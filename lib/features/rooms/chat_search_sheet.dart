import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_sheet.dart';
import '../../data/local/app_database.dart';
import '../../domain/emoji_text.dart';
import 'room_controller.dart';
import 'widgets/chat_widgets.dart';

/// Search inside this room's chat (messages on this phone). Returns the id of the message
/// the user picked, so the chat can scroll to it.
Future<String?> showChatSearch(
  BuildContext context,
  RoomController controller,
  String Function(String userId) nameOf,
) {
  return showAppSheet<String>(
    context: context,
    tall: true,
    builder: (_) => _ChatSearch(controller: controller, nameOf: nameOf),
  );
}

class _ChatSearch extends StatefulWidget {
  const _ChatSearch({required this.controller, required this.nameOf});

  final RoomController controller;
  final String Function(String userId) nameOf;

  @override
  State<_ChatSearch> createState() => _ChatSearchState();
}

class _ChatSearchState extends State<_ChatSearch> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<LocalMessage> _results = const [];
  String _lastQuery = '';
  bool _searching = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => _run(value));
  }

  Future<void> _run(String value) async {
    final q = value.trim();
    if (q.isEmpty) {
      setState(() {
        _results = const [];
        _lastQuery = '';
      });
      return;
    }
    setState(() => _searching = true);
    final found = await widget.controller.search(q);
    if (!mounted || _query.text.trim() != q) return;
    setState(() {
      _results = found;
      _lastQuery = q;
      _searching = false;
    });
  }

  String _time(LocalMessage m) {
    final t = DateTime.fromMillisecondsSinceEpoch(
      m.serverCreatedMs ?? m.createdLocalMs,
    );
    final now = DateTime.now();
    final hm =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (t.year == now.year && t.month == now.month && t.day == now.day) {
      return hm;
    }
    return '${t.day}/${t.month}/${t.year % 100}  $hm';
  }

  /// The text with the matching part in bold.
  TextSpan _highlight(
    String text,
    String query,
    TextStyle base,
    TextStyle bold,
  ) {
    final lower = text.toLowerCase();
    final q = query.toLowerCase();
    final spans = <TextSpan>[];
    var from = 0;
    while (q.isNotEmpty) {
      final at = lower.indexOf(q, from);
      if (at < 0) break;
      if (at > from) spans.add(TextSpan(text: text.substring(from, at)));
      spans.add(TextSpan(text: text.substring(at, at + q.length), style: bold));
      from = at + q.length;
    }
    if (from < text.length) spans.add(TextSpan(text: text.substring(from)));
    return TextSpan(style: base, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final base = theme.textTheme.bodyMedium!;
    final bold = base.copyWith(
      color: tokens.accent,
      fontWeight: FontWeight.w800,
    );
    final keyboard = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _query,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _onChanged,
              onSubmitted: _run,
              decoration: InputDecoration(
                hintText: 'Search this chat',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _query.clear();
                          _run('');
                        },
                      ),
              ),
            ),
          ),
          Expanded(
            child: _lastQuery.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'Find messages, file names and captions.\nSearches the chat saved on this phone.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ),
                  )
                : _results.isEmpty
                ? Center(
                    child: Text(
                      _searching ? 'Searching' : 'No messages found',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  )
                : ListView.separated(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: _results.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, indent: 72),
                    itemBuilder: (context, i) {
                      final m = _results[i];
                      final text = m.mediaName != null && m.type == 'file'
                          ? m.mediaName!
                          : m.body;
                      return ListTile(
                        leading: MemberAvatar(
                          name: widget.nameOf(m.userId),
                          userId: m.userId,
                          size: 40,
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.nameOf(m.userId),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(_time(m), style: theme.textTheme.bodySmall),
                          ],
                        ),
                        subtitle: Text.rich(
                          _highlight(
                            normalizeEmoji(text),
                            _lastQuery,
                            base,
                            bold,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => Navigator.of(context).pop(m.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
