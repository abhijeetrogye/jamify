import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/services.dart';
import '../../app/theme/app_theme.dart';
import '../../core/result/result.dart';
import '../../data/providers.dart';
import '../../domain/room.dart';
import '../../domain/validation.dart';
import '../player/player_overlay.dart';

/// Enter a 6-digit code (ROOM-2). Pops with the room id when the user is in the room.
/// Each outcome has its own message (invalid, full, too many attempts).
class JoinRoomDialog extends ConsumerStatefulWidget {
  const JoinRoomDialog({super.key});

  @override
  ConsumerState<JoinRoomDialog> createState() => _JoinRoomDialogState();
}

class _JoinRoomDialogState extends ConsumerState<JoinRoomDialog> {
  final _controller = TextEditingController();
  String? _error;
  bool _joining = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final validation = validateRoomCode(_controller.text);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }

    setState(() {
      _error = null;
      _joining = true;
    });

    final result = await ref
        .read(roomsRepositoryProvider)
        .joinRoom(normalizeRoomCode(_controller.text));
    if (!mounted) return;

    switch (result) {
      case Ok<JoinResult>(:final value) when value.isInRoom:
        HapticFeedback.lightImpact();
        // Leave→rejoin while music is already playing never gets a new playback event;
        // clear decline and catch up so the song syncs again.
        await ref.read(autoJoinProvider).catchUp(roomId: value.roomId);
        if (!mounted) return;
        Navigator.of(context).pop(value.roomId);
      case Ok<JoinResult>(:final value):
        setState(() {
          _joining = false;
          _error = _messageFor(value.outcome);
        });
      case Err<JoinResult>(:final failure):
        setState(() {
          _joining = false;
          _error = failure.message;
        });
    }
  }

  static String _messageFor(JoinOutcome outcome) => switch (outcome) {
    JoinOutcome.invalidCode =>
      'No room matches that code. Check it and try again.',
    JoinOutcome.roomFull => 'This room is full (8 members).',
    JoinOutcome.tooManyAttempts =>
      'Too many wrong codes. Wait 10 minutes and try again.',
    JoinOutcome.joined || JoinOutcome.alreadyMember => '',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final codeStyle = theme.textTheme.headlineSmall?.copyWith(
      letterSpacing: 6,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return AlertDialog(
      insetPadding: dialogInsets(),
      title: const Text('Join with code'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ask a friend for theirs, or paste the message they sent you.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _controller,
            enabled: !_joining,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 60, // allows pasting a full share message ("Join my Jamify room with code 123456")
            textAlign: TextAlign.center,
            style: codeStyle,
            decoration: InputDecoration(
              hintText: '000 000',
              hintStyle: codeStyle?.copyWith(
                color: tokens.textSecondary.withValues(alpha: 0.35),
              ),
              counterText: '',
              errorText: _error,
              errorMaxLines: 3,
            ),
            onChanged: (value) {
              // Extract a 6-digit code if the user pasted a share message (ux.md 2.2).
              final match = RegExp(r'\b(\d{3}\s?\d{3})\b').firstMatch(value);
              if (match != null && value.length > roomCodeLength + 1) {
                final extracted = normalizeRoomCode(match.group(1)!);
                _controller.value = TextEditingValue(
                  text: extracted,
                  selection: TextSelection.collapsed(offset: extracted.length),
                );
              }
            },
            onSubmitted: (_) => _join(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _joining ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _joining ? null : _join,
          child: _joining
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.onSurface,
                  ),
                )
              : const Text('Join'),
        ),
      ],
    );
  }
}
