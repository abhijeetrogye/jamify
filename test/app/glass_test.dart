import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/app/preferences.dart';
import 'package:jamify/app/theme/app_theme.dart';
import 'package:jamify/app/widgets/glass.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Widget> _app({required bool reduce}) async {
  SharedPreferences.setMockInitialValues({'reduce_glass': reduce});
  final prefs = await SharedPreferences.getInstance();
  return ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      home: const Scaffold(
        body: Glass(
          tint: Color(0x8C1A1B1F),
          child: SizedBox(width: 200, height: 80, child: Text('Surface')),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('glass blurs the backdrop by default', (tester) async {
    await tester.pumpWidget(await _app(reduce: false));
    await tester.pump();

    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('Surface'), findsOneWidget);
  });

  testWidgets('"Reduce glass effects" swaps glass for a solid surface', (
    tester,
  ) async {
    await tester.pumpWidget(await _app(reduce: true));
    await tester.pump();

    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Surface'), findsOneWidget);
  });
}
