import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/sketch_modal_sheet.dart';
import '../flights/flight_gamification.dart';
import '../flights/flight_models.dart';
import '../flights/loft_controller.dart';
import 'profile_avatars.dart';

/// Opens a modal sheet showing a friend's profile, shared flight stats, and actions.
Future<void> showFriendProfileSheet(
  BuildContext context, {
  required FriendshipRecord friendship,
  PeerProfile? peer,
  VoidCallback? onSendPigeon,
}) {
  return showSketchModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => FriendProfileSheet(
      friendship: friendship,
      peer: peer,
      onSendPigeon: onSendPigeon,
    ),
  );
}

class FriendProfileSheet extends ConsumerWidget {
  const FriendProfileSheet({
    super.key,
    required this.friendship,
    this.peer,
    this.onSendPigeon,
  });

  final FriendshipRecord friendship;
  final PeerProfile? peer;
  final VoidCallback? onSendPigeon;

  Future<void> _confirmRemove(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Remove friend?'),
        content: Text(
          'Remove @${friendship.peerUsername} from your friends? '
          'You will need to send a new request to exchange pigeons again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    await ref.read(loftControllerProvider.notifier).removeFriendship(friendship);
    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loft = ref.watch(loftControllerProvider);
    final scheme = Theme.of(context).colorScheme;

    final peerId = friendship.peerId;
    final resolvedPeer = peer ??
        loft.contacts.where((c) => c.id == peerId).firstOrNull;
    final avatarId = resolvedPeer?.avatarId ?? 'pigeon_amber';
    final displayName = resolvedPeer?.effectiveName ?? '@${friendship.peerUsername}';
    final bio = resolvedPeer?.bio;
    final hasLocation = resolvedPeer?.hasLocation ?? false;

    final sharedFlights = loft.flights
        .where((f) => f.senderId == peerId || f.recipientId == peerId)
        .toList(growable: false);
    final sharedStats = FlightStats.fromFlights(sharedFlights, loft.nowUtc);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              PigeonAvatarBadge(avatarId: avatarId, radius: 42),
              const SizedBox(height: 12),
              Text(
                displayName,
                style: AppTypography.boldTitleLarge(context),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 2),
              Text(
                '@${friendship.peerUsername}',
                style: AppTypography.mutedBodyMedium(context),
              ),
              const SizedBox(height: 8),
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                  hasLocation ? Icons.location_on : Icons.location_off_outlined,
                  size: 16,
                  color: hasLocation
                      ? scheme.secondary
                      : AppColors.of(context).inkDisabled,
                ),
                label: Text(
                  hasLocation ? 'Neighborhood set' : 'No neighborhood yet',
                ),
              ),
              if (bio != null && bio.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  bio.trim(),
                  textAlign: TextAlign.center,
                  style: AppTypography.secondaryBodyMedium(context),
                ),
              ],
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            decoration: AppTheme.sketchBox(
              context,
              color: AppColors.of(context).postItBg,
              borderRadius: AppRadii.callout,
              shadowOffset: const Offset(3, 3),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    value: '${sharedStats.totalFlights}',
                    label: 'Pigeons',
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    value: '${sharedStats.totalKm.toStringAsFixed(0)} km',
                    label: 'Flown Together',
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    value: sharedStats.totalFlights > 0
                        ? '${sharedStats.longestKm.toStringAsFixed(0)} km'
                        : '—',
                    label: 'Longest',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () {
              ref.read(loftControllerProvider.notifier).selectPeer(peerId);
              Navigator.of(context).pop();
              onSendPigeon?.call();
            },
            icon: const Icon(Icons.send_rounded),
            label: Text('Send Pigeon to @${friendship.peerUsername}'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: scheme.error),
            onPressed: () => _confirmRemove(context, ref),
            icon: const Icon(Icons.person_remove_outlined),
            label: const Text('Remove Friend'),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: AppTypography.boldTitleMedium(context),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: AppTypography.mutedLabelSmall(context),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
