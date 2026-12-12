import '../../crypto/e2ee_service.dart';

class UserProfile {
  const UserProfile({
    required this.id,
    required this.username,
    required this.publicKey,
    this.h3Cell,
    this.displayName,
    this.bio,
    this.avatarId = 'pigeon_amber',
  });

  final String id;
  final String username;
  final String publicKey;
  final String? h3Cell;
  final String? displayName;
  final String? bio;
  final String avatarId;

  String get effectiveName =>
      (displayName != null && displayName!.trim().isNotEmpty)
          ? displayName!.trim()
          : '@$username';

  UserProfile copyWith({
    String? h3Cell,
    String? displayName,
    bool clearDisplayName = false,
    String? bio,
    bool clearBio = false,
    String? avatarId,
  }) {
    return UserProfile(
      id: id,
      username: username,
      publicKey: publicKey,
      h3Cell: h3Cell ?? this.h3Cell,
      displayName: clearDisplayName ? null : (displayName ?? this.displayName),
      bio: clearBio ? null : (bio ?? this.bio),
      avatarId: avatarId ?? this.avatarId,
    );
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      username: json['username'] as String,
      publicKey: json['public_key'] as String,
      h3Cell: json['h3_cell'] as String?,
      displayName: json['display_name'] as String?,
      bio: json['bio'] as String?,
      avatarId: (json['avatar_id'] as String?) ?? 'pigeon_amber',
    );
  }
}

class KeyBackupRecord {
  const KeyBackupRecord({
    required this.id,
    required this.userId,
    required this.unlockType,
    this.credentialId,
    required this.salt,
    required this.wrappedPrivateKey,
  });

  final String id;
  final String userId;
  final String unlockType; // 'passkey_prf' | 'passphrase'
  final String? credentialId;
  final String salt;
  final String wrappedPrivateKey;

  factory KeyBackupRecord.fromJson(Map<String, dynamic> json) {
    return KeyBackupRecord(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      unlockType: json['unlock_type'] as String,
      credentialId: json['credential_id'] as String?,
      salt: json['salt'] as String,
      wrappedPrivateKey: json['wrapped_private_key'] as String,
    );
  }
}

enum VaultStage {
  unconfigured,
  loading,
  unauthenticated,
  needsKeySetup,
  locked,
  unlocked,
}

class AuthVaultState {
  const AuthVaultState({
    required this.stage,
    this.userId,
    this.email,
    this.profile,
    this.backups = const <KeyBackupRecord>[],
    this.identity,
    this.busyMessage,
    this.errorMessage,
    this.infoMessage,
  });

  final VaultStage stage;
  final String? userId;
  final String? email;
  final UserProfile? profile;
  final List<KeyBackupRecord> backups;
  final E2eeIdentity? identity;
  final String? busyMessage;
  final String? errorMessage;
  final String? infoMessage;

  bool get isBusy => busyMessage != null;

  bool get hasPasskeyPrf =>
      backups.any((b) => b.unlockType == 'passkey_prf');

  bool get hasPassphrase =>
      backups.any((b) => b.unlockType == 'passphrase');

  AuthVaultState copyWith({
    VaultStage? stage,
    String? userId,
    String? email,
    UserProfile? profile,
    List<KeyBackupRecord>? backups,
    E2eeIdentity? identity,
    String? busyMessage,
    bool clearBusy = false,
    String? errorMessage,
    bool clearError = false,
    String? infoMessage,
    bool clearInfo = false,
  }) {
    return AuthVaultState(
      stage: stage ?? this.stage,
      userId: userId ?? this.userId,
      email: email ?? this.email,
      profile: profile ?? this.profile,
      backups: backups ?? this.backups,
      identity: identity ?? this.identity,
      busyMessage: clearBusy ? null : (busyMessage ?? this.busyMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      infoMessage: clearInfo ? null : (infoMessage ?? this.infoMessage),
    );
  }
}
