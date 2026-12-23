import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/services.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../data/local/app_database.dart';
import '../../../data/voice_service.dart';
import '../../../domain/emoji_text.dart';
import 'chat_widgets.dart';

/// One chat message: text, photo, file, or voice note. Bubbles are solid and
/// group by sender: the name shows on the first, the tail corner on the last.
class MessageBubble extends ConsumerWidget {
  const MessageBubble({
    super.key,
    this.anchorKey,
    required this.message,
    required this.mine,
    required this.name,
    required this.isFirst,
    required this.isLast,
    required this.onRetry,
    required this.onLongPress,
    required this.onOpenImage,
    this.replyTo,
    this.replyName,
    this.onTapReply,
    this.reactions = const {},
    this.myId,
    this.onReply,
    this.onDoubleTap,
    this.onTapReactions,
    this.onOpenViewOnce,
    this.highlighted = false,
    this.delivered = false,
    this.read = false,
    this.showAvatar = false,
  });

  /// Tap on a view-once photo that has not been opened yet.
  final VoidCallback? onOpenViewOnce;

  /// Own messages: every peer has delivered / read (ticks).
  final bool delivered;
  final bool read;

  /// Set on the oldest unread message so the room can scroll to it.
  final GlobalKey? anchorKey;
  final LocalMessage message;
  final bool mine;
  final String name;

  /// First and last message of a run from the same sender.
  final bool isFirst;
  final bool isLast;
  final VoidCallback onRetry;
  final VoidCallback onLongPress;
  final void Function(LocalMessage) onOpenImage;

  /// The answered message on this phone (null when it is gone or never arrived).
  final LocalMessage? replyTo;
  final String? replyName;
  final VoidCallback? onTapReply;

  /// user id -> emoji.
  final Map<String, String> reactions;
  final String? myId;
  final VoidCallback? onReply;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onTapReactions;

  /// Briefly true after jumping here from a reply quote.
  final bool highlighted;

  /// Group chats only: reserve a gutter and paint the avatar on the last bubble of a run.
  final bool showAvatar;

  DateTime get _time => DateTime.fromMillisecondsSinceEpoch(
    message.serverCreatedMs ?? message.createdLocalMs,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = context.tokens;

    if (message.kind == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: tokens.surfaceHigh.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              message.body,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
      );
    }

    final failed = message.status == 'failed';
    final pending = message.status == 'pending';
    final deleted = message.deletedMs != null;
    final jumbo =
        !deleted && message.type == 'text' && isJumboEmoji(message.body);
    final textColor = mine ? tokens.bubbleOwnText : tokens.bubbleOtherText;
    final metaColor = textColor.withValues(alpha: mine ? 0.72 : 0.6);

    // WhatsApp-style grouping: full corners on the first of a run, a 6dp tail on the last.
    const full = Radius.circular(18);
    const tight = Radius.circular(6);
    final sideTop = isFirst ? full : tight;
    final sideBottom = isLast ? tight : tight;
    final radius = mine
        ? BorderRadius.only(
            topLeft: full,
            bottomLeft: full,
            topRight: sideTop,
            bottomRight: sideBottom,
          )
        : BorderRadius.only(
            topRight: full,
            bottomRight: full,
            topLeft: sideTop,
            bottomLeft: sideBottom,
          );

    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;
    final meta = _Meta(
      time: formatClock(context, _time),
      mine: mine,
      pending: pending,
      failed: failed,
      delivered: delivered,
      read: read,
      edited: !deleted && message.editedMs != null,
      color: metaColor,
      readColor: tokens.accent,
      errorColor: theme.colorScheme.error,
    );

