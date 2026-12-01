import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/services.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/equalizer.dart';
import '../../app/widgets/message_view.dart';
import '../../app/widgets/pressable.dart';
import '../../core/result/result.dart';
import '../../data/chat_service.dart';
import '../../data/providers.dart';
import '../../domain/room.dart';
import '../player/artwork_color.dart';
import '../player/player_overlay.dart';
import '../player/video_meta.dart';
import 'join_room_dialog.dart';
import 'rooms_home_data.dart';
import 'widgets/chat_widgets.dart';

/// Home: greeting, rooms with music playing right now, and every room (ROOM-3, F-103).
class RoomsScreen extends ConsumerStatefulWidget {
  const RoomsScreen({super.key});

  @override
  ConsumerState<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends ConsumerState<RoomsScreen> {
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    // Signed in by now: start "who is online" and music auto join for the whole session.
    try {
      ref.read(presenceServiceProvider);
      ref.read(autoJoinProvider);
    } catch (_) {
      // Backend not initialized (widget tests): the screen still works without them.
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openRoom(String roomId) async {
    await context.push('/rooms/$roomId');
    // Membership may have changed (left room, room deleted), and the song may have too.
    ref.invalidate(roomsListProvider);
  }

  Future<void> _create() async {
    setState(() => _creating = true);
    final result = await ref.read(roomsRepositoryProvider).createRoom();
    if (!mounted) return;
    setState(() => _creating = false);

    switch (result) {
      case Ok<Room>(:final value):
        ref.invalidate(roomsListProvider);
        await _openRoom(value.id);
      case Err<Room>(:final failure):
        _showMessage(failure.message);
    }
  }

  Future<void> _join() async {
    final roomId = await showDialog<String>(
      context: context,
      builder: (_) => const JoinRoomDialog(),
    );
    if (roomId == null || !mounted) return;
    await _openRoom(roomId);
  }

  static String _greeting(DateTime now) {
    final h = now.hour;
    if (h < 5) return 'Up late';
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final rooms = ref.watch(roomsListProvider);
    final previews =
        ref.watch(roomPreviewsProvider).value ?? const <String, RoomPreview>{};
    final extras =
        ref.watch(roomExtrasProvider).value ?? const <String, RoomExtras>{};
    final name = switch (ref.watch(entryProvider).value) {
      Ok<String?>(:final value) => value,
      _ => null,
    };
    final inviteCount = ref.watch(roomInvitesProvider).value?.length ?? 0;
    final requestCount =
        ref.watch(friendOverviewProvider).value?.incoming.length ?? 0;
    final socialCount = inviteCount + requestCount;

    return ValueListenableBuilder<bool>(
      valueListenable: playerOverlayActive,
      builder: (context, _, _) {
        final host = activePlayerHost;
        return ListenableBuilder(
          listenable: host ?? playerOverlayActive,
          builder: (context, _) {
            final listeningRoomId = host?.listeningRoomId;
            final media = MediaQuery.of(context);
            final dark = Theme.of(context).brightness == Brightness.dark;
            // Action bar: 12 + 52 + 12, plus the system inset.
            final barHeight = 12 + 52 + 12 + media.padding.bottom;
            final contentTop = miniPlayerInset(host);

            final roomList = switch (rooms.value) {
              Ok<List<Room>>(:final value) => value,
              _ => const <Room>[],
            };
            final live =
                [
                  for (final room in roomList)
                    if (extras[room.id]?.hasSong ?? false) room,
                ]..sort((a, b) {
                  final pa = extras[a.id]!.isPlaying ? 0 : 1;
                  final pb = extras[b.id]!.isPlaying ? 0 : 1;
                  return pa != pb
                      ? pa - pb
                      : b.lastActivityAt.compareTo(a.lastActivityAt);
                });

            Widget padded(Widget child) => Padding(
              padding: EdgeInsets.only(top: contentTop, bottom: barHeight),
              child: child,
            );

            final body = rooms.when(
              loading: () => padded(const _SkeletonList()),
              error: (error, _) => padded(
                MessageView(
                  icon: Icons.error_outline,
                  message: 'Could not load your rooms.',
                  actionLabel: 'Try again',
                  onAction: () => ref.invalidate(roomsListProvider),
                ),
              ),
              data: (result) => switch (result) {
                Err<List<Room>>(:final failure) => padded(
                  MessageView(
                    icon: Icons.cloud_off_outlined,
                    message: failure.message,
                    actionLabel: 'Try again',
                    onAction: () => ref.invalidate(roomsListProvider),
                  ),
                ),
                Ok<List<Room>>(:final value) when value.isEmpty => padded(
                  _NoRooms(greeting: _greeting(DateTime.now()), name: name),
                ),
                Ok<List<Room>>(:final value) => RefreshIndicator(
                  edgeOffset: contentTop,
                  onRefresh: () async {
                    ref.invalidate(roomsListProvider);
                    await ref.read(roomExtrasProvider.future);
                  },
                  child: ListView(
                    padding: EdgeInsets.only(
                      top: contentTop,
                      bottom: barHeight + 16,
                    ),
                    children: [
                      _Greeting(
                        greeting: _greeting(DateTime.now()),
                        name: name,
                        unread: previews.values.fold<int>(
                          0,
                          (s, p) => s + p.unreadCount,
                        ),
                        live: live.where((r) => extras[r.id]!.isPlaying).length,
                      ),
                      if (socialCount > 0)
                        _InviteBanner(
                          invites: inviteCount,
                          requests: requestCount,
                          onTap: () => context.push('/friends'),
                        ),
                      if (live.isNotEmpty) ...[
                        _SectionLabel(
                          title: extras[live.first.id]!.isPlaying
                              ? 'Live now'
                              : 'Jump back in',
                          live: extras[live.first.id]!.isPlaying,
                        ),
                        _LiveCarousel(
                          rooms: live,
                          extras: extras,
                          listeningRoomId: listeningRoomId,
                          onOpen: _openRoom,
                        ),
                      ],
                      _SectionLabel(title: 'Rooms', count: value.length),
                      for (var i = 0; i < value.length; i++) ...[
                        _RoomRow(
                          room: value[i],
                          preview: previews[value[i].id],
                          extras: extras[value[i].id],
                          isListening: listeningRoomId == value[i].id,
                          onTap: () => _openRoom(value[i].id),
                        ),
                        if (i < value.length - 1)
                          const Divider(indent: 86, endIndent: 20),
                      ],
                    ],
                  ),
                ),
              },
            );

            return Scaffold(
              extendBody: true,
              appBar: AppBar(
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                titleSpacing: 20,
                title: Row(
                  children: [
                    Image.asset(
                      dark
                          ? 'assets/brand/monogram_dark.png'
                          : 'assets/brand/monogram_light.png',
                      height: 26,
                      semanticLabel: 'Jamify logo',
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Jamify',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
                actions: [
                  IconButton(
                    tooltip: 'Friends',
                    icon: Badge(
                      isLabelVisible: socialCount > 0,
                      label: Text('$socialCount'),
                      child: const Icon(Icons.people_outline_rounded),
                    ),
                    onPressed: () => context.push('/friends'),
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: () => context.push('/settings'),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
              body: body,
              bottomNavigationBar: _ActionBar(
                creating: _creating,
                onJoin: _join,
                onCreate: _create,
              ),
            );
          },
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Header and sections
// -----------------------------------------------------------------------------

class _Greeting extends StatelessWidget {
  const _Greeting({
    required this.greeting,
    required this.name,
    required this.unread,
    required this.live,
  });

  final String greeting;
  final String? name;
  final int unread;
  final int live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = [
      if (live > 0) '$live playing now',
      if (unread > 0) '$unread unread',
    ];
    final hasName = name != null && name!.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            hasName ? '$greeting, $name' : greeting,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.displaySmall,
          ),
          if (parts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(parts.join('  ·  '), style: theme.textTheme.bodyMedium),
          ],
        ],
      ),
    );
  }
}

/// "2 room invites, 1 friend request": opens the friends screen where they are answered.
class _InviteBanner extends StatelessWidget {
  const _InviteBanner({
    required this.invites,
    required this.requests,
    required this.onTap,
  });

  final int invites;
  final int requests;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final parts = [
      if (invites > 0) '$invites room ${invites == 1 ? 'invite' : 'invites'}',
      if (requests > 0)
        '$requests friend ${requests == 1 ? 'request' : 'requests'}',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Pressable(
        onTap: onTap,
        semanticLabel: 'Open friends',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: theme.colorScheme.surface,
            border: Border.all(color: tokens.outline),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tokens.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  parts.join('  ·  '),
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: tokens.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small uppercase section label, with an optional count or live dot.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, this.count, this.live = false});

  final String title;
  final int? count;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
      child: Row(
        children: [
          if (live) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.success,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text(title.toUpperCase(), style: theme.textTheme.labelSmall),
          if (count != null) ...[
            const SizedBox(width: 8),
            Text(
              '$count',
              style: theme.textTheme.labelSmall?.copyWith(
                color: tokens.textSecondary.withValues(alpha: 0.7),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Live now
// -----------------------------------------------------------------------------

class _LiveCarousel extends StatelessWidget {
  const _LiveCarousel({
    required this.rooms,
    required this.extras,
    required this.listeningRoomId,
    required this.onOpen,
  });

  final List<Room> rooms;
  final Map<String, RoomExtras> extras;
  final String? listeningRoomId;
  final void Function(String roomId) onOpen;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final single = rooms.length == 1;
    final cardWidth = single ? width - 40 : math.min(width * 0.78, 340.0);
    return SizedBox(
      height: 220,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        physics: single
            ? const NeverScrollableScrollPhysics()
            : const BouncingScrollPhysics(),
        itemCount: rooms.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final room = rooms[i];
          return SizedBox(
            width: cardWidth,
            child: _LiveCard(
              room: room,
              extras: extras[room.id]!,
              listeningHere: listeningRoomId == room.id,
              onTap: () => onOpen(room.id),
            ),
          );
        },
      ),
    );
  }
}

/// Artwork-first card: the song fills the card, with who is in the room.
class _LiveCard extends StatelessWidget {
  const _LiveCard({
    required this.room,
    required this.extras,
    required this.listeningHere,
    required this.onTap,
  });

  final Room room;
  final RoomExtras extras;
  final bool listeningHere;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final videoId = extras.videoId!;
    final status = !extras.isPlaying
        ? 'Paused'
        : listeningHere
        ? 'You\'re listening'
        : 'Playing';
    return Pressable(
      onTap: onTap,
      semanticLabel: 'Open room ${room.displayCode}',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // hqdefault is 4:3 with letterbox bars; scaling crops them away.
            Transform.scale(
              scale: 1.36,
              child: Image.network(
                artworkUrl(videoId, large: true),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    ColoredBox(color: context.tokens.surfaceHigh),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.35, 1],
                  colors: [Color(0x00000000), Color(0xD9000000)],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      EqualizerBars(size: 10, playing: extras.isPlaying),
                      const SizedBox(width: 8),
                      Text(
                        status.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FutureBuilder<VideoMeta?>(
                    future: videoMeta(videoId),
                    builder: (context, snap) {
                      final meta = snap.data;
                      return Text(
                        meta?.title ?? ' ',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _AvatarStack(
                        members: extras.members,
                        size: 22,
                        ring: Colors.black,
                      ),
                      if (extras.members.isNotEmpty) const SizedBox(width: 8),
                      Text(
                        room.displayCode,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: Colors.white70,
                          fontFeatures: const [FontFeature.tabularFigures()],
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

class _AvatarStack extends StatelessWidget {
  const _AvatarStack({required this.members, this.size = 22, this.ring});

  static const max = 3;

  final List<(String, String)> members;
  final double size;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) return const SizedBox.shrink();
    final shown = members.take(max).toList();
    final extra = members.length - shown.length;
    final step = size * 0.68;
    final ringColor = ring ?? Theme.of(context).scaffoldBackgroundColor;
    final count = shown.length + (extra > 0 ? 1 : 0);
    return SizedBox(
      width: size + step * (count - 1),
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: step * i,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ringColor, width: 1.5),
                ),
                child: MemberAvatar(
                  name: shown[i].$2,
                  userId: shown[i].$1,
                  size: size - 3,
                ),
              ),
            ),
          if (extra > 0)
            Positioned(
              left: step * shown.length,
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.tokens.surfaceHigh,
                  border: Border.all(color: ringColor, width: 1.5),
                ),
                child: Text(
                  '+$extra',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: size * 0.38,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Room rows
// -----------------------------------------------------------------------------

String _shortAgo(DateTime time, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  return '${(diff.inDays / 7).floor()}w';
}

class _RoomRow extends StatelessWidget {
  const _RoomRow({
    required this.room,
    required this.preview,
    required this.extras,
    required this.isListening,
    required this.onTap,
  });

  final Room room;
  final RoomPreview? preview;
  final RoomExtras? extras;
  final bool isListening;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final unread = preview?.unreadCount ?? 0;
    final members = extras?.members ?? const <(String, String)>[];
    final memberLine = isListening
        ? 'You\'re listening here'
        : members.length <= 1
        ? null
        : '${members.length} members';

    return Semantics(
      label: 'Room ${room.displayCode}',
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Row(
            children: [
              _RoomCover(extras: extras),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            room.displayCode,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        Text(
                          _shortAgo(room.lastActivityAt),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: unread > 0 ? tokens.accent : null,
                            fontWeight: unread > 0 ? FontWeight.w600 : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            preview?.lastMessage ?? 'No messages yet',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: unread > 0
                                  ? theme.colorScheme.onSurface
                                  : null,
                              fontWeight: unread > 0 ? FontWeight.w500 : null,
                            ),
                          ),
                        ),
                        if (unread > 0)
                          Container(
                            margin: const EdgeInsets.only(left: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            constraints: const BoxConstraints(minWidth: 20),
                            decoration: BoxDecoration(
                              color: tokens.accent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: theme.colorScheme.onPrimary,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (memberLine != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _AvatarStack(members: members, size: 20),
                          if (members.isNotEmpty) const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              memberLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isListening ? tokens.accent : null,
                                fontWeight: isListening
                                    ? FontWeight.w600
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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

/// The room's song artwork, or a quiet tile when nothing is playing.
class _RoomCover extends StatelessWidget {
  const _RoomCover({required this.extras});

  final RoomExtras? extras;

  @override
  Widget build(BuildContext context) {
    const size = 52.0;
    final tokens = context.tokens;
    final videoId = extras?.videoId;
    if (videoId != null) {
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Transform.scale(
                scale: 1.34,
                child: Image.network(
                  artworkUrl(videoId),
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      ColoredBox(color: tokens.surfaceHigh),
                ),
              ),
            ),
            if (extras!.isPlaying)
              Positioned(
                right: 4,
                bottom: 4,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const EqualizerBars(size: 9),
                ),
              ),
          ],
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: tokens.surfaceHigh,
      ),
      child: Icon(
        Icons.music_note_outlined,
        size: 22,
        color: tokens.textSecondary,
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Action bar, loading, empty
// -----------------------------------------------------------------------------

/// Bottom bar with the two ways into a room.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.creating,
    required this.onJoin,
    required this.onCreate,
  });

  final bool creating;
  final VoidCallback onJoin;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: tokens.outline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onJoin,
                  child: const Text('Join with code'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: creating ? null : onCreate,
                  child: creating
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: theme.colorScheme.onSurface,
                          ),
                        )
                      : const Text('New room'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Placeholder rows while rooms load.
class _SkeletonList extends StatefulWidget {
  const _SkeletonList();

  @override
  State<_SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<_SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.onSurface;
    Widget bar(double w, double h, double r) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(r),
      ),
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Opacity(
        opacity: 0.05 + 0.04 * _c.value,
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          children: [
            bar(220, 30, 8),
            const SizedBox(height: 40),
            for (var i = 0; i < 4; i++) ...[
              Row(
                children: [
                  bar(52, 52, 12),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bar(110, 14, 6),
                        const SizedBox(height: 8),
                        bar(double.infinity, 12, 6),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),
            ],
          ],
        ),
      ),
    );
  }
}

class _NoRooms extends StatelessWidget {
  const _NoRooms({required this.greeting, required this.name});

  final String greeting;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasName = name != null && name!.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        Text(
          hasName ? '$greeting, $name' : greeting,
          style: theme.textTheme.displaySmall,
        ),
        const SizedBox(height: 48),
        Text('Nothing playing yet', style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Text(
            'Rooms you start or join show up here. Up to eight friends can listen and chat in one.',
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}
