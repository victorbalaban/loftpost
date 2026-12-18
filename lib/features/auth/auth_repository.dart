import 'package:supabase_flutter/supabase_flutter.dart';

import '../../crypto/key_wrapping.dart';
import 'auth_models.dart';

class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  User? get currentUser => _client.auth.currentUser;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    String? captchaToken,
  }) {
    return _client.auth.signUp(
      email: email.trim(),
      password: password,
      captchaToken: captchaToken,
    );
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
    String? captchaToken,
  }) {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
      captchaToken: captchaToken,
    );
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<void> updatePassword(String newPassword) async {
    await _client.auth.updateUser(UserAttributes(password: newPassword));
  }

  Future<void> deleteAccount() async {
    final response = await _client.functions.invoke('delete-account');
    if (response.status < 200 || response.status >= 300) {
      final data = response.data;
      final message = (data is Map && data['error'] is String)
          ? data['error'] as String
          : 'Account deletion failed (HTTP ${response.status}).';
      throw StateError(message);
    }
    await _client.auth.signOut();
  }

  static const _profileColumns =
      'id, username, public_key, h3_cell, display_name, bio, avatar_id';

  Future<UserProfile?> fetchProfile(String userId) async {
    final data = await _client
        .from('profiles')
        .select(_profileColumns)
        .eq('id', userId)
        .maybeSingle();
    if (data == null) return null;
    return UserProfile.fromJson(data);
  }

  Future<UserProfile> upsertProfile({
    required String userId,
    required String username,
    required String publicKeyBase64,
  }) async {
    final data = await _client
        .from('profiles')
        .upsert({
          'id': userId,
          'username': username.trim(),
          'public_key': publicKeyBase64,
        })
        .select(_profileColumns)
        .single();
    return UserProfile.fromJson(data);
  }

  Future<UserProfile> updateProfileDetails({
    required String userId,
    String? displayName,
    String? bio,
    required String avatarId,
  }) async {
    final trimmedName = displayName?.trim();
    final trimmedBio = bio?.trim();
    final data = await _client
        .from('profiles')
        .update({
          'display_name':
              (trimmedName == null || trimmedName.isEmpty) ? null : trimmedName,
          'bio': (trimmedBio == null || trimmedBio.isEmpty) ? null : trimmedBio,
          'avatar_id': avatarId,
        })
        .eq('id', userId)
        .select(_profileColumns)
        .single();
    return UserProfile.fromJson(data);
  }

  Future<List<KeyBackupRecord>> fetchBackups(String userId) async {
    final rows = await _client
        .from('key_backups')
        .select('id, user_id, unlock_type, credential_id, salt, wrapped_private_key')
        .eq('user_id', userId);
    return rows.map(KeyBackupRecord.fromJson).toList();
  }

  Future<void> insertBackup({
    required String userId,
    required WrappedKeyBackup backup,
  }) async {
    await _client.from('key_backups').insert({
      'user_id': userId,
      'unlock_type': backup.unlockType,
      'credential_id': backup.credentialId,
      'salt': backup.saltBase64,
      'wrapped_private_key': backup.wrappedPrivateKeyBase64,
    });
  }

  Future<void> replacePassphraseBackup({
    required String userId,
    required WrappedKeyBackup backup,
  }) async {
    final updated = await _client
        .from('key_backups')
        .update({
          'salt': backup.saltBase64,
          'wrapped_private_key': backup.wrappedPrivateKeyBase64,
        })
        .eq('user_id', userId)
        .eq('unlock_type', 'passphrase')
        .select('id');

    if (updated.isEmpty) {
      await insertBackup(userId: userId, backup: backup);
    }
  }
}
