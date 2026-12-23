import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/services.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_sheet.dart';
import '../../data/music_service.dart';
import 'room_controller.dart';
import 'search_sheet.dart';

/// Opens the queue sized to the space below the mini player.
Future<void> showQueueSheet(
  BuildContext context,
  String roomId,
  RoomController controller,
) {
  return showAppSheet<void>(
    context: context,
    tall: true,
    builder: (_) => QueueSheet(roomId: roomId, controller: controller),
  );
}

/// The room's music: what is playing, Up next (play, remove, clear), and add more
/// (MUS-7 to MUS-9).
class QueueSheet extends ConsumerWidget {
  const QueueSheet({super.key, required this.roomId, required this.controller});

  final String roomId;
  final RoomController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = ref.watch(playerHostProvider);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([controller, host]),
      builder: (context, _) {
        final listeningHere = host.listeningRoomId == roomId;
        final currentId = listeningHere ? host.playback?.queueItemId : null;
        final videoId = listeningHere ? host.playback?.videoId : null;
        final items = controller.queue;
        final current = items.where((q) => q.id == currentId).firstOrNull;
        final upNext = currentId == null
            ? items
            : items
                  .where(
                    (q) =>
                        q.id != currentId &&
                        q.position > (current?.position ?? -1),
                  )
                  .toList();
        final title = listeningHere && host.controller.metadata.title.isNotEmpty
            ? host.controller.metadata.title
            : current?.title;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Music', style: theme.textTheme.headlineSmall),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (value) => _clear(context, ref, value),
                    itemBuilder: (_) => [
                      if (videoId != null)
                        const PopupMenuItem(
                          value: 'song',
                          child: ListTile(
                            leading: Icon(Icons.stop_circle_outlined),
                            title: Text('Stop song for everyone'),
                          ),
                        ),
                      if (upNext.isNotEmpty)
                        const PopupMenuItem(
                          value: 'queue',
                          child: ListTile(
                            leading: Icon(Icons.playlist_remove_rounded),
                            title: Text('Clear Up next'),
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'all',
                        child: ListTile(
                          leading: Icon(Icons.delete_sweep_outlined),
                          title: Text('Clear all music'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  12,
                  0,
                  12,
                  MediaQuery.paddingOf(context).bottom + 16,
                ),
                children: [
                  _SectionLabel('Now playing'),
                  if (videoId != null)
                    _NowPlayingCard(
                      videoId: videoId,
                      title: title ?? 'Loading song...',
                      subtitle: host.controller.metadata.author,
                      playing: host.playback?.isPlaying ?? false,
                      onToggle: host.togglePlay,
                      onStop: () => _clear(context, ref, 'song'),
                    )
                  else
                    _EmptyNowPlaying(
                      listeningHere: listeningHere,
                      onSearch: () => _openSearch(context),
                    ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(child: _SectionLabel('Up next')),
                      if (upNext.isNotEmpty)
                        TextButton(
                          onPressed: () => _clear(context, ref, 'queue'),
                          child: const Text('Clear'),
                        ),
                    ],
                  ),
                  if (upNext.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                      child: Text(
                        'Nothing queued. Add songs and they play one after another.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  for (var i = 0; i < upNext.length; i++)
                    Dismissible(
                      key: ValueKey(upNext[i].id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(
                          color: context.tokens.errorColor.withValues(
                            alpha: 0.16,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.delete_outline_rounded,
                          color: context.tokens.errorColor,
                        ),
                      ),
                      onDismissed: (_) => _remove(context, upNext[i]),
                      child: _QueueRow(
                        index: i + 1,
                        item: upNext[i],
                        onPlay: () => _playNow(ref, upNext[i]),
                        onRemove: () => _remove(context, upNext[i]),
                      ),
                    ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _openSearch(context),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add songs'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  void _openSearch(BuildContext context) {
    final navigator = Navigator.of(context);
    final outer = navigator.context;
    navigator.pop();
    showSearchSheet(outer, roomId);
  }

  Future<void> _playNow(WidgetRef ref, QueueItem item) async {
    HapticFeedback.mediumImpact();
    final host = ref.read(playerHostProvider);
    if (host.listeningRoomId != roomId) {
      await startListeningHere(host, roomId);
    }
    await host.playSong(videoId: item.videoId, queueItemId: item.id);
  }

  Future<void> _remove(BuildContext context, QueueItem item) async {
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await controller.removeFromQueue(item.id);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not remove that song. Try again.')),
      );
    }
  }

  Future<void> _clear(BuildContext context, WidgetRef ref, String what) async {
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    final host = ref.read(playerHostProvider);
    try {
      switch (what) {
        case 'song':
          if (host.listeningRoomId == roomId) {
            await host.clearSong();
          } else {
            await controller.clearMusic();
          }
        case 'queue':
          final current = host.listeningRoomId == roomId
              ? host.playback?.queueItemId
              : null;
          for (final q
              in controller.queue.where((q) => q.id != current).toList()) {
            await controller.removeFromQueue(q.id);
          }
        case 'all':
          if (host.listeningRoomId == roomId) {
            await host.clearSong(clearQueue: true);
            await controller.loadQueue();
          } else {
            await controller.clearMusic(clearQueue: true);
          }
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't clear the music. Try again.")),
      );
    }
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}

class _NowPlayingCard extends StatelessWidget {
  const _NowPlayingCard({
    required this.videoId,
    required this.title,
    required this.subtitle,
    required this.playing,
    required this.onToggle,
    required this.onStop,
  });

  final String videoId;
  final String title;
  final String subtitle;
  final bool playing;
  final VoidCallback onToggle;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [AppColors.navy.withValues(alpha: 0.35), tokens.surfaceHigh],
        ),
        border: Border.all(color: tokens.outline),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              'https://i.ytimg.com/vi/$videoId/mqdefault.jpg',
              width: 88,
              height: 56,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  Container(width: 88, height: 56, color: tokens.surfaceHigh),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: playing ? 'Pause' : 'Play',
            icon: Icon(
              playing
                  ? Icons.pause_circle_filled_rounded
                  : Icons.play_circle_fill_rounded,
              size: 40,
            ),
            color: Colors.white,
            onPressed: onToggle,
          ),
          IconButton(
            tooltip: 'Stop song for everyone',
            icon: Icon(Icons.close_rounded, color: tokens.textSecondary),
            onPressed: onStop,
          ),
        ],
      ),
    );
  }
}

class _EmptyNowPlaying extends StatelessWidget {
  const _EmptyNowPlaying({required this.listeningHere, required this.onSearch});

  final bool listeningHere;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onSearch,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: tokens.surfaceHigh,
          border: Border.all(color: tokens.outline),
        ),
        child: Row(
          children: [
            Icon(Icons.music_off_rounded, color: tokens.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                listeningHere
                    ? 'Nothing playing. Search for a song.'
                    : 'Join the music to see what is playing.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: tokens.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.index,
    required this.item,
    required this.onPlay,
    required this.onRemove,
  });

  final int index;
  final QueueItem item;
  final VoidCallback onPlay;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onPlay,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                '$index',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium,
              ),
            ),
            const SizedBox(width: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 64,
                height: 44,
                child: item.thumbnail == null
                    ? ColoredBox(
                        color: tokens.surfaceHigh,
                        child: const Icon(Icons.music_note_rounded),
                      )
                    : Image.network(item.thumbnail!, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontSize: 15,
                  height: 1.25,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Remove from Up next',
              icon: Icon(
                Icons.remove_circle_outline_rounded,
                color: tokens.textSecondary,
              ),
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}
