import 'dart:ui' as ui;

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../app/services.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/widgets/app_sheet.dart';
import '../../player/player_overlay.dart';
import 'chat_widgets.dart';

/// Quick reactions in the long-press menu (features F-202).
const kQuickReactions = ['❤️', '👍', '😂', '😮', '😢', '🙏'];

/// Opens the full emoji set (emoji_picker_flutter) and returns the chosen glyph.
Future<String?> showReactionPicker(BuildContext context) async {
  // The long-press menu route is still dismissing; wait one frame so the sheet
  // does not open against a half-disposed navigator (blank / white screen).
  await Future<void>.delayed(Duration.zero);
  if (!context.mounted) return null;

  final tokens = context.tokens;
  final accent = tokens.accent;
  final surface = tokens.surfaceHigh;
  final secondary = tokens.textSecondary;
  return showAppSheet<String>(
    context: context,
    tall: true,
    builder: (sheet) => Material(
      color: surface,
      child: EmojiPicker(
        onEmojiSelected: (_, emoji) => Navigator.of(sheet).pop(emoji.emoji),
        config: Config(
          // Parent SizedBox from [showAppSheet] already bounds the height.
          checkPlatformCompatibility: false,
          emojiViewConfig: EmojiViewConfig(
            columns: 8,
            emojiSizeMax: 28,
            backgroundColor: surface,
            noRecents: Text(
              'No recent emoji',
              style: TextStyle(fontSize: 14, color: secondary),
            ),
          ),
          categoryViewConfig: CategoryViewConfig(
            backgroundColor: surface,
            indicatorColor: accent,
            iconColor: secondary,
            iconColorSelected: accent,
            backspaceColor: accent,
          ),
          bottomActionBarConfig: BottomActionBarConfig(
            backgroundColor: surface,
            buttonColor: accent,
            buttonIconColor: tokens.bubbleOwnText,
            showBackspaceButton: false,
          ),
          searchViewConfig: SearchViewConfig(backgroundColor: surface),
        ),
      ),
    ),
  );
}

/// One row in the action list.
class MenuAction {
  const MenuAction(this.id, this.icon, this.label, {this.danger = false});

  final String id;
  final IconData icon;
  final String label;
  final bool danger;
}

/// Long-press menu: the blurred chat behind, a reaction bar, the message, and its actions.
/// Pops with `react:` plus the emoji, or an action id.
class MessageMenu extends StatefulWidget {
  const MessageMenu({
    super.key,
    required this.animation,
    required this.preview,
    required this.mine,
    required this.myReaction,
    required this.actions,
    required this.canReact,
  });

  final Animation<double> animation;
  final Widget preview;
  final bool mine;
  final String? myReaction;
  final List<MenuAction> actions;
  final bool canReact;

  @override
  State<MessageMenu> createState() => _MessageMenuState();
}

class _MessageMenuState extends State<MessageMenu> {
  void _pick(String emoji) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop('react:$emoji');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final curved = CurvedAnimation(
      parent: widget.animation,
      curve: Curves.easeOutCubic,
    );
    final align = widget.mine
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;

    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: curved,
        builder: (context, child) => Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: 14 * curved.value,
                    sigmaY: 14 * curved.value,
                  ),
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.45 * curved.value),
                  ),
                ),
              ),
            ),
            Opacity(
              opacity: curved.value,
              child: Transform.scale(
                scale: 0.94 + 0.06 * curved.value,
                alignment: widget.mine
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: child,
              ),
            ),
          ],
        ),
        child: SafeArea(
          child: Builder(
            builder: (context) {
              // Player overlay sits above routes; keep the reaction bar under the mini player.
              final topClearance = miniPlayerInset(activePlayerHost) + 12;
              return Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(14, 24 + topClearance, 14, 24),
                  child: Column(
                    crossAxisAlignment: align,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.canReact) ...[
                        _ReactionBar(
                          selected: widget.myReaction,
                          onPick: _pick,
                          onMore: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(context).pop('pick_emoji');
                          },
                        ),
                        const SizedBox(height: 10),
                      ],
                      IgnorePointer(child: widget.preview),
                      const SizedBox(height: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Material(
                          color: tokens.surfaceHigh,
                          borderRadius: BorderRadius.circular(18),
                          clipBehavior: Clip.antiAlias,
                          elevation: 10,
                          shadowColor: Colors.black54,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (
                                var i = 0;
                                i < widget.actions.length;
                                i++
                              ) ...[
                                if (i > 0)
                                  Divider(height: 1, color: tokens.outline),
                                InkWell(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    Navigator.of(context)
                                        .pop(widget.actions[i].id);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 13,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            widget.actions[i].label,
                                            style: theme.textTheme.bodyLarge
                                                ?.copyWith(
                                                  color:
                                                      widget.actions[i].danger
                                                      ? tokens.errorColor
                                                      : null,
                                                ),
                                          ),
                                        ),
                                        Icon(
                                          widget.actions[i].icon,
                                          size: 20,
                                          color: widget.actions[i].danger
                                              ? tokens.errorColor
                                              : tokens.textSecondary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ReactionBar extends StatelessWidget {
  const _ReactionBar({
    required this.selected,
    required this.onPick,
    required this.onMore,
  });

  final String? selected;
  final ValueChanged<String> onPick;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    Widget emoji(String e, {double size = 26}) {
      final active = e == selected;
      return GestureDetector(
        onTap: () => onPick(e),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? tokens.accent.withValues(alpha: 0.25)
                : Colors.transparent,
          ),
          child: Text(e, style: kEmojiStyle.copyWith(fontSize: size)),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Material(
        color: tokens.surfaceHigh,
        borderRadius: BorderRadius.circular(30),
        elevation: 10,
        shadowColor: Colors.black54,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final e in kQuickReactions) emoji(e),
              GestureDetector(
                onTap: onMore,
                child: Container(
                  width: 38,
                  height: 38,
                  margin: const EdgeInsets.only(left: 2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                  child: Icon(Icons.add_rounded, color: tokens.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