    final Widget body;
    if (deleted) {
      body = _DeletedBody(meta: meta, textColor: textColor, mine: mine);
    } else if (message.viewOnce && message.type == 'image') {
      body = _ViewOnceBody(
        message: message,
        meta: meta,
        mine: mine,
        pending: pending,
        failed: failed,
        textColor: textColor,
        onOpen: onOpenViewOnce,
        onRetry: onRetry,
      );
    } else {
      switch (message.type) {
        case 'image':
          body = _ImageBody(
            message: message,
            meta: meta,
            mine: mine,
            pending: pending,
            failed: failed,
            maxWidth: maxWidth,
            textColor: textColor,
            onOpen: () => onOpenImage(message),
            onRetry: onRetry,
          );
        case 'file':
          body = _FileBody(
            message: message,
            meta: meta,
            textColor: textColor,
            mine: mine,
          );
        case 'voice':
          body = _VoiceBody(
            message: message,
            meta: meta,
            mine: mine,
            textColor: textColor,
          );
        default:
          body = _TextBody(
            message: message,
            meta: meta,
            jumbo: jumbo,
            textColor: textColor,
            failed: failed,
          );
      }
    }

    final quote = message.replyToId == null
        ? null
        : _ReplyQuote(
            original: replyTo,
            name: replyName,
            mine: mine,
            textColor: textColor,
            onTap: onTapReply,
          );
    final content = quote == null
        ? body
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [quote, body],
          );

    final bubble = jumbo
        ? content
        : DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              color: mine ? tokens.bubbleOwn : tokens.bubbleOther,
              border: mine ? null : Border.all(color: tokens.outline),
            ),
            child: ClipRRect(borderRadius: radius, child: content),
          );

    final bubbleRow = Row(
      mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!mine && showAvatar)
          SizedBox(
            width: 36,
            child: isLast
                ? Padding(
                    padding: const EdgeInsets.only(right: 6, bottom: 2),
                    child: GestureDetector(
                      onTap: () => context.push('/profile/${message.userId}'),
                      child: MemberAvatar(
                        name: name,
                        userId: message.userId,
                        size: 30,
                      ),
                    ),
                  )
                : null,
          ),
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: failed ? onRetry : null,
              // Text only: a double-tap recognizer delays the play and open buttons of media.
              onDoubleTap: message.type == 'text' && !failed && !pending
                  ? onDoubleTap
                  : null,
              onLongPress: () {
                HapticFeedback.lightImpact();
                onLongPress();
              },
              child: Column(
                crossAxisAlignment: mine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (!mine && isFirst && showAvatar)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, bottom: 3),
                      child: Text(
                        name,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: tokens.secondaryAccent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  bubble,
                  if (reactions.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(
                        top: 3,
                        left: mine ? 0 : 6,
                        right: mine ? 6 : 0,
                      ),
                      child: _ReactionPills(
                        reactions: reactions,
                        myId: myId,
                        onTap: onTapReactions,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    final swipeable = onReply == null || pending || failed
        ? bubbleRow
        : _SwipeToReply(onReply: onReply!, child: bubbleRow);

    // Color-only highlight — never animate padding (that jitters a reverse list).
    return Padding(
      padding: EdgeInsets.only(top: isFirst ? 6 : 1, bottom: isLast ? 2 : 0),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: highlighted
              ? tokens.accent.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: KeyedSubtree(key: anchorKey, child: swipeable),
      ),
    );
  }
}

/// The answered message, at the top of a bubble. Tap to scroll to it.
class _ReplyQuote extends StatelessWidget {
  const _ReplyQuote({
    required this.original,
    required this.name,
    required this.mine,
    required this.textColor,
    this.onTap,
  });

