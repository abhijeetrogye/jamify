import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../data/local/app_database.dart';
import '../../../data/voice_service.dart';
import 'chat_widgets.dart';

/// WhatsApp-style dock: rounded field + circular attach/send/mic, Jamify colors.
/// Attach on the left; the right button is send when there is text, mic when not.
/// Tap the microphone for hands-free recording, or hold and release to send.
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.controller,
    required this.recorder,
    required this.canSend,
    required this.charCount,
    required this.onSend,
    required this.onAttach,
    required this.onVoiceReady,
    required this.onMicDenied,
    this.focusNode,
    this.replyTo,
    this.replyName,
    this.onCancelReply,
    this.editing,
    this.onCancelEdit,
  });

  final TextEditingController controller;
  final VoiceRecorder recorder;
  final bool canSend;
  final int charCount;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final Future<void> Function(VoiceClip clip) onVoiceReady;
  final VoidCallback onMicDenied;
  final FocusNode? focusNode;
  final LocalMessage? replyTo;
  final String? replyName;
  final VoidCallback? onCancelReply;
  final LocalMessage? editing;
  final VoidCallback? onCancelEdit;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  static const _cancelDistance = 110.0;
  static const _lockDistance = 80.0;

  Offset _drag = Offset.zero;
  bool _willCancel = false;
  bool _pressed = false;
  bool _sending = false;

  VoiceRecorder get _recorder => widget.recorder;

  Future<void> _startHold() async {
    _pressed = true;
    HapticFeedback.mediumImpact();
    final ok = await _recorder.start();
    if (!ok) {
      if (_recorder.permissionDenied) widget.onMicDenied();
      return;
    }
    if (!_pressed && _recorder.phase == RecorderPhase.recording) {
      _recorder.lock();
    }
  }

  Future<void> _startTap() async {
    if (_recorder.phase != RecorderPhase.idle) return;
    HapticFeedback.mediumImpact();
    final ok = await _recorder.start();
    if (!ok) {
      if (_recorder.permissionDenied) widget.onMicDenied();
      return;
    }
    _recorder.lock();
  }

  Future<void> _sendRecording() async {
    if (_sending) return;
    _sending = true;
    try {
      final clip = await _recorder.finish();
      if (clip != null) {
        HapticFeedback.lightImpact();
        await widget.onVoiceReady(clip);
      } else if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Too short to send. Record a little longer.'),
            ),
          );
      }
    } finally {
      _sending = false;
    }
  }

  void _onMove(LongPressMoveUpdateDetails details) {
    if (_recorder.phase != RecorderPhase.recording) return;
    final offset = details.offsetFromOrigin;
    final cancel = offset.dx < -_cancelDistance * 0.6;
    if (cancel != _willCancel) HapticFeedback.selectionClick();
    setState(() {
      _willCancel = cancel;
      _drag = offset;
    });
    if (offset.dx < -_cancelDistance) {
      setState(() {
        _willCancel = false;
        _drag = Offset.zero;
      });
      HapticFeedback.heavyImpact();
      _recorder.cancel();
    } else if (offset.dy < -_lockDistance) {
      setState(() => _drag = Offset.zero);
      HapticFeedback.mediumImpact();
      _recorder.lock();
    }
  }

  void _onRelease() {
    _pressed = false;
    final cancel = _willCancel;
    setState(() {
      _drag = Offset.zero;
      _willCancel = false;
    });
    if (_recorder.phase != RecorderPhase.recording) return;
    if (cancel) {
      _recorder.cancel();
    } else if (_recorder.tooShort) {
      _recorder.lock();
    } else {
      _sendRecording();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _recorder,
      builder: (context, _) {
        final phase = _recorder.phase;
        final recording = phase != RecorderPhase.idle;
        final tokens = context.tokens;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.bottomCenter,
                  child: widget.editing != null && !recording
                      ? _ReplyStrip(
                          message: widget.editing!,
                          name: 'Edit message',
                          icon: Icons.edit_outlined,
                          onClose: widget.onCancelEdit,
                        )
                      : widget.replyTo != null && !recording
                      ? _ReplyStrip(
                          message: widget.replyTo!,
                          name: 'Replying to ${widget.replyName ?? 'Member'}',
                          icon: Icons.reply_rounded,
                          onClose: widget.onCancelReply,
                        )
                      : const SizedBox(width: double.infinity),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: tokens.surfaceHigh.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: tokens.outline),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(2, 2, 6, 2),
                          child: recording
                              ? _recordingBar(context, phase)
                              : _field(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _trailing(context, phase),
                  ],
                ),
              ],
            ),
            if (phase == RecorderPhase.recording)
              Positioned(
                right: 8,
                bottom: 72,
                child: _LockHint(
                  progress: (-_drag.dy / _lockDistance).clamp(0.0, 1.0),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _field(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _RoundIcon(
          tooltip: 'Attach',
          icon: Icons.add_rounded,
          color: Colors.transparent,
          iconColor: tokens.textSecondary,
          onTap: widget.onAttach,
          size: 42,
        ),
        Expanded(
          child: TextField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            minLines: 1,
            maxLines: 5,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            style: Theme.of(context).textTheme.bodyLarge,
            decoration: InputDecoration(
              hintText: 'Message',
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 2,
                vertical: 11,
              ),
              counterText: widget.charCount > 900
                  ? '${widget.charCount} / 1000'
                  : '',
            ),
          ),
        ),
      ],
    );
  }

  Widget _recordingBar(BuildContext context, RecorderPhase phase) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final holding = phase == RecorderPhase.recording;
    final review = phase == RecorderPhase.review;
    final dx = _drag.dx.clamp(-_cancelDistance, 0.0);
    return SizedBox(
      height: 46,
      child: Row(
        children: [
          if (!holding)
            _RoundIcon(
              tooltip: 'Delete recording',
              icon: Icons.delete_outline_rounded,
              color: tokens.errorColor.withValues(alpha: 0.14),
              iconColor: tokens.errorColor,
              onTap: () {
                HapticFeedback.lightImpact();
                _recorder.cancel();
              },
              size: 42,
            )
          else
            const SizedBox(width: 12),
          const SizedBox(width: 6),
          _PulsingDot(active: !review),
          const SizedBox(width: 8),
          SizedBox(
            width: 46,
            child: Text(
              formatDuration(_recorder.elapsed),
              style: theme.textTheme.labelLarge?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: holding
                ? Opacity(
                    opacity: (1 - (-dx / _cancelDistance)).clamp(0.2, 1.0),
                    child: Transform.translate(
                      offset: Offset(dx * 0.5, 0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.chevron_left_rounded,
                            size: 20,
                            color: _willCancel
                                ? tokens.errorColor
                                : tokens.textSecondary,
                          ),
                          Flexible(
                            child: Text(
                              _willCancel
                                  ? 'Release to cancel'
                                  : 'Slide to cancel',
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: _willCancel ? tokens.errorColor : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: _LiveBars(levels: _recorder.levels, frozen: review),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _trailing(BuildContext context, RecorderPhase phase) {
    final tokens = context.tokens;
    final typing = widget.canSend && phase == RecorderPhase.idle;

    if (phase == RecorderPhase.locked || phase == RecorderPhase.review) {
      return _ActionButton(
        key: const ValueKey('send-voice'),
        tooltip: 'Send voice note',
        color: AppColors.navy,
        onTap: _sendRecording,
        child: const Icon(Icons.send_rounded, color: Colors.white, size: 22),
      );
    }
    if (typing) {
      return _ActionButton(
        key: const ValueKey('send'),
        tooltip: 'Send',
        color: AppColors.navy,
        onTap: widget.onSend,
        child: const Icon(Icons.send_rounded, color: Colors.white, size: 22),
      );
    }

    final holding = phase == RecorderPhase.recording;
    return SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: RawGestureDetector(
          gestures: {
            LongPressGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  LongPressGestureRecognizer
                >(
                  () => LongPressGestureRecognizer(
                    duration: const Duration(milliseconds: 200),
                  ),
                  (recognizer) {
                    recognizer
                      ..onLongPressStart = (_) {
                        _startHold();
                      }
                      ..onLongPressMoveUpdate = _onMove
                      ..onLongPressEnd = (_) {
                        _onRelease();
                      }
                      ..onLongPressCancel = _onRelease;
                  },
                ),
            TapGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                  TapGestureRecognizer.new,
                  (recognizer) => recognizer.onTap = _startTap,
                ),
          },
          child: Semantics(
            button: true,
            label: 'Record a voice note. Tap to record hands-free, or hold to record.',
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              width: holding ? 56 : 48,
              height: holding ? 56 : 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: holding ? tokens.errorColor : AppColors.navy,
                boxShadow: [
                  BoxShadow(
                    color: (holding ? tokens.errorColor : AppColors.navy)
                        .withValues(alpha: 0.35),
                    blurRadius: holding ? 16 : 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Icon(
                Icons.mic_rounded,
                color: Colors.white,
                size: holding ? 28 : 22,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReplyStrip extends StatelessWidget {
  const _ReplyStrip({
    required this.message,
    required this.name,
    required this.icon,
    this.onClose,
  });

  final LocalMessage message;
  final String name;
  final IconData icon;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: BoxDecoration(
        color: tokens.surfaceHigh.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.outline),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 36,
            decoration: BoxDecoration(
              color: tokens.accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Icon(icon, size: 18, color: tokens.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  quoteText(message),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cancel reply',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.close_rounded,
              size: 20,
              color: tokens.textSecondary,
            ),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.tooltip,
    required this.color,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final Color color;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 48, height: 48, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.iconColor,
    required this.onTap,
    this.size = 46,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, color: iconColor, size: 24),
          ),
        ),
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.active});

  final bool active;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.tokens.errorColor;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(
            alpha: widget.active ? 0.45 + 0.55 * _c.value : 0.5,
          ),
        ),
      ),
    );
  }
}

class _LiveBars extends StatelessWidget {
  const _LiveBars({required this.levels, required this.frozen});

  final List<int> levels;
  final bool frozen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final count = (box.maxWidth / 5).floor().clamp(8, 60);
        final recent = levels.length > count
            ? levels.sublist(levels.length - count)
            : levels;
        final padded = [...List.filled(count - recent.length, 1), ...recent];
        return WaveformBars(
          levels: padded,
          progress: 1,
          active: frozen ? context.tokens.textSecondary : context.tokens.accent,
          inactive: context.tokens.textSecondary,
          height: 30,
        );
      },
    );
  }
}

class _LockHint extends StatelessWidget {
  const _LockHint({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: 44,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: tokens.surfaceHigh,
        border: Border.all(color: tokens.outline),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            progress > 0.8 ? Icons.lock_rounded : Icons.lock_open_rounded,
            size: 18,
            color: progress > 0.8 ? tokens.accent : tokens.textSecondary,
          ),
          const SizedBox(height: 4),
          Transform.translate(
            offset: Offset(0, -6 * progress),
            child: Icon(
              Icons.keyboard_arrow_up_rounded,
              size: 18,
              color: tokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
