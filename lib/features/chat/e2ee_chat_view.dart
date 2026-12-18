import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/time_format.dart';
import '../../core/widgets/sketch_modal_sheet.dart';
import '../auth/auth_controller.dart';
import '../flights/flight_gamification.dart';
import '../flights/flight_models.dart';
import '../flights/loft_controller.dart';
import '../flights/weather_wind_service.dart';
import '../friends/friends_sheet.dart';

const double _kDesktopBreakpoint = 720;

class E2eeChatView extends ConsumerStatefulWidget {
  const E2eeChatView({
    super.key,
    this.isActive = true,
    this.routePeerId,
  });

  final bool isActive;
  final String? routePeerId;

  @override
  ConsumerState<E2eeChatView> createState() => _E2eeChatViewState();
}

class _E2eeChatViewState extends ConsumerState<E2eeChatView> {
  final _msgCtrl = TextEditingController();
  final _msgFocusNode = FocusNode();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  bool _mobileThreadOpen = false;
  bool _wasMsgFocused = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _msgFocusNode.addListener(_handleMsgFocusChange);
  }

  @override
  void dispose() {
    _msgFocusNode.removeListener(_handleMsgFocusChange);
    _msgFocusNode.dispose();
    _msgCtrl.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _handleMsgFocusChange() {
    final isFocused = _msgFocusNode.hasFocus;
    if (isFocused && !_wasMsgFocused) {
      _scrollToBottom();
    }
    _wasMsgFocused = isFocused;
  }

  Future<void> _send(PeerProfile peer) async {
    final text = _msgCtrl.text;
    if (text.trim().isEmpty) return;
    final ok = await ref
        .read(loftControllerProvider.notifier)
        .sendEncryptedMessage(recipient: peer, plaintext: text);
    if (ok && mounted) {
      _msgCtrl.clear();
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      if (_scrollCtrl.offset <= 0.0) return;
      _scrollCtrl.animateTo(
        0.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _openChat(PeerProfile peer) {
    final notifier = ref.read(loftControllerProvider.notifier);
    notifier.selectPeer(peer.id);
    notifier.markPeerAsRead(peer.id);
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/messages/${peer.id}');
    } else {
      setState(() => _mobileThreadOpen = true);
    }
    _scrollToBottom();
  }

  Future<void> _showNewChatPicker(List<PeerProfile> contacts) async {
    final picked = await showSketchModalBottomSheet<PeerProfile>(
      context: context,
      builder: (ctx) => _NewChatPickerSheet(contacts: contacts),
    );
    if (picked != null && mounted) {
      _openChat(picked);
    }
  }

  List<_ConversationSummary> _buildConversations({
    required LoftState loft,
    required String? myUserId,
  }) {
    if (myUserId == null) return const [];
    final contactsById = {for (final c in loft.contacts) c.id: c};
    final flightsByPeer = <String, List<FlightRecord>>{};

    for (final f in loft.flights) {
      final peerId = f.senderId == myUserId ? f.recipientId : f.senderId;
      if (!contactsById.containsKey(peerId)) continue;
      flightsByPeer.putIfAbsent(peerId, () => <FlightRecord>[]).add(f);
    }

    final summaries = <_ConversationSummary>[];
    for (final entry in flightsByPeer.entries) {
      final peer = contactsById[entry.key]!;
      final list = entry.value..sort((a, b) => a.sentAt.compareTo(b.sentAt));
      final last = list.last;
      final inFlightCount =
          list.where((f) => !f.isLandedAt(loft.nowUtc)).length;

      final isIncomingSealed =
          last.senderId != myUserId && !last.isLandedAt(loft.nowUtc);
      String preview;
      if (isIncomingSealed) {
        preview =
            'Pigeon in flight • ${EuTimeFormat.formatDuration(last.remainingAt(loft.nowUtc))}';
      } else if (loft.failedDecryptIds.contains(last.id)) {
        preview = 'Could not decrypt message';
      } else {
        final text = loft.decryptedById[last.id];
        if (text != null && text.isNotEmpty) {
          preview = last.senderId == myUserId ? 'You: $text' : text;
        } else {
          preview = 'Opening delivered letter...';
        }
      }

      final unreadCount = loft.unreadCountForPeer(peer.id, myUserId);

      summaries.add(
        _ConversationSummary(
          peer: peer,
          lastFlight: last,
          preview: preview,
          inFlightCount: inFlightCount,
          unreadCount: unreadCount,
          isIncomingSealed: isIncomingSealed,
        ),
      );
    }

    summaries.sort(
      (a, b) => b.lastFlight.sentAt.compareTo(a.lastFlight.sentAt),
    );
    return summaries;
  }

  @override
  Widget build(BuildContext context) {
    final loft = ref.watch(loftControllerProvider);
    final myUserId = ref.watch(authControllerProvider).userId;
    final incomingCount =
        myUserId == null ? 0 : loft.incomingRequests(myUserId).length;
    final selectedPeer = widget.routePeerId != null
        ? (loft.contacts
                .where((c) => c.id == widget.routePeerId)
                .firstOrNull ??
            loft.selectedPeer)
        : loft.selectedPeer;

    if (loft.isLoading && loft.contacts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (loft.contacts.isEmpty) {
      return _NoFriendsEmptyState(
        incomingCount: incomingCount,
        onAddFriend: () => showFriendsSheet(context),
      );
    }

    final allConversations = _buildConversations(
      loft: loft,
      myUserId: myUserId,
    );
    final query = _searchQuery.trim().toLowerCase();
    final filteredConversations = query.isEmpty
        ? allConversations
        : allConversations
            .where((c) => c.peer.username.toLowerCase().contains(query))
            .toList(growable: false);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= _kDesktopBreakpoint;
        final router = GoRouter.maybeOf(context);
        final isMessagesTabActive = widget.isActive &&
            (router == null ||
                GoRouterState.of(context).uri.path.startsWith('/messages'));
        final isThreadOpen = isDesktop
            ? selectedPeer != null
            : (router != null ? widget.routePeerId != null : _mobileThreadOpen);

        if (isMessagesTabActive &&
            isThreadOpen &&
            selectedPeer != null &&
            loft.unreadCountForPeer(selectedPeer.id, myUserId) > 0) {
          final peerToMark = selectedPeer.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              ref.read(loftControllerProvider.notifier).markPeerAsRead(peerToMark);
            }
          });
        }

        if (isDesktop) {
          return Row(
            children: [
              SizedBox(
                width: 330,
                child: _ConversationListPane(
                  conversations: filteredConversations,
                  hasAnyConversations: allConversations.isNotEmpty,
                  selectedPeerId: selectedPeer?.id,
                  nowUtc: loft.nowUtc,
                  searchController: _searchCtrl,
                  onSearchChanged: (v) => setState(() => _searchQuery = v),
                  onSelectConversation: (c) => _openChat(c.peer),
                  onNewChat: () => _showNewChatPicker(loft.contacts),
                ),
              ),
              VerticalDivider(
                width: 2,
                thickness: 2,
                color: AppColors.of(context).borderSketch,
              ),
              Expanded(
                child: selectedPeer == null
                    ? _DesktopEmptyThreadPane(
                        onNewChat: () => _showNewChatPicker(loft.contacts),
                      )
                    : _ChatThreadPane(
                        loft: loft,
                        myUserId: myUserId,
                        peer: selectedPeer,
                        showBackButton: false,
                        msgController: _msgCtrl,
                        msgFocusNode: _msgFocusNode,
                        scrollController: _scrollCtrl,
                        onBack: () {},
                        onSend: () => _send(selectedPeer),
                        onDismissError: () => ref
                            .read(loftControllerProvider.notifier)
                            .clearError(),
                      ),
              ),
            ],
          );
        }

        // Mobile drill-down: Inbox -> Chat Thread
        if (isThreadOpen && selectedPeer != null) {
          return PopScope(
            canPop: router != null || !widget.isActive,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && router == null && mounted) {
                setState(() => _mobileThreadOpen = false);
              }
            },
            child: _ChatThreadPane(
              loft: loft,
              myUserId: myUserId,
              peer: selectedPeer,
              showBackButton: true,
              msgController: _msgCtrl,
              msgFocusNode: _msgFocusNode,
              scrollController: _scrollCtrl,
              onBack: () {
                if (router != null) {
                  if (router.canPop()) {
                    router.pop();
                  } else {
                    router.go('/messages');
                  }
                } else {
                  setState(() => _mobileThreadOpen = false);
                }
              },
              onSend: () => _send(selectedPeer),
              onDismissError: () =>
                  ref.read(loftControllerProvider.notifier).clearError(),
            ),
          );
        }

        return _ConversationListPane(
          conversations: filteredConversations,
          hasAnyConversations: allConversations.isNotEmpty,
          selectedPeerId: null,
          nowUtc: loft.nowUtc,
          searchController: _searchCtrl,
          onSearchChanged: (v) => setState(() => _searchQuery = v),
          onSelectConversation: (c) => _openChat(c.peer),
          onNewChat: () => _showNewChatPicker(loft.contacts),
        );
      },
    );
  }
}

