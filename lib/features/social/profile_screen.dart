import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/services.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/settings_group.dart';
import '../../core/logging/app_log.dart';
import '../../core/result/result.dart';
import '../../data/avatar_directory.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../../data/social_service.dart';
import '../../domain/validation.dart';
import '../player/player_overlay.dart';
import '../rooms/widgets/chat_widgets.dart';

/// Profile of someone else, with the friend actions that fit the relation.
final profileCardProvider = FutureProvider.autoDispose
    .family<ProfileCard?, String>((ref, userId) {
      ref.watch(socialTickProvider);
      return ref.watch(socialServiceProvider).profileCard(userId);
    });

/// `/profile` is your own profile (edit); `/profile/:id` is someone else's.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.userId});

  final String? userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = currentUserId();
    if (userId == null || userId == me) return const _MyProfile();
    return _OtherProfile(userId: userId!);
  }
}

// -----------------------------------------------------------------------------
// My profile
// -----------------------------------------------------------------------------

class _MyProfile extends ConsumerStatefulWidget {
  const _MyProfile();

  @override
  ConsumerState<_MyProfile> createState() => _MyProfileState();
}

class _MyProfileState extends ConsumerState<_MyProfile> {
  final _name = TextEditingController();
  final _bio = TextEditingController();
  final _username = TextEditingController();
  String? _code;
  bool _loading = true;
  bool _saving = false;
  bool _uploading = false;
  String _savedName = '';
  String _savedBio = '';
  String _savedUsername = '';
  String? _usernameError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _username.dispose();
    super.dispose();
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load() async {
    final social = ref.read(socialServiceProvider);
    try {
      final profile = await social.myProfile();
      final code = await social.myFriendCode();
      if (!mounted) return;
      setState(() {
        _savedName = (profile?['name'] as String?) ?? '';
        _savedBio = (profile?['bio'] as String?) ?? '';
        _savedUsername = (profile?['username'] as String?) ?? '';
        _name.text = _savedName;
        _bio.text = _savedBio;
        _username.text = _savedUsername;
        _code = code;
        _loading = false;
      });
    } catch (error) {
      AppLog.warn('profile', 'load failed', error: error);
      if (!mounted) return;
      setState(() => _loading = false);
      _toast("Couldn't load your profile.");
    }
  }