  final LocalMessage? original;
  final String? name;
  final bool mine;
  final Color textColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bar = mine ? Colors.white : tokens.accent;
    final o = original;
    final icon = o == null ? null : quoteIcon(o);
    return GestureDetector(
      onTap: o == null ? null : onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(5, 5, 5, 0),
        padding: const EdgeInsets.fromLTRB(0, 0, 10, 0),
        decoration: BoxDecoration(
          color: (mine ? Colors.black : tokens.accent).withValues(
            alpha: mine ? 0.16 : 0.1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Container(width: 3, height: 40, color: bar),
            const SizedBox(width: 8),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      o == null ? 'Reply' : (name ?? 'Member'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: mine ? Colors.white : tokens.accent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        if (icon != null) ...[
                          Icon(
                            icon,
                            size: 14,
                            color: textColor.withValues(alpha: 0.75),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text(
                            o == null
                                ? 'Original message unavailable'
                                : quoteText(o),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: textColor.withValues(alpha: 0.78),
                              fontSize: 13,
                              fontStyle: o == null
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Grouped reactions under a bubble: "❤️ 2  😂".
class _ReactionPills extends StatelessWidget {
  const _ReactionPills({
    required this.reactions,
    required this.myId,
    this.onTap,
  });

  final Map<String, String> reactions;
  final String? myId;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final counts = <String, int>{};
    for (final e in reactions.values) {
      counts[e] = (counts[e] ?? 0) + 1;
    }
    final ordered = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final mineEmoji = myId == null ? null : reactions[myId];
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: tokens.surfaceHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: mineEmoji != null
                ? tokens.accent.withValues(alpha: 0.7)
                : tokens.outline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in ordered.take(4)) ...[
              Text(entry.key, style: kEmojiStyle.copyWith(fontSize: 15)),
              if (entry.value > 1)
                Padding(
                  padding: const EdgeInsets.only(left: 2, right: 2),
                  child: Text(
                    '${entry.value}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              if (entry != ordered.take(4).last) const SizedBox(width: 3),
            ],
          ],
        ),
      ),
    );
  }
}

/// Drag a message to the right to answer it (with a haptic tick at the threshold).
class _SwipeToReply extends StatefulWidget {
  const _SwipeToReply({required this.onReply, required this.child});

  final VoidCallback onReply;
  final Widget child;

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply>
    with SingleTickerProviderStateMixin {
  static const _trigger = 64.0;
  static const _max = 90.0;

  late final AnimationController _back = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  final ValueNotifier<double> _dx = ValueNotifier(0);
  double _from = 0;
  bool _armed = false;
  bool _tracking = false;

  @override
  void initState() {
    super.initState();
    _back.addListener(() {
      _dx.value = _from * (1 - Curves.easeOutCubic.transform(_back.value));
    });
  }

  @override
  void dispose() {
    _back.dispose();
    _dx.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails d) {
    // Only claim the gesture once the drag is clearly horizontal, so vertical
    // list scrolling stays smooth on diagonal flicks.
    if (!_tracking) {
      if (d.delta.dx.abs() <= d.delta.dy.abs() || d.delta.dx < 1.5) return;
      _tracking = true;
    }
    _back.stop();
    final next = (_dx.value + d.delta.dx).clamp(0.0, _max);
    final armed = next >= _trigger;
    if (armed && !_armed) HapticFeedback.mediumImpact();
    _armed = armed;
    _dx.value = next;
  }

  void _end([DragEndDetails? _]) {
    if (!_tracking && !_armed) return;
    if (_armed) widget.onReply();
    _armed = false;
    _tracking = false;
    _from = _dx.value;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: _end,
      child: ValueListenableBuilder<double>(
        valueListenable: _dx,
        builder: (context, dx, child) {
          final progress = (dx / _trigger).clamp(0.0, 1.0);
          return Stack(
            alignment: Alignment.centerLeft,
            children: [
              Positioned(
                left: 4,
                child: Opacity(
                  opacity: progress,
                  child: Transform.scale(
                    scale: 0.6 + 0.4 * progress,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: context.tokens.surfaceHigh,
                      ),
                      child: Icon(
                        Icons.reply_rounded,
                        size: 20,
                        color: context.tokens.accent,
                      ),
                    ),
                  ),
                ),
              ),
              Transform.translate(offset: Offset(dx, 0), child: child),
            ],
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// Time and status, bottom right inside the bubble.
class _Meta extends StatelessWidget {
  const _Meta({
    required this.time,
    required this.mine,
    required this.pending,
    required this.failed,
    required this.delivered,
    required this.read,
    this.edited = false,
    required this.color,
    required this.readColor,
    required this.errorColor,
  });

  final String time;
  final bool mine;
  final bool pending;
  final bool failed;
  final bool delivered;
  final bool read;
  final bool edited;
  final Color color;
  final Color readColor;
  final Color errorColor;

  @override
  Widget build(BuildContext context) {
    final Widget tick;
    if (failed) {
      tick = Icon(
        Icons.error_outline,
        key: const ValueKey('f'),
        size: 14,
        color: errorColor,
        semanticLabel: 'Not sent',
      );
    } else if (pending) {
      tick = Icon(
        Icons.schedule,
        key: const ValueKey('p'),
        size: 13,
        color: color,
        semanticLabel: 'Sending',
      );
    } else if (read) {
      tick = Icon(
        Icons.done_all_rounded,
        key: const ValueKey('r'),
        size: 15,
        color: readColor,
        semanticLabel: 'Seen',
      );
    } else if (delivered) {
      tick = Icon(
        Icons.done_all_rounded,
        key: const ValueKey('d'),
        size: 15,
        color: color,
        semanticLabel: 'Delivered',
      );
    } else {
      tick = Icon(
        Icons.done_rounded,
        key: const ValueKey('s'),
        size: 15,
        color: color,
        semanticLabel: 'Sent',
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (edited) ...[
          Text(
            'Edited',
            style: TextStyle(color: color, fontSize: 11, height: 1.2),
          ),
          const SizedBox(width: 4),
        ],
        Text(
          time,
          style: TextStyle(
            color: failed ? errorColor : color,
            fontSize: 11,
            height: 1.2,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (mine) ...[
          const SizedBox(width: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            child: tick,
          ),
        ],
      ],
    );
  }
}

class _TextBody extends StatelessWidget {
  const _TextBody({
    required this.message,
    required this.meta,
    required this.jumbo,
    required this.textColor,
    required this.failed,
  });

  final LocalMessage message;
  final Widget meta;
  final bool jumbo;
  final Color textColor;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = jumbo
        ? kEmojiStyle.copyWith(fontSize: 40, height: 1.2)
        : theme.textTheme.bodyLarge?.copyWith(color: textColor, height: 1.35);
    if (jumbo) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message.body, style: style),
            const SizedBox(height: 2),
            meta,
            if (failed)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  message.failureReason ?? "Couldn't send. Tap to retry.",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    // WhatsApp-style: clock sits on the last line; an invisible clone reserves
    // the trailing space so the real meta can overlay bottom-right.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 7, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: message.body, style: style),
                    const TextSpan(text: '  '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: Opacity(opacity: 0, child: meta),
                    ),
                  ],
                ),
              ),
              Positioned(right: 0, bottom: 0, child: meta),
            ],
          ),
          if (failed)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                message.failureReason ?? "Couldn't send. Tap to retry.",
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "This message was deleted": what is left after Delete for everyone.
class _DeletedBody extends StatelessWidget {
  const _DeletedBody({
    required this.meta,
    required this.textColor,
    required this.mine,
  });

  final Widget meta;
  final Color textColor;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = mine
        ? 'You deleted this message'
        : 'This message was deleted';
    final style = theme.textTheme.bodyMedium?.copyWith(
      color: textColor.withValues(alpha: 0.7),
      fontStyle: FontStyle.italic,
      height: 1.35,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 7, 10, 6),
      child: Stack(
        children: [
          Text.rich(
            TextSpan(
              children: [
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.block_rounded,
                      size: 16,
                      color: textColor.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                TextSpan(text: label, style: style),
                const TextSpan(text: '  '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: Opacity(opacity: 0, child: meta),
                ),
              ],
            ),
          ),
          Positioned(right: 0, bottom: 0, child: meta),
        ],
      ),
    );
  }
}

/// A photo that can be opened once. Nothing of the picture is kept in the chat.
class _ViewOnceBody extends StatelessWidget {
  const _ViewOnceBody({
    required this.message,
    required this.meta,
    required this.mine,
    required this.pending,
    required this.failed,
    required this.textColor,
    required this.onOpen,
    required this.onRetry,
  });

  final LocalMessage message;
  final Widget meta;
  final bool mine;
  final bool pending;
  final bool failed;
  final Color textColor;
  final VoidCallback? onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final opened = message.openedMs != null;
    final canOpen = !mine && !opened && !pending && !failed && onOpen != null;
    final label = mine
        ? (opened ? 'Opened' : (pending ? 'Sending photo' : 'Photo, view once'))
        : (opened ? 'Opened' : 'Tap to view photo');
    final icon = opened
        ? Icons.check_circle_outline_rounded
        : Icons.filter_1_rounded;
    // Keep the bubble content-sized (not full chat width). Stretch made view-once
    // rows look like huge empty photo bubbles.
    return InkWell(
      onTap: failed ? onRetry : (canOpen ? onOpen : null),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: textColor.withValues(alpha: opened ? 0.4 : 0.85),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 16,
                    color: textColor.withValues(alpha: opened ? 0.5 : 0.95),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: textColor.withValues(alpha: opened ? 0.6 : 1),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            if (failed)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  message.failureReason ?? "Couldn't send. Tap to retry.",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            const SizedBox(height: 2),
            Align(alignment: Alignment.centerRight, child: meta),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Photos
// -----------------------------------------------------------------------------

class _ImageBody extends ConsumerWidget {
  const _ImageBody({
    required this.message,
    required this.meta,
    required this.mine,
    required this.pending,
    required this.failed,
    required this.maxWidth,
    required this.textColor,
    required this.onOpen,
    required this.onRetry,
  });

  final LocalMessage message;
  final Widget meta;
  final bool mine;
  final bool pending;
  final bool failed;
  final double maxWidth;
  final Color textColor;
  final VoidCallback onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = (message.mediaWidth ?? 4).toDouble();
    final h = (message.mediaHeight ?? 3).toDouble();
    final ratio = (w / h).clamp(0.62, 1.7);
    final width = maxWidth.clamp(0, 300).toDouble();
    final caption = message.body == 'Photo' ? null : message.body;
    final theme = Theme.of(context);

    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(3),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: AspectRatio(
                aspectRatio: ratio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      onTap: pending || failed ? null : onOpen,
                      child: Hero(
                        tag: 'media_${message.id}',
                        child: LocalImage(message: message, cacheWidth: 720),
                      ),
                    ),
                    if (caption == null)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        left: 0,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
                            alignment: Alignment.centerRight,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x00000000), Color(0x99000000)],
                              ),
                            ),
                            child: DefaultTextStyle.merge(
                              style: const TextStyle(color: Colors.white),
                              child: _MetaWhite(child: meta),
                            ),
                          ),
                        ),
                      ),
                    if (pending)
                      const Center(
                        child: _OverlayBadge(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    if (failed)
                      Center(
                        child: GestureDetector(
                          onTap: onRetry,
                          child: const _OverlayBadge(
                            child: Icon(
                              Icons.refresh_rounded,
                              color: Colors.white,
                              semanticLabel: 'Tap to retry',
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (caption != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 3, 10, 6),
              child: Stack(
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: caption,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: textColor,
                            height: 1.35,
                          ),
                        ),
                        const TextSpan(text: '  '),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.baseline,
                          baseline: TextBaseline.alphabetic,
                          child: Opacity(opacity: 0, child: meta),
                        ),
                      ],
                    ),
                  ),
                  Positioned(right: 0, bottom: 0, child: meta),
                ],
              ),
            ),
          if (failed)
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 0, 11, 7),
              child: Text(
                message.failureReason ?? "Couldn't send. Tap to retry.",
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Forces a [_Meta] row to white text on a photo (its colors are theme based otherwise).
class _MetaWhite extends StatelessWidget {
  const _MetaWhite({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (child is! _Meta) return child;
    final m = child as _Meta;
    return _Meta(
      time: m.time,
      mine: m.mine,
      pending: m.pending,
      failed: m.failed,
      delivered: m.delivered,
      read: m.read,
      edited: m.edited,
      color: Colors.white.withValues(alpha: 0.9),
      readColor: AppColors.navyMist,
      errorColor: m.errorColor,
    );
  }
}

class _OverlayBadge extends StatelessWidget {
  const _OverlayBadge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0x88000000),
      ),
      child: child,
    );
  }
}

