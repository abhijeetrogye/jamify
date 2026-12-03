import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/calls/call_overlay.dart';
import '../features/player/player_overlay.dart';
import 'preferences.dart';
import 'router.dart';
import 'services.dart';
import 'theme/app_theme.dart';
import 'version_gate.dart';

/// Root widget. Theme follows Settings (system, light, or dark) and pauses
/// presence and heartbeats when backgrounded so push notifications still deliver.
class JamifyApp extends ConsumerStatefulWidget {
  const JamifyApp({super.key});

  @override
  ConsumerState<JamifyApp> createState() => _JamifyAppState();
}

class _JamifyAppState extends ConsumerState<JamifyApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => _onForeground(true),
      onPause: () => _onForeground(false),
      onHide: () => _onForeground(false),
      // Force-stop / process death: last chance to clear presence so pushes are not delayed.
      onDetach: () => _onForeground(false),
    );
  }

  void _onForeground(bool foreground) {
    activeRoomSessions?.setForeground(foreground);
    activePresence?.setForeground(foreground);
    activeAutoJoin?.setForeground(foreground);
    if (foreground) {
      activeOutbox?.kick();
      unawaited(_syncInbox());
      unawaited(_syncCalls());
    }
  }

  /// Local watches re-read rows a background push already saved, then anything
  /// that push missed is fetched on this connection.
  Future<void> _syncInbox() async {
    try {
      ref.read(appDatabaseProvider).refreshMessageWatchers();
      await ref.read(chatServiceProvider).catchUpMine();
    } catch (error) {
      // Signed out, or the database override is not mounted yet.
    }
  }

  Future<void> _syncCalls() async {
    try {
      await ref.read(callControllerProvider).refresh();
    } catch (_) {}
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Jamify',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(goRouterProvider),
      builder: (context, child) =>
          _Shell(child: child ?? const SizedBox.shrink()),
    );
  }
}

/// Screens plus the global player layer. The player gets its own [Overlay], because the
/// YouTube widget places its video through an OverlayPortal and the Navigator's overlay is
/// not an ancestor of this layer. Without it the player fails to build (gray boxes in release).
class _Shell extends StatefulWidget {
  const _Shell({required this.child});

  final Widget child;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  late final OverlayEntry _entry = OverlayEntry(
    builder: (context) => Stack(
      fit: StackFit.expand,
      children: [
        VersionGate(child: widget.child),
        const Positioned.fill(child: PlayerOverlay()),
        const CallOverlay(),
      ],
    ),
  );

  @override
  void didUpdateWidget(covariant _Shell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.child != widget.child) _entry.markNeedsBuild();
  }

  @override
  void dispose() {
    _entry.remove();
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Overlay(initialEntries: [_entry]);
  }
}
