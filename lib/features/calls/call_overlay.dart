import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/services.dart';
import '../../app/theme/app_colors.dart';
import '../../app/widgets/app_sheet.dart';
import '../../data/call_service.dart';
import '../../domain/call_clock.dart';
import '../rooms/widgets/chat_widgets.dart';
import 'call_controller.dart';

/// Incoming ring, outgoing wait, and the in-call grid. Drawn above every route
/// so a call continues when the user leaves the room screen.
class CallOverlay extends ConsumerWidget {
  const CallOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calls = ref.watch(callControllerProvider);
    return ListenableBuilder(
      listenable: calls,
      builder: (context, _) {
        if (calls.phase == CallPhase.idle) return const SizedBox.shrink();
        return Positioned.fill(child: _CallSurface(calls: calls));
      },
    );
  }
}

class _CallSurface extends StatelessWidget {
  const _CallSurface({required this.calls});

  final CallController calls;

  @override
  Widget build(BuildContext context) {
    final current = calls.call;
    if (current == null) return const SizedBox.shrink();
    return Material(
      color: const Color(0xFF0B0B0A),
      child: SafeArea(
        child: switch (calls.phase) {
          CallPhase.incoming => _Incoming(calls: calls, live: current),
          CallPhase.outgoing => _Outgoing(calls: calls, live: current),
          CallPhase.inCall => _InCall(calls: calls, live: current),
          CallPhase.idle => const SizedBox.shrink(),
        },
      ),
    );
  }
}

class _Incoming extends StatelessWidget {
  const _Incoming({required this.calls, required this.live});

  final CallController calls;
  final LiveCall live;

  @override
  Widget build(BuildContext context) {
    final video = live.isVideo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 36),
      child: Column(
        children: [
          Text(
            video ? 'Incoming video call' : 'Incoming voice call',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: AppColors.chalkSoft),
          ),
          const SizedBox(height: 28),
          MemberAvatar(
            name: live.callerName,
            userId: live.startedBy,
            size: 112,
          ),
          const SizedBox(height: 20),
          Text(
            live.callerName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: AppColors.chalk, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            'Room ${live.roomCode}',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppColors.chalkSoft),
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _RoundAction(
                color: AppColors.errorDark,
                icon: Icons.call_end_rounded,
                label: 'Decline',
                onTap: () {
                  HapticFeedback.mediumImpact();
                  unawaited(calls.decline());
                },
              ),
              if (video)
                _RoundAction(
                  color: const Color(0xFF2E6B4A),
                  icon: Icons.phone_rounded,
                  label: 'Voice',
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    unawaited(_accept(context, video: false));
                  },
                ),
              _RoundAction(
                color: const Color(0xFF2FA360),
                icon: video ? Icons.videocam_rounded : Icons.call_rounded,
                label: 'Accept',
                onTap: () {
                  HapticFeedback.mediumImpact();
                  unawaited(_accept(context, video: video));
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _accept(BuildContext context, {required bool video}) async {
    final error = await calls.accept(video: video);
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }
}

class _Outgoing extends StatelessWidget {
  const _Outgoing({required this.calls, required this.live});

  final CallController calls;
  final LiveCall live;

  @override
  Widget build(BuildContext context) {
    final ringing = calls.roster.where(
      (p) => p.ringing && p.userId != calls.me,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 36, 24, 36),
      child: Column(
        children: [
          Text(
            live.isVideo ? 'Video call' : 'Voice call',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: AppColors.chalkSoft),
          ),
          const Spacer(),
          if (ringing.length == 1)
            MemberAvatar(
              name: ringing.first.name,
              userId: ringing.first.userId,
              size: 112,
            )
          else
            _FacePile(people: ringing.toList()),
          const SizedBox(height: 20),
          Text(
            ringing.isEmpty
                ? 'Calling…'
                : ringing.map((p) => p.name).join(', '),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: AppColors.chalk, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            'Ringing',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppColors.chalkSoft),
          ),
          if (calls.banner != null) ...[
            const SizedBox(height: 12),
            Text(
              calls.banner!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppColors.chalkSoft),
            ),
            if (!calls.inChannel && !calls.joining)
              TextButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  unawaited(calls.retryConnect());
                },
                child: const Text('Retry'),
              ),
          ],
          const Spacer(),
          _RoundAction(
            color: AppColors.errorDark,
            icon: Icons.call_end_rounded,
            label: 'Cancel',
            onTap: () {
              HapticFeedback.mediumImpact();
              unawaited(calls.hangUp());
            },
          ),
        ],
      ),
    );
  }
}

