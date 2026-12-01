import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../core/result/result.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../../domain/validation.dart';

/// Setup for a new account (AUTH-2): the display name friends see and a unique username
/// that lets anyone find the person and send a friend request. Shown after any kind of
/// sign-in until both are saved.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key, this.state});

  /// What is already known (from Google, or a half finished setup). Optional.
  final AccountState? state;

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  Timer? _debounce;
  String? _nameError;
  String? _usernameError;
  bool _checking = false;
  bool? _available;
  bool _saving = false;
  bool _usernameEdited = false;

  @override
  void initState() {
    super.initState();
    final state = widget.state;
    final name = state?.name ?? state?.suggestedName;
    if (name != null) _name.text = name;
    final username = state?.username;
    if (username != null) {
      _username.text = username;
      _usernameEdited = true;
    } else if (name != null) {
      _username.text = suggestUsername(name);
    }
    if (_username.text.isNotEmpty) _scheduleCheck();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  void _onNameChanged(String value) {
    if (_nameError != null) setState(() => _nameError = null);
    // Suggest a username from the name until the person writes their own.
    if (!_usernameEdited) {
      _username.text = suggestUsername(value);
      _scheduleCheck();
    }
  }

  void _onUsernameChanged(String value) {
    _usernameEdited = true;
    _scheduleCheck();
  }

  void _scheduleCheck() {
    _debounce?.cancel();
    final value = normalizeUsername(_username.text);
    final problem = value.isEmpty ? null : validateUsername(value);
    setState(() {
      _available = null;
      _usernameError = problem;
      _checking = value.isNotEmpty && problem == null;
    });
    if (!_checking) return;
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      final result = await ref
          .read(accountRepositoryProvider)
          .usernameAvailable(value);
      if (!mounted || normalizeUsername(_username.text) != value) return;
      setState(() {
        _checking = false;
        switch (result) {
          case Ok<bool>(:final value):
            _available = value;
            if (!value) _usernameError = 'That username is taken.';
          case Err<bool>():
            // The save step checks again; do not block on a failed lookup.
            _available = null;
        }
      });
    });
  }

  Future<void> _save() async {
    final nameProblem = validateDisplayName(_name.text);
    final usernameProblem = validateUsername(_username.text);
    if (nameProblem != null || usernameProblem != null) {
      setState(() {
        _nameError = nameProblem;
        _usernameError = usernameProblem;
      });
      return;
    }

    setState(() {
      _nameError = null;
      _usernameError = null;
      _saving = true;
    });

    final result = await ref
        .read(accountRepositoryProvider)
        .saveProfile(
          normalizeDisplayName(_name.text),
          normalizeUsername(_username.text),
        );

    if (!mounted) return;
    switch (result) {
      case Ok<ProfileSaveOutcome>(:final value):
        switch (value) {
          case ProfileSaveOutcome.saved:
            // The entry screen rebuilds with the rooms list and disposes this screen.
            ref.invalidate(accountStateProvider);
          case ProfileSaveOutcome.usernameTaken:
            setState(() {
              _saving = false;
              _available = false;
              _usernameError = 'That username is taken.';
            });
          case ProfileSaveOutcome.usernameInvalid:
            setState(() {
              _saving = false;
              _usernameError = 'That username is not allowed. Try another.';
            });
        }
      case Err<ProfileSaveOutcome>(:final failure):
        setState(() {
          _saving = false;
          _nameError = failure.message;
        });
    }
  }

  Future<void> _useAnotherAccount() async {
    await ref.read(accountRepositoryProvider).signOut();
    if (mounted) ref.invalidate(accountStateProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final tokens = context.tokens;

    Widget? usernameStatus;
    if (_checking) {
      usernameStatus = const Padding(
        padding: EdgeInsets.all(15),
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    } else if (_available == true) {
      usernameStatus = Icon(Icons.check_rounded, color: tokens.success);
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 88),
                  Text('Your profile', style: textTheme.displayMedium),
                  const SizedBox(height: 12),
                  Text(
                    'This is how friends find you and see you in rooms.',
                    style: textTheme.bodyLarge?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 36),
                  TextField(
                    controller: _name,
                    enabled: !_saving,
                    maxLength: maxDisplayNameLength,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Name',
                      errorText: _nameError,
                      counterText: '',
                    ),
                    onChanged: _onNameChanged,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _username,
                    enabled: !_saving,
                    maxLength: maxUsernameLength + 1,
                    textInputAction: TextInputAction.done,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: 'Username',
                      prefixText: '@',
                      errorText: _usernameError,
                      helperText: _available == true
                          ? 'Available'
                          : 'Letters, numbers and _ · $minUsernameLength to $maxUsernameLength characters',
                      suffixIcon: usernameStatus,
                      counterText: '',
                    ),
                    onChanged: _onUsernameChanged,
                    onSubmitted: (_) => _saving ? null : _save(),
                  ),
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.onSurface,
                            ),
                          )
                        : const Text('Continue'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _saving ? null : _useAnotherAccount,
                    style: TextButton.styleFrom(
                      foregroundColor: tokens.textSecondary,
                    ),
                    child: const Text('Switch account'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
