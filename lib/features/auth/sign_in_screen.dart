import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../core/config/env.dart';
import '../../core/result/result.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../../domain/validation.dart';

enum _Step { choose, email }

/// First screen for someone who is not signed in: Google, email, or a guest account.
/// Every path ends at the setup screen (name and username) or, for returning people, home.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Step _step = _Step.choose;
  bool _creating = true;
  bool _hidePassword = true;
  bool _busy = false;
  String? _emailError;
  String? _passwordError;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  AccountRepository get _account => ref.read(accountRepositoryProvider);

  void _done() => ref.invalidate(accountStateProvider);

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() => _run(() async {
    final result = await _account.signInWithGoogle();
    if (!mounted) return;
    switch (result) {
      case Ok<bool>(:final value):
        if (value) {
          _done();
        } else {
          // User closed the picker — stay quiet. Real failures use Err below.
          setState(() => _error = null);
        }
      case Err<bool>(:final failure):
        setState(() => _error = failure.message);
    }
  });

  Future<void> _guest() => _run(() async {
    final result = await _account.signInAsGuest();
    if (!mounted) return;
    switch (result) {
      case Ok<void>():
        _done();
      case Err<void>(:final failure):
        setState(() => _error = failure.message);
    }
  });

  Future<void> _submitEmail() async {
    final emailError = validateEmail(_email.text);
    final passwordError = _creating
        ? validatePassword(_password.text)
        : (_password.text.isEmpty ? 'Enter your password.' : null);
    setState(() {
      _emailError = emailError;
      _passwordError = passwordError;
    });
    if (emailError != null || passwordError != null) return;

    await _run(() async {
      if (_creating) {
        final result = await _account.signUpWithEmail(
          _email.text,
          _password.text,
        );
        if (!mounted) return;
        switch (result) {
          case Ok<EmailOutcome>(:final value):
            if (value == EmailOutcome.signedIn) {
              _done();
            } else {
              setState(() {
                _creating = false;
                _password.clear();
                _notice =
                    'We sent a link to ${_email.text.trim()}. Open it, then sign in here.';
              });
            }
          case Err<EmailOutcome>(:final failure):
            setState(() => _error = failure.message);
        }
      } else {
        final result = await _account.signInWithEmail(
          _email.text,
          _password.text,
        );
        if (!mounted) return;
        switch (result) {
          case Ok<void>():
            _done();
          case Err<void>(:final failure):
            setState(() => _error = failure.message);
        }
      }
    });
  }

  Future<void> _forgot() async {
    final emailError = validateEmail(_email.text);
    if (emailError != null) {
      setState(() => _emailError = 'Enter your email above first.');
      return;
    }
    await _run(() async {
      final result = await _account.sendPasswordReset(_email.text);
      if (!mounted) return;
      switch (result) {
        case Ok<void>():
          setState(
            () => _notice =
                'If ${_email.text.trim()} has an account, a reset link is on its way.',
          );
        case Err<void>(:final failure):
          setState(() => _error = failure.message);
      }
    });
  }

  void _back() => setState(() {
    _step = _Step.choose;
    _error = null;
    _notice = null;
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final email = _step == _Step.email;

    return PopScope(
      canPop: !email,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && email) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: email
                          ? SizedBox(
                              height: 48,
                              child: IconButton(
                                tooltip: 'Back',
                                onPressed: _busy ? null : _back,
                                icon: const Icon(Icons.arrow_back_rounded),
                                style: IconButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                ),
                              ),
                            )
                          : Image.asset(
                              dark
                                  ? 'assets/brand/monogram_dark.png'
                                  : 'assets/brand/monogram_light.png',
                              height: 88,
                              filterQuality: FilterQuality.high,
                              semanticLabel: 'Jamify logo',
                            ),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      email
                          ? (_creating ? 'Join Jamify' : 'Welcome back')
                          : 'Music is better together.',
                      style: theme.textTheme.displayMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      email
                          ? (_creating
                                ? 'Use an email you can open. Your rooms and friends stay with it.'
                                : 'Use the email and password you joined with.')
                          : 'Chat, trade voice notes, and hear the same song at the same moment as your friends.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: context.tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 36),
                    if (email) ..._emailForm(context) else ..._choose(context),
                    if (_notice != null) ...[
                      const SizedBox(height: 16),
                      _Banner(text: _notice!, error: false),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      _Banner(text: _error!, error: true),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _spinner(Color color) => SizedBox(
    width: 18,
    height: 18,
    child: CircularProgressIndicator(strokeWidth: 2, color: color),
  );

  List<Widget> _choose(BuildContext context) {
    final theme = Theme.of(context);
    return [
      if (Env.isGoogleConfigured) ...[
        OutlinedButton(
          onPressed: _busy ? null : _google,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const _GoogleMark(),
              const SizedBox(width: 12),
              const Text('Continue with Google'),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
      FilledButton(
        onPressed: _busy ? null : () => setState(() => _step = _Step.email),
        child: const Text('Use email'),
      ),
      const SizedBox(height: 24),
      Row(
        children: [
          Expanded(child: Divider(color: context.tokens.outline)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text('or', style: theme.textTheme.bodySmall),
          ),
          Expanded(child: Divider(color: context.tokens.outline)),
        ],
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: _busy ? null : _guest,
        style: TextButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: theme.colorScheme.onSurface,
        ),
        child: _busy
            ? _spinner(theme.colorScheme.onSurface)
            : const Text('Try it as a guest'),
      ),
      Text(
        'No sign-up. It stays on this phone until you add an email.',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall,
      ),
    ];
  }

  List<Widget> _emailForm(BuildContext context) {
    final theme = Theme.of(context);
    return [
      TextField(
        controller: _email,
        enabled: !_busy,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
        decoration: InputDecoration(labelText: 'Email', errorText: _emailError),
        onChanged: (_) {
          if (_emailError != null) setState(() => _emailError = null);
        },
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _password,
        enabled: !_busy,
        obscureText: _hidePassword,
        textInputAction: TextInputAction.done,
        autofillHints: [
          _creating ? AutofillHints.newPassword : AutofillHints.password,
        ],
        decoration: InputDecoration(
          labelText: 'Password',
          helperText: _creating
              ? 'At least $minPasswordLength characters'
              : null,
          errorText: _passwordError,
          suffixIcon: IconButton(
            tooltip: _hidePassword ? 'Show password' : 'Hide password',
            icon: Icon(
              _hidePassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
            onPressed: () => setState(() => _hidePassword = !_hidePassword),
          ),
        ),
        onChanged: (_) {
          if (_passwordError != null) setState(() => _passwordError = null);
        },
        onSubmitted: (_) => _busy ? null : _submitEmail(),
      ),
      if (!_creating)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _busy ? null : _forgot,
            child: const Text('Forgot password?'),
          ),
        )
      else
        const SizedBox(height: 20),
      const SizedBox(height: 4),
      FilledButton(
        onPressed: _busy ? null : _submitEmail,
        child: _busy
            ? _spinner(theme.colorScheme.onSurface)
            : Text(_creating ? 'Create account' : 'Sign in'),
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: _busy
            ? null
            : () => setState(() {
                _creating = !_creating;
                _error = null;
                _notice = null;
                _passwordError = null;
              }),
        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44)),
        child: Text(_creating ? 'I already have an account' : 'I\'m new here'),
      ),
    ];
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.error});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = error ? tokens.errorColor : tokens.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.outline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            error
                ? Icons.error_outline_rounded
                : Icons.mark_email_read_outlined,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

/// A plain "G" in the four Google colors. The official artwork is not bundled.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) => const SweepGradient(
        colors: [
          Color(0xFF4285F4),
          Color(0xFF34A853),
          Color(0xFFFBBC05),
          Color(0xFFEA4335),
          Color(0xFF4285F4),
        ],
        stops: [0, 0.3, 0.5, 0.75, 1],
      ).createShader(rect),
      child: const Text(
        'G',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
