import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/env.dart';
import '../../core/logging/app_log.dart';

/// Initializes the Supabase client once, before runApp.
///
/// The app still starts when settings are missing. The home screen then shows
/// a configuration error instead of crashing.
Future<void> initSupabase() async {
  if (!Env.isSupabaseConfigured) {
    AppLog.warn(
      'bootstrap',
      'SUPABASE_URL or SUPABASE_PUBLISHABLE_KEY is not set. '
          'Run with --dart-define-from-file=config/local.json',
    );
    return;
  }

  try {
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabasePublishableKey,
    );
    AppLog.info('bootstrap', 'Supabase initialized.');
  } catch (error, stackTrace) {
    AppLog.error(
      'bootstrap',
      'Supabase initialization failed',
      error: error,
      stackTrace: stackTrace,
    );
  }
}
