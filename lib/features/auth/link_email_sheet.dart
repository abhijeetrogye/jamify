import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../core/result/result.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../../domain/validation.dart';

/// Adds an email and password to a guest account, so it survives a lost phone or a reinstall.
/// Returns the outcome when it worked, or null when it was closed.
Future<EmailOutcome?> showLinkEmailSheet(BuildContext context) {
  return showModalBottomSheet<EmailOutcome>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const _LinkEmailSheet(),
  );
}

class _LinkEmailSheet extends ConsumerStatefulWidget {
  const _LinkEmailSheet();

  @override
  ConsumerState<_LinkEmailSheet> createState() => _LinkEmailSheetState();
}

class _LinkEmailSheetState extends ConsumerState<_LinkEmailSheet> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hide = true;
  bool _busy = false;
  String? _emailError;
  String? _passwordError;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final emailError = validateEmail(_email.text);
    final passwordError = validatePassword(_password.text);
    setState(() {
      _emailError = emailError;
      _passwordError = passwordError;
      _error = null;
    });
    if (emailError != null || passwordError != null) return;

    setState(() => _busy = true);
    final result = await ref
        .read(accountRepositoryProvider)
        .linkEmail(_email.text, _password.text);
    if (!mounted) return;
    switch (result) {
      case Ok<EmailOutcome>(:final value):
        Navigator.of(context).pop(value);
      case Err<EmailOutcome>(:final failure):
        setState(() {
          _busy = false;
          _error = failure.message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Keep your account', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Sign in on any phone and keep the same friends, rooms and username.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Email',
                errorText: _emailError,
              ),
              onChanged: (_) {
                if (_emailError != null) setState(() => _emailError = null);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              enabled: !_busy,
              obscureText: _hide,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Password',
                helperText: 'At least $minPasswordLength characters',
                errorText: _passwordError,
                suffixIcon: IconButton(
                  tooltip: _hide ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _hide
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
              onChanged: (_) {
                if (_passwordError != null) {
                  setState(() => _passwordError = null);
                }
              },
              onSubmitted: (_) => _busy ? null : _submit(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tokens.errorColor,
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}