  bool get _dirty =>
      _name.text.trim() != _savedName ||
      _bio.text.trim() != _savedBio ||
      normalizeUsername(_username.text) != _savedUsername;

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      _toast('Your name cannot be empty.');
      return;
    }
    final username = normalizeUsername(_username.text);
    final usernameChanged = username != _savedUsername;
    if (usernameChanged) {
      final problem = validateUsername(username);
      if (problem != null) {
        setState(() => _usernameError = problem);
        return;
      }
    }
    setState(() {
      _saving = true;
      _usernameError = null;
    });
    try {
      if (usernameChanged) {
        final result = await ref
            .read(accountRepositoryProvider)
            .changeUsername(username);
        if (!mounted) return;
        final outcome = switch (result) {
          Ok<ProfileSaveOutcome>(:final value) => value,
          Err<ProfileSaveOutcome>() => null,
        };
        if (outcome != ProfileSaveOutcome.saved) {
          setState(() {
            _saving = false;
            _usernameError = switch (outcome) {
              ProfileSaveOutcome.usernameTaken => 'That username is taken.',
              ProfileSaveOutcome.usernameInvalid =>
                'That username is not allowed. Try another.',
              _ => "Couldn't save the username. Try again.",
            };
          });
          return;
        }
        _savedUsername = username;
      }
      await ref
          .read(socialServiceProvider)
          .updateProfile(name: name, bio: _bio.text.trim());
      if (!mounted) return;
      setState(() {
        _savedName = name;
        _savedBio = _bio.text.trim();
        _saving = false;
      });
      ref.invalidate(accountStateProvider);
      HapticFeedback.lightImpact();
      _toast('Profile saved');
    } catch (error) {
      AppLog.warn('profile', 'save failed', error: error);
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(
        "Couldn't save. Check your name (1 to 30 characters) and try again.",
      );
    }
  }

  Future<void> _pickPicture() async {
    if (_uploading) return;
    setState(() => _uploading = true);
    try {
      final file = await ref.read(mediaServiceProvider).pickAvatar();
      if (file == null) {
        // User closed the gallery.
        return;
      }
      await ref.read(socialServiceProvider).setAvatar(file);
      HapticFeedback.lightImpact();
      if (mounted) _toast('Picture updated');
    } catch (error) {
      AppLog.warn('profile', 'avatar failed', error: error);
      if (!mounted) return;
      final msg = error.toString();
      if (msg.contains('avatar_too_large')) {
        _toast('That photo is too large. Try a smaller one.');
      } else if (msg.contains('empty_avatar')) {
        _toast("Couldn't read that photo. Try another.");
      } else if (msg.contains('Row level security') ||
          msg.contains('403') ||
          msg.contains('Unauthorized')) {
        _toast("Couldn't upload — sign in again and try once more.");
      } else {
        _toast("Couldn't update your picture. Try again.");
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _removePicture() async {
    setState(() => _uploading = true);
    try {
      await ref.read(socialServiceProvider).removeAvatar();
    } catch (error) {
      AppLog.warn('profile', 'avatar remove failed', error: error);
      if (mounted) _toast("Couldn't remove your picture. Try again.");
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final me = currentUserId();
    return Scaffold(
      appBar: AppBar(title: const Text('Your profile')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                const MiniPlayerSpacer(),
                const SizedBox(height: 16),
                Center(
                  child: Stack(
                    children: [
                      ListenableBuilder(
                        listenable: Listenable.merge([
                          _name,
                          AvatarDirectory.instance,
                        ]),
                        builder: (context, _) {
                          final hasPic =
                              AvatarDirectory.instance.pathOf(me) != null;
                          return GestureDetector(
                            onTap: hasPic
                                ? () => openAvatarViewer(
                                    context,
                                    name: _name.text,
                                    userId: me,
                                  )
                                : null,
                            child: MemberAvatar(
                              name: _name.text,
                              userId: me,
                              size: 112,
                            ),
                          );
                        },
                      ),
                      if (_uploading)
                        const Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0x88000000),
                            ),
                            child: Center(
                              child: SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Material(
                          color: AppColors.navy,
                          shape: const CircleBorder(
                            side: BorderSide(color: Colors.black26),
                          ),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _pickPicture,
                            child: const Padding(
                              padding: EdgeInsets.all(10),
                              child: Icon(
                                Icons.photo_camera_rounded,
                                color: Colors.white,
                                size: 20,
                                semanticLabel: 'Change picture',
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ListenableBuilder(
                  listenable: AvatarDirectory.instance,
                  builder: (context, _) =>
                      AvatarDirectory.instance.pathOf(me) != null
                      ? Center(
                          child: TextButton(
                            onPressed: _uploading ? null : _removePicture,
                            child: const Text('Remove picture'),
                          ),
                        )
                      : const SizedBox(height: 12),
                ),
                const SettingsSectionTitle('About you'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      TextField(
                        controller: _name,
                        maxLength: 30,
                        textCapitalization: TextCapitalization.words,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Name',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _username,
                        maxLength: maxUsernameLength + 1,
                        autocorrect: false,
                        enableSuggestions: false,
                        onChanged: (_) => setState(() => _usernameError = null),
                        decoration: InputDecoration(
                          labelText: 'Username',
                          prefixText: '@',
                          counterText: '',
                          errorText: _usernameError,
                          helperText: 'Friends find you with this.',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _bio,
                        maxLength: 80,
                        minLines: 1,
                        maxLines: 2,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Bio',
                          hintText: 'A line about you',
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving || !_dirty ? null : _save,
                          child: Text(_saving ? 'Saving' : 'Save changes'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SettingsSectionTitle('Friend code'),
                SettingsGroup(
                  children: [
                    ListTile(
                      leading: const SettingsTileIcon(Icons.qr_code_2_rounded),
                      title: Text(
                        _code ?? '',
                        style: theme.textTheme.titleLarge?.copyWith(
                          letterSpacing: 3,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text('Share it so friends can find you.'),
                      trailing: IconButton(
                        tooltip: 'Copy',
                        icon: const Icon(Icons.copy_rounded),
                        onPressed: _code == null
                            ? null
                            : () async {
                                await Clipboard.setData(
                                  ClipboardData(
                                    text:
                                        'Add me on Jamify with my friend code: $_code',
                                  ),
                                );
                                if (mounted) _toast('Friend code copied');
                              },
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 10, 28, 0),
                  child: Text(
                    'Only your name, picture and bio are visible to others. Your friend code lets people send you a request; nobody gets in without your OK.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SettingsGroup(
                  children: [
                    ListTile(
                      leading: const SettingsTileIcon(Icons.group_rounded),
                      title: const Text('Friends'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/friends'),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

// -----------------------------------------------------------------------------
// Someone else
// -----------------------------------------------------------------------------

class _OtherProfile extends ConsumerStatefulWidget {
  const _OtherProfile({required this.userId});

  final String userId;

  @override
  ConsumerState<_OtherProfile> createState() => _OtherProfileState();
}

class _OtherProfileState extends ConsumerState<_OtherProfile> {
  bool _busy = false;

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<String?> Function(SocialService s) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final message = await action(ref.read(socialServiceProvider));
      if (message != null && mounted) _toast(message);
      ref.invalidate(profileCardProvider(widget.userId));
      ref.invalidate(friendOverviewProvider);
    } catch (error) {
      AppLog.warn('profile', 'action failed', error: error);
      if (mounted) _toast('Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmRemove(String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: dialogInsets(),
        title: Text('Remove $name?'),
        content: const Text(
          'You will no longer be friends. You can send a new request later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run((s) async {
      await s.remove(widget.userId);
      return 'Removed';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final card = ref.watch(profileCardProvider(widget.userId));
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: card.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text("Couldn't load this profile.")),
        data: (c) {
          if (c == null) {
            return const Center(child: Text('This person is not available.'));
          }
          final since = c.createdAt;
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              const MiniPlayerSpacer(),
              const SizedBox(height: 20),
              Center(
                child: ListenableBuilder(
                  listenable: AvatarDirectory.instance,
                  builder: (context, _) {
                    final hasPic =
                        AvatarDirectory.instance.pathOf(c.userId) != null;
                    return GestureDetector(
                      onTap: hasPic
                          ? () => openAvatarViewer(
                              context,
                              name: c.name,
                              userId: c.userId,
                            )
                          : null,
                      child: MemberAvatar(
                        name: c.name,
                        userId: c.userId,
                        size: 112,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: Text(c.name, style: theme.textTheme.headlineMedium),
              ),
              if ((c.username ?? '').isNotEmpty)
                Center(
                  child: Text(
                    '@${c.username}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: tokens.accent,
                    ),
                  ),
                ),
              if ((c.bio ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 6, 32, 0),
                  child: Text(
                    c.bio!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  [
                    if (c.sharedRooms > 0)
                      '${c.sharedRooms} ${c.sharedRooms == 1 ? 'room' : 'rooms'} together',
                    if (since != null) 'Joined ${since.year}',
                  ].join('  ·  '),
                  style: theme.textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _Actions(
                  card: c,
                  busy: _busy,
                  onRun: _run,
                  onRemove: () => _confirmRemove(c.name),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.card,
    required this.busy,
    required this.onRun,
    required this.onRemove,
  });

  final ProfileCard card;
  final bool busy;
  final Future<void> Function(Future<String?> Function(SocialService s) action)
  onRun;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final id = card.userId;
    switch (card.relation) {
      case 'friends':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _FriendsBadge(),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: busy ? null : onRemove,
              icon: const Icon(Icons.person_remove_alt_1_rounded),
              label: const Text('Remove friend'),
            ),
          ],
        );
      case 'outgoing':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FilledButton(onPressed: null, child: Text('Request sent')),
            const SizedBox(height: 10),
            TextButton(
              onPressed: busy
                  ? null
                  : () => onRun((s) async {
                      await s.remove(id);
                      return 'Request canceled';
                    }),
              child: const Text('Cancel request'),
            ),
          ],
        );
      case 'incoming':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => onRun((s) async {
                      await s.respond(id, accept: true);
                      return 'You are now friends';
                    }),
              icon: const Icon(Icons.check_rounded),
              label: const Text('Accept request'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: busy
                  ? null
                  : () => onRun((s) async {
                      await s.respond(id, accept: false);
                      return 'Request declined';
                    }),
              child: const Text('Decline'),
            ),
          ],
        );
      default:
        return FilledButton.icon(
          onPressed: busy
              ? null
              : () => onRun((s) async {
                  final result = await s.sendRequest(id);
                  return switch (result) {
                    'sent' => 'Friend request sent',
                    'accepted' => 'You are now friends',
                    'already_requested' => 'Request already sent',
                    'already_friends' => 'You are already friends',
                    _ => "Couldn't send the request",
                  };
                }),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('Add friend'),
        );
    }
  }
}

class _FriendsBadge extends StatelessWidget {
  const _FriendsBadge();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: tokens.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle_rounded, color: tokens.accent, size: 20),
          const SizedBox(width: 8),
          Text(
            'Friends',
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: tokens.accent),
          ),
        ],
      ),
    );
  }
}

/// Full-screen profile picture (WhatsApp-style), or no-op when they have none.
void openAvatarViewer(
  BuildContext context, {
  required String name,
  required String userId,
}) {
  final url = AvatarDirectory.instance.urlFor(
    AvatarDirectory.instance.pathOf(userId),
  );
  if (url == null) return;
  Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black87,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (context, animation, _) => FadeTransition(
        opacity: animation,
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            title: Text(name, style: const TextStyle(color: Colors.white)),
          ),
          body: Center(
            child: InteractiveViewer(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    MemberAvatar(name: name, userId: userId, size: 160),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
