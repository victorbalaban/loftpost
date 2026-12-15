import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config.dart';
import '../core/supabase_provider.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/auth_models.dart';
import 'web_push_client.dart';

final webPushClientProvider =
    Provider<WebPushClient>((ref) => createWebPushClient());

class PushRepository {
  PushRepository(this._client);

  final SupabaseClient _client;

  Future<void> saveSubscription({
    required String userId,
    required BrowserPushSubscription subscription,
  }) async {
    await _client.from('push_subscriptions').upsert(
      {
        'user_id': userId,
        'endpoint': subscription.endpoint,
        'p256dh': subscription.p256dh,
        'auth_secret': subscription.authSecret,
      },
      onConflict: 'user_id,endpoint',
    );
  }

  Future<void> deleteSubscription({
    required String userId,
    required String endpoint,
  }) async {
    await _client
        .from('push_subscriptions')
        .delete()
        .eq('user_id', userId)
        .eq('endpoint', endpoint);
  }

  Future<int> countMySubscriptions(String userId) async {
    final rows = await _client
        .from('push_subscriptions')
        .select('id')
        .eq('user_id', userId);
    return rows.length;
  }
}

final pushRepositoryProvider = Provider<PushRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  return PushRepository(client);
});

class PushAlertsState {
  const PushAlertsState({
    this.env = const PushEnvStatus(
      isPushSupported: false,
      isIosSafariNonStandalone: false,
      isStandalone: false,
      permission: PushPermissionState.unsupported,
    ),
    this.subscriptionCount = 0,
    this.isBusy = false,
    this.bannerDismissed = false,
    this.permissionPromptDismissed = false,
    this.statusMessage,
    this.errorMessage,
  });

  final PushEnvStatus env;
  final int subscriptionCount;
  final bool isBusy;
  final bool bannerDismissed;
  final bool permissionPromptDismissed;
  final String? statusMessage;
  final String? errorMessage;

  bool get isAlertsEnabled =>
      env.permission == PushPermissionState.granted && subscriptionCount > 0;

  bool get showIosInstallBanner =>
      env.isIosSafariNonStandalone && !bannerDismissed;

  bool get showPermissionPrompt =>
      AppConfig.isPushConfigured &&
      env.isPushSupported &&
      !isAlertsEnabled &&
      env.permission == PushPermissionState.promptNeeded &&
      !permissionPromptDismissed;

  PushAlertsState copyWith({
    PushEnvStatus? env,
    int? subscriptionCount,
    bool? isBusy,
    bool? bannerDismissed,
    bool? permissionPromptDismissed,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PushAlertsState(
      env: env ?? this.env,
      subscriptionCount: subscriptionCount ?? this.subscriptionCount,
      isBusy: isBusy ?? this.isBusy,
      bannerDismissed: bannerDismissed ?? this.bannerDismissed,
      permissionPromptDismissed:
          permissionPromptDismissed ?? this.permissionPromptDismissed,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final pushControllerProvider =
    NotifierProvider<PushController, PushAlertsState>(PushController.new);

class PushController extends Notifier<PushAlertsState> {
  static const Duration _statusDismissDuration = Duration(seconds: 5);

  Timer? _statusDismissTimer;

  @override
  PushAlertsState build() {
    _cancelStatusTimer();
    ref.onDispose(_cancelStatusTimer);
    final vault = ref.watch(authControllerProvider);
    Future.microtask(() => refreshStatus(userId: vault.userId, stage: vault.stage));
    return const PushAlertsState();
  }

  void _cancelStatusTimer() {
    _statusDismissTimer?.cancel();
    _statusDismissTimer = null;
  }

  void _scheduleStatusDismiss() {
    _cancelStatusTimer();
    _statusDismissTimer = Timer(_statusDismissDuration, () {
      _statusDismissTimer = null;
      state = state.copyWith(clearStatus: true);
    });
  }

  Future<void> refreshStatus({String? userId, VaultStage? stage}) async {
    final client = ref.read(webPushClientProvider);
    final env = await client.inspectEnvironment();
    var count = 0;

    final repo = ref.read(pushRepositoryProvider);
    if (repo != null && userId != null && stage == VaultStage.unlocked) {
      try {
        count = await repo.countMySubscriptions(userId);
      } catch (_) {
        // Non-fatal.
      }
    }

    state = state.copyWith(env: env, subscriptionCount: count);
  }

  void dismissIosBanner() {
    state = state.copyWith(bannerDismissed: true);
  }

  void dismissPermissionPrompt() {
    state = state.copyWith(permissionPromptDismissed: true);
  }

  Future<void> enablePigeonAlerts() async {
    if (!AppConfig.isPushConfigured) {
      state = state.copyWith(
        errorMessage:
            'VAPID_PUBLIC_KEY is not configured. Pass it via --dart-define-from-file=.env.',
      );
      return;
    }

    final repo = ref.read(pushRepositoryProvider);
    final userId = ref.read(authControllerProvider).userId;
    if (repo == null || userId == null) return;

    _cancelStatusTimer();
    state = state.copyWith(
      isBusy: true,
      clearError: true,
      clearStatus: true,
    );

    try {
      final client = ref.read(webPushClientProvider);
      final sub = await client.subscribe(AppConfig.vapidPublicKey);
      await repo.saveSubscription(userId: userId, subscription: sub);

      final env = await client.inspectEnvironment();
      final count = await repo.countMySubscriptions(userId);

      state = state.copyWith(
        env: env,
        subscriptionCount: count,
        isBusy: false,
        statusMessage: 'Pigeon landing alerts enabled on this device.',
      );
      _scheduleStatusDismiss();
    } catch (e) {
      final env = await ref.read(webPushClientProvider).inspectEnvironment();
      state = state.copyWith(
        env: env,
        isBusy: false,
        errorMessage: 'Could not enable alerts: $e',
      );
    }
  }

  Future<void> disablePigeonAlerts() async {
    final repo = ref.read(pushRepositoryProvider);
    final userId = ref.read(authControllerProvider).userId;
    if (repo == null || userId == null) return;

    _cancelStatusTimer();
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final endpoint =
          await ref.read(webPushClientProvider).unsubscribeAndGetEndpoint();
      if (endpoint != null) {
        await repo.deleteSubscription(userId: userId, endpoint: endpoint);
      }
      final env = await ref.read(webPushClientProvider).inspectEnvironment();
      final count = await repo.countMySubscriptions(userId);
      state = state.copyWith(
        env: env,
        subscriptionCount: count,
        isBusy: false,
        statusMessage: 'Pigeon alerts disabled for this browser.',
      );
      _scheduleStatusDismiss();
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'Could not disable alerts: $e',
      );
    }
  }
}
