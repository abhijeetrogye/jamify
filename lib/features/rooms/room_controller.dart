import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/logging/app_log.dart';
import '../../data/avatar_directory.dart';
import '../../data/chat_service.dart';
import '../../data/clock_service.dart';
import '../../data/local/app_database.dart';
import '../../data/media_service.dart';
import '../../data/music_service.dart';
import '../../data/outbox.dart';
import '../../data/presence_service.dart';
import '../../data/room_channel.dart';
import '../../data/voice_service.dart';

/// Room-wide settings everyone shares and sees change live.
class RoomInfo {
  const RoomInfo({
    this.keepChat = false,
    this.wallpaper,
    this.pinnedMessageId,
    this.pinnedText,
    this.pinnedBy,
  });

  factory RoomInfo.fromRow(Map<String, dynamic> row) => RoomInfo(
    keepChat: row['keep_chat'] == true,
    wallpaper: row['wallpaper'] as String?,
    pinnedMessageId: row['pinned_message_id'] as String?,
    pinnedText: row['pinned_text'] as String?,
    pinnedBy: row['pinned_by'] as String?,
  );

  final bool keepChat;

  /// `preset:<name>` or `img:<storage path>`; null is the default look.
  final String? wallpaper;
  final String? pinnedMessageId;
  final String? pinnedText;
  final String? pinnedBy;

  bool get hasPin => pinnedMessageId != null && (pinnedText ?? '').isNotEmpty;
}

class RoomMember {
  const RoomMember({
    required this.userId,
    required this.name,
    required this.muted,
  });

  final String userId;
  final String name;
  final bool muted;
}

/// Everything the room screen shows. Chat comes from the local DB; the rest from realtime plus fetches.
class RoomController extends ChangeNotifier {
  RoomController({
    required this.roomId,
    required this.client,
    required this.chat,
    required this.music,
    required this.sessions,
    required this.outbox,
    required this.clock,
    this.presenceService,
  });

  static const _tag = 'room_controller';

  final PresenceService? presenceService;

  final String roomId;
  final SupabaseClient client;
  final ChatService chat;
  final MusicService music;
  final RoomSessions sessions;
  final Outbox outbox;
  final ClockService clock;

  List<LocalMessage> messages = const [];

  /// Unread chat messages when the room was opened, and the oldest of them (for "N new messages").
  int unreadAtOpen = 0;
  String? firstUnreadId;
  bool _unreadCaptured = false;

  /// message id -> (user id -> emoji).
  Map<String, Map<String, String>> reactions = const {};

  /// Own messages only: all peers delivered / all peers read (for ticks).
  Map<String, ({bool delivered, bool read})> receipts = const {};

  /// Quick lookup for reply quotes.
  Map<String, LocalMessage> byId = const {};

  List<QueueItem> queue = const [];
  List<RoomMember> members = const [];
  PresenceSnapshot _roomPresence = const PresenceSnapshot(
    onlineUsers: {},
    listeningUsers: {},
  );
  Set<String> _globalOnline = const {};

  /// "Online" means the app is open in the foreground (global presence). Who is listening comes
  /// from this room's channel. Falls back to the room channel if global presence is unavailable.
  PresenceSnapshot get presence {
    final service = presenceService;
    final useGlobal = service != null && service.ready;
    final online = useGlobal
        ? {..._globalOnline}
        : {..._roomPresence.onlineUsers};
    final me = chat.myId;
    if (me != null) online.add(me);
    return PresenceSnapshot(
      onlineUsers: online,
      listeningUsers: _roomPresence.listeningUsers,
    );
  }

  /// Shared room settings: keep chat, wallpaper, pinned message.
  RoomInfo info = const RoomInfo();

  Map<String, String> names = {};
  bool loaded = false;

  /// Other users typing in this room (this user's own devices are filtered out).
  Set<String> typingIds = const {};

  /// Display names for the typing line, in the order people started typing.
  List<String> get typingNames {
    final service = presenceService;
    // A person who is no longer online cannot be typing (their flag is just not expired yet).
    final filter = service != null && service.ready && _globalOnline.isNotEmpty;
    return [
      for (final id in typingIds)
        if (id != chat.myId && (!filter || _globalOnline.contains(id)))
          names[id] ?? 'Someone',
    ];
  }

