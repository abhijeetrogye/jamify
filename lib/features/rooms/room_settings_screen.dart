import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/services.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/settings_group.dart';
import '../../core/result/result.dart';
import '../../data/avatar_directory.dart';
import '../../data/providers.dart';
import '../../domain/message_timer.dart';
import '../../domain/room.dart';
import '../player/player_overlay.dart';
import 'wallpapers.dart';
import 'widgets/chat_widgets.dart';

/// Room settings: disappearing messages (CHAT-9), mute (ROOM-6), leave (ROOM-5).
class RoomSettingsScreen extends ConsumerStatefulWidget {
  const RoomSettingsScreen({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<RoomSettingsScreen> createState() => _RoomSettingsScreenState();
}

class _RoomSettingsScreenState extends ConsumerState<RoomSettingsScreen> {
  bool _leaving = false;
  bool _loading = true;
  MessageTimer _timer = MessageTimer.off;
  bool _muted = false;
  bool _keepChat = false;
  String? _wallpaper;
  List<({String id, String name})> _members = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = ref.read(supabaseClientProvider);
    final userId = currentUserId();
    try {
      final room = await client
          .from('rooms')
          .select('message_ttl, keep_chat, wallpaper')
          .eq('id', widget.roomId)
          .maybeSingle();
      final memberRows = await client
          .from('room_members')
          .select('user_id')
          .eq('room_id', widget.roomId);
      final ids = [for (final r in memberRows) r['user_id'] as String];
      final profiles = ids.isEmpty
          ? <dynamic>[]
          : await client
                .from('profiles')
                .select('id, name, avatar_path')
                .inFilter('id', ids);
      AvatarDirectory.instance.putRows(profiles);
      final names = {
        for (final p in profiles)
          p['id'] as String: (p['name'] as String?) ?? 'Member',
      };
      // Always list every room_members row (not only profiles that came back), so
      // missing profile rows never hide people who are actually in the room.
      final members = [
        for (final id in ids) (id: id, name: names[id] ?? 'Member'),
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      final member = await client
          .from('room_members')
          .select('muted')
          .eq('room_id', widget.roomId)
          .eq('user_id', userId)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _timer = MessageTimer.fromInterval(room?['message_ttl'] as String?);
        _muted = member?['muted'] == true;
        _keepChat = room?['keep_chat'] == true;
        _wallpaper = room?['wallpaper'] as String?;
        _members = members;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Could not load room settings.');
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _setTimer(MessageTimer value) async {
    final previous = _timer;
    setState(() => _timer = value);
    try {
      await ref.read(musicServiceProvider).setRoomTtl(widget.roomId, value.ttl);
    } catch (_) {
      if (!mounted) return;
      setState(() => _timer = previous);
      _showMessage('Could not change the timer. Try again.');
    }
  }

  Future<void> _setKeepChat(bool value) async {
    final previous = _keepChat;
    setState(() => _keepChat = value);
    try {
      await ref
          .read(supabaseClientProvider)
          .rpc(
            'set_keep_chat',
            params: {'p_room': widget.roomId, 'p_keep': value},
          );
      if (!mounted) return;
      if (value) setState(() => _timer = MessageTimer.off);
    } catch (_) {
      if (!mounted) return;
      setState(() => _keepChat = previous);
      _showMessage('Could not change this. Try again.');
    }
  }

  Future<void> _pickWallpaper() async {
    await showWallpaperSheet(context, widget.roomId, _wallpaper);
    if (!mounted) return;
    final room = await ref
        .read(supabaseClientProvider)
        .from('rooms')
        .select('wallpaper')
        .eq('id', widget.roomId)
        .maybeSingle();
    if (mounted) setState(() => _wallpaper = room?['wallpaper'] as String?);
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: dialogInsets(),
        title: const Text('Clear this chat?'),
        content: const Text(
          'All messages in this room are removed from this phone only. Other people keep theirs, and new messages still arrive.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.errorColor,
              foregroundColor: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.night
                  : AppColors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(chatServiceProvider).clearChat(widget.roomId);
    if (mounted) _showMessage('Chat cleared on this phone');
  }

  Future<void> _setMuted(bool value) async {
    final previous = _muted;
    setState(() => _muted = value);
    try {
      await ref
          .read(supabaseClientProvider)
          .rpc(
            'set_room_muted',
            params: {'p_room': widget.roomId, 'p_muted': value},
          );
    } catch (_) {
      if (!mounted) return;
      setState(() => _muted = previous);
      _showMessage('Could not change notifications. Try again.');
    }
  }

  Future<void> _confirmLeave() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: dialogInsets(),
        title: const Text('Leave this room?'),
        content: const Text(
          'You will stop seeing this room. Its messages are removed from this device. You can rejoin later with the code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.errorColor,
              // White on the light-red dark-theme error is only 3:1 (style.md 6.8).
              foregroundColor: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.night
                  : AppColors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _leaving = true);
    final host = ref.read(playerHostProvider);
    if (host.listeningRoomId == widget.roomId) {
      await stopListeningByChoice(host);
    }
    final result = await ref
        .read(roomsRepositoryProvider)
        .leaveRoom(widget.roomId);
    if (!mounted) return;

    switch (result) {
      case Ok<LeaveOutcome>():
        await ref.read(chatServiceProvider).forgetRoom(widget.roomId);
        ref.invalidate(roomsListProvider);
        ref.invalidate(roomProvider(widget.roomId));
        if (mounted) context.go('/');
      case Err<LeaveOutcome>(:final failure):
        setState(() => _leaving = false);
        _showMessage(failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return Scaffold(
      appBar: AppBar(title: const Text('Room settings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const MiniPlayerSpacer(),
                const SettingsSectionTitle('Chat'),
                SettingsGroup(
                  children: [
                    SwitchListTile(
                      secondary: const SettingsTileIcon(
                        Icons.bookmark_added_rounded,
                      ),
                      title: const Text('Keep chat'),
                      subtitle: const Text(
                        'Messages are never removed by timers, and the room is not deleted when quiet. Everyone sees the change.',
                      ),
                      value: _keepChat,
                      onChanged: _setKeepChat,
                    ),
                    ListTile(
                      leading: const SettingsTileIcon(Icons.wallpaper_rounded),
                      title: const Text('Chat wallpaper'),
                      subtitle: const Text(
                        'Changes the background for everyone in this room.',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _pickWallpaper,
                    ),
                    ListTile(
                      leading: SettingsTileIcon(
                        Icons.cleaning_services_rounded,
                        color: tokens.errorColor,
                      ),
                      title: const Text('Clear chat'),
                      subtitle: const Text(
                        'Removes all messages from this phone only.',
                      ),
                      onTap: _confirmClear,
                    ),
                  ],
                ),
                if (_members.isNotEmpty) ...[
                  SettingsSectionTitle('Members  ·  ${_members.length}'),
                  SettingsGroup(
                    children: [
                      for (final m in _members)
                        ListTile(
                          leading: MemberAvatar(
                            name: m.name,
                            userId: m.id,
                            size: 40,
                          ),
                          title: Text(
                            m.id == currentUserId()
                                ? '${m.name} (you)'
                                : m.name,
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.push(
                            m.id == currentUserId()
                                ? '/profile'
                                : '/profile/${m.id}',
                          ),
                        ),
                    ],
                  ),
                ],
                const SettingsSectionTitle('Disappearing messages'),
                SettingsGroup(
                  children: [
                    RadioGroup<MessageTimer>(
                      groupValue: _timer,
                      onChanged: (value) {
                        if (value != null) _setTimer(value);
                      },
                      child: Column(
                        children: [
                          for (final option in MessageTimer.values)
                            RadioListTile<MessageTimer>(
                              title: Text(option.label),
                              value: option,
                              enabled: !_keepChat,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 10, 28, 0),
                  child: Text(
                    "${_keepChat ? 'Turn off Keep chat to use a timer. ' : ''}Applies to new messages. Everyone in the room sees a notice in the chat. Screenshots can't be blocked, and a device that is offline removes messages when it reconnects.",
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
                const SettingsSectionTitle('Notifications'),
                SettingsGroup(
                  children: [
                    SwitchListTile(
                      secondary: SettingsTileIcon(
                        _muted
                            ? Icons.notifications_off_rounded
                            : Icons.notifications_rounded,
                      ),
                      title: const Text('Mute notifications in this room'),
                      subtitle: const Text(
                        'You will not get push notifications for this room.',
                      ),
                      value: _muted,
                      onChanged: _setMuted,
                    ),
                  ],
                ),
                const SettingsSectionTitle('Membership'),
                SettingsGroup(
                  children: [
                    ListTile(
                      leading: SettingsTileIcon(
                        Icons.logout_rounded,
                        color: tokens.errorColor,
                      ),
                      title: Text(
                        'Leave room',
                        style: TextStyle(color: tokens.errorColor),
                      ),
                      subtitle: const Text(
                        'Removes you from this room. The room is deleted when the last member leaves.',
                      ),
                      enabled: !_leaving,
                      onTap: _leaving ? null : _confirmLeave,
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
