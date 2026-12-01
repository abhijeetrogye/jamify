import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/services.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_sheet.dart';
import '../../data/music_service.dart';
import '../../domain/youtube_link.dart';
import 'widgets/chat_widgets.dart';

/// Opens music search sized to the space below the mini player.
Future<void> showSearchSheet(BuildContext context, String roomId) {
  return showAppSheet<void>(
    context: context,
    tall: true,
    builder: (_) => SearchSheet(roomId: roomId),
  );
}

/// Search YouTube (MUS-1 to MUS-6) or paste a link. Play now or add to the queue.
class SearchSheet extends ConsumerStatefulWidget {
  const SearchSheet({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends ConsumerState<SearchSheet> {
  final _query = TextEditingController();
  bool _busy = false;
  String? _error;
  List<Song> _songs = const [];
  final Set<String> _added = {};

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  static const _messages = {
    'daily_cap':
        "You've used today's searches. Paste a link or try again tomorrow.",
    'quota_exhausted':
        'Search is resting for today. Paste a YouTube link instead.',
    'not_playable': "This song isn't available for you.",
    'invalid_video': "That link doesn't look like a YouTube video.",
    'query_too_short': 'Type at least two letters.',
    'search_failed': 'Search failed. Try again.',
  };

  Future<void> _submit() async {
    final text = _query.text.trim();
    if (text.isEmpty) return;
    final music = ref.read(musicServiceProvider);
    FocusScope.of(context).unfocus();

    setState(() {
      _busy = true;
      _error = null;
      _songs = const [];
    });

    final link = parseYoutubeLink(text);
    final outcome = link != null
        ? await music.lookupVideo(link.videoId)
        : isPlaylistLink(text)
        ? const SearchOutcome(error: 'playlist_unsupported')
        : await music.search(text);

    if (!mounted) return;
    setState(() {
      _busy = false;
      _songs = outcome.songs;
      _error = outcome.error == null
          ? (outcome.songs.isEmpty ? 'No songs found.' : null)
          : outcome.error == 'playlist_unsupported'
          ? 'Playlists are not supported yet. Paste a single video link.'
          : (_messages[outcome.error] ?? 'Search failed. Try again.');
    });
  }

  Future<void> _enqueue(Song song) async {
    HapticFeedback.lightImpact();
    setState(() => _added.add(song.videoId));
    try {
      await ref.read(musicServiceProvider).enqueue(widget.roomId, song);
    } catch (_) {
      if (mounted) setState(() => _added.remove(song.videoId));
      _toast('Could not add that song. Try again.');
    }
  }

  Future<void> _playNow(Song song) async {
    HapticFeedback.mediumImpact();
    final host = ref.read(playerHostProvider);
    final navigator = Navigator.of(context);
    try {
      if (host.listeningRoomId != widget.roomId) {
        await startListeningHere(host, widget.roomId);
      }
      navigator.pop();
      await host.playSong(videoId: song.videoId, durationMs: song.durationMs);
    } catch (_) {
      _toast('Could not start that song. Try again.');
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text('Add music', style: theme.textTheme.headlineSmall),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: Text(
              'Everyone in the room hears what you play.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _query,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _submit(),
              style: theme.textTheme.bodyLarge,
              decoration: InputDecoration(
                hintText: 'Songs, artists, or a YouTube link',
                prefixIcon: const Icon(Icons.search_rounded),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide(color: tokens.outline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide(color: tokens.accent, width: 1.5),
                ),
                suffixIcon: Padding(
                  padding: const EdgeInsets.all(6),
                  child: IconButton.filled(
                    tooltip: 'Search',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                    onPressed: _busy ? null : _submit,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 2,
            child: _busy ? const LinearProgressIndicator(minHeight: 2) : null,
          ),
          Expanded(
            child: _songs.isEmpty
                ? _SearchEmpty(error: _error, busy: _busy)
                : ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      8,
                      4,
                      8,
                      MediaQuery.paddingOf(context).bottom + 16,
                    ),
                    itemCount: _songs.length,
                    itemBuilder: (context, index) {
                      final song = _songs[index];
                      final host = ref.read(playerHostProvider);
                      final alreadyPlaying =
                          host.listeningRoomId == widget.roomId &&
                          host.playback?.videoId != null;
                      final added = _added.contains(song.videoId);
                      return _SongRow(
                        song: song,
                        added: added,
                        // Row tap adds to Up next while a song is playing (ux.md 3.5).
                        onTap: alreadyPlaying
                            ? (added ? null : () => _enqueue(song))
                            : () => _playNow(song),
                        onPlay: () => _playNow(song),
                        onAdd: () => _enqueue(song),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SearchEmpty extends StatelessWidget {
  const _SearchEmpty({required this.error, required this.busy});

  final String? error;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    if (busy) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 0, 40, 60),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.accent.withValues(alpha: 0.12),
              ),
              child: Icon(
                error == null
                    ? Icons.graphic_eq_rounded
                    : Icons.search_off_rounded,
                color: tokens.accent,
                size: 34,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              error ?? 'Find something to play together',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall,
            ),
            if (error == null) ...[
              const SizedBox(height: 6),
              Text(
                'Search by song or artist, or paste a YouTube link.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.song,
    required this.added,
    required this.onTap,
    required this.onPlay,
    required this.onAdd,
  });

  final Song song;
  final bool added;
  final VoidCallback? onTap;
  final VoidCallback onPlay;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final duration = song.durationMs > 0
        ? formatDuration(Duration(milliseconds: song.durationMs))
        : null;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 72,
                height: 54,
                child: song.thumbnail == null
                    ? ColoredBox(
                        color: tokens.surfaceHigh,
                        child: const Icon(Icons.music_note_rounded),
                      )
                    : Image.network(song.thumbnail!, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 15,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      song.channel,
                      ?duration,
                    ].where((s) => s.isNotEmpty).join('  ·  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: added ? 'Added to Up next' : 'Add to Up next',
              onPressed: added ? null : onAdd,
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  added
                      ? Icons.check_circle_rounded
                      : Icons.add_circle_outline_rounded,
                  key: ValueKey(added),
                  color: added ? tokens.success : tokens.textSecondary,
                  size: 26,
                ),
              ),
            ),
            Material(
              color: AppColors.navy,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onPlay,
                child: const SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
