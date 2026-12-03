import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_restart.dart';
import '../../app/preferences.dart';
import '../../app/services.dart';
import '../calls/call_controller.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/settings_group.dart';
import '../../core/result/result.dart';
import '../../data/avatar_directory.dart';
import '../../data/providers.dart';
import '../../data/push_service.dart';
import '../../data/repositories.dart';
import '../auth/link_email_sheet.dart';
import '../player/player_overlay.dart';
import '../rooms/widgets/chat_widgets.dart';

/// App settings: notification permission and the glass switch (style.md 5.3, ux.md 2.7).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  PushStatus? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back from the system settings screen should show the new state.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final status = await ref.read(pushServiceProvider).status();
    try {
      await ref
          .read(socialServiceProvider)
          .myProfile(); // hydrates AvatarDirectory
    } catch (_) {
      // Avatar is optional on this screen.
    }
    if (mounted) setState(() => _status = status);
  }

  Future<void> _enable() async {
    await ref.read(pushServiceProvider).requestPermissionAndRegister();
    await _refresh();
  }

  Future<void> _openSettings() async {
    await ref.read(pushServiceProvider).openSystemNotificationSettings();
  }

  bool _signingOut = false;

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _linkEmail() async {
    final outcome = await showLinkEmailSheet(context);
    if (outcome == null || !mounted) return;
    ref.invalidate(accountStateProvider);
    _toast(
      outcome == EmailOutcome.confirmEmail
          ? 'Check your inbox and open the link to finish adding your email.'
          : 'Email added. Your account is safe.',
    );
  }

  Future<void> _signOut(bool guest) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: dialogInsets(),
        title: const Text('Sign out?'),
        content: Text(
          guest
              ? 'This guest account has no email. If you sign out, its friends, rooms and username are lost for good. Add an email first to keep it.'
              : 'Messages saved on this phone are removed. Your account, friends and rooms stay safe, and they come back when you sign in again.',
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
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _signingOut = true);
    final host = ref.read(playerHostProvider);
    final calls = ref.read(callControllerProvider);
    final push = ref.read(pushServiceProvider);
    final account = ref.read(accountRepositoryProvider);
    final db = ref.read(appDatabaseProvider);
    if (calls.phase != CallPhase.idle) await calls.hangUp();
    if (host.listeningRoomId != null) {
      await host.stopListening(writePause: true);
    }
    await push.unregister();
    final result = await account.signOut();
    if (!mounted) return;
    if (result is Err<void>) {
      setState(() => _signingOut = false);
      _toast(result.failure.message);
      return;
    }
    await db.wipe();
    AvatarDirectory.instance.clear();
    playerOverlayActive.value = false;
    if (mounted) AppRestart.restart(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduce = ref.watch(reduceGlassProvider);
    final status = _status;
    final name = switch (ref.watch(entryProvider).value) {
      Ok<String?>(:final value) => value,
      _ => null,
    };
    final account = switch (ref.watch(accountStateProvider).value) {
      Ok<AccountState>(:final value) => value,
      _ => null,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const MiniPlayerSpacer(),
          if (name != null && name.isNotEmpty)
            _ProfileCard(
              name: name,
              userId: currentUserId(),
              onTap: () => context.push('/profile'),
            ),
          const SettingsSectionTitle('People'),
          SettingsGroup(
            children: [
              ListTile(
                leading: const SettingsTileIcon(Icons.group_rounded),
                title: const Text('Friends'),
                subtitle: const Text(
                  'Requests, people you know, and your code.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/friends'),
              ),
            ],
          ),
          const SettingsSectionTitle('Account'),
          SettingsGroup(
            children: [
              ListTile(
                leading: SettingsTileIcon(
                  account?.isGuest == true
                      ? Icons.person_outline_rounded
                      : Icons.verified_user_rounded,
                ),
                title: Text(
                  account == null
                      ? 'Checking...'
                      : account.isGuest
                      ? 'Guest account'
                      : (account.email ?? 'Signed in with Google'),
                ),
                subtitle: Text(
                  account?.username == null
                      ? 'No username yet'
                      : '@${account!.username}',
                ),
              ),
              if (account?.isGuest == true)
                ListTile(
                  leading: const SettingsTileIcon(Icons.shield_outlined),
                  title: const Text('Keep your account'),
                  subtitle: const Text(
                    'Add an email so you can sign in again.',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _linkEmail,
                ),
              ListTile(
                leading: SettingsTileIcon(
                  Icons.logout_rounded,
                  color: context.tokens.errorColor,
                ),
                title: Text(
                  'Sign out',
                  style: TextStyle(color: context.tokens.errorColor),
                ),
                enabled: !_signingOut,
                onTap: _signingOut
                    ? null
                    : () => _signOut(account?.isGuest == true),
              ),
            ],
          ),
          const SettingsSectionTitle('Notifications'),
          SettingsGroup(
            children: [
              if (status == null)
                const ListTile(title: Text('Checking...'))
              else
                ListTile(
                  leading: const SettingsTileIcon(Icons.notifications_rounded),
                  title: const Text('New message alerts'),
                  subtitle: Text(_describe(status)),
                  trailing: _trailing(status),
                ),
              // Optional tip, only in settings and only when alerts are on (ux.md 2.7).
              if (status == PushStatus.granted)
                ListTile(
                  leading: const SettingsTileIcon(Icons.battery_saver_rounded),
                  title: const Text('Alerts arrive late?'),
                  subtitle: const Text(
                    'Some phones hold back alerts. Let Jamify run in the background to fix that.',
                  ),
                  trailing: OutlinedButton(
                    onPressed: () =>
                        ref.read(pushServiceProvider).openBatterySettings(),
                    child: const Text('Open'),
                  ),
                ),
            ],
          ),
          const SettingsSectionTitle('Music'),
          SettingsGroup(
            children: [
              SwitchListTile(
                secondary: const SettingsTileIcon(Icons.graphic_eq_rounded),
                title: const Text('Join music automatically'),
                subtitle: const Text(
                  'Music starts on this phone as soon as someone in your rooms presses play.',
                ),
                value: ref.watch(autoJoinMusicProvider),
                onChanged: (value) =>
                    ref.read(autoJoinMusicProvider.notifier).set(value),
              ),
            ],
          ),
          const SettingsSectionTitle('Appearance'),
          SettingsGroup(
            children: [
              ListTile(
                leading: const SettingsTileIcon(Icons.contrast_rounded),
                title: const Text('Theme'),
                subtitle: Text(switch (ref.watch(themeModeProvider)) {
                  ThemeMode.light => 'Light',
                  ThemeMode.dark => 'Dark',
                  ThemeMode.system => 'Match the phone',
                }),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('System'),
                      icon: Icon(Icons.phone_android_rounded, size: 16),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode_outlined, size: 16),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode_outlined, size: 16),
                    ),
                  ],
                  selected: {ref.watch(themeModeProvider)},
                  onSelectionChanged: (value) =>
                      ref.read(themeModeProvider.notifier).set(value.first),
                  showSelectedIcon: false,
                ),
              ),
              SwitchListTile(
                secondary: const SettingsTileIcon(Icons.blur_off_rounded),
                title: const Text('Reduce glass effects'),
                subtitle: const Text(
                  'Solid panels instead of frosted glass. Easier on older phones.',
                ),
                value: reduce,
                onChanged: (value) =>
                    ref.read(reduceGlassProvider.notifier).set(value),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Center(
            child: Opacity(
              opacity: 0.7,
              child: Image.asset(
                theme.brightness == Brightness.dark
                    ? 'assets/brand/monogram_dark.png'
                    : 'assets/brand/monogram_light.png',
                height: 36,
                semanticLabel: 'Jamify logo',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Jamify',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge?.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  String _describe(PushStatus status) => switch (status) {
    PushStatus.unsupported => 'Not available in this build.',
    PushStatus.notDetermined =>
      'Off. Turn on to hear about new messages in your rooms.',
    PushStatus.granted => 'On. You are not notified for your own messages, muted rooms, or rooms you are active in.',
    PushStatus.denied => 'Off for Jamify in system settings.',
  };

  Widget? _trailing(PushStatus status) => switch (status) {
    PushStatus.unsupported => null,
    PushStatus.notDetermined => FilledButton.tonal(
      onPressed: _enable,
      child: const Text('Enable'),
    ),
    PushStatus.granted => const Icon(Icons.check_circle_outline),
    PushStatus.denied => OutlinedButton(
      onPressed: _openSettings,
      child: const Text('Open settings'),
    ),
  };
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.name,
    required this.userId,
    required this.onTap,
  });

  final String name;
  final String userId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
        child: Row(
          children: [
            MemberAvatar(name: name, userId: userId, size: 56),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Your profile',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: tokens.textSecondary),
          ],
        ),
      ),
    );
  }
}
