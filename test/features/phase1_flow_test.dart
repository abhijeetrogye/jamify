import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/app/preferences.dart';
import 'package:jamify/core/errors/app_failure.dart';
import 'package:jamify/core/result/result.dart';
import 'package:jamify/data/providers.dart';
import 'package:jamify/domain/room.dart';
import 'package:jamify/features/entry/entry_screen.dart';
import 'package:jamify/features/rooms/rooms_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';

late SharedPreferences _prefs;

Widget _app(FakeAccountRepository account, FakeRoomsRepository rooms) {
  return ProviderScope(
    overrides: [
      accountRepositoryProvider.overrideWithValue(account),
      roomsRepositoryProvider.overrideWithValue(rooms),
      sharedPreferencesProvider.overrideWithValue(_prefs),
    ],
    // Reduced motion stops the looping home glow, so pumpAndSettle can settle.
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: const EntryScreen(),
    ),
  );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('entry', () {
    testWidgets('new user sees the welcome screen', (tester) async {
      await tester.pumpWidget(
        _app(FakeAccountRepository(), FakeRoomsRepository()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your profile'), findsOneWidget);
      expect(find.byType(RoomsScreen), findsNothing);
    });

    testWidgets('returning user goes straight to the rooms list', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(FakeAccountRepository(displayName: 'Ana'), FakeRoomsRepository()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RoomsScreen), findsOneWidget);
      expect(find.text('Your profile'), findsNothing);
    });

    testWidgets('shows a readable message when the account check fails', (
      tester,
    ) async {
      final account = FakeAccountRepository(
        stateFailure: const AppFailure(
          FailureKind.config,
          'Sign-in is not available yet. Please try again later.',
        ),
      );
      await tester.pumpWidget(_app(account, FakeRoomsRepository()));
      await tester.pumpAndSettle();

      expect(
        find.text('Sign-in is not available yet. Please try again later.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('someone who is signed out sees the sign-in options', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(FakeAccountRepository(signedIn: false), FakeRoomsRepository()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Use email'), findsOneWidget);
      expect(find.text('Try it as a guest'), findsOneWidget);
      expect(find.byType(RoomsScreen), findsNothing);
    });

    testWidgets('continuing as a guest leads to the setup screen', (
      tester,
    ) async {
      final account = FakeAccountRepository(signedIn: false);
      await tester.pumpWidget(_app(account, FakeRoomsRepository()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Try it as a guest'));
      await tester.pumpAndSettle();

      expect(account.guestSignedIn, isTrue);
      expect(find.text('Your profile'), findsOneWidget);
    });

    testWidgets('email sign-in validates before calling the server', (
      tester,
    ) async {
      final account = FakeAccountRepository(signedIn: false);
      await tester.pumpWidget(_app(account, FakeRoomsRepository()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Use email'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'not-an-email');
      await tester.enterText(find.byType(TextField).last, 'short');
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Use at least 8 characters.'), findsOneWidget);
      expect(account.emailSignedIn, isNull);
    });

    testWidgets('email sign-in with good details opens the setup screen', (
      tester,
    ) async {
      final account = FakeAccountRepository(signedIn: false);
      await tester.pumpWidget(_app(account, FakeRoomsRepository()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Use email'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'ana@example.com');
      await tester.enterText(find.byType(TextField).last, 'a-long-password');
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(account.emailSignedIn, 'ana@example.com');
      expect(find.text('Your profile'), findsOneWidget);
    });
  });

  group('welcome', () {
    testWidgets('rejects a one-character name without saving', (tester) async {
      final account = FakeAccountRepository();
      await tester.pumpWidget(_app(account, FakeRoomsRepository()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'A');
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Use at least 2 characters.'), findsOneWidget);
      expect(account.savedName, isNull);
    });

    testWidgets('refuses a username that is taken', (tester) async {
      final account = FakeAccountRepository();
      await tester.pumpWidget(_app(account, FakeRoomsRepository()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Ana');
      await tester.enterText(find.byType(TextField).last, 'taken_name');
      await tester.pumpAndSettle();

      expect(find.text('That username is taken.'), findsOneWidget);
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(account.savedUsername, isNull);
      expect(find.byType(RoomsScreen), findsNothing);
    });

    testWidgets('rejects a username with spaces or symbols', (tester) async {
      final account = FakeAccountRepository();
      await tester.pumpWidget(_app(account, FakeRoomsRepository()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Ana');
      await tester.enterText(find.byType(TextField).last, 'ana smith!');
      await tester.pumpAndSettle();

      expect(
        find.text('Use only letters, numbers, and underscores.'),
        findsOneWidget,
      );
      expect(account.savedUsername, isNull);
    });

    testWidgets('saves a valid name and opens the rooms list', (tester) async {
      final account = FakeAccountRepository();
      await tester.pumpWidget(_app(account, FakeRoomsRepository()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '  Ana  ');
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(account.savedName, 'Ana');
      expect(account.savedUsername, 'ana');
      expect(find.byType(RoomsScreen), findsOneWidget);
    });
  });

  group('rooms list', () {
    testWidgets('lists the rooms the user belongs to', (tester) async {
      final rooms = FakeRoomsRepository(
        rooms: [Room(id: 'r1', code: '048213', lastActivityAt: DateTime.now())],
      );
      await tester.pumpWidget(
        _app(FakeAccountRepository(displayName: 'Ana'), rooms),
      );
      await tester.pumpAndSettle();

      expect(find.text('048 213'), findsOneWidget);
    });

    testWidgets('shows an empty state when there are no rooms', (tester) async {
      await tester.pumpWidget(
        _app(FakeAccountRepository(displayName: 'Ana'), FakeRoomsRepository()),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Nothing playing yet'), findsOneWidget);
    });
  });

  group('join by code', () {
    Future<void> openJoinDialog(WidgetTester tester) async {
      await tester.tap(find.text('Join with code'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'rejects input that is not six digits, without calling the server',
      (tester) async {
        final rooms = FakeRoomsRepository();
        await tester.pumpWidget(
          _app(FakeAccountRepository(displayName: 'Ana'), rooms),
        );
        await tester.pumpAndSettle();
        await openJoinDialog(tester);

        await tester.enterText(find.byType(TextField), '12');
        await tester.tap(find.text('Join'));
        await tester.pumpAndSettle();

        expect(find.text('Enter the 6-digit code.'), findsOneWidget);
        expect(rooms.joinedCodes, isEmpty);
      },
    );

    testWidgets('sends the code without spaces', (tester) async {
      final rooms = FakeRoomsRepository();
      await tester.pumpWidget(
        _app(FakeAccountRepository(displayName: 'Ana'), rooms),
      );
      await tester.pumpAndSettle();
      await openJoinDialog(tester);

      await tester.enterText(find.byType(TextField), '048 213');
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();

      expect(rooms.joinedCodes, ['048213']);
      expect(
        find.text('No room matches that code. Check it and try again.'),
        findsOneWidget,
      );
    });

    testWidgets('shows the lockout message after too many attempts', (
      tester,
    ) async {
      final rooms = FakeRoomsRepository(
        joinResult: const Ok(JoinResult(JoinOutcome.tooManyAttempts)),
      );
      await tester.pumpWidget(
        _app(FakeAccountRepository(displayName: 'Ana'), rooms),
      );
      await tester.pumpAndSettle();
      await openJoinDialog(tester);

      await tester.enterText(find.byType(TextField), '111111');
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();

      expect(
        find.text('Too many wrong codes. Wait 10 minutes and try again.'),
        findsOneWidget,
      );
    });

    testWidgets('shows the full-room message', (tester) async {
      final rooms = FakeRoomsRepository(
        joinResult: const Ok(JoinResult(JoinOutcome.roomFull)),
      );
      await tester.pumpWidget(
        _app(FakeAccountRepository(displayName: 'Ana'), rooms),
      );
      await tester.pumpAndSettle();
      await openJoinDialog(tester);

      await tester.enterText(find.byType(TextField), '222222');
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();

      expect(find.text('This room is full (8 members).'), findsOneWidget);
    });
  });
}