/// A chat photo from this phone, downloading first when needed. Shows a calm placeholder
/// while loading and a plain message when the file is no longer on the server.
class LocalImage extends ConsumerStatefulWidget {
  const LocalImage({
    super.key,
    required this.message,
    this.cacheWidth,
    this.fit = BoxFit.cover,
  });

  final LocalMessage message;
  final int? cacheWidth;
  final BoxFit fit;

  @override
  ConsumerState<LocalImage> createState() => _LocalImageState();
}

class _LocalImageState extends ConsumerState<LocalImage> {
  late Future<File?> _file = _load();

  Future<File?> _load() =>
      ref.read(mediaServiceProvider).ensureLocal(widget.message);

  @override
  void didUpdateWidget(covariant LocalImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.id != widget.message.id ||
        (oldWidget.message.localPath != widget.message.localPath &&
            widget.message.localPath != null)) {
      _file = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return FutureBuilder<File?>(
      future: _file,
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return ColoredBox(
            color: tokens.surfaceHigh,
            child: const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        if (file == null) {
          return ColoredBox(
            color: tokens.surfaceHigh,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    color: tokens.textSecondary,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Media is no longer available',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          );
        }
        return Image.file(
          file,
          fit: widget.fit,
          cacheWidth: widget.cacheWidth,
          gaplessPlayback: true,
          frameBuilder: (context, child, frame, sync) {
            if (sync) return child;
            return AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: const Duration(milliseconds: 220),
              child: child,
            );
          },
          errorBuilder: (_, _, _) => ColoredBox(
            color: tokens.surfaceHigh,
            child: Icon(
              Icons.broken_image_outlined,
              color: tokens.textSecondary,
            ),
          ),
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Files
// -----------------------------------------------------------------------------

class _FileBody extends ConsumerStatefulWidget {
  const _FileBody({
    required this.message,
    required this.meta,
    required this.textColor,
    required this.mine,
  });

  final LocalMessage message;
  final Widget meta;
  final Color textColor;
  final bool mine;

  @override
  ConsumerState<_FileBody> createState() => _FileBodyState();
}

class _FileBodyState extends ConsumerState<_FileBody> {
  bool _busy = false;
  late bool _downloaded = _pathExists(widget.message.localPath);

  static bool _pathExists(String? path) =>
      path != null && File(path).existsSync();

  @override
  void didUpdateWidget(covariant _FileBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.localPath != widget.message.localPath) {
      _downloaded = _pathExists(widget.message.localPath);
    }
  }

  String get _ext {
    final name = widget.message.mediaName ?? '';
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  (IconData, Color) get _kind => switch (_ext) {
    'pdf' => (Icons.picture_as_pdf_rounded, const Color(0xFFE5646E)),
    'doc' || 'docx' => (Icons.description_rounded, const Color(0xFF5B86D6)),
    'xls' || 'xlsx' => (Icons.table_chart_rounded, const Color(0xFF4CC38F)),
    'ppt' || 'pptx' => (Icons.slideshow_rounded, const Color(0xFFE0A33A)),
    _ => (Icons.insert_drive_file_rounded, AppColors.chalkSoft),
  };

  Future<void> _open() async {
    if (_busy ||
        widget.message.status != 'sent' && widget.message.localPath == null) {
      return;
    }
    setState(() => _busy = true);
    final media = ref.read(mediaServiceProvider);
    final ok = await media.openExternally(widget.message);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _downloaded = _pathExists(widget.message.localPath) || _downloaded;
    });
    if (!ok) {
      final saved = await media.saveToDevice(widget.message);
      if (!mounted) return;
      setState(
        () =>
            _downloaded = _pathExists(widget.message.localPath) || _downloaded,
      );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              saved == null
                  ? 'Media is no longer available'
                  : 'No app can open this file. Saved to $saved',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, color) = _kind;
    final message = widget.message;
    final size = message.mediaSize == null
        ? ''
        : formatBytes(message.mediaSize!);
    return InkWell(
      onTap: _open,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 12, 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 26),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.mediaName ?? message.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: widget.textColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (_ext.isNotEmpty) _ext.toUpperCase(),
                          size,
                        ].where((s) => s.isNotEmpty).join('  ·  '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: widget.textColor.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 36,
                  height: 36,
                  child: _busy
                      ? const Padding(
                          padding: EdgeInsets.all(8),
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : Icon(
                          _downloaded || widget.mine
                              ? Icons.open_in_new_rounded
                              : Icons.download_rounded,
                          color: widget.textColor.withValues(alpha: 0.85),
                          semanticLabel: _downloaded || widget.mine
                              ? 'Open'
                              : 'Download',
                        ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Align(alignment: Alignment.centerRight, child: widget.meta),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Voice notes
// -----------------------------------------------------------------------------

class _VoiceBody extends ConsumerWidget {
  const _VoiceBody({
    required this.message,
    required this.meta,
    required this.mine,
    required this.textColor,
  });

  final LocalMessage message;
  final Widget meta;
  final bool mine;
  final Color textColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(voicePlaybackProvider);
    final levels = parseWaveform(message.waveform);
    final total = Duration(milliseconds: message.mediaDurationMs ?? 0);
    final tokens = context.tokens;
    final buttonFill = mine ? Colors.white : tokens.accent;
    final buttonIcon = mine ? AppColors.navy : AppColors.night;
    final active = mine ? Colors.white : tokens.accent;
    final inactive = (mine ? Colors.white : tokens.bubbleOtherText).withValues(
      alpha: 0.32,
    );

    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) {
        final current = playback.isCurrent(message.id);
        final playing = current && playback.playing;
        final loading = current && playback.loading;
        final totalForProgress = current && playback.total > Duration.zero
            ? playback.total
            : total;
        final progress = current && totalForProgress > Duration.zero
            ? playback.position.inMilliseconds / totalForProgress.inMilliseconds
            : 0.0;
        final shown = current ? playback.position : total;
        final unplayed = !mine && !message.played;

        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 12, 7),
          child: SizedBox(
            width: 250,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: () async {
                        HapticFeedback.selectionClick();
                        final ok = await playback.toggle(message);
                        if (!ok && context.mounted) {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(
                                content: Text('Media is no longer available'),
                              ),
                            );
                        }
                      },
                      child: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: buttonFill,
                        ),
                        child: loading
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: buttonIcon,
                                ),
                              )
                            : Icon(
                                playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: buttonIcon,
                                size: 28,
                                semanticLabel: playing
                                    ? 'Pause voice note'
                                    : 'Play voice note',
                              ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          void seek(double dx) {
                            if (current) {
                              playback.seekFraction(dx / box.maxWidth);
                            }
                          }

                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (d) => seek(d.localPosition.dx),
                            onHorizontalDragUpdate: (d) =>
                                seek(d.localPosition.dx),
                            child: WaveformBars(
                              levels: levels,
                              progress: progress,
                              active: active,
                              inactive: inactive,
                              height: 32,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const SizedBox(width: 52),
                    if (unplayed)
                      Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tokens.accent,
                        ),
                      ),
                    Text(
                      formatDuration(shown),
                      style: TextStyle(
                        color: textColor.withValues(alpha: 0.75),
                        fontSize: 12,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (current) ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: playback.cycleSpeed,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            color: textColor.withValues(alpha: 0.16),
                          ),
                          child: Text(
                            '${playback.speed == playback.speed.roundToDouble() ? playback.speed.round() : playback.speed}x',
                            style: TextStyle(
                              color: textColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    meta,
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
