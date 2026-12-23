import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/services.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_sheet.dart';
import '../../core/logging/app_log.dart';
import '../../data/social_service.dart';
import 'widgets/chat_widgets.dart';

/// Pick friends to invite to this room. Only friends can be invited; they get a push and an
/// invite on their home screen, and join with one tap.
Future<void> showInviteFriendsSheet(
  BuildContext context,
  String roomId,
  Set<String> memberIds,
) {
  return showAppSheet<void>(
    context: context,
    builder: (_) => _InviteFriends(roomId: roomId, memberIds: memberIds),
  );
}

class _InviteFriends extends ConsumerStatefulWidget {
  const _InviteFriends({required this.roomId, required this.memberIds});

  final String roomId;
  final Set<String> memberIds;

  @override
  ConsumerState<_InviteFriends> createState() => _InviteFriendsState();
}

class _InviteFriendsState extends ConsumerState<_InviteFriends> {
  /// user id -> result of the invite ('invited', 'already_invited', ...), or 'busy'.
  final Map<String, String> _state = {};

  Future<void> _invite(FriendEntry friend) async {
    setState(() => _state[friend.userId] = 'busy');
    try {
      final result = await ref
          .read(socialServiceProvider)
          .inviteToRoom(widget.roomId, friend.userId);
      if (!mounted) return;
      setState(() => _state[friend.userId] = result);
      if (result == 'room_full') {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('This room is full (8 people).')),
          );
      }
    } catch (error) {
      AppLog.warn('invite', 'failed', error: error);
      if (!mounted) return;
      setState(() => _state.remove(friend.userId));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't send the invite. Try again.")),
        );
    }
  }

  Widget _trailing(FriendEntry friend) {
    final state = _state[friend.userId];
    if (widget.memberIds.contains(friend.userId) || state == 'already_member') {
      return const Text('In room');
    }
    return switch (state) {
      'busy' => const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      'invited' || 'already_invited' => const Text('Invited'),
      'room_full' => const Text('Room full'),
      _ => FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(72, 40)),
        onPressed: () => _invite(friend),
        child: const Text('Invite'),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final overview = ref.watch(friendOverviewProvider);
    final friends = overview.value?.friends ?? const <FriendEntry>[];
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Invite friends',
                style: theme.textTheme.headlineSmall,
              ),
            ),
            if (overview.isLoading && overview.value == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (friends.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'You have no friends yet. Add friends first, then you can invite them to rooms.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        context.push('/friends');
                      },
                      icon: const Icon(Icons.group_add_rounded),
                      label: const Text('Find friends'),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final f in friends)
                      ListTile(
                        leading: MemberAvatar(
                          name: f.name,
                          userId: f.userId,
                          size: 40,
                        ),
                        title: Text(f.name),
                        trailing: _trailing(f),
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
