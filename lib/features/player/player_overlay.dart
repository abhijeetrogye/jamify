import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../app/router.dart';
import '../../app/services.dart';
import '../calls/call_controller.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/aurora.dart';
import '../../app/widgets/equalizer.dart';
import '../../data/music_service.dart';
import '../rooms/search_sheet.dart';
import 'artwork_color.dart';
import 'player_host.dart';
import 'video_meta.dart';

/// Height of the docked mini player and the gap around it (below the app bar).
const double kMiniPlayerHeight = 64;
const double kMiniPlayerGap = 8;

/// Space a screen must keep free under its app bar while the mini player is docked.
double miniPlayerInset(PlayerHost? host) =>
    host != null && host.isListening && !host.expanded
    ? kMiniPlayerHeight + kMiniPlayerGap * 2
    : 0;

/// `insetPadding` for dialogs: the player layer is drawn above dialogs, so keep them below the mini bar.
EdgeInsets dialogInsets() =>
    EdgeInsets.fromLTRB(32, 24 + miniPlayerInset(activePlayerHost), 32, 24);

/// Drop at the top of a screen body (below the app bar) so content starts under the mini player.
class MiniPlayerSpacer extends StatelessWidget {
  const MiniPlayerSpacer({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: playerOverlayActive,
      builder: (context, _, _) {
        final host = activePlayerHost;
        if (host == null) return const SizedBox.shrink();
        return ListenableBuilder(
          listenable: host,
          builder: (context, _) => AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            height: miniPlayerInset(host),
          ),
        );
      },
    );
  }
}

/// One video surface for the whole app (architecture 8): a mini player docked under the app
/// bar, or the full now-playing screen. The video widget keeps its place in the tree, so
/// switching modes does not reload it.
class PlayerOverlay extends ConsumerWidget {
  const PlayerOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<bool>(
      valueListenable: playerOverlayActive,
      builder: (context, active, _) {
        if (!active) return const SizedBox.shrink();
        final host = ref.read(playerHostProvider);
        final calls = ref.read(callControllerProvider);
        return ListenableBuilder(
          listenable: Listenable.merge([host, calls]),
          builder: (context, _) {
            if (!host.isListening) return const SizedBox.shrink();
            if (calls.phase != CallPhase.idle) return const SizedBox.shrink();
            return _PlayerLayer(host: host);
          },
        );
      },
    );
  }
}

class _PlayerLayer extends ConsumerStatefulWidget {
  const _PlayerLayer({required this.host});

  final PlayerHost host;

  @override
  ConsumerState<_PlayerLayer> createState() => _PlayerLayerState();
}

