import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_provider.dart';
import '../../crypto/e2ee_service.dart';
import '../../crypto/key_wrapping.dart';
import '../../crypto/webauthn_prf.dart';
import 'auth_models.dart';
import 'auth_repository.dart';

final e2eeServiceProvider = Provider<E2eeService>((ref) => E2eeService());

final passphraseKeyWrapperProvider =
    Provider<PassphraseKeyWrapper>((ref) => PassphraseKeyWrapper());

final prfKeyWrapperProvider =
    Provider<PrfKeyWrapper>((ref) => PrfKeyWrapper());

final webAuthnPrfClientProvider =
    Provider<WebAuthnPrfClient>((ref) => createWebAuthnPrfClient());

final authRepositoryProvider = Provider<AuthRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  return AuthRepository(client);
});

final authControllerProvider =
    NotifierProvider<AuthController, AuthVaultState>(AuthController.new);

class AuthController extends Notifier<AuthVaultState> {
  StreamSubscription<AuthState>? _authSub;

  @override
  AuthVaultState build() {
    final repo = ref.watch(authRepositoryProvider);
    if (repo == null) {
      return const AuthVaultState(stage: VaultStage.unconfigured);
    }

    _authSub?.cancel();
    _authSub = repo.authStateChanges.listen((authState) {
      final event = authState.event;
      if (event == AuthChangeEvent.signedOut) {
        state = const AuthVaultState(stage: VaultStage.unauthenticated);
      }
    });
    ref.onDispose(() {
      _authSub?.cancel();
    });

    final user = repo.currentUser;
    if (user == null) {
      return const AuthVaultState(stage: VaultStage.unauthenticated);
    }

    Future.microtask(() => _loadUserVault(user));
    return AuthVaultState(
      stage: VaultStage.loading,
      userId: user.id,
      email: user.email,
      busyMessage: 'Loading your account...',
    );
  }

  Future<void> _loadUserVault(User user) async {
    final repo = ref.read(authRepositoryProvider);
    if (repo == null) return;

    try {
      final profile = await repo.fetchProfile(user.id);
      final backups = await repo.fetchBackups(user.id);

      if (profile == null || backups.isEmpty) {
        state = AuthVaultState(
          stage: VaultStage.needsKeySetup,
          userId: user.id,
          email: user.email,
          profile: profile,
          backups: backups,
        );
        return;
      }

      state = AuthVaultState(
        stage: VaultStage.locked,
        userId: user.id,
        email: user.email,
        profile: profile,
        backups: backups,
      );
    } catch (e) {
      state = AuthVaultState(
        stage: VaultStage.unauthenticated,
        errorMessage: 'Failed to load vault: $e',
      );
    }
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String username,
    required String recoveryPassphrase,
    String? captchaToken,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    if (repo == null) return;

    state = state.copyWith(
      busyMessage: 'Creating your account...',
      clearError: true,
      clearInfo: true,
    );

    try {
      final response = await repo.signUp(
        email: email,
        password: password,
        captchaToken: captchaToken,
      );
      final user = response.user;
      if (user == null) {
        state = state.copyWith(
          stage: VaultStage.unauthenticated,
          clearBusy: true,
          errorMessage: 'Sign-up did not return a user record.',
        );
        return;
      }

      if (response.session == null) {
        state = AuthVaultState(
          stage: VaultStage.unauthenticated,
          infoMessage:
              'Check your email to confirm your account, then sign in to set up your private messages.',
        );
        return;
      }

      await _initializeVaultForUser(
        repo: repo,
        user: user,
        username: username,
        recoveryPassphrase: recoveryPassphrase,
      );
    } on AuthException catch (e) {
      state = state.copyWith(
        stage: VaultStage.unauthenticated,
        clearBusy: true,
        errorMessage: e.message,
      );
    } on PostgrestException catch (e) {
      state = state.copyWith(
        stage: VaultStage.unauthenticated,
        clearBusy: true,
        errorMessage: _friendlyProfileError(e),
      );
    } catch (e) {
      state = state.copyWith(
        stage: VaultStage.unauthenticated,
        clearBusy: true,
        errorMessage: 'Sign-up failed: $e',
      );
    }
  }

