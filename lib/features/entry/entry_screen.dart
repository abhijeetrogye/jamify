import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/services.dart';
import '../../app/widgets/message_view.dart';
import '../../core/result/result.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';
import '../auth/sign_in_screen.dart';
import '../rooms/rooms_screen.dart';
import '../welcome/welcome_screen.dart';

/// Start screen (route `/`). Not signed in: sign-in options. Signed in without a name or
/// username: the setup screen. Everyone else: the rooms list (AUTH-1, AUTH-2).
class EntryScreen extends ConsumerWidget {
  const EntryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(accountStateProvider);

    // Push starts once setup is done (token registration needs a session). It is a no-op
    // until Firebase is configured.
    ref.listen(accountStateProvider, (previous, next) {
      if (next case AsyncData(value: Ok<AccountState>(:final value))
          when value.ready) {
        ref.read(pushServiceProvider).start();
      }
    });

    return entry.when(
      // Saving a profile or changing the username refreshes the state without a spinner.
      skipLoadingOnReload: true,
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        body: MessageView(
          icon: Icons.error_outline,
          message: 'Something went wrong. Please try again.',
          actionLabel: 'Try again',
          onAction: () => ref.invalidate(accountStateProvider),
        ),
      ),
      data: (result) => switch (result) {
        Ok<AccountState>(:final value) =>
          !value.signedIn
              ? const SignInScreen()
              : value.ready
              ? const RoomsScreen()
              : WelcomeScreen(state: value),
        Err<AccountState>(:final failure) => Scaffold(
          body: MessageView(
            icon: Icons.cloud_off_outlined,
            message: failure.message,
            actionLabel: 'Try again',
            onAction: () => ref.invalidate(accountStateProvider),
          ),
        ),
      },
    );
  }
}
