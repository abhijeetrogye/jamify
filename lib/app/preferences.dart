import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Overridden in main.dart with the opened preferences store.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider is overridden in main.dart',
  );
});

/// Settings > Appearance: system, light, or dark. Defaults to following the phone.
class ThemeModePref extends Notifier<ThemeMode> {
  static const _key = 'theme_mode';

  @override
  ThemeMode build() {
    final raw = ref.read(sharedPreferencesProvider).getString(_key);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> set(ThemeMode value) async {
    state = value;
    final raw = switch (value) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await ref.read(sharedPreferencesProvider).setString(_key, raw);
  }
}

final themeModeProvider = NotifierProvider<ThemeModePref, ThemeMode>(
  ThemeModePref.new,
);

/// Settings > "Reduce glass effects" (style.md section 5.3). Solid surfaces instead of glass.
class ReduceGlass extends Notifier<bool> {
  static const _key = 'reduce_glass';

  @override
  bool build() => ref.read(sharedPreferencesProvider).getBool(_key) ?? false;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(sharedPreferencesProvider).setBool(_key, value);
  }
}

final reduceGlassProvider = NotifierProvider<ReduceGlass, bool>(
  ReduceGlass.new,
);

/// Settings > "Join music automatically": start playing as soon as someone in your rooms does.
class AutoJoinMusic extends Notifier<bool> {
  static const _key = 'auto_join_music';

  @override
  bool build() => ref.read(sharedPreferencesProvider).getBool(_key) ?? true;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(sharedPreferencesProvider).setBool(_key, value);
  }
}

final autoJoinMusicProvider = NotifierProvider<AutoJoinMusic, bool>(
  AutoJoinMusic.new,
);
