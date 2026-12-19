import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/sketch_modal_sheet.dart';
import '../auth/auth_controller.dart';
import '../flights/loft_controller.dart';
import '../profile/friend_profile_sheet.dart';
import '../profile/profile_avatars.dart';

/// Opens the Friends & Friend Requests modal sheet.
Future<void> showFriendsSheet(BuildContext context) {
  return showSketchModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => const FriendsSheet(),
  );
}

class FriendsSheet extends StatelessWidget {
  const FriendsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        child: const SingleChildScrollView(
          child: FriendsSection(),
        ),
      ),
    );
  }
}

/// Reusable inline Friends & Friend Requests section (add by @username,
/// accept/decline incoming requests, cancel sent requests, view friend profiles).
class FriendsSection extends ConsumerStatefulWidget {
  const FriendsSection({super.key, this.onSendPigeon});

  final void Function(String peerId)? onSendPigeon;

  @override
  ConsumerState<FriendsSection> createState() => _FriendsSectionState();
}

class _FriendsSectionState extends ConsumerState<FriendsSection> {
  static const Duration _successDismissDuration = Duration(seconds: 5);

  final _usernameCtrl = TextEditingController();
  Timer? _successDismissTimer;
  bool _submitting = false;
  String? _formError;
  String? _formSuccess;

  @override
  void dispose() {
    _successDismissTimer?.cancel();
    _usernameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    _successDismissTimer?.cancel();
    setState(() {
      _submitting = true;
      _formError = null;
      _formSuccess = null;
    });

    final err = await ref
        .read(loftControllerProvider.notifier)
        .sendFriendRequest(_usernameCtrl.text);

    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (err != null) {
        _formError = err;
      } else {
        _formSuccess = ref.read(loftControllerProvider).statusMessage ??
            'Friend request sent.';
        _usernameCtrl.clear();
        _successDismissTimer = Timer(_successDismissDuration, () {
          if (mounted) {
            setState(() => _formSuccess = null);
          }
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final loft = ref.watch(loftControllerProvider);
    final ctrl = ref.read(loftControllerProvider.notifier);
    final myUserId = ref.watch(authControllerProvider).userId ?? '';
    final incoming = loft.incomingRequests(myUserId);
    final outgoing = loft.outgoingRequests(myUserId);
    final accepted = loft.acceptedFriendships;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.group_add_outlined, color: scheme.primary),
            const SizedBox(width: 10),
            Text(
              'Friends',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _usernameCtrl,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _submitting ? null : _submit(),
                decoration: const InputDecoration(
                  labelText: 'Add by username',
                  hintText: 'alice',
                  prefixText: '@',
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: _submitting ? null : _submit,
              icon: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.person_add_alt_1),
              label: const Text('Add'),
            ),
          ],
        ),
        if (_formError != null) ...[
          const SizedBox(height: 8),
          Text(
            _formError!,
            style: AppTypography.errorCaption(scheme),
          ),
        ],
        if (_formSuccess != null) ...[
          const SizedBox(height: 8),
          Text(
            _formSuccess!,
            style: AppTypography.secondaryCaption(scheme),
          ),
        ],
        if (incoming.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'Incoming requests (${incoming.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          for (final req in incoming)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                child: Icon(Icons.person_outline),
              ),
              title: Text('@${req.peerUsername}'),
              subtitle: const Text('Wants to exchange pigeons'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Decline',
                    onPressed: () => ctrl.removeFriendship(req),
                    icon: const Icon(Icons.close),
                  ),
                  FilledButton.tonal(
                    onPressed: () => ctrl.acceptFriendRequest(req),
                    child: const Text('Accept'),
                  ),
                ],
              ),
            ),
        ],
        if (outgoing.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Sent requests (${outgoing.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          for (final req in outgoing)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                child: Icon(Icons.hourglass_top),
              ),
              title: Text('@${req.peerUsername}'),
              subtitle: const Text('Pending acceptance'),
              trailing: TextButton(
                onPressed: () => ctrl.removeFriendship(req),
                child: const Text('Cancel'),
              ),
            ),
        ],
        const SizedBox(height: 16),
        Text(
          'Your friends (${accepted.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 6),
        if (accepted.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No friends yet. Add someone by their exact @username above.',
              style: AppTypography.secondaryBodySmall(context),
            ),
          )
        else
          for (final friend in accepted)
            Builder(
              builder: (context) {
                final peer = loft.contacts
                    .where((c) => c.id == friend.peerId)
                    .firstOrNull;
                final hasDisplayName = peer?.displayName != null &&
                    peer!.displayName!.trim().isNotEmpty;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  onTap: () => showFriendProfileSheet(
                    context,
                    friendship: friend,
                    peer: peer,
                    onSendPigeon: () {
                      if (widget.onSendPigeon != null) {
                        widget.onSendPigeon!(friend.peerId);
                      } else {
                        final router = GoRouter.maybeOf(context);
                        Navigator.of(context).maybePop();
                        router?.go('/messages/${friend.peerId}');
                      }
                    },
                  ),
                  leading: PigeonAvatarBadge(
                    avatarId: peer?.avatarId,
                    radius: 20,
                  ),
                  title: Text(
                    hasDisplayName
                        ? peer.displayName!.trim()
                        : '@${friend.peerUsername}',
                  ),
                  subtitle: hasDisplayName
                      ? Text(
                          '@${friend.peerUsername}',
                          style: AppTypography.mutedText(context),
                        )
                      : null,
                  trailing: Icon(
                    Icons.chevron_right,
                    color: AppColors.of(context).inkDisabled,
                  ),
                );
              },
            ),
      ],
    );
  }
}