class _PlayerLayerState extends ConsumerState<_PlayerLayer>
    with WidgetsBindingObserver {
  static const _side = 10.0;
  static const _miniVideoW = 76.0;
  static const _miniVideoH = 44.0;
  static const _headerH = 56.0;
  static const _artPad = 24.0;

  Timer? _tick;
  double _positionS = 0;
  double? _dragS;

  String? _artFor;
  Color _art = AppColors.navy;

  PlayerHost get host => widget.host;

  // The router answers Back before plain binding observers, so the layer also registers a
  // priority child dispatcher; otherwise Back pops the page hidden under the full player.
  BackButtonDispatcher? _rootBack;
  ChildBackButtonDispatcher? _back;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rootBack = ref.read(goRouterProvider).backButtonDispatcher;
    _back = ChildBackButtonDispatcher(_rootBack!)
      ..addCallback(didPopRoute)
      ..takePriority();
    _tick = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _updatePosition(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final back = _back;
    if (back != null) {
      back.removeCallback(didPopRoute);
      _rootBack?.forget(back);
    }
    _tick?.cancel();
    super.dispose();
  }

  /// Back closes the menu, then the full player, before any page is popped.
  @override
  Future<bool> didPopRoute() async {
    if (_menuOpen) {
      setState(() => _menuOpen = false);
      return true;
    }
    if (host.expanded) {
      host.setExpanded(false);
      return true;
    }
    return false;
  }

  /// The room's position comes from the playback row (what everyone hears); when this phone
  /// is paused on its own, from the local player.
  Future<void> _updatePosition() async {
    if (!mounted || _dragS != null) return;
    final p = host.playback;
    double next;
    if (p != null &&
        p.videoId != null &&
        host.following &&
        !host.voiceHeld &&
        !host.waitingForPlay) {
      next = p.targetMs(host.clock.serverNowMs) / 1000;
    } else {
      if (!host.expanded) return;
      next = await host.controller.currentTime;
    }
    if (mounted && (next - _positionS).abs() > 0.05) {
      setState(() => _positionS = next);
    }
  }

  void _loadArt(String? videoId) {
    if (videoId == null || videoId == _artFor) return;
    _artFor = videoId;
    artworkColor(videoId).then((color) {
      if (!mounted || _artFor != videoId || color == null) return;
      setState(() => _art = color);
    });
  }

  bool _menuOpen = false;

  void _setExpanded(bool value) {
    HapticFeedback.selectionClick();
    // Pages can claim Back priority later (for example a BackButtonListener); reclaim it.
    if (value) _back?.takePriority();
    if (!value) _menuOpen = false;
    host.setExpanded(value);
  }

  double get _durationS {
    final ms = host.playback?.durationMs;
    if (ms != null && ms > 0) return ms / 1000;
    final meta = host.controller.metadata.duration;
    return meta.inMilliseconds / 1000;
  }

  void _openSearch() {
    final roomId = host.listeningRoomId;
    final navContext = rootNavigatorKey.currentContext;
    if (roomId == null || navContext == null) return;
    host.setExpanded(false);
    showSearchSheet(navContext, roomId);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final topInset = media.padding.top;
    final expanded = host.expanded;
    final videoId = host.playback?.videoId;
    _loadArt(videoId);

    final miniTop = topInset + kToolbarHeight + kMiniPlayerGap;
    final artW = width - _artPad * 2;
    final artH = artW * 9 / 16;
    final videoRect = expanded
        ? Rect.fromLTWH(_artPad, topInset + _headerH + 20, artW, artH)
        : Rect.fromLTWH(
            _side + 10,
            miniTop + (kMiniPlayerHeight - _miniVideoH) / 2,
            _miniVideoW,
            _miniVideoH,
          );

    return Theme(
      // The player is always dark (style.md 6.6): white text on the artwork color.
      data: AppTheme.dark,
      child: Builder(
        builder: (context) => Material(
          type: MaterialType.transparency,
          child: StreamBuilder<YoutubePlayerValue>(
            stream: host.controller.stream,
            initialData: host.controller.value,
            builder: (context, _) => Stack(
              children: [
                if (expanded)
                  Positioned.fill(child: _background())
                else
                  Positioned(
                    left: _side,
                    right: _side,
                    top: miniTop,
                    height: kMiniPlayerHeight,
                    child: _miniBar(context),
                  ),

                // Video: one widget, same tree position in both modes.
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  left: videoRect.left,
                  top: videoRect.top,
                  width: videoRect.width,
                  height: videoRect.height,
                  child: _video(expanded, videoId),
                ),

                if (expanded)
                  Positioned.fill(child: _expanded(context, topInset, artH))
                else
                  Positioned(
                    left: _side + 10 + _miniVideoW + 12,
                    right: _side + 4,
                    top: miniTop,
                    height: kMiniPlayerHeight,
                    child: _miniControls(context),
                  ),

                // Drawn in this overlay (above the navigator). A Navigator sheet
                // would open under the player and look broken when minimized.
                if (expanded && _menuOpen) ..._playerMenu(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _video(bool expanded, String? videoId) {
    final radius = BorderRadius.circular(expanded ? 16 : 8);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: expanded
            ? const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 40,
                  offset: Offset(0, 18),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black),
            // Slight zoom crops YouTube's title strip and logo at the edges.
            Transform.scale(
              scale: expanded ? 1.0 : 1.18,
              child: YoutubePlayer(
                controller: host.controller,
                aspectRatio: 16 / 9,
                backgroundColor: Colors.black,
              ),
            ),
            if (videoId == null)
              ColoredBox(
                color: AppColors.nightHigh,
                child: Icon(
                  Icons.music_note_rounded,
                  color: Colors.white.withValues(alpha: 0.5),
                  size: expanded ? 64 : 22,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Mini player
  // ---------------------------------------------------------------------------

  Widget _miniBar(BuildContext context) {
    final durationS = _durationS;
    final progress = durationS > 0
        ? (_positionS / durationS).clamp(0.0, 1.0)
        : 0.0;
    final tint = Color.lerp(_art, AppColors.night, 0.35)!;
    return GestureDetector(
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) > 250) _setExpanded(true);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              color: Color(0x59000000),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            children: [
              Positioned.fill(child: InkWell(onTap: () => _setExpanded(true))),
              Positioned(
                left: 10,
                right: 10,
                bottom: 0,
                height: 2,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(1),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 2,
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniControls(BuildContext context) {
    final theme = Theme.of(context);
    final playing = host.playingHere;
    final hasSong = host.playback?.videoId != null;
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _setExpanded(true),
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) > 250) _setExpanded(true);
            },
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _titleOf(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 14,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    if (playing && host.following && !host.voiceHeld) ...[
                      const EqualizerBars(size: 11),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        _statusLine(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (hasSong)
          IconButton(
            tooltip: playing ? 'Pause' : 'Play',
            iconSize: 34,
            color: Colors.white,
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              transitionBuilder: (child, a) =>
                  ScaleTransition(scale: a, child: child),
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                key: ValueKey(playing),
              ),
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              host.needsTap ? host.acknowledgeTap() : host.togglePlay();
            },
          )
        else
          IconButton(
            tooltip: 'Search music',
            color: Colors.white,
            icon: const Icon(Icons.search_rounded),
            onPressed: _openSearch,
          ),
        IconButton(
          tooltip: 'Stop listening on this phone',
          iconSize: 22,
          color: Colors.white.withValues(alpha: 0.8),
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            HapticFeedback.lightImpact();
            stopListeningByChoice(host);
          },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Full player (Spotify-style now playing on the app's own palette)
  // ---------------------------------------------------------------------------

  /// Living artwork glow: slow color fields from the song's artwork over the midnight canvas.
  Widget _background() {
    return Aurora(colors: auroraColorsFor(_art), intensity: 0.95);
  }

  Widget _expanded(BuildContext context, double topInset, double artH) {
    final theme = Theme.of(context);
    final durationS = _durationS;
    final shown = (_dragS ?? _positionS)
        .clamp(0, durationS > 0 ? durationS : 0)
        .toDouble();
    final playing = host.playingHere;
    final hasSong = host.playback?.videoId != null;
    final upNext = host.upNext;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Column(
      children: [
        // Header: collapse, where it plays from, and more.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) > 250) _setExpanded(false);
          },
          child: SizedBox(
            height: topInset + _headerH,
            child: Padding(
              padding: EdgeInsets.only(top: topInset, left: 4, right: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Minimize player',
                    iconSize: 32,
                    color: Colors.white,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    onPressed: () => _setExpanded(false),
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'PLAYING IN ROOM',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontSize: 10.5,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          host.roomLabel ?? 'Your room',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: Colors.white,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'More',
                    color: Colors.white,
                    icon: const Icon(Icons.more_vert_rounded),
                    onPressed: () => setState(() => _menuOpen = true),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: 20 + artH + 20),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(_artPad, 0, _artPad, bottom + 24),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _titleOf(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _authorOf().isNotEmpty ? _authorOf() : _statusLine(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: _SyncPill(label: _syncLabel(playing)),
                  ),
                ],
              ),
              if (host.notice != null) ...[
                const SizedBox(height: 10),
                Text(
                  host.notice!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white70,
                  ),
                ),
              ],
              if (host.needsTap) ...[
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.night,
                  ),
                  onPressed: host.acknowledgeTap,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Tap to join the music'),
                ),
              ],
              if (host.unavailableForMe) ...[
                const SizedBox(height: 12),
                Text(
                  "This song isn't available for you. Others can still hear it.",
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white70,
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: host.skipForMe,
                    child: const Text('Skip for me'),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  activeTrackColor: Colors.white,
                  inactiveTrackColor: Colors.white.withValues(alpha: 0.22),
                  thumbColor: Colors.white,
                  thumbShape: RoundSliderThumbShape(
                    enabledThumbRadius: _dragS != null ? 8 : 6,
                  ),
                  overlayShape: SliderComponentShape.noOverlay,
                  trackShape: const _FullWidthTrack(),
                ),
                child: Slider(
                  value: durationS > 0 ? shown : 0,
                  max: durationS > 0 ? durationS : 1,
                  onChangeStart: (v) => setState(() => _dragS = v),
                  onChanged: durationS > 0
                      ? (v) => setState(() => _dragS = v)
                      : null,
                  onChangeEnd: durationS > 0
                      ? (v) {
                          setState(() {
                            _positionS = v;
                            _dragS = null;
                          });
                          host.seekTo((v * 1000).round());
                        }
                      : null,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_clock(shown), style: _timeStyle(theme)),
                  Text(
                    durationS > 0 ? '-${_clock(durationS - shown)}' : '--:--',
                    style: _timeStyle(theme),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: host.following
                        ? 'Listening along'
                        : 'Not listening along',
                    iconSize: 26,
                    color: host.following ? AppColors.white : Colors.white54,
                    icon: Icon(
                      host.following
                          ? Icons.sync_rounded
                          : Icons.sync_disabled_rounded,
                    ),
                    onPressed: () => host.setFollowing(!host.following),
                  ),
                  IconButton(
                    tooltip: 'Back 10 seconds',
                    iconSize: 34,
                    color: Colors.white,
                    icon: const Icon(Icons.replay_10_rounded),
                    onPressed: hasSong
                        ? () => host.seekTo(
                            ((shown - 10) * 1000).round().clamp(0, 1 << 31),
                          )
                        : null,
                  ),
                  _PlayButton(
                    playing: playing,
                    enabled: hasSong,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      host.needsTap ? host.acknowledgeTap() : host.togglePlay();
                    },
                  ),
                  IconButton(
                    tooltip: 'Next song',
                    iconSize: 40,
                    color: Colors.white,
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: hasSong ? host.skipNext : null,
                  ),
                  IconButton(
                    tooltip: 'Forward 10 seconds',
                    iconSize: 34,
                    color: Colors.white,
                    icon: const Icon(Icons.forward_10_rounded),
                    onPressed: hasSong
                        ? () => host.seekTo(((shown + 10) * 1000).round())
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _TogetherCard(host: host),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Up next',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: _openSearch,
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('Add songs'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (upNext.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    'Nothing queued. Added songs play one after another for everyone.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                )
              else
                for (final item in upNext.take(20))
                  _UpNextRow(
                    item: item,
                    onPlay: () => host.playSong(
                      videoId: item.videoId,
                      queueItemId: item.id,
                    ),
                    onRemove: () => host.removeFromQueue(item.id),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  /// Bottom sheet inside the player overlay so it stays on top of the full player.
  List<Widget> _playerMenu(BuildContext context) {
    final hasSong = host.playback?.videoId != null;
    final hasQueue = host.queue.isNotEmpty || hasSong;
    final bottom = MediaQuery.paddingOf(context).bottom;

    Widget row(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool danger = false,
    }) {
      final color = danger ? context.tokens.errorColor : Colors.white;
      return ListTile(
        leading: Icon(icon, color: color),
        title: Text(label, style: TextStyle(color: color)),
        onTap: () {
          setState(() => _menuOpen = false);
          onTap();
        },
      );
    }

    return [
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _menuOpen = false),
          child: const ColoredBox(color: Color(0x99000000)),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Material(
          color: AppColors.nightHigh,
          elevation: 16,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                row(Icons.search_rounded, 'Add songs', _openSearch),
                if (hasSong)
                  row(
                    Icons.stop_circle_outlined,
                    'Stop song for everyone',
                    () => host.clearSong(),
                  ),
                if (hasQueue)
                  row(
                    Icons.delete_sweep_outlined,
                    'Clear all music',
                    () => host.clearSong(clearQueue: true),
                    danger: true,
                  ),
                row(
                  Icons.headset_off_rounded,
                  'Stop listening on this phone',
                  host.stopListening,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    ];
  }

  TextStyle? _timeStyle(ThemeData theme) => theme.textTheme.bodySmall?.copyWith(
    color: Colors.white.withValues(alpha: 0.7),
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  String _clock(double seconds) {
    final s = seconds.isNaN || seconds < 0 ? 0 : seconds.floor();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  // YouTube reports metadata only once a video plays; oEmbed fills in while paused or loading.
  VideoMeta? _meta;
  String? _metaFor;

  void _loadMeta(String? videoId) {
    if (videoId == null || videoId == _metaFor) return;
    _metaFor = videoId;
    _meta = null;
    videoMeta(videoId).then((meta) {
      if (mounted && _metaFor == videoId && meta != null) {
        setState(() => _meta = meta);
      }
    });
  }

  String _titleOf() {
    final videoId = host.playback?.videoId;
    if (videoId == null) return 'Nothing playing';
    _loadMeta(videoId);
    final title = host.controller.metadata.title;
    if (title.isNotEmpty) return title;
    return _meta?.title ?? 'Loading song...';
  }

  String _authorOf() {
    if (host.playback?.videoId == null) return '';
    final author = host.controller.metadata.author;
    return author.isNotEmpty ? author : (_meta?.author ?? '');
  }

  String _statusLine() {
    if (host.playback?.videoId == null) return 'Search for a song to play';
    if (host.voiceHeld) return 'Paused for a voice note';
    if (!host.following) return 'Paused for you';
    if (host.waitingForPlay) return 'Press play to start';
    if (host.needsTap) return 'Tap play to join the music';
    final author = _authorOf();
    final who = host.othersListening ? 'Listening together' : 'Listening alone';
    return author.isEmpty ? who : '$author  ·  $who';
  }

  String _syncLabel(bool playing) {
    if (host.playback?.videoId == null) return 'Idle';
    if (host.voiceHeld) return 'Voice note';
    if (!host.following) return 'Paused for you';
    if (host.controller.value.playerState == PlayerState.buffering) {
      return 'Syncing';
    }
    return playing ? 'In sync' : 'Paused';
  }
}

/// Slider track that runs edge to edge (no side padding for the thumb).
class _FullWidthTrack extends RoundedRectSliderTrackShape {
  const _FullWidthTrack();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final height = sliderTheme.trackHeight ?? 4;
    final top = offset.dy + (parentBox.size.height - height) / 2;
    return Rect.fromLTWH(offset.dx, top, parentBox.size.width, height);
  }
}

class _TogetherCard extends StatelessWidget {
  const _TogetherCard({required this.host});

  final PlayerHost host;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.12),
            ),
            child: Icon(
              host.othersListening
                  ? Icons.groups_rounded
                  : Icons.headphones_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  host.othersListening
                      ? 'Listening together'
                      : 'Listening alone',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  host.following
                      ? 'Play, pause, seek, and skip are shared with the room.'
                      : 'Paused for you. Tap sync to rejoin the room.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UpNextRow extends StatelessWidget {
  const _UpNextRow({
    required this.item,
    required this.onPlay,
    required this.onRemove,
  });

  final QueueItem item;
  final VoidCallback onPlay;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onPlay,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                item.thumbnail ?? artworkUrl(item.videoId),
                width: 60,
                height: 40,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    Container(width: 60, height: 40, color: Colors.white10),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: Colors.white),
              ),
            ),
            IconButton(
              tooltip: 'Remove from Up next',
              color: Colors.white60,
              icon: const Icon(Icons.remove_circle_outline_rounded),
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncPill extends StatelessWidget {
  const _SyncPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final good = label == 'In sync';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: good ? AppColors.successDark : AppColors.warningDark,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({
    required this.playing,
    required this.enabled,
    required this.onTap,
  });

  final bool playing;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: playing ? 'Pause' : 'Play',
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: enabled ? Colors.white : Colors.white24,
            boxShadow: const [
              BoxShadow(
                color: Color(0x55000000),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            transitionBuilder: (child, a) =>
                ScaleTransition(scale: a, child: child),
            child: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              key: ValueKey(playing),
              size: 42,
              color: AppColors.night,
            ),
          ),
        ),
      ),
    );
  }
}