  RoomChannel? _channel;
  StreamSubscription<Set<String>>? _typingSub;
  StreamSubscription<List<LocalMessage>>? _msgSub;
  StreamSubscription<Map<String, Map<String, String>>>? _reactionSub;
  StreamSubscription<PresenceSnapshot>? _presenceSub;
  StreamSubscription<Set<String>>? _onlineSub;
  StreamSubscription<Map<String, dynamic>>? _roomSub;
  StreamSubscription<void>? _queueSub;
  RealtimeChannel? _receiptChannel;
  Timer? _expiry;
  Timer? _receiptDebounce;
  Timer? _catchUpTimer;
  bool _disposed = false;

  Future<void> open() async {
    _channel = await sessions.acquire(roomId);
    _msgSub = chat.watchRoom(roomId).listen(_onRows);
    _reactionSub = chat.watchReactions(roomId).listen((value) {
      reactions = value;
      _notify();
    });
    _presenceSub = _channel!.presence.listen((p) {
      _roomPresence = p;
      _notify();
    });
    if (presenceService != null) {
      _globalOnline = presenceService!.online;
      _onlineSub = presenceService!.stream.listen((ids) {
        _globalOnline = ids;
        _notify();
      });
    }
    _roomSub = _channel!.roomChanged.listen((row) {
      info = RoomInfo.fromRow(row);
      _notify();
    });
    _queueSub = _channel!.queueChanged.listen((_) => loadQueue());
    _typingSub = _channel!.typing.listen(_onTyping);

    await Future.wait([loadQueue(), loadMembers(), loadInfo()]);
    loaded = true;
    _notify();
    await chat.purgeExpired();
    await chat.catchUp(roomId);
    await chat.flushReads(roomId);
    outbox.kick();
    await chat.catchUpReactions(roomId);
    _listenReceipts();
    await refreshReceipts();
    _catchUpTimer?.cancel();
    // Realtime can miss a burst. A short poll keeps new messages and ticks current.
    _catchUpTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_disposed) return;
      try {
        final added = await chat.catchUp(roomId);
        await chat.flushReads(roomId);
        if (added > 0) await refreshReceipts();
      } catch (error) {
        AppLog.warn(_tag, 'catch-up failed', error: error);
      }
    });
  }

  Future<void> close() async {
    await _stopTyping();
    await _msgSub?.cancel();
    await _reactionSub?.cancel();
    await _presenceSub?.cancel();
    await _onlineSub?.cancel();
    await _roomSub?.cancel();
    await _queueSub?.cancel();
    await _typingSub?.cancel();
    _expiry?.cancel();
    _receiptDebounce?.cancel();
    _catchUpTimer?.cancel();
    final receiptChannel = _receiptChannel;
    _receiptChannel = null;
    if (receiptChannel != null) await client.removeChannel(receiptChannel);
    await sessions.release(roomId);
  }

  void _listenReceipts() {
    if (_receiptChannel != null) return;
    final channel = client.channel('receipts:$roomId');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'message_receipts',
      callback: (_) {
        _receiptDebounce?.cancel();
        _receiptDebounce = Timer(
          const Duration(milliseconds: 250),
          refreshReceipts,
        );
      },
    );
    channel.subscribe();
    _receiptChannel = channel;
  }

  /// Reloads delivery/read for messages I sent in this room.
  Future<void> refreshReceipts() async {
    final me = chat.myId;
    if (me == null) return;
    final mine = messages
        .where((m) => m.userId == me && m.status == 'sent' && m.kind == 'user')
        .map((m) => m.id)
        .toList();
    final others = members.map((m) => m.userId).where((id) => id != me).toSet();
    final next = await chat.receiptStatusFor(mine, otherMemberIds: others);
    if (next == null || _disposed) return;
    receipts = next;
    _notify();
  }

  // Typing: a "true" is re-sent every 3 seconds while the user keeps typing (receivers expire a
  // typing flag after 5 seconds). A "false" goes out when the box is empty, after 4 seconds idle,
  // when the message is sent, or when the screen closes.
  static const _typingResendEvery = Duration(seconds: 2);
  static const _typingIdleAfter = Duration(seconds: 3);
  Timer? _typingIdle;
  DateTime? _typingSentAt;

  /// Call on every composer change with the raw text.
  void noteTyping(String text) {
    if (text.trim().isEmpty) {
      _stopTyping();
      return;
    }
    final now = DateTime.now();
    final sent = _typingSentAt;
    if (sent == null || now.difference(sent) >= _typingResendEvery) {
      _typingSentAt = now;
      _channel?.sendTyping(userId: chat.myId ?? '', typing: true);
    }
    _typingIdle?.cancel();
    _typingIdle = Timer(_typingIdleAfter, _stopTyping);
  }

  Future<void> _stopTyping() async {
    _typingIdle?.cancel();
    _typingIdle = null;
    if (_typingSentAt == null) return;
    _typingSentAt = null;
    await _channel?.sendTyping(userId: chat.myId ?? '', typing: false);
  }

  void _onTyping(Set<String> ids) {
    typingIds = ids;
    final unknown = ids.where((id) => !names.containsKey(id)).toSet();
    if (unknown.isNotEmpty) _resolveNames(unknown);
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onRows(List<LocalMessage> rows) {
    final now = clock.serverNowMs;
    messages = ChatService.orderForDisplay(rows, now);
    byId = {for (final m in messages) m.id: m};
    // Local-first: the chat shows as soon as this phone's copy is read.
    loaded = true;

    // Capture what was unread before this screen marks it read (first emission only).
    if (!_unreadCaptured) {
      _unreadCaptured = true;
      final unread = messages
          .where((m) => m.readPending && m.kind == 'user')
          .toList();
      unreadAtOpen = unread.length;
      firstUnreadId = unread.isEmpty ? null : unread.first.id;
    }
    _notify();

    // Mark others' messages read while the screen shows them (logic 5.7).
    if (rows.any((m) => m.readPending)) {
      chat.flushReads(roomId).then((_) => outbox.kick());
    }
    // Own messages: refresh ticks when the list changes (new send, catch-up).
    final me = chat.myId;
    if (me != null && rows.any((m) => m.userId == me && m.status == 'sent')) {
      refreshReceipts();
    }
    _resolveNames(rows.map((m) => m.userId).toSet());

    _expiry?.cancel();
    final next = ChatService.nextExpiryMs(rows, now);
    if (next != null) {
      _expiry = Timer(
        Duration(milliseconds: (next - now).clamp(0, 1 << 31)),
        () async {
          await chat.purgeExpired();
        },
      );
    }
  }

  Future<void> _resolveNames(Set<String> ids) async {
    final missing = ids
        .where((id) => id.isNotEmpty && !names.containsKey(id))
        .toList();
    if (missing.isEmpty) return;
    try {
      final rows = await client
          .from('profiles')
          .select('id, name, avatar_path')
          .inFilter('id', missing);
      AvatarDirectory.instance.putRows(rows);
      for (final row in rows) {
        names[row['id'] as String] = (row['name'] as String?) ?? 'Member';
      }
      _notify();
    } catch (error) {
      AppLog.warn(_tag, 'names failed', error: error);
    }
  }

  Future<void> loadQueue() async {
    try {
      queue = await music.fetchQueue(roomId);
      _notify();
    } catch (error) {
      AppLog.warn(_tag, 'queue failed', error: error);
    }
  }

  Future<void> loadMembers() async {
    try {
      final rows = await client
          .from('room_members')
          .select('user_id, muted')
          .eq('room_id', roomId);
      final ids = rows.map((r) => r['user_id'] as String).toList();
      final profiles = ids.isEmpty
          ? <dynamic>[]
          : await client
                .from('profiles')
                .select('id, name, avatar_path')
                .inFilter('id', ids);
      AvatarDirectory.instance.putRows(profiles);
      for (final p in profiles) {
        names[p['id'] as String] = (p['name'] as String?) ?? 'Member';
      }
      members = rows
          .map(
            (r) => RoomMember(
              userId: r['user_id'] as String,
              name: names[r['user_id'] as String] ?? 'Member',
              muted: r['muted'] == true,
            ),
          )
          .toList();
      _notify();
      await refreshReceipts();
    } catch (error) {
      AppLog.warn(_tag, 'members failed', error: error);
    }
  }

  /// The message the next send answers (F-201). Cleared after sending.
  LocalMessage? replyTo;

  /// The message the composer is rewriting. Cleared after a successful edit.
  LocalMessage? editing;

  void setEditing(LocalMessage? message) {
    editing = message;
    if (message != null) replyTo = null;
    _notify();
  }

  Future<bool> edit(String text) async {
    final message = editing;
    if (message == null) return false;
    final ok = await chat.editMessage(roomId, message, text);
    if (ok) {
      editing = null;
      _notify();
    }
    return ok;
  }

  void setReplyTo(LocalMessage? message) {
    replyTo = message;
    _notify();
  }

  String? _takeReply() {
    final id = replyTo?.id;
    if (id != null) {
      replyTo = null;
      _notify();
    }
    return id;
  }

  Future<void> send(String text) async {
    _stopTyping();
    final reply = replyTo?.id;
    await chat.queueMessage(roomId, text, replyToId: reply);
    if (reply != null) _takeReply();
    outbox.kick();
  }

  /// Toggles [emoji] as my reaction: the same emoji again removes it.
  Future<bool> react(String messageId, String emoji) {
    final mine = reactions[messageId]?[chat.myId];
    return chat.react(roomId, messageId, mine == emoji ? null : emoji);
  }

  Future<void> clearMusic({bool clearQueue = false}) async {
    await music.clearMusic(roomId, clearQueue: clearQueue);
    await loadQueue();
  }

  Future<void> removeFromQueue(String itemId) async {
    queue = queue.where((q) => q.id != itemId).toList();
    _notify();
    try {
      await music.removeQueueItem(itemId);
    } finally {
      await loadQueue();
    }
  }

  Future<void> sendPhoto(
    PreparedPhoto photo, {
    String? caption,
    bool viewOnce = false,
  }) async {
    await chat.queueMedia(
      roomId: roomId,
      type: 'image',
      localPath: photo.path,
      fileName: photo.name,
      mime: 'image/jpeg',
      size: photo.size,
      width: photo.width,
      height: photo.height,
      caption: caption,
      replyToId: _takeReply(),
      viewOnce: viewOnce,
    );
    outbox.kick();
  }

  Future<void> sendFile(PreparedFile file) async {
    await chat.queueMedia(
      roomId: roomId,
      type: 'file',
      localPath: file.path,
      fileName: file.name,
      mime: file.mime,
      size: file.size,
      replyToId: _takeReply(),
    );
    outbox.kick();
  }

  Future<void> sendVoice(VoiceClip clip) async {
    await chat.queueMedia(
      roomId: roomId,
      type: 'voice',
      localPath: clip.path,
      fileName: 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
      mime: 'audio/mp4',
      size: clip.size,
      durationMs: clip.durationMs,
      waveform: clip.waveform,
      replyToId: _takeReply(),
    );
    outbox.kick();
  }

  Future<void> retry(String messageId) => outbox.retry(messageId);

  Future<void> deleteLocal(String messageId) =>
      chat.deleteLocalMessage(messageId);

  Future<bool> deleteForEveryone(LocalMessage message) =>
      chat.deleteForEveryone(message);

  Future<void> clearChat() => chat.clearChat(roomId);

  Future<List<LocalMessage>> search(String query) => chat.search(roomId, query);

  Future<void> loadInfo() async {
    try {
      final row = await client
          .from('rooms')
          .select(
            'keep_chat, wallpaper, pinned_message_id, pinned_text, pinned_by',
          )
          .eq('id', roomId)
          .maybeSingle();
      if (row != null) {
        info = RoomInfo.fromRow(row);
        _notify();
      }
    } catch (error) {
      AppLog.warn(_tag, 'room info failed', error: error);
    }
  }

  /// Pins [message] for everyone, or unpins when null. Returns false when it failed.
  Future<bool> pin(LocalMessage? message) async {
    try {
      String? text;
      if (message != null) {
        text = message.type == 'image'
            ? 'Photo'
            : message.type == 'voice'
            ? 'Voice note'
            : message.body;
        if (text.length > 140) text = text.substring(0, 140);
      }
      await client.rpc(
        'pin_message',
        params: {'p_room': roomId, 'p_message': message?.id, 'p_text': text},
      );
      await loadInfo();
      return true;
    } catch (error) {
      AppLog.warn(_tag, 'pin failed', error: error);
      return false;
    }
  }

  Future<void> invite(String userId) => client.rpc(
    'invite_to_room',
    params: {'p_room': roomId, 'p_user': userId},
  );

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