class _ConversationSummary {
  const _ConversationSummary({
    required this.peer,
    required this.lastFlight,
    required this.preview,
    required this.inFlightCount,
    required this.unreadCount,
    required this.isIncomingSealed,
  });

  final PeerProfile peer;
  final FlightRecord lastFlight;
  final String preview;
  final int inFlightCount;
  final int unreadCount;
  final bool isIncomingSealed;
}

class _NoFriendsEmptyState extends StatelessWidget {
  const _NoFriendsEmptyState({
    required this.incomingCount,
    required this.onAddFriend,
  });

  final int incomingCount;
  final VoidCallback onAddFriend;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.group_outlined,
              size: 42,
              color: AppColors.of(context).inkDisabled,
            ),
            const SizedBox(height: 12),
            Text(
              'No friends in your loft yet.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              incomingCount > 0
                  ? 'You have $incomingCount incoming friend request${incomingCount == 1 ? '' : 's'} waiting!'
                  : 'Add a friend by their @username to start exchanging pigeons.',
              textAlign: TextAlign.center,
              style: AppTypography.secondaryBodySmall(context),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAddFriend,
              icon: const Icon(Icons.person_add_alt_1),
              label: Text(
                incomingCount > 0
                    ? 'Friends ($incomingCount request${incomingCount == 1 ? '' : 's'})'
                    : 'Add friend by @username',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConversationListPane extends StatelessWidget {
  const _ConversationListPane({
    required this.conversations,
    required this.hasAnyConversations,
    required this.selectedPeerId,
    required this.nowUtc,
    required this.searchController,
    required this.onSearchChanged,
    required this.onSelectConversation,
    required this.onNewChat,
  });

  final List<_ConversationSummary> conversations;
  final bool hasAnyConversations;
  final String? selectedPeerId;
  final DateTime nowUtc;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<_ConversationSummary> onSelectConversation;
  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(
            children: [
              Text(
                'Chats',
                style: AppTypography.semiBoldTitleLarge(context),
              ),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: onNewChat,
                icon: const Icon(Icons.edit_square, size: 18),
                label: const Text('New chat'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search chats...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                    )
                  : null,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: AppRadii.composer,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: AppRadii.composer,
                borderSide: BorderSide(
                  color: AppColors.of(context).borderInput,
                  width: AppTheme.borderWidth,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: AppRadii.composer,
                borderSide: BorderSide(
                  color: AppColors.of(context).focusRing,
                  width: AppTheme.focusBorderWidth,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: !hasAnyConversations
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline,
                          size: 40,
                          color: AppColors.of(context).inkEmptyIcon,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No active chats yet',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Start a conversation with one of your friends.',
                          textAlign: TextAlign.center,
                          style: AppTypography.mutedBodySmall(context),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: onNewChat,
                          icon: const Icon(Icons.edit_square),
                          label: const Text('New chat'),
                        ),
                      ],
                    ),
                  ),
                )
              : conversations.isEmpty
                  ? Center(
                      child: Text(
                        'No chats match "${searchController.text.trim()}"',
                        style: AppTypography.mutedBodyMedium(context),
                      ),
                    )
                  : ListView.separated(
                      itemCount: conversations.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        indent: 72,
                        color: AppColors.of(context).borderDivider,
                      ),
                      itemBuilder: (context, index) {
                        final item = conversations[index];
                        final isSelected = item.peer.id == selectedPeerId;
                        return _ConversationTile(
                          key: ValueKey(item.peer.id),
                          summary: item,
                          isSelected: isSelected,
                          nowUtc: nowUtc,
                          onTap: () => onSelectConversation(item),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    super.key,
    required this.summary,
    required this.isSelected,
    required this.nowUtc,
    required this.onTap,
  });

  final _ConversationSummary summary;
  final bool isSelected;
  final DateTime nowUtc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final peer = summary.peer;
    final timeLabel = EuTimeFormat.formatContextualTimestamp(
      summary.lastFlight.sentAt,
      now: nowUtc,
    );

    return Material(
      color: isSelected
          ? AppColors.of(context).postItBg
          : AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              _PeerAvatar(
                username: peer.username,
                hasInFlight: summary.inFlightCount > 0,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '@${peer.username}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.semiBoldTitleSmall(context),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          timeLabel,
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: summary.unreadCount > 0
                                        ? scheme.primary
                                        : (summary.isIncomingSealed
                                            ? scheme.secondary
                                            : AppColors.of(context).inkDisabled),
                                    fontWeight: summary.unreadCount > 0
                                        ? FontWeight.w700
                                        : null,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (summary.isIncomingSealed) ...[
                          Icon(
                            Icons.flight,
                            size: 14,
                            color: scheme.secondary,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            summary.preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: summary.unreadCount > 0
                                      ? AppColors.of(context).inkPrimary
                                      : (summary.isIncomingSealed
                                          ? scheme.secondary
                                          : AppColors.of(context).inkTertiary),
                                  fontWeight: summary.unreadCount > 0
                                      ? FontWeight.w600
                                      : null,
                                ),
                          ),
                        ),
                        if (summary.unreadCount > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: AppRadii.pillRadius,
                            ),
                            child: Text(
                              '${summary.unreadCount}',
                              style: AppTypography.boldLabelSmall(
                                context,
                                color: scheme.onPrimary,
                              ),
                            ),
                          ),
                        ],
                        if (summary.inFlightCount > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.secondary.withValues(alpha: 0.18),
                              borderRadius: AppRadii.pillRadius,
                            ),
                            child: Text(
                              '${summary.inFlightCount}',
                              style: AppTypography.boldLabelSmall(
                                context,
                                color: scheme.secondary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopEmptyThreadPane extends StatelessWidget {
  const _DesktopEmptyThreadPane({required this.onNewChat});

  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.mark_email_read_outlined,
              size: 52,
              color: AppColors.of(context).inkDesktopEmpty,
            ),
            const SizedBox(height: 16),
            Text(
              'Loftpost Messages',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Select a conversation on the left or start a new pigeon thread.',
              textAlign: TextAlign.center,
              style: AppTypography.mutedBodyMedium(context),
            ),
            const SizedBox(height: 18),
            FilledButton.tonalIcon(
              onPressed: onNewChat,
              icon: const Icon(Icons.edit_square),
              label: const Text('New chat'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatThreadPane extends StatelessWidget {
  const _ChatThreadPane({
    required this.loft,
    required this.myUserId,
    required this.peer,
    required this.showBackButton,
    required this.msgController,
    required this.msgFocusNode,
    required this.scrollController,
    required this.onBack,
    required this.onSend,
    this.onDismissError,
  });

  final LoftState loft;
  final String? myUserId;
  final PeerProfile peer;
  final bool showBackButton;
  final TextEditingController msgController;
  final FocusNode msgFocusNode;
  final ScrollController scrollController;
  final VoidCallback onBack;
  final VoidCallback onSend;
  final VoidCallback? onDismissError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final peerFlights = loft.flights
        .where(
          (f) =>
              (f.senderId == myUserId && f.recipientId == peer.id) ||
              (f.senderId == peer.id && f.recipientId == myUserId),
        )
        .toList(growable: false)
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));

    final inFlightCount =
        peerFlights.where((f) => !f.isLandedAt(loft.nowUtc)).length;

    String subtitle;
    if (!peer.hasLocation) {
      subtitle = 'Location not set yet';
    } else if (inFlightCount > 0) {
      subtitle =
          '$inFlightCount pigeon${inFlightCount == 1 ? '' : 's'} in flight';
    } else {
      subtitle = 'End-to-end encrypted';
    }

    return Column(
      children: [
        // Sticky WhatsApp-style chat header
        Container(
          padding: EdgeInsets.fromLTRB(
            showBackButton ? 4 : 16,
            8,
            8,
            8,
          ),
          decoration: BoxDecoration(
            color: AppColors.of(context).chatHeaderOverlay,
            border: Border(
              bottom: BorderSide(
                color: AppColors.of(context).borderSketch,
                width: AppTheme.borderWidth,
              ),
            ),
          ),
          child: Row(
            children: [
              if (showBackButton)
                IconButton(
                  tooltip: 'Back to chats',
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back),
                ),
              _PeerAvatar(
                username: peer.username,
                hasInFlight: inFlightCount > 0,
                radius: 19,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '@${peer.username}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.semiBoldTitleMedium(context),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: inFlightCount > 0
                                ? scheme.secondary
                                : AppColors.of(context).inkTertiary,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: peerFlights.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No pigeons sent with @${peer.username} yet.\nWrite a note below to launch the first flight.',
                      textAlign: TextAlign.center,
                      style: AppTypography.mutedBodyMedium(context),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: scrollController,
                  reverse: true,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  itemCount: peerFlights.length,
                  itemBuilder: (context, index) {
                    final flightIndex = peerFlights.length - 1 - index;
                    final flight = peerFlights[flightIndex];
                    final prev =
                        flightIndex > 0 ? peerFlights[flightIndex - 1] : null;
                    final showDateHeader = prev == null ||
                        !_isSameLocalDay(prev.sentAt, flight.sentAt);

                    return Column(
                      children: [
                        if (showDateHeader)
                          _DateDivider(
                            dateTime: flight.sentAt,
                            nowUtc: loft.nowUtc,
                          ),
                        PigeonMessageBubble(
                          flight: flight,
                          isMine: flight.senderId == myUserId,
                          nowUtc: loft.nowUtc,
                          clearText: loft.decryptedById[flight.id],
                          failedDecrypt:
                              loft.failedDecryptIds.contains(flight.id),
                          wind: loft.windByFlightId[flight.id],
                        ),
                      ],
                    );
                  },
                ),
        ),
        if (loft.errorMessage != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            decoration: BoxDecoration(
              color: scheme.errorContainer.withValues(alpha: 0.45),
              border: Border(
                top: BorderSide(
                  color: AppColors.of(context).borderSketch,
                  width: AppTheme.borderWidth,
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 18,
                  color: scheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    loft.errorMessage!,
                    style: AppTypography.errorSmall(scheme),
                  ),
                ),
                if (onDismissError != null)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    tooltip: 'Dismiss',
                    visualDensity: VisualDensity.compact,
                    onPressed: onDismissError,
                  ),
              ],
            ),
          ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: AppColors.of(context).paperBg,
              border: Border(
                top: BorderSide(
                  color: AppColors.of(context).borderSketch,
                  width: AppTheme.borderWidth,
                ),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: msgController,
                    focusNode: msgFocusNode,
                    minLines: 1,
                    maxLines: 4,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    enabled: !loft.isSending && peer.hasLocation,
                    decoration: InputDecoration(
                      hintText: peer.hasLocation
                          ? 'Message @${peer.username}...'
                          : '@${peer.username} needs to set their location first',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: AppRadii.composer,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: AppRadii.composer,
                        borderSide: BorderSide(
                          color: AppColors.of(context).borderInput,
                          width: AppTheme.borderWidth,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: AppRadii.composer,
                        borderSide: BorderSide(
                          color: AppColors.of(context).focusRing,
                          width: AppTheme.focusBorderWidth,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed:
                      loft.isSending || !peer.hasLocation ? null : onSend,
                  tooltip: 'Send pigeon',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(46, 46),
                  ),
                  icon: loft.isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static bool _isSameLocalDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({required this.dateTime, required this.nowUtc});

  final DateTime dateTime;
  final DateTime nowUtc;

  @override
  Widget build(BuildContext context) {
    final local = dateTime.toLocal();
    final ref = nowUtc.toLocal();
    final yesterday = ref.subtract(const Duration(days: 1));

    String label;
    if (local.year == ref.year &&
        local.month == ref.month &&
        local.day == ref.day) {
      label = 'Today';
    } else if (local.year == yesterday.year &&
        local.month == yesterday.month &&
        local.day == yesterday.day) {
      label = 'Yesterday';
    } else {
      label = EuTimeFormat.formatDate(dateTime);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: AppTheme.sketchBox(
            context,
            color: AppColors.of(context).cardBg,
            borderRadius: AppRadii.pillRadius,
            shadowOffset: const Offset(2, 2),
          ),
          child: Text(
            label,
            style: AppTypography.secondaryLabelSmall(context),
          ),
        ),
      ),
    );
  }
}

class _PeerAvatar extends StatelessWidget {
  const _PeerAvatar({
    required this.username,
    this.hasInFlight = false,
    this.radius = 22,
  });

  final String username;
  final bool hasInFlight;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = username.isNotEmpty ? username[0].toUpperCase() : '?';

    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: radius,
          backgroundColor: scheme.primary.withValues(alpha: 0.2),
          child: Text(
            initial,
            style: AppTypography.avatarInitial(radius, scheme.primary),
          ),
        ),
        if (hasInFlight)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: scheme.secondary,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.of(context).paperBg,
                  width: 2,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _NewChatPickerSheet extends StatefulWidget {
  const _NewChatPickerSheet({required this.contacts});

  final List<PeerProfile> contacts;

  @override
  State<_NewChatPickerSheet> createState() => _NewChatPickerSheetState();
}

class _NewChatPickerSheetState extends State<_NewChatPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.contacts
        .where(
          (c) => c.username.toLowerCase().contains(_query.trim().toLowerCase()),
        )
        .toList(growable: false)
      ..sort((a, b) => a.username.compareTo(b.username));

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.65,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                child: Row(
                  children: [
                    Text(
                      'New chat',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    hintText: 'Filter friends by @username...',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'No matching friends',
                          style: AppTypography.mutedBodyMedium(context),
                        ),
                      )
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final peer = filtered[index];
                          return ListTile(
                            leading: _PeerAvatar(username: peer.username),
                            title: Text('@${peer.username}'),
                            subtitle: Text(
                              peer.hasLocation
                                  ? 'Ready to receive pigeons'
                                  : 'Location not set yet',
                              style: AppTypography.captionSmall(
                                context,
                                color: peer.hasLocation
                                    ? AppColors.of(context).inkTertiary
                                    : Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            onTap: () => Navigator.of(context).pop(peer),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Redesigned WhatsApp-style chat bubble displaying sealed-in-flight pigeons,
/// quirky flight status, weather wind flavor, and decrypted E2EE notes.
class PigeonMessageBubble extends StatelessWidget {
  const PigeonMessageBubble({
    super.key,
    required this.flight,
    required this.isMine,
    required this.nowUtc,
    required this.clearText,
    this.failedDecrypt = false,
    this.wind,
  });

  final FlightRecord flight;
  final bool isMine;
  final DateTime nowUtc;
  final String? clearText;
  final bool failedDecrypt;
  final WindCondition? wind;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final align = isMine ? Alignment.centerRight : Alignment.centerLeft;
    final landed = flight.isLandedAt(nowUtc);
    final progress = flight.progressAt(nowUtc);
    final remaining = flight.remainingAt(nowUtc);
    final km = (flight.distanceMeters / 1000.0).toStringAsFixed(0);
    final flavor = FlightStatusFlavor.describe(
      flightId: flight.id,
      progress: progress,
      landed: landed,
    );

    final semantic = AppColors.of(context);
    final bool sealedInFlight = !isMine && !landed;
    final Color bgColor = isMine
        ? semantic.bubbleOutgoing
        : sealedInFlight
            ? semantic.bubbleIncomingSealed
            : semantic.cardBg;

    final BorderRadius borderRadius = AppRadii.chatBubble(isMine: isMine);

    final timestampText = EuTimeFormat.formatTime(
      landed ? flight.deliverAt : flight.sentAt,
    );

    return Align(
      alignment: align,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
          decoration: AppTheme.sketchBox(
            context,
            color: bgColor,
            borderColor: sealedInFlight ? scheme.secondary : semantic.borderSketch,
            borderRadius: borderRadius,
            shadowOffset: const Offset(2, 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (sealedInFlight) ...[
                Row(
                  children: [
                    Icon(Icons.flight_takeoff, size: 15, color: scheme.secondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Arriving in ${EuTimeFormat.formatDuration(remaining)} (${EuTimeFormat.formatTime(flight.deliverAt)})',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(color: scheme.secondary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: AppRadii.pillRadius,
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    color: scheme.secondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$flavor • $km km • Sealed until landing',
                  style: AppTypography.secondaryBodySmall(context),
                ),
                if (wind != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Weather: ${wind!.summary}',
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: scheme.secondary),
                  ),
                ],
              ] else if (failedDecrypt) ...[
                Text(
                  'Could not open this message (missing or mismatched private key).',
                  style: AppTypography.errorCaption(scheme),
                ),
              ] else if (clearText != null) ...[
                Text(
                  clearText!,
                  style: AppTypography.chatBubbleBody(context),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      landed ? Icons.done_all : Icons.flight_takeoff,
                      size: 13,
                      color: landed ? scheme.secondary : scheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      landed
                          ? '$km km • $timestampText'
                          : 'Flying (${EuTimeFormat.formatDuration(remaining)}) • $timestampText',
                      style: AppTypography.chatBubbleTimestamp(context),
                    ),
                  ],
                ),
              ] else ...[
                const Text('Opening delivered letter...'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
