import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/services.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_sheet.dart';
import '../../app/widgets/aurora.dart';
import '../../app/widgets/equalizer.dart';
import '../../app/widgets/pressable.dart';
import '../../app/widgets/message_view.dart';
import '../../core/result/result.dart';
import '../../data/chat_service.dart';
import '../../data/local/app_database.dart';
import '../../data/media_service.dart';
import '../../data/providers.dart';
import '../../data/push_service.dart';
import '../../data/voice_service.dart';
import '../../domain/room.dart';
import '../../domain/youtube_link.dart';
import '../player/artwork_color.dart';
import '../player/player_overlay.dart';
import '../../data/presence_service.dart';
import 'chat_search_sheet.dart';
import 'invite_friends_sheet.dart';
import 'media_pages.dart';
import 'wallpapers.dart';
import 'queue_sheet.dart';
import 'room_controller.dart';
import 'search_sheet.dart';
import 'widgets/chat_widgets.dart';
import 'widgets/composer.dart';
import 'widgets/message_bubble.dart';
import 'widgets/message_menu.dart';

/// Room detail: members, listen toggle, chat, queue, and search.
class RoomScreen extends ConsumerWidget {
  const RoomScreen({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(roomProvider(roomId));

    return room.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Room')),
        body: MessageView(
          icon: Icons.error_outline,
          message: 'Could not open this room.',
          actionLabel: 'Try again',
          onAction: () => ref.invalidate(roomProvider(roomId)),
        ),
      ),
      data: (result) => switch (result) {
        Err<Room?>(:final failure) => Scaffold(
          appBar: AppBar(title: const Text('Room')),
          body: MessageView(
            icon: Icons.cloud_off_outlined,
            message: failure.message,
            actionLabel: 'Try again',
            onAction: () => ref.invalidate(roomProvider(roomId)),
          ),
        ),
        Ok<Room?>(value: null) => Scaffold(
          appBar: AppBar(title: const Text('Room')),
          body: MessageView(
            icon: Icons.meeting_room_outlined,
            message: 'This room has ended.',
            actionLabel: 'Back to rooms',
            onAction: () => context.go('/'),
          ),
        ),
        Ok<Room?>(value: final room?) => _RoomBody(room: room),
      },
    );
  }
}

class _RoomBody extends ConsumerStatefulWidget {
  const _RoomBody({required this.room});

  final Room room;

  @override
  ConsumerState<_RoomBody> createState() => _RoomBodyState();
}

class _RoomBodyState extends ConsumerState<_RoomBody> {
  late final RoomController _controller;
  // Read in initState: dispose must not touch `ref` (Riverpod throws once the element is unmounted).
  late final VoiceRecorder _recorder;
  late final VoicePlayback _playback;
  final _composer = TextEditingController();
  final _composerFocus = FocusNode();
  final _scroll = ScrollController();
  final _composerKey = GlobalKey();
  final _firstUnreadKey = GlobalKey();
  final _jumpKey = GlobalKey();

  bool _canSend = false;
  bool _unreadChipDismissed = false;
  bool _openedAtUnread = false;
  int _charCount = 0;
  ParsedLink? _pastedLink;
  bool _showScrollToBottom = false;
  PushStatus? _pushPrompt;
  double _composerHeight = 58;
  String? _jumpTargetId;
  String? _highlightId;
  int _messageCountSeen = 0;
  int _newWhileAway = 0;

