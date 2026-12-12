import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../auth/auth_controller.dart';
import '../flights/flight_gamification.dart';
import '../flights/loft_controller.dart';
import '../friends/friends_sheet.dart';
import 'edit_profile_sheet.dart';
import 'profile_avatars.dart';
import 'settings_sheet.dart';

/// Redesigned social + gamified Profile tab.
class ProfileView extends ConsumerWidget {
  const ProfileView({super.key, this.onNavigateToMap});

  final VoidCallback? onNavigateToMap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vault = ref.watch(authControllerProvider);
    final loft = ref.watch(loftControllerProvider);
    final profile = vault.profile;
    final stats = FlightStats.fromFlights(loft.flights, loft.nowUtc);
    final acceptedCount = loft.acceptedFriendships.length;
    final scheme = Theme.of(context).colorScheme;

    final hasDisplayName =
        profile?.displayName != null && profile!.displayName!.trim().isNotEmpty;
    final hasBio = profile?.bio != null && profile!.bio!.trim().isNotEmpty;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Profile Header Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: profile == null
                            ? null
                            : () => showEditProfileSheet(
                                  context,
                                  profile: profile,
                                ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            PigeonAvatarBadge(
                              avatarId: profile?.avatarId,
                              radius: 44,
                            ),
                            Positioned(
                              right: -2,
                              bottom: -2,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Theme.of(context).cardColor,
                                    width: 2,
                                  ),
                                ),
                                child: Icon(
                                  Icons.edit,
                                  size: 14,
                                  color: scheme.onPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        hasDisplayName
                            ? profile.displayName!.trim()
                            : '@${profile?.username ?? 'friend'}',
                        style: AppTypography.boldHeadlineSmall(context),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '@${profile?.username ?? 'friend'}',
                        style: AppTypography.mutedBodyMedium(context),
                      ),
                      const SizedBox(height: 10),
                      if (hasBio)
                        Text(
                          profile.bio!.trim(),
                          textAlign: TextAlign.center,
                          style: AppTypography.highBodyMedium(context),
                        )
                      else if (profile != null)
                        GestureDetector(
                          onTap: () => showEditProfileSheet(
                            context,
                            profile: profile,
                          ),
                          child: Text(
                            'Add a short bio...',
                            style: AppTypography.placeholderBodySmall(context),
                          ),
                        ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(
                              loft.myLocation != null
                                  ? Icons.location_on
                                  : Icons.location_off_outlined,
                              size: 16,
                              color: loft.myLocation != null
                                  ? scheme.secondary
                                  : AppColors.of(context).inkDisabled,
                            ),
                            label: Text(
                              loft.myLocation != null
                                  ? 'Neighborhood set'
                                  : 'Set neighborhood',
                            ),
                            onPressed: () => showSettingsSheet(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: profile == null
                                  ? null
                                  : () => showEditProfileSheet(
                                        context,
                                        profile: profile,
                                      ),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Edit Profile'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          IconButton.outlined(
                            tooltip: 'Settings',
                            onPressed: () => showSettingsSheet(context),
                            icon: const Icon(Icons.settings_outlined),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 2. KPI Stats Row
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(
                          child: _KpiStat(
                            value: '${stats.totalFlights}',
                            label: 'Pigeons',
                          ),
                        ),
                        VerticalDivider(
                          width: 2,
                          thickness: 2,
                          color: AppColors.of(context).borderSketch,
                        ),
                        Expanded(
                          child: _KpiStat(
                            value: '${stats.totalKm.toStringAsFixed(0)} km',
                            label: 'Flown',
                          ),
                        ),
                        VerticalDivider(
                          width: 2,
                          thickness: 2,
                          color: AppColors.of(context).borderSketch,
                        ),
                        Expanded(
                          child: _KpiStat(
                            value: '$acceptedCount',
                            label: 'Friends',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 3. Gamified Rank & Progress Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: AppTheme.sketchBox(
                              context,
                              color: AppColors.of(context).postItBg,
                              borderRadius: AppRadii.iconBadge,
                              shadowOffset: const Offset(2, 2),
                            ),
                            child: Icon(
                              Icons.emoji_events,
                              color: scheme.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  stats.rankTitle,
                                  style: AppTypography.boldTitleMedium(context),
                                ),
                                Text(
                                  'Rank Tier ${stats.rankTierIndex + 1} of 5',
                                  style: AppTypography.mutedLabelSmall(context),
                                ),
                              ],
                            ),
                          ),
                          if (stats.longestKm > 0)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                'Best: ${stats.longestKm.toStringAsFixed(0)} km',
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: AppRadii.progress,
                        child: LinearProgressIndicator(
                          value: stats.progressToNextRank,
                          minHeight: 8,
                          backgroundColor: AppColors.of(context).borderSubtle,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            stats.isMaxRank ? scheme.secondary : scheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        stats.isMaxRank
                            ? 'Max rank achieved! Your flock rules the skies.'
                            : '${stats.kmToNextRank.toStringAsFixed(0)} km to ${stats.nextRankTitle}',
                        style: AppTypography.secondaryBodySmall(context),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 4. Friends Section Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: FriendsSection(onSendPigeon: onNavigateToMap),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiStat extends StatelessWidget {
  const _KpiStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: AppTypography.boldTitleLarge(context),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: AppTypography.mutedBodySmall(context),
        ),
      ],
    );
  }
}