class _InCall extends StatelessWidget {
  const _InCall({required this.calls, required this.live});

  final CallController calls;
  final LiveCall live;

  @override
  Widget build(BuildContext context) {
    final others = [
      for (final person in calls.roster)
        if (person.inCall && person.userId != calls.me) person,
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Add people',
                color: AppColors.chalk,
                onPressed: () => _invite(context),
                icon: const Icon(Icons.person_add_alt_1_rounded),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      live.isVideo ? 'Video call' : 'Voice call',
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: AppColors.chalk),
                    ),
                    _Elapsed(since: live.answeredAt ?? live.createdAt),
                  ],
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
        ),
        if (calls.banner != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Column(
              children: [
                Text(
                  calls.banner!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.chalkSoft),
                ),
                if (!calls.inChannel && !calls.joining) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      unawaited(calls.retryConnect());
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ],
            ),
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
            child: _Stage(calls: calls, others: others),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _RoundAction(
                color: calls.micOn ? const Color(0xFF2A2A28) : AppColors.chalk,
                icon: calls.micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                iconColor: calls.micOn ? AppColors.chalk : AppColors.night,
                label: calls.micOn ? 'Mute' : 'Unmute',
                onTap: () {
                  HapticFeedback.selectionClick();
                  unawaited(calls.toggleMic());
                },
              ),
              _RoundAction(
                color: calls.cameraOn
                    ? const Color(0xFF2A2A28)
                    : AppColors.chalk,
                icon: calls.cameraOn
                    ? Icons.videocam_rounded
                    : Icons.videocam_off_rounded,
                iconColor: calls.cameraOn ? AppColors.chalk : AppColors.night,
                label: calls.cameraOn ? 'Camera' : 'Camera off',
                onTap: () {
                  HapticFeedback.selectionClick();
                  unawaited(calls.toggleCamera());
                },
              ),
              _RoundAction(
                color: calls.speakerOn
                    ? AppColors.chalk
                    : const Color(0xFF2A2A28),
                icon: calls.speakerOn
                    ? Icons.volume_up_rounded
                    : Icons.volume_down_rounded,
                iconColor: calls.speakerOn ? AppColors.night : AppColors.chalk,
                label: 'Speaker',
                onTap: () {
                  HapticFeedback.selectionClick();
                  unawaited(calls.toggleSpeaker());
                },
              ),
              if (calls.cameraOn)
                _RoundAction(
                  color: const Color(0xFF2A2A28),
                  icon: Icons.cameraswitch_rounded,
                  label: 'Flip',
                  onTap: () {
                    HapticFeedback.selectionClick();
                    unawaited(calls.switchCamera());
                  },
                ),
              _RoundAction(
                color: AppColors.errorDark,
                icon: Icons.call_end_rounded,
                label: 'Leave',
                onTap: () {
                  HapticFeedback.mediumImpact();
                  unawaited(calls.hangUp());
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _invite(BuildContext context) async {
    final people = await calls.candidates();
    if (!context.mounted) return;
    if (people.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Everyone in this room is already here.')),
      );
      return;
    }
    await showAppSheet<void>(
      context: context,
      builder: (sheet) => ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Text(
              'Add to the call',
              style: Theme.of(sheet).textTheme.titleMedium,
            ),
          ),
          for (final person in people)
            ListTile(
              leading: MemberAvatar(
                name: person.name,
                userId: person.userId,
                size: 40,
              ),
              title: Text(person.name),
              onTap: () async {
                Navigator.of(sheet).pop();
                final error = await calls.invite(person.userId);
                if (error != null && context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(error)));
                }
              },
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _Stage extends StatelessWidget {
  const _Stage({required this.calls, required this.others});

  final CallController calls;
  final List<CallRosterEntry> others;

  @override
  Widget build(BuildContext context) {
    final tiles = <Widget>[
      for (final person in others) _PeerTile(calls: calls, person: person),
      _LocalTile(calls: calls),
    ];
    if (tiles.length == 1) return tiles.first;
    final columns = tiles.length <= 4 ? 2 : 3;
    return GridView.count(
      crossAxisCount: columns,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 0.72,
      children: tiles,
    );
  }
}

class _LocalTile extends StatelessWidget {
  const _LocalTile({required this.calls});

  final CallController calls;

  @override
  Widget build(BuildContext context) {
    final engine = calls.engine;
    final me = calls.me ?? '';
    final name = 'You';
    final showVideo = calls.cameraOn && engine != null;
    return _TileChrome(
      name: name,
      muted: !calls.micOn,
      speaking: false,
      child: showVideo
          ? AgoraVideoView(
              controller: VideoViewController(
                rtcEngine: engine,
                canvas: const VideoCanvas(uid: 0),
                useAndroidSurfaceView: true,
              ),
            )
          : MemberAvatar(name: name, userId: me, size: 72),
    );
  }
}

class _PeerTile extends StatelessWidget {
  const _PeerTile({required this.calls, required this.person});

  final CallController calls;
  final CallRosterEntry person;

  @override
  Widget build(BuildContext context) {
    final engine = calls.engine;
    final live = calls.call;
    final showVideo =
        person.cameraOn &&
        calls.remoteVideo.contains(person.uid) &&
        engine != null &&
        live != null;
    return _TileChrome(
      name: person.name,
      muted: !person.micOn,
      speaking: calls.speaking.contains(person.uid),
      child: showVideo
          ? AgoraVideoView(
              controller: VideoViewController.remote(
                rtcEngine: engine,
                canvas: VideoCanvas(uid: person.uid),
                connection: RtcConnection(channelId: live.id),
                useAndroidSurfaceView: true,
              ),
            )
          : MemberAvatar(name: person.name, userId: person.userId, size: 72),
    );
  }
}

class _TileChrome extends StatelessWidget {
  const _TileChrome({
    required this.name,
    required this.muted,
    required this.speaking,
    required this.child,
  });

  final String name;
  final bool muted;
  final bool speaking;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A18),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: speaking ? const Color(0xFF2FA360) : const Color(0x22FFFFFF),
          width: speaking ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(child: child),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: AppColors.chalk),
                    ),
                  ),
                  if (muted)
                    const Icon(
                      Icons.mic_off_rounded,
                      size: 16,
                      color: AppColors.chalkSoft,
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

class _Elapsed extends StatefulWidget {
  const _Elapsed({required this.since});

  final DateTime since;

  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clock = formatCallClock(DateTime.now().difference(widget.since));
    return Text(
      clock,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: AppColors.chalkSoft),
    );
  }
}

class _FacePile extends StatelessWidget {
  const _FacePile({required this.people});

  final List<CallRosterEntry> people;

  @override
  Widget build(BuildContext context) {
    final shown = people.take(4).toList();
    return SizedBox(
      height: 72,
      width: 36.0 + shown.length * 44,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * 44,
              child: MemberAvatar(
                name: shown[i].name,
                userId: shown[i].userId,
                size: 72,
              ),
            ),
        ],
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor = AppColors.white,
  });

  final Color color;
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: color,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 64,
              height: 64,
              child: Icon(icon, color: iconColor, size: 28),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: AppColors.chalkSoft),
        ),
      ],
    );
  }
}