  Future<void> signIn({
    required String email,
    required String password,
    String? captchaToken,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    if (repo == null) return;

    state = state.copyWith(
      busyMessage: 'Signing in...',
      clearError: true,
      clearInfo: true,
    );

    try {
      final response = await repo.signIn(
        email: email,
        password: password,
        captchaToken: captchaToken,
      );
      final user = response.user;
      if (user == null) {
        state = state.copyWith(
          clearBusy: true,
          errorMessage: 'Invalid credentials.',
        );
        return;
      }
      await _loadUserVault(user);
    } on AuthException catch (e) {
      state = state.copyWith(
        stage: VaultStage.unauthenticated,
        clearBusy: true,
        errorMessage: e.message,
      );
    } on PostgrestException catch (e) {
      state = state.copyWith(
        stage: VaultStage.unauthenticated,
        clearBusy: true,
        errorMessage: _friendlyProfileError(e),
      );
    } catch (e) {
      state = state.copyWith(
        stage: VaultStage.unauthenticated,
        clearBusy: true,
        errorMessage: 'Sign-in failed: $e',
      );
    }
  }

  Future<void> completeVaultSetup({
    required String username,
    required String recoveryPassphrase,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final user = repo?.currentUser;
    if (repo == null || user == null) return;

    state = state.copyWith(
      busyMessage: 'Setting up your private key...',
      clearError: true,
      clearInfo: true,
    );

    try {
      await _initializeVaultForUser(
        repo: repo,
        user: user,
        username: username,
        recoveryPassphrase: recoveryPassphrase,
      );
    } on PostgrestException catch (e) {
      state = state.copyWith(
        clearBusy: true,
        errorMessage: _friendlyProfileError(e),
      );
    } catch (e) {
      state = state.copyWith(
        clearBusy: true,
        errorMessage: 'Vault setup failed: $e',
      );
    }
  }

  Future<void> _initializeVaultForUser({
    required AuthRepository repo,
    required User user,
    required String username,
    required String recoveryPassphrase,
  }) async {
    state = state.copyWith(
      busyMessage: 'Securing your recovery passphrase...',
    );
    final e2ee = ref.read(e2eeServiceProvider);
    final wrapper = ref.read(passphraseKeyWrapperProvider);

    final identity = await e2ee.generateIdentity();
    final backup = await wrapper.wrapPrivateKey(
      privateKeyBytes: identity.privateKeyBytes,
      passphrase: recoveryPassphrase,
    );

    final profile = await repo.upsertProfile(
      userId: user.id,
      username: username,
      publicKeyBase64: identity.publicKeyBase64,
    );
    await repo.insertBackup(userId: user.id, backup: backup);
    final backups = await repo.fetchBackups(user.id);

    state = AuthVaultState(
      stage: VaultStage.unlocked,
      userId: user.id,
      email: user.email,
      profile: profile,
      backups: backups,
      identity: identity,
      infoMessage:
          'Account ready! You can also enable Face ID / Touch ID unlock in Profile settings.',
    );
  }

  Future<void> unlockWithPassphrase(String passphrase) async {
    final profile = state.profile;
    final backup = state.backups
        .where((b) => b.unlockType == 'passphrase')
        .firstOrNull;
    if (profile == null || backup == null) {
      state = state.copyWith(
        errorMessage: 'No passphrase backup found for this account.',
      );
      return;
    }

    state = state.copyWith(
      busyMessage: 'Checking recovery passphrase...',
      clearError: true,
      clearInfo: true,
    );

    try {
      final wrapper = ref.read(passphraseKeyWrapperProvider);
      final e2ee = ref.read(e2eeServiceProvider);

      final seed = await wrapper.unwrapPrivateKey(
        wrappedPrivateKeyBase64: backup.wrappedPrivateKey,
        saltBase64: backup.salt,
        passphrase: passphrase,
      );
      final identity = await e2ee.identityFromSeed(seed);
      if (identity.publicKeyBase64 != profile.publicKey) {
        throw StateError('Recovered public key does not match profile key.');
      }

      state = state.copyWith(
        stage: VaultStage.unlocked,
        identity: identity,
        clearBusy: true,
        clearError: true,
      );
    } catch (_) {
      state = state.copyWith(
        clearBusy: true,
        errorMessage: 'Incorrect recovery passphrase or corrupted key backup.',
      );
    }
  }

  Future<void> unlockWithPasskeyPrf() async {
    final profile = state.profile;
    final backup = state.backups
        .where((b) => b.unlockType == 'passkey_prf' && b.credentialId != null)
        .firstOrNull;
    if (profile == null || backup == null) {
      state = state.copyWith(
        errorMessage: 'No Passkey PRF backup enrolled on this account.',
      );
      return;
    }

    state = state.copyWith(
      busyMessage: 'Waiting for Face ID / Touch ID...',
      clearError: true,
      clearInfo: true,
    );

    try {
      final webAuthn = ref.read(webAuthnPrfClientProvider);
      final prfWrapper = ref.read(prfKeyWrapperProvider);
      final e2ee = ref.read(e2eeServiceProvider);

      final saltBytes = Uint8List.fromList(base64Decode(backup.salt));
      final prfOutput = await webAuthn.evaluatePrf(
        credentialIdBase64Url: backup.credentialId!,
        prfSalt: saltBytes,
      );
      final seed = await prfWrapper.unwrapPrivateKey(
        wrappedPrivateKeyBase64: backup.wrappedPrivateKey,
        saltBase64: backup.salt,
        prfOutput: prfOutput,
      );
      final identity = await e2ee.identityFromSeed(seed);
      if (identity.publicKeyBase64 != profile.publicKey) {
        throw StateError('Unwrapped Passkey identity does not match profile.');
      }

      state = state.copyWith(
        stage: VaultStage.unlocked,
        identity: identity,
        clearBusy: true,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(
        clearBusy: true,
        errorMessage: 'Passkey unlock failed: $e',
      );
    }
  }

  Future<void> enrollPasskeyPrf() async {
    final repo = ref.read(authRepositoryProvider);
    final profile = state.profile;
    final identity = state.identity;
    final userId = state.userId;
    if (repo == null || profile == null || identity == null || userId == null) {
      return;
    }

    final webAuthn = ref.read(webAuthnPrfClientProvider);
    if (!webAuthn.isSupported) {
      state = state.copyWith(
        errorMessage:
            'WebAuthn PRF is unavailable here (requires HTTPS/localhost in Chrome 128+ or Safari 18+).',
      );
      return;
    }

    state = state.copyWith(
      busyMessage: 'Registering biometric Passkey with PRF...',
      clearError: true,
      clearInfo: true,
    );

    try {
      final registration = await webAuthn.registerAndEvaluatePrf(
        userId: userId,
        username: state.email ?? profile.username,
        displayName: profile.username,
      );

      if (!registration.prfEnabled || registration.prfOutput == null) {
        state = state.copyWith(
          clearBusy: true,
          errorMessage:
              'Passkey registered, but your browser/authenticator reported prf.enabled = false. '
              'Your Argon2id recovery passphrase remains your active key backup.',
        );
        return;
      }

      final prfWrapper = ref.read(prfKeyWrapperProvider);
      final wrapped = await prfWrapper.wrapPrivateKey(
        privateKeyBytes: identity.privateKeyBytes,
        prfOutput: registration.prfOutput!,
        prfSalt: registration.prfSalt,
        credentialId: registration.credentialIdBase64Url,
      );

      await repo.insertBackup(userId: userId, backup: wrapped);
      final backups = await repo.fetchBackups(userId);

      state = state.copyWith(
        backups: backups,
        clearBusy: true,
        infoMessage:
            'Biometric unlock enabled! Both Face ID / Touch ID and your recovery passphrase can unlock your messages.',
      );
    } catch (e) {
      state = state.copyWith(
        clearBusy: true,
        errorMessage: 'Passkey enrollment failed: $e',
      );
    }
  }

  void updateProfileH3Cell(String h3Cell) {
    final profile = state.profile;
    if (profile == null || profile.h3Cell == h3Cell) return;
    state = state.copyWith(
      profile: profile.copyWith(h3Cell: h3Cell),
    );
  }

  /// Updates the signed-in user's display name, bio, and preset avatar badge.
  Future<String?> updateProfileDetails({
    String? displayName,
    String? bio,
    required String avatarId,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final userId = state.userId;
    if (repo == null || userId == null) {
      return 'You must be signed in to update your profile.';
    }
    try {
      final updated = await repo.updateProfileDetails(
        userId: userId,
        displayName: displayName,
        bio: bio,
        avatarId: avatarId,
      );
      state = state.copyWith(
        profile: updated,
        clearError: true,
        infoMessage: 'Profile updated.',
      );
      return null;
    } on PostgrestException catch (e) {
      return _friendlyProfileError(e);
    } catch (e) {
      return 'Could not update profile: $e';
    }
  }

  void lockVault() {
    if (state.stage != VaultStage.unlocked) return;
    state = AuthVaultState(
      stage: VaultStage.locked,
      userId: state.userId,
      email: state.email,
      profile: state.profile,
      backups: state.backups,
      infoMessage: 'Messages locked. Your key has been cleared from memory.',
    );
  }

  Future<String?> updatePassword(String newPassword) async {
    final repo = ref.read(authRepositoryProvider);
    if (repo == null || state.userId == null) {
      return 'You must be signed in to update your password.';
    }
    try {
      await repo.updatePassword(newPassword);
      state = state.copyWith(
        clearError: true,
        infoMessage: 'Password updated.',
      );
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return 'Could not update password: $e';
    }
  }

  Future<String?> changeRecoveryPassphrase({
    required String newPassphrase,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final userId = state.userId;
    final identity = state.identity;
    if (repo == null || userId == null || identity == null) {
      return 'Unlock your messages first to change your recovery passphrase.';
    }
    try {
      final wrapper = ref.read(passphraseKeyWrapperProvider);
      final backup = await wrapper.wrapPrivateKey(
        privateKeyBytes: identity.privateKeyBytes,
        passphrase: newPassphrase,
      );
      await repo.replacePassphraseBackup(userId: userId, backup: backup);
      final backups = await repo.fetchBackups(userId);
      state = state.copyWith(
        backups: backups,
        clearError: true,
        infoMessage: 'Recovery passphrase updated.',
      );
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (e) {
      return 'Could not update recovery passphrase: $e';
    }
  }

  Future<String?> deleteAccount() async {
    final repo = ref.read(authRepositoryProvider);
    if (repo == null || state.userId == null) {
      return 'You must be signed in to delete your account.';
    }
    try {
      await repo.deleteAccount();
      state = const AuthVaultState(
        stage: VaultStage.unauthenticated,
        infoMessage: 'Your account has been permanently deleted.',
      );
      return null;
    } on FunctionException catch (e) {
      final details = e.details;
      if (details is Map && details['error'] is String) {
        return details['error'] as String;
      }
      return e.reasonPhrase ?? 'Account deletion failed.';
    } catch (e) {
      return 'Could not delete account: $e';
    }
  }

  Future<void> signOut() async {
    final repo = ref.read(authRepositoryProvider);
    await repo?.signOut();
    state = const AuthVaultState(stage: VaultStage.unauthenticated);
  }

  String _friendlyProfileError(PostgrestException e) {
    if (e.code == '23505' && e.message.toLowerCase().contains('username')) {
      return 'That username is already taken. Please choose another.';
    }
    if (e.code == '23505') {
      return 'That username is already taken. Please choose another.';
    }
    return e.message;
  }
}