  @override
  void initState() {
    super.initState();
    _recorder = ref.read(voiceRecorderProvider);
    _playback = ref.read(voicePlaybackProvider);
    _controller = RoomController(
      roomId: widget.room.id,
      client: ref.read(supabaseClientProvider),
      chat: ref.read(chatServiceProvider),
      music: ref.read(musicServiceProvider),
      sessions: ref.read(roomSessionsProvider),
      outbox: ref.read(outboxProvider),
      clock: ref.read(clockServiceProvider),
      presenceService: _presenceOrNull(),
    );
    _controller.addListener(_onRoomChanged);
    _controller.addListener(_trackIncomingWhileAway);
    _controller.open();
    _composer.addListener(_onComposerChanged);
    _scroll.addListener(_onScrollChanged);
    _checkPushPrompt();
    // Sync music if the room is already playing (leave/rejoin or open while live).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measureComposer();
      ref.read(autoJoinProvider).catchUp(roomId: widget.room.id);
    });
  }

  PresenceService? _presenceOrNull() {
    try {
      return ref.read(presenceServiceProvider);
    } catch (_) {
      return null;
    }
  }

  /// Opens the list at the first unread message, once, when the room has loaded.
  void _onRoomChanged() {
    if (_openedAtUnread ||
        !_controller.loaded ||
        _controller.firstUnreadId == null) {
      return;
    }
    _openedAtUnread = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jumpToFirstUnread();
    });
  }

  Future<void> _checkPushPrompt() async {
    final offer = await ref.read(pushServiceProvider).promptToShow();
    if (mounted) setState(() => _pushPrompt = offer);
  }

  /// "Not now" is saved, so the card stays away on later launches (settings still has the switch).
  Future<void> _dismissPush() async {
    await ref.read(pushServiceProvider).dismissPrompt();
    if (mounted) setState(() => _pushPrompt = null);
  }

  Future<void> _enablePush() async {
    final push = ref.read(pushServiceProvider);
    if (_pushPrompt == PushStatus.denied) {
      await push.openSystemNotificationSettings();
    } else {
      await push.requestPermissionAndRegister();
    }
    await _checkPushPrompt();
  }

  void _onComposerChanged() {
    final raw = _composer.text;
    final trimmed = raw.trim();
    final canSend = trimmed.isNotEmpty;
    _controller.noteTyping(raw);
    final link = parseYoutubeLink(trimmed);
    if (canSend != _canSend ||
        raw.length != _charCount ||
        link?.videoId != _pastedLink?.videoId) {
      setState(() {
        _canSend = canSend;
        _charCount = raw.length;
        _pastedLink = link;
      });
    }
  }

  void _onScrollChanged() {
    final away = _scroll.hasClients && _scroll.offset > 240;
    // Back at the latest messages, the "new messages" chip has nothing left to point to.
    final hideChip =
        !away && !_unreadChipDismissed && _controller.unreadAtOpen > 0;
    if (away != _showScrollToBottom ||
        hideChip ||
        (!away && _newWhileAway > 0)) {
      setState(() {
        _showScrollToBottom = away;
        if (!away) _newWhileAway = 0;
        if (hideChip) _unreadChipDismissed = true;
      });
    }
  }

  void _trackIncomingWhileAway() {
    final count = _controller.messages.length;
    if (_messageCountSeen == 0) {
      _messageCountSeen = count;
      return;
    }
    if (count <= _messageCountSeen) {
      _messageCountSeen = count;
      return;
    }
    final gained = count - _messageCountSeen;
    _messageCountSeen = count;
    if (_showScrollToBottom && gained > 0 && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _newWhileAway += gained);
      });
    }
  }

  Future<void> _jumpToFirstUnread() async {
    final id = _controller.firstUnreadId;
    if (id != null) await _scrollToMessage(id, _firstUnreadKey);
    if (mounted) setState(() => _unreadChipDismissed = true);
  }

  /// Scrolls to a message. Off-screen items are not built, so the list is walked upward until
  /// the anchor appears.
  Future<bool> _scrollToMessage(String id, GlobalKey key) async {
    final rows = _controller.messages;
    final index = rows.indexWhere((m) => m.id == id);
    if (index < 0 || !_scroll.hasClients) return false;
    final fromBottom = rows.length - 1 - index;
    var target = fromBottom * 80.0;
    for (
      var attempt = 0;
      attempt < 14 && mounted && _scroll.hasClients;
      attempt++
    ) {
      final anchor = key.currentContext;
      if (anchor != null && anchor.mounted) {
        await Scrollable.ensureVisible(
          anchor,
          alignment: 0.35,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
        return true;
      }
      final position = _scroll.position;
      _scroll.jumpTo(target.clamp(0.0, position.maxScrollExtent));
      if (target >= position.maxScrollExtent) break;
      target += position.viewportDimension * 0.8;
      await WidgetsBinding.instance.endOfFrame;
    }
    return false;
  }

  /// Tap on a reply quote: scroll to the original and flash it.
  Future<void> _jumpToMessage(String id) async {
    setState(() => _jumpTargetId = id);
    await WidgetsBinding.instance.endOfFrame;
    final found = await _scrollToMessage(id, _jumpKey);
    if (!mounted) return;
    if (!found) {
      _showMessage('Original message unavailable');
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _highlightId = id);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (mounted && _highlightId == id) setState(() => _highlightId = null);
  }

  /// The chat scrolls behind the floating composer, so its height sets the list padding.
  void _measureComposer() {
    final box = _composerKey.currentContext?.findRenderObject() as RenderBox?;
    final height = box?.size.height;
    if (!mounted || height == null || (height - _composerHeight).abs() < 1) {
      return;
    }
    setState(() => _composerHeight = height);
  }

  void _onComposerSizeChanged(SizeChangedLayoutNotification _) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measureComposer();
    });
  }

  @override
  void dispose() {
    _composer.removeListener(_onComposerChanged);
    _scroll.removeListener(_onScrollChanged);
    _controller.removeListener(_onRoomChanged);
    _controller.removeListener(_trackIncomingWhileAway);
    // Leaving the room ends any recording or voice note in progress.
    _recorder.cancel();
    _playback.stop();
    _composer.dispose();
    _composerFocus.dispose();
    _scroll.dispose();
    _controller.close();
    _controller.dispose();
    super.dispose();
  }

  void _showMessage(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(
      ClipboardData(text: 'Join my Jamify room with code ${widget.room.code}'),
    );
    HapticFeedback.lightImpact();
    if (mounted) _showMessage('Invite copied');
  }

  /// Who is in this room: avatars + names. Copy invite stays available from here too.
  Future<void> _showMembers() async {
    await _controller.loadMembers();
    if (!mounted) return;
    final presence = _controller.presence;
    final members = [..._controller.members]
      ..sort((a, b) {
        final ao = presence.onlineUsers.contains(a.userId) ? 0 : 1;
        final bo = presence.onlineUsers.contains(b.userId) ? 0 : 1;
        return ao.compareTo(bo);
      });
    final me = currentUserId();
    await showAppSheet<void>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          members.isEmpty
                              ? 'Members'
                              : 'Members · ${members.length}',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          _copyCode();
                        },
                        icon: const Icon(Icons.content_copy_rounded, size: 16),
                        label: const Text('Copy invite'),
                      ),
                    ],
                  ),
                ),
                if (members.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No one listed yet. Open room settings to refresh.',
                    ),
                  )
                else
                  for (final m in members)
                    ListTile(
                      leading: MemberAvatar(
                        name: m.name,
                        userId: m.userId,
                        size: 40,
                        online: presence.onlineUsers.contains(m.userId)
                            ? true
                            : null,
                      ),
                      title: Text(m.userId == me ? '${m.name} (you)' : m.name),
                      subtitle: Text(
                        presence.onlineUsers.contains(m.userId)
                            ? 'Online'
                            : 'Offline',
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        context.push(
                          m.userId == me ? '/profile' : '/profile/${m.userId}',
                        );
                      },
                    ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _send() async {
    final text = _composer.text;
    if (text.trim().isEmpty) return;
    if (_controller.editing != null) {
      final ok = await _controller.edit(text);
      if (!mounted) return;
      if (!ok) {
        _showMessage(
          "Couldn't edit that message. You can edit text for 15 minutes.",
        );
        return;
      }
      HapticFeedback.lightImpact();
      _composer.clear();
      return;
    }
    try {
      await _controller.send(text);
      HapticFeedback.lightImpact();
      _composer.clear();
      if (_scroll.hasClients && _scroll.offset > 0) {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    } on ArgumentError catch (error) {
      _showMessage(
        error.message == 'too_long'
            ? 'Messages can be up to 1000 characters.'
            : 'Type a message first.',
      );
    }
  }

  String _nameOf(String userId) => userId == currentUserId()
      ? 'You'
      : (_controller.names[userId] ?? 'Member');

  void _startReply(LocalMessage message) {
    HapticFeedback.selectionClick();
    _controller.setEditing(null);
    _controller.setReplyTo(message);
    _composerFocus.requestFocus();
  }

  void _startEdit(LocalMessage message) {
    HapticFeedback.selectionClick();
    _controller.setReplyTo(null);
    _controller.setEditing(message);
    _composer.text = message.body;
    _composer.selection = TextSelection.collapsed(
      offset: _composer.text.length,
    );
    _composerFocus.requestFocus();
  }

  bool _canEdit(LocalMessage message) {
    if (message.userId != currentUserId()) return false;
    if (message.type != 'text' || message.status != 'sent') return false;
    if (message.deletedMs != null || message.viewOnce) return false;
    final at = message.serverCreatedMs ?? message.createdLocalMs;
    return DateTime.now().millisecondsSinceEpoch - at <
        ChatService.editWindow.inMilliseconds;
  }

  Future<void> _react(LocalMessage message, String emoji) async {
    HapticFeedback.lightImpact();
    final ok = await _controller.react(message.id, emoji);
    if (!ok && mounted) _showMessage("Couldn't react. Try again.");
  }

  // ---------------------------------------------------------------------------
  // Attachments
  // ---------------------------------------------------------------------------

  Future<void> _showAttachSheet() async {
    FocusScope.of(context).unfocus();
    final choice = await showAppSheet<String>(
      context: context,
      builder: (context) => const _AttachSheet(),
    );
    if (choice == null || !mounted) return;
    final media = ref.read(mediaServiceProvider);
    try {
      switch (choice) {
        case 'photos':
          await _sendPhotos(await media.pickPhotos());
        case 'camera':
          final shot = await media.takePhoto();
          if (shot != null) await _sendPhotos([shot]);
        case 'file':
          final file = await media.pickDocument();
          if (file != null) {
            await _controller.sendFile(file);
            HapticFeedback.lightImpact();
          }
      }
    } on MediaTooLarge {
      _showMessage('That file is too large. The limit is 5 MB.');
    } on MediaTypeBlocked {
      _showMessage(
        "This type of file can't be sent. Try a PDF, document, or text file.",
      );
    } on PlatformException catch (error) {
      _showMessage(
        error.code.contains('denied')
            ? 'Allow access in system settings to attach this.'
            : "Couldn't attach that. Try again.",
      );
    }
  }

  Future<void> _sendPhotos(List<PreparedPhoto> photos) async {
    if (photos.isEmpty || !mounted) return;
    final choice = await Navigator.of(context).push<PhotoChoice>(
      MaterialPageRoute(
        builder: (_) => PhotoPreviewPage(photos: photos),
        fullscreenDialog: true,
      ),
    );
    if (choice == null) return;
    for (var i = 0; i < photos.length; i++) {
      await _controller.sendPhoto(
        photos[i],
        caption: i == 0 ? choice.caption : null,
        viewOnce: choice.viewOnce,
      );
    }
    HapticFeedback.lightImpact();
  }

  Future<void> _sendVoice(VoiceClip clip) async {
    if (_controller.editing != null) {
      _controller.setEditing(null);
      _composer.clear();
    }
    await _controller.sendVoice(clip);
  }

  void _openImage(LocalMessage tapped) {
    final images = _controller.messages
        .where(
          (m) =>
              m.type == 'image' &&
              m.status != 'failed' &&
              !m.viewOnce &&
              m.deletedMs == null,
        )
        .toList();
    final index = images.indexWhere((m) => m.id == tapped.id);
    if (index < 0) return;
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) => MediaViewerPage(
          images: images,
          initialIndex: index,
          nameOf: _nameOf,
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  bool _openingOnce = false;

  /// View once: the photo is fetched into memory first, then the single view is claimed on the
  /// server, then shown. Nothing is written to this phone.
  Future<void> _openViewOnce(LocalMessage message) async {
    if (_openingOnce ||
        message.openedMs != null ||
        message.userId == currentUserId()) {
      return;
    }
    _openingOnce = true;
    try {
      final bytes = await ref.read(mediaServiceProvider).downloadBytes(message);
      if (!mounted) return;
      if (bytes == null) {
        _showMessage(
          "Couldn't load the photo. Check your connection and try again.",
        );
        return;
      }
      final claimed = await ref
          .read(chatServiceProvider)
          .claimViewOnce(message);
      if (!mounted) return;
      if (!claimed) {
        _showMessage('This photo was already opened.');
        return;
      }
      final caption = message.body == 'Photo' ? null : message.body;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => ViewOnceViewerPage(
            bytes: bytes,
            senderName: _nameOf(message.userId),
            caption: caption,
          ),
        ),
      );
    } finally {
      _openingOnce = false;
    }
  }

  /// Gentle "Play this song?" action when a YouTube link is pasted into chat.
  Future<void> _playPastedLink(ParsedLink link) async {
    final music = ref.read(musicServiceProvider);
    final outcome = await music.lookupVideo(link.videoId);
    if (!mounted) return;
    if (outcome.error != null || outcome.songs.isEmpty) {
      _showMessage("This song isn't available for you.");
      return;
    }
    final song = outcome.songs.first;
    final host = ref.read(playerHostProvider);
    if (host.listeningRoomId != widget.room.id) {
      await startListeningHere(host, widget.room.id);
    }
    await host.playSong(
      videoId: song.videoId,
      durationMs: song.durationMs,
      startMs: link.startSeconds * 1000,
    );
    HapticFeedback.lightImpact();
    _composer.clear();
  }

  Future<void> _toggleListening() async {
    final host = ref.read(playerHostProvider);
    if (host.listeningRoomId == widget.room.id) {
      await stopListeningByChoice(host);
      return;
    }
    if (host.isListening) {
      final other = host.listeningRoomId;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          insetPadding: dialogInsets(),
          title: const Text("Switch to this room's music?"),
          content: const Text('Music stops in the other room for you.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Switch'),
            ),
          ],
        ),
      );
      if (ok != true || other == null) return;
    }
    HapticFeedback.lightImpact();
    await startListeningHere(host, widget.room.id);
  }

  Future<void> _openChatSearch() async {
    FocusScope.of(context).unfocus();
    final id = await showChatSearch(context, _controller, _nameOf);
    if (id != null && mounted) await _jumpToMessage(id);
  }

  Future<void> _inviteFriends() async {
    FocusScope.of(context).unfocus();
    await showInviteFriendsSheet(context, widget.room.id, {
      for (final m in _controller.members) m.userId,
    });
  }

  Future<void> _openSearch() async {
    FocusScope.of(context).unfocus();
    await showSearchSheet(context, widget.room.id);
  }

  Future<void> _openQueue() async {
    FocusScope.of(context).unfocus();
    await showQueueSheet(context, widget.room.id, _controller);
  }

  // ---------------------------------------------------------------------------
  // Long-press menu, reactions
  // ---------------------------------------------------------------------------

  Future<void> _showMessageMenu(LocalMessage message) async {
    HapticFeedback.mediumImpact();
    FocusScope.of(context).unfocus();
    final host = ref.read(playerHostProvider);
    if (host.expanded) host.setExpanded(false);
    final me = currentUserId();
    final mine = message.userId == me;
    final sent = message.status == 'sent';
    final isMedia = message.type != 'text';
    final isLabel =
        message.body == 'Photo' ||
        message.body == 'Voice note' ||
        message.body == message.mediaName;
    final deleted = message.deletedMs != null;
    final viewOnce = message.viewOnce;
    final pinnedHere = _controller.info.pinnedMessageId == message.id;
    final actions = deleted
        ? [
            const MenuAction(
              'delete',
              Icons.delete_outline_rounded,
              'Delete for me',
              danger: true,
            ),
          ]
        : [
            if (sent && !viewOnce)
              const MenuAction('reply', Icons.reply_rounded, 'Reply'),
            if (_canEdit(message))
              const MenuAction('edit', Icons.edit_outlined, 'Edit'),
            if (sent && !viewOnce)
              MenuAction(
                pinnedHere ? 'unpin' : 'pin',
                pinnedHere ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                pinnedHere ? 'Unpin' : 'Pin for everyone',
              ),
            if (!viewOnce && (!isMedia || !isLabel))
              const MenuAction('copy', Icons.copy_rounded, 'Copy'),
            if (isMedia && sent && !viewOnce)
              MenuAction(
                'save',
                Icons.download_rounded,
                message.type == 'image'
                    ? 'Save to gallery'
                    : 'Save to Downloads',
              ),
            if (message.status == 'failed')
              const MenuAction('retry', Icons.refresh_rounded, 'Retry'),
            const MenuAction(
              'delete',
              Icons.delete_outline_rounded,
              'Delete for me',
              danger: true,
            ),
            if (mine && sent)
              const MenuAction(
                'delete_all',
                Icons.delete_forever_rounded,
                'Delete for everyone',
                danger: true,
              ),
          ];

    final choice = await Navigator.of(context).push<String>(
      PageRouteBuilder<String>(
        opaque: false,
        barrierDismissible: true,
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (_, animation, _) => MessageMenu(
          animation: animation,
          mine: mine,
          canReact: sent && !deleted,
          myReaction: _controller.reactions[message.id]?[me],
          actions: actions,
          preview: _bubbleFor(
            message,
            isFirst: true,
            isLast: true,
            interactive: false,
          ),
        ),
      ),
    );
    if (!mounted) return;
    // Closing the route restores focus to the composer; only Reply should open the keyboard.
    if (choice != 'reply') _composerFocus.unfocus();
    if (choice == null) return;
    if (choice == 'pick_emoji') {
      if (!mounted) return;
      final emoji = await showReactionPicker(context);
      if (!mounted) return;
      if (emoji != null && emoji.isNotEmpty) await _react(message, emoji);
      return;
    }
    if (choice.startsWith('react:')) {
      await _react(message, choice.substring(6));
      return;
    }
    switch (choice) {
      case 'reply':
        _startReply(message);
      case 'edit':
        _startEdit(message);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.body));
        _showMessage('Copied');
      case 'save':
        final saved = await ref
            .read(mediaServiceProvider)
            .saveToDevice(message);
        if (!mounted) return;
        _showMessage(
          saved == null ? 'Media is no longer available' : 'Saved to $saved',
        );
      case 'retry':
        await _controller.retry(message.id);
      case 'delete':
        await _controller.deleteLocal(message.id);
      case 'delete_all':
        await _confirmDeleteForEveryone(message);
      case 'pin':
        final ok = await _controller.pin(message);
        if (!ok && mounted) _showMessage("Couldn't pin. Try again.");
      case 'unpin':
        final ok = await _controller.pin(null);
        if (!ok && mounted) _showMessage("Couldn't unpin. Try again.");
    }
  }

  Future<void> _confirmDeleteForEveryone(LocalMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: dialogInsets(),
        title: const Text('Delete for everyone?'),
        content: const Text(
          'The message is removed for everyone in this room. They will see that it was deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.errorColor,
              foregroundColor: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.night
                  : AppColors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await _controller.deleteForEveryone(message);
    if (!ok && mounted) {
      _showMessage("Couldn't delete. Check your connection and try again.");
    }
  }

  Future<void> _showReactions(LocalMessage message) async {
    final me = currentUserId();
    await showAppSheet<void>(
      context: context,
      builder: (sheet) => ListenableBuilder(
        listenable: _controller,
        builder: (sheet, _) {
          final entries =
              (_controller.reactions[message.id] ?? const {}).entries.toList()
                ..sort((a, b) => a.key == me ? -1 : (b.key == me ? 1 : 0));
          final theme = Theme.of(sheet);
          return SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    entries.length == 1
                        ? '1 reaction'
                        : '${entries.length} reactions',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No reactions yet.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                for (final e in entries)
                  ListTile(
                    leading: MemberAvatar(
                      name: _nameOf(e.key),
                      userId: e.key,
                      size: 36,
                    ),
                    title: Text(_nameOf(e.key)),
                    subtitle: e.key == me ? const Text('Tap to remove') : null,
                    trailing: Text(
                      e.value,
                      style: kEmojiStyle.copyWith(fontSize: 26),
                    ),
                    onTap: e.key == me
                        ? () {
                            Navigator.of(sheet).pop();
                            _react(message, e.value);
                          }
                        : null,
                  ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _bubbleFor(
    LocalMessage message, {
    required bool isFirst,
    required bool isLast,
    bool interactive = true,
    GlobalKey? anchorKey,
  }) {
    final me = currentUserId();
    final replyId = message.replyToId;
    final original = replyId == null ? null : _controller.byId[replyId];
    final receipt = _controller.receipts[message.id];
    return MessageBubble(
      anchorKey: anchorKey,
      message: message,
      mine: message.userId == me,
      name: _controller.names[message.userId] ?? 'Member',
      isFirst: isFirst,
      isLast: isLast,
      showAvatar: _controller.members.length > 2,
      replyTo: original,
      replyName: original == null ? null : _nameOf(original.userId),
      onTapReply: replyId == null || !interactive
          ? null
          : () => _jumpToMessage(replyId),
      reactions: _controller.reactions[message.id] ?? const {},
      myId: me,
      delivered: receipt?.delivered == true,
      read: receipt?.read == true,
      highlighted: interactive && _highlightId == message.id,
      onReply: interactive ? () => _startReply(message) : null,
      onDoubleTap: interactive ? () => _react(message, '❤️') : null,
      onTapReactions: interactive ? () => _showReactions(message) : null,
      onRetry: () {
        HapticFeedback.lightImpact();
        _controller.retry(message.id);
      },
      onLongPress: interactive ? () => _showMessageMenu(message) : () {},
      onOpenImage: _openImage,
      onOpenViewOnce: interactive ? () => _openViewOnce(message) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final host = ref.watch(playerHostProvider);
    final outbox = ref.watch(outboxProvider);
    final tokens = context.tokens;
    final media = MediaQuery.of(context);
    // Own the keyboard inset ourselves so composer + list pad in lockstep
    // (avoids the snap when Scaffold resize and viewInsets fight).
    final composerBottom =
        media.viewPadding.bottom + media.viewInsets.bottom + 6;
    final chatBottom = composerBottom + _composerHeight + 8;

    return ListenableBuilder(
      listenable: Listenable.merge([_controller, host, outbox.offline]),
      builder: (context, _) {
        final listeningHere = host.listeningRoomId == widget.room.id;
        final presence = _controller.presence;
        final members = _controller.members;
        final online = members
            .where((m) => presence.onlineUsers.contains(m.userId))
            .length;
        final subtitle = members.isEmpty
            ? 'Tap for members'
            : online > 0
            ? '$online online  ·  ${members.length} ${members.length == 1 ? 'member' : 'members'}'
            : '${members.length} ${members.length == 1 ? 'member' : 'members'}';
        return Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            titleSpacing: 0,
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: _RoomTitle(
              subtitle: subtitle,
              controller: _controller,
              onTap: _showMembers,
            ),
            actions: [
              _MusicButton(
                listening: listeningHere,
                playing: listeningHere && host.playingHere,
                onTap: listeningHere ? _openQueue : _toggleListening,
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.more_vert_rounded),
                position: PopupMenuPosition.under,
                offset: Offset(0, miniPlayerInset(activePlayerHost)),
                onSelected: (value) {
                  switch (value) {
                    case 'search':
                      _openSearch();
                    case 'queue':
                      _openQueue();
                    case 'listen':
                      _toggleListening();
                    case 'invite':
                      _copyCode();
                    case 'friends':
                      _inviteFriends();
                    case 'find':
                      _openChatSearch();
                    case 'wallpaper':
                      showWallpaperSheet(
                        context,
                        widget.room.id,
                        _controller.info.wallpaper,
                      );
                    case 'settings':
                      context.push('/rooms/${widget.room.id}/settings');
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'search',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.library_music_outlined),
                      title: Text('Add songs'),
                      contentPadding: EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'queue',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.queue_music_rounded),
                      title: Text('Music and Up next'),
                      contentPadding: EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'listen',
                    child: ListTile(
                      dense: true,
                      leading: Icon(
                        listeningHere
                            ? Icons.headset_off_outlined
                            : Icons.headset_rounded,
                      ),
                      title: Text(
                        listeningHere
                            ? 'Stop music on this phone'
                            : 'Join the music',
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'find',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.search_rounded),
                      title: Text('Search chat'),
                      contentPadding: EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'friends',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.group_add_rounded),
                      title: Text('Invite friends'),
                      contentPadding: EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'invite',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.link_rounded),
                      title: Text('Copy invite'),
                      contentPadding: EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'wallpaper',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.wallpaper_rounded),
                      title: Text('Chat wallpaper'),
                      contentPadding: EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'settings',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.tune_rounded),
                      title: Text('Room settings'),
                      contentPadding: EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: Stack(
            fit: StackFit.expand,
            children: [
              _ChatBackdrop(
                videoId: listeningHere ? host.playback?.videoId : null,
                wallpaper: _controller.info.wallpaper,
              ),
              Column(
                children: [
                  const MiniPlayerSpacer(),
                  if (outbox.offline.value)
                    Container(
                      width: double.infinity,
                      color: tokens.warning.withValues(alpha: 0.16),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.cloud_off_outlined,
                            size: 18,
                            color: tokens.warning,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              "Offline. Messages will send when you're back.",
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_controller.info.hasPin)
                    _PinnedBanner(
                      text: _controller.info.pinnedText!,
                      by: _controller.info.pinnedBy == null
                          ? null
                          : _nameOf(_controller.info.pinnedBy!),
                      onTap: () =>
                          _jumpToMessage(_controller.info.pinnedMessageId!),
                      onUnpin: () => _controller.pin(null),
                    ),
                  if (_pushPrompt != null)
                    _PushCard(
                      status: _pushPrompt!,
                      onNotNow: _dismissPush,
                      onAction: _enablePush,
                    ),
                  if (!listeningHere)
                    _MusicBanner(
                      othersListening: presence.listeningUsers.isNotEmpty,
                      listeningElsewhere: host.isListening,
                      onJoin: _toggleListening,
                    ),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: _ChatList(
                            controller: _controller,
                            scrollController: _scroll,
                            bottomPadding: chatBottom,
                            firstUnreadKey: _firstUnreadKey,
                            jumpKey: _jumpKey,
                            jumpTargetId: _jumpTargetId,
                            roomCode: widget.room.displayCode,
                            onShareCode: _copyCode,
                            bubbleFor: _bubbleFor,
                            typingNames: _controller.typingNames,
                          ),
                        ),
                        if (_controller.unreadAtOpen > 0 &&
                            !_unreadChipDismissed)
                          Positioned(
                            top: 8,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: _FloatingChip(
                                icon: Icons.arrow_upward_rounded,
                                label: _controller.unreadAtOpen == 1
                                    ? '1 new message'
                                    : '${_controller.unreadAtOpen} new messages',
                                onTap: _jumpToFirstUnread,
                              ),
                            ),
                          ),
                        if (_pastedLink != null)
                          Positioned(
                            left: 12,
                            bottom: chatBottom,
                            child: _FloatingChip(
                              icon: Icons.play_arrow_rounded,
                              label: 'Play this song?',
                              onTap: () => _playPastedLink(_pastedLink!),
                            ),
                          ),
                        if (_showScrollToBottom)
                          Positioned(
                            right: 14,
                            bottom: chatBottom,
                            child: Material(
                              color: tokens.surfaceHigh,
                              shape: CircleBorder(
                                side: BorderSide(color: tokens.outline),
                              ),
                              elevation: 4,
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () {
                                  setState(() => _newWhileAway = 0);
                                  _scroll.animateTo(
                                    0,
                                    duration: const Duration(milliseconds: 260),
                                    curve: Curves.easeOutCubic,
                                  );
                                },
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    alignment: Alignment.center,
                                    children: [
                                      const Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                      ),
                                      if (_newWhileAway > 0)
                                        Positioned(
                                          top: -2,
                                          right: -2,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 5,
                                              vertical: 1,
                                            ),
                                            constraints: const BoxConstraints(
                                              minWidth: 18,
                                            ),
                                            decoration: BoxDecoration(
                                              color: tokens.accent,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              _newWhileAway > 99
                                                  ? '99+'
                                                  : '$_newWhileAway',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onPrimary,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          left: 8,
                          right: 8,
                          bottom: composerBottom,
                          child:
                              NotificationListener<
                                SizeChangedLayoutNotification
                              >(
                                onNotification: (n) {
                                  _onComposerSizeChanged(n);
                                  return true;
                                },
                                child: SizeChangedLayoutNotifier(
                                  child: KeyedSubtree(
                                    key: _composerKey,
                                    child: Composer(
                                      controller: _composer,
                                      focusNode: _composerFocus,
                                      recorder: _recorder,
                                      canSend: _canSend,
                                      charCount: _charCount,
                                      onSend: _send,
                                      onAttach: _showAttachSheet,
                                      onVoiceReady: _sendVoice,
                                      replyTo: _controller.editing == null
                                          ? _controller.replyTo
                                          : null,
                                      replyName: _controller.replyTo == null
                                          ? null
                                          : _nameOf(
                                              _controller.replyTo!.userId,
                                            ),
                                      onCancelReply: () =>
                                          _controller.setReplyTo(null),
                                      editing: _controller.editing,
                                      onCancelEdit: () {
                                        _controller.setEditing(null);
                                        _composer.clear();
                                      },
                                      onMicDenied: () => _showMessage(
                                        'Allow the microphone in system settings to record voice notes.',
                                        action: SnackBarAction(
                                          label: 'Settings',
                                          onPressed: () => ref
                                              .read(pushServiceProvider)
                                              .openAppSettings(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Avatars and who is here. Tap opens the members list. The invite code lives in More.
class _RoomTitle extends StatelessWidget {
  const _RoomTitle({
    required this.subtitle,
    required this.controller,
    required this.onTap,
  });

  final String subtitle;
  final RoomController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final presence = controller.presence;
    final members = [...controller.members]
      ..sort((a, b) {
        final ao = presence.onlineUsers.contains(a.userId) ? 0 : 1;
        final bo = presence.onlineUsers.contains(b.userId) ? 0 : 1;
        return ao.compareTo(bo);
      });
    final shown = members.take(3).toList();
    final ring = theme.scaffoldBackgroundColor;
    final title = members.isEmpty
        ? 'Room'
        : members.length == 1
        ? members.first.name
        : members.take(2).map((m) => m.name).join(', ');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 4, 8, 4),
        child: Row(
          children: [
            if (shown.isNotEmpty)
              SizedBox(
                width: 34.0 + (shown.length - 1) * 18,
                height: 34,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var i = shown.length - 1; i >= 0; i--)
                      Positioned(
                        left: i * 18.0,
                        child: Container(
                          padding: const EdgeInsets.all(1.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: ring,
                          ),
                          child: MemberAvatar(
                            name: shown[i].name,
                            userId: shown[i].userId,
                            size: 30,
                            online:
                                presence.onlineUsers.contains(shown[i].userId)
                                ? true
                                : null,
                            ringColor: ring,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (shown.isNotEmpty) const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Row(
                    children: [
                      if (presence.onlineUsers.isNotEmpty) ...[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: tokens.success,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.15,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The room's mood: a still glow in the colors of the song playing here (brand colors when
/// nothing is). Still, not animated: the glass bars above it would re-blur on every frame.
class _ChatBackdrop extends ConsumerWidget {
  const _ChatBackdrop({this.videoId, this.wallpaper});

  final String? videoId;

  /// The room's shared wallpaper (`preset:...` or `img:...`); null shows the song mood.
  final String? wallpaper;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wp = wallpaper;
    if (wp != null && wp.isNotEmpty) return ChatWallpaper(wallpaper: wp);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final id = videoId;
    final art = id == null ? null : ref.watch(artworkColorProvider(id)).value;
    return Aurora(
      colors: auroraColorsFor(art),
      base: dark ? AppColors.night : AppColors.white,
      intensity: dark ? (art == null ? 0.38 : 0.5) : 0.12,
    );
  }
}

/// The pinned message, under the app bar. Tap jumps to it; the pin icon unpins.
class _PinnedBanner extends StatelessWidget {
  const _PinnedBanner({
    required this.text,
    required this.by,
    required this.onTap,
    required this.onUnpin,
  });

  final String text;
  final String? by;
  final VoidCallback onTap;
  final VoidCallback onUnpin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Material(
        color: tokens.surfaceHigh.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: tokens.outline),
            ),
            child: Row(
              children: [
                Icon(Icons.push_pin_rounded, size: 18, color: tokens.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        by == null ? 'Pinned' : 'Pinned by $by',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: tokens.accent,
                        ),
                      ),
                      Text(
                        text.replaceAll('\n', ' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Unpin',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: onUnpin,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Music control in the app bar: headphones to join, equalizer while listening.
class _MusicButton extends StatelessWidget {
  const _MusicButton({
    required this.listening,
    required this.playing,
    required this.onTap,
  });

  final bool listening;
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final fill = listening
        ? theme.colorScheme.onSurface
        : theme.colorScheme.surface;
    final fg = listening
        ? theme.colorScheme.surface
        : theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
      child: Pressable(
        onTap: onTap,
        semanticLabel: listening ? 'Music in this room' : 'Join the music',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: listening ? fill : tokens.outline),
          ),
          child: listening
              ? EqualizerBars(size: 12, color: fg, playing: playing)
              : Icon(Icons.headphones_rounded, size: 18, color: fg),
        ),
      ),
    );
  }
}

/// Invitation to the room's music, shown until this phone joins.
class _MusicBanner extends StatelessWidget {
  const _MusicBanner({
    required this.othersListening,
    required this.listeningElsewhere,
    required this.onJoin,
  });

  final bool othersListening;
  final bool listeningElsewhere;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final title = othersListening
        ? 'Music is playing here'
        : listeningElsewhere
        ? 'Bring your music here'
        : 'Listen together';
    final body = othersListening
        ? 'Join to hear it in sync with everyone.'
        : listeningElsewhere
        ? 'You are listening in another room.'
        : 'Play YouTube songs in sync with this room.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: tokens.outline),
        ),
        child: InkWell(
          onTap: onJoin,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                Icon(
                  othersListening
                      ? Icons.graphic_eq_rounded
                      : Icons.headphones_rounded,
                  color: theme.colorScheme.onSurface,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 1),
                      Text(
                        body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  listeningElsewhere
                      ? 'Switch'
                      : (othersListening ? 'Join' : 'Start'),
                  style: theme.textTheme.labelLarge,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingChip extends StatelessWidget {
  const _FloatingChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.onSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: theme.colorScheme.surface),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.surface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// In-room notification card. Two states: ask (never asked) or fix (denied).
class _PushCard extends StatelessWidget {
  const _PushCard({
    required this.status,
    required this.onNotNow,
    required this.onAction,
  });

  final PushStatus status;
  final VoidCallback onNotNow;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final denied = status == PushStatus.denied;
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: tokens.surfaceHigh.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.outline),
      ),
      child: Row(
        children: [
          Icon(
            Icons.notifications_active_outlined,
            size: 22,
            color: tokens.accent,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              denied
                  ? 'Notifications are off for Jamify.'
                  : 'Get notified when friends message.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          TextButton(onPressed: onNotNow, child: const Text('Not now')),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 38),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onPressed: onAction,
            child: Text(denied ? 'Settings' : 'Enable'),
          ),
        ],
      ),
    );
  }
}

/// Photos, camera, and files.
class _AttachSheet extends StatelessWidget {
  const _AttachSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Share', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _AttachOption(
                  icon: Icons.photo_library_outlined,
                  label: 'Photos',
                  onTap: () => Navigator.pop(context, 'photos'),
                ),
                _AttachOption(
                  icon: Icons.photo_camera_outlined,
                  label: 'Camera',
                  onTap: () => Navigator.pop(context, 'camera'),
                ),
                _AttachOption(
                  icon: Icons.description_outlined,
                  label: 'File',
                  onTap: () => Navigator.pop(context, 'file'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Up to 5 photos at a time. Files up to 5 MB: PDF, Office documents, text.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachOption extends StatelessWidget {
  const _AttachOption({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return InkResponse(
      onTap: onTap,
      radius: 48,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: theme.colorScheme.surface,
              border: Border.all(color: tokens.outline),
            ),
            child: Icon(icon, color: theme.colorScheme.onSurface, size: 26),
          ),
          const SizedBox(height: 10),
          Text(label, style: theme.textTheme.labelLarge),
        ],
      ),
    );
  }
}

class _ChatList extends StatelessWidget {
  const _ChatList({
    required this.controller,
    required this.scrollController,
    required this.bottomPadding,
    required this.firstUnreadKey,
    required this.jumpKey,
    required this.jumpTargetId,
    required this.roomCode,
    required this.onShareCode,
    required this.bubbleFor,
    this.typingNames = const [],
  });

  /// Display names of people typing now; shown as a row at the bottom of the chat.
  final List<String> typingNames;

  final RoomController controller;
  final ScrollController scrollController;
  final double bottomPadding;
  final GlobalKey firstUnreadKey;
  final GlobalKey jumpKey;
  final String? jumpTargetId;
  final String roomCode;
  final VoidCallback onShareCode;
  final Widget Function(
    LocalMessage message, {
    required bool isFirst,
    required bool isLast,
    bool interactive,
    GlobalKey? anchorKey,
  })
  bubbleFor;

  DateTime _timeOf(LocalMessage m) => DateTime.fromMillisecondsSinceEpoch(
    m.serverCreatedMs ?? m.createdLocalMs,
  );

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Two messages belong to one visual run: same sender, same day, within five minutes.
  bool _sameRun(LocalMessage a, LocalMessage b) =>
      a.kind == 'user' &&
      b.kind == 'user' &&
      a.userId == b.userId &&
      _sameDay(_timeOf(a), _timeOf(b)) &&
      (_timeOf(a).difference(_timeOf(b)).inMinutes).abs() < 5;

  @override
  Widget build(BuildContext context) {
    if (!controller.loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final rows = controller.messages;
    if (rows.isEmpty) {
      return _EmptyChat(
        code: roomCode,
        onShare: onShareCode,
        bottomPadding: bottomPadding,
      );
    }
    final now = DateTime.now();
    // The list is reversed, so index 0 is the newest item. The typing row (if any) sits there.
    final typingRow = typingNames.isEmpty ? 0 : 1;
    return ListView.builder(
      controller: scrollController,
      reverse: true,
      scrollCacheExtent: const ScrollCacheExtent.pixels(800),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(8, 6, 8, bottomPadding),
      itemCount: rows.length + typingRow,
      itemBuilder: (context, rawIndex) {
        if (typingRow == 1 && rawIndex == 0) {
          return _TypingRow(names: typingNames);
        }
        final index = rawIndex - typingRow;
        final message = rows[rows.length - 1 - index];
        final older = index + 1 < rows.length
            ? rows[rows.length - 2 - index]
            : null;
        final newer = index > 0 ? rows[rows.length - index] : null;
        final newDay =
            older == null || !_sameDay(_timeOf(older), _timeOf(message));
        final isFirst = older == null || newDay || !_sameRun(older, message);
        final isLast = newer == null || !_sameRun(message, newer);
        final unreadHere = message.id == controller.firstUnreadId;
        final GlobalKey? anchor = message.id == jumpTargetId
            ? jumpKey
            : unreadHere
            ? firstUnreadKey
            : null;

        return Column(
          key: ValueKey(message.id),
          children: [
            if (newDay) _DayPill(label: formatDayLabel(_timeOf(message), now)),
            if (unreadHere) const _NewMessagesDivider(),
            bubbleFor(
              message,
              isFirst: isFirst,
              isLast: isLast,
              anchorKey: anchor,
            ),
          ],
        );
      },
    );
  }
}

/// "Ana is typing": three pulsing dots in a small other-bubble.
class _TypingRow extends StatelessWidget {
  const _TypingRow({required this.names});

  final List<String> names;

  String get _label {
    if (names.length == 1) return '${names.first} is typing';
    if (names.length == 2) return '${names[0]} and ${names[1]} are typing';
    return '${names.length} people are typing';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2, left: 4),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: tokens.bubbleOther,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
              ),
            ),
            child: const _TypingDots(),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              _label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: tokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.tokens.textSecondary;
    return Semantics(
      label: 'Typing',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Opacity(
                // Each dot peaks a third of a cycle after the previous one.
                opacity:
                    0.3 +
                    0.7 *
                        (math.sin(2 * math.pi * (_controller.value - i / 3)) +
                            1) /
                        2,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayPill extends StatelessWidget {
  const _DayPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: tokens.surfaceHigh.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.2),
          ),
        ),
      ),
    );
  }
}

class _NewMessagesDivider extends StatelessWidget {
  const _NewMessagesDivider();

  @override
  Widget build(BuildContext context) {
    final color = context.tokens.accent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(child: Divider(color: color.withValues(alpha: 0.6))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              'New messages',
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: color),
            ),
          ),
          Expanded(child: Divider(color: color.withValues(alpha: 0.6))),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({
    required this.code,
    required this.onShare,
    required this.bottomPadding,
  });

  final String code;
  final VoidCallback onShare;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Say hello', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                'Send a message, a photo, or a voice note, or start a song for everyone.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 20),
              OutlinedButton(onPressed: onShare, child: Text('Invite · $code')),
            ],
          ),
        ),
      ),
    );
  }
}
