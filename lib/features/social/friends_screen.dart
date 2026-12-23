import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/services.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/settings_group.dart';
import '../../core/logging/app_log.dart';
import '../../data/providers.dart';
import '../../data/social_service.dart';
import '../../domain/validation.dart';
import '../player/player_overlay.dart';
import '../rooms/widgets/chat_widgets.dart';

/// Friends: add by code, answer requests and room invites, open profiles (`/friends`).
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  final _code = TextEditingController();
  final _query = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  bool _looking = false;
  UserHit? _found;
  String? _notFound;
  List<UserHit> _hits = const [];
  String? _hitsMessage;

  @override
  void dispose() {
    _debounce?.cancel();
    _code.dispose();
    _query.dispose();
    super.dispose();
  }

  /// Live username search: waits for a short pause in typing.
  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final query = normalizeUsername(value);
    if (query.length < 2) {
      setState(() {
        _hits = const [];
        _hitsMessage = null;
        _looking = false;
      });
      return;
    }
    setState(() => _looking = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final hits = await ref.read(socialServiceProvider).searchUsers(query);
        if (!mounted || normalizeUsername(_query.text) != query) return;
        setState(() {
          _hits = hits;
          _hitsMessage = hits.isEmpty
              ? 'No one with a username starting "$query".'
              : null;
          _looking = false;
        });
      } catch (error) {
        AppLog.warn('friends', 'search failed', error: error);
        if (!mounted) return;
        setState(() {
          _hits = const [];
          _hitsMessage = "Couldn't search. Try again.";
          _looking = false;
        });
      }
    });
  }

  Future<void> _requestFromHit(UserHit hit) async {
    await _request(hit.userId);
    if (mounted) _onQueryChanged(_query.text);
  }

  Future<void> _acceptHit(UserHit hit) async {
    await _respond(hit.userId, true);
    if (mounted) _onQueryChanged(_query.text);
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _find() async {
    final code = _code.text.trim();
    if (code.length < 6 || _searching) {
      setState(() => _notFound = 'Enter the 8 character friend code.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _found = null;
      _notFound = null;
    });
    try {
      final found = await ref.read(socialServiceProvider).findByCode(code);
      if (!mounted) return;
      setState(() {
        _found = found;
        _notFound = found == null
            ? 'No one has that code. Check it and try again.'
            : null;
      });
    } catch (error) {
      AppLog.warn('friends', 'find failed', error: error);
      if (mounted) setState(() => _notFound = "Couldn't search. Try again.");
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _request(String userId) async {
    try {
      final result = await ref.read(socialServiceProvider).sendRequest(userId);
      if (!mounted) return;
      _toast(switch (result) {
        'sent' => 'Friend request sent',
        'accepted' => 'You are now friends',
        'already_requested' => 'Request already sent',
        'already_friends' => 'You are already friends',
        _ => "Couldn't send the request",
      });
      setState(() {
        _found = null;
        _code.clear();
      });
      ref.invalidate(friendOverviewProvider);
    } catch (error) {
      AppLog.warn('friends', 'request failed', error: error);
      if (mounted) _toast("Couldn't send the request. Try again.");
    }
  }

  Future<void> _respond(String userId, bool accept) async {
    try {
      await ref.read(socialServiceProvider).respond(userId, accept: accept);
      if (mounted) _toast(accept ? 'You are now friends' : 'Request declined');
      ref.invalidate(friendOverviewProvider);
    } catch (error) {
      AppLog.warn('friends', 'respond failed', error: error);
      if (mounted) _toast('Something went wrong. Try again.');
    }
  }

  Future<void> _cancel(String userId) async {
    try {
      await ref.read(socialServiceProvider).remove(userId);
      ref.invalidate(friendOverviewProvider);
    } catch (error) {
      AppLog.warn('friends', 'cancel failed', error: error);
      if (mounted) _toast('Something went wrong. Try again.');
    }
  }

  Future<void> _answerInvite(RoomInviteEntry invite, bool accept) async {
    try {
      final result = await ref
          .read(socialServiceProvider)
          .respondToInvite(invite.id, accept: accept);
      ref.invalidate(roomInvitesProvider);
      if (!mounted) return;
      switch (result.status) {
        case 'joined' || 'already_member':
          ref.invalidate(roomsListProvider);
          if (result.roomId != null) {
            await ref.read(autoJoinProvider).catchUp(roomId: result.roomId);
            if (!mounted) return;
            context.push('/rooms/${result.roomId}');
          }
        case 'room_full':
          _toast('That room is full (8 people).');
        case 'declined':
          _toast('Invite declined');
        default:
          _toast('That invite is no longer available.');
      }
    } catch (error) {
      AppLog.warn('friends', 'invite answer failed', error: error);
      if (mounted) _toast('Something went wrong. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final overview = ref.watch(friendOverviewProvider);
    final invites =
        ref.watch(roomInvitesProvider).value ?? const <RoomInviteEntry>[];
    final data = overview.value ?? const FriendOverview();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
        actions: [
          IconButton(
            tooltip: 'My profile and friend code',
            icon: const Icon(Icons.badge_outlined),
            onPressed: () => context.push('/profile'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(friendOverviewProvider);
          ref.invalidate(roomInvitesProvider);
          await ref.read(friendOverviewProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            const MiniPlayerSpacer(),
            if (invites.isNotEmpty) ...[
              const SettingsSectionTitle('Room invites'),
              SettingsGroup(
                children: [
                  for (final invite in invites)
                    ListTile(
                      leading: MemberAvatar(
                        name: invite.inviterName,
                        userId: invite.inviterId,
                        size: 40,
                      ),
                      title: Text('Room ${invite.displayCode}'),
                      subtitle: Text('${invite.inviterName} invited you'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Decline',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => _answerInvite(invite, false),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(64, 40),
                            ),
                            onPressed: () => _answerInvite(invite, true),
                            child: const Text('Join'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            const SettingsSectionTitle('Find people'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: _onQueryChanged,
                decoration: InputDecoration(
                  labelText: 'Username',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _looking
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : (_query.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  _query.clear();
                                  _onQueryChanged('');
                                },
                              )),
                ),
              ),
            ),
            if (_hitsMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
                child: Text(
                  _hitsMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            if (_hits.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SettingsGroup(
                  children: [
                    for (final hit in _hits)
                      ListTile(
                        leading: MemberAvatar(
                          name: hit.name,
                          userId: hit.userId,
                          size: 40,
                        ),
                        title: Text(hit.name),
                        subtitle: Text('@${hit.username ?? ''}'),
                        onTap: () => context.push('/profile/${hit.userId}'),
                        trailing: switch (hit.relation) {
                          'friends' => const Text('Friends'),
                          'outgoing' => const Text('Requested'),
                          'incoming' => FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(72, 40),
                            ),
                            onPressed: () => _acceptHit(hit),
                            child: const Text('Accept'),
                          ),
                          _ => FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(72, 40),
                            ),
                            onPressed: () => _requestFromHit(hit),
                            child: const Text('Add'),
                          ),
                        },
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                  title: const Text('Have a friend code?'),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _code,
                            maxLength: 8,
                            textCapitalization: TextCapitalization.characters,
                            textInputAction: TextInputAction.search,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp('[A-Za-z0-9]'),
                              ),
                            ],
                            onSubmitted: (_) => _find(),
                            decoration: const InputDecoration(
                              labelText: 'Friend code',
                              counterText: '',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(80, 56),
                          ),
                          onPressed: _searching ? null : _find,
                          child: _searching
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Find'),
                        ),
                      ],
                    ),
                    if (_notFound != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _notFound!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: tokens.errorColor,
                            ),
                          ),
                        ),
                      ),
                    if (_found != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: MemberAvatar(
                          name: _found!.name,
                          userId: _found!.userId,
                          size: 40,
                        ),
                        title: Text(_found!.name),
                        subtitle: _found!.username == null
                            ? null
                            : Text('@${_found!.username}'),
                        onTap: () => context.push('/profile/${_found!.userId}'),
                        trailing: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(72, 40),
                          ),
                          onPressed: () => _request(_found!.userId),
                          child: const Text('Add'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (data.incoming.isNotEmpty) ...[
              SettingsSectionTitle('Requests  ·  ${data.incoming.length}'),
              SettingsGroup(
                children: [
                  for (final f in data.incoming)
                    ListTile(
                      leading: MemberAvatar(
                        name: f.name,
                        userId: f.userId,
                        size: 40,
                      ),
                      title: Text(f.name),
                      subtitle: Text(
                        f.bio?.isNotEmpty == true
                            ? f.bio!
                            : 'Wants to be your friend',
                      ),
                      onTap: () => context.push('/profile/${f.userId}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Decline',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => _respond(f.userId, false),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(72, 40),
                            ),
                            onPressed: () => _respond(f.userId, true),
                            child: const Text('Accept'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            SettingsSectionTitle('Your friends  ·  ${data.friends.length}'),
            if (overview.isLoading && overview.value == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (data.friends.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 4, 28, 0),
                child: Text(
                  'Nobody here yet. Search a username above, or open Have a friend code.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              )
            else
              SettingsGroup(
                children: [
                  for (final f in data.friends)
                    ListTile(
                      leading: Consumer(
                        builder: (context, ref, _) {
                          final online =
                              ref.watch(onlineUsersProvider).value ??
                              const <String>{};
                          return MemberAvatar(
                            name: f.name,
                            userId: f.userId,
                            size: 40,
                            online: online.contains(f.userId) ? true : null,
                          );
                        },
                      ),
                      title: Text(f.name),
                      subtitle: f.username != null
                          ? Text('@${f.username}')
                          : null,
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/profile/${f.userId}'),
                    ),
                ],
              ),
            if (data.outgoing.isNotEmpty) ...[
              SettingsSectionTitle('Sent requests  ·  ${data.outgoing.length}'),
              SettingsGroup(
                children: [
                  for (final f in data.outgoing)
                    ListTile(
                      leading: MemberAvatar(
                        name: f.name,
                        userId: f.userId,
                        size: 40,
                      ),
                      title: Text(f.name),
                      subtitle: const Text('Waiting for them to accept'),
                      onTap: () => context.push('/profile/${f.userId}'),
                      trailing: TextButton(
                        onPressed: () => _cancel(f.userId),
                        child: const Text('Cancel'),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
