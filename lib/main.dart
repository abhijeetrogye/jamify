import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'app/app.dart';
import 'app/app_restart.dart';
import 'app/preferences.dart';
import 'app/services.dart';
import 'app/widgets/glass.dart';
import 'core/config/env.dart';
import 'core/error/global_error_handler.dart';
import 'data/local/app_database.dart';
import 'data/push_service.dart';
import 'services/supabase/supabase_bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installGlobalErrorHandlers();
  if (Env.isFirebaseConfigured) {
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: Env.firebaseApiKey,
        appId: Env.firebaseAppId,
        messagingSenderId: Env.firebaseSenderId,
        projectId: Env.firebaseProjectId,
      ),
    );
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
  }
  GlassPerformance.start();
  await initSupabase();

  final db = await AppDatabase.open();
  final deviceId = await _loadDeviceId();
  final prefs = await SharedPreferences.getInstance();

  runApp(
    AppRestart(
      child: ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          deviceIdProvider.overrideWithValue(deviceId),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const JamifyApp(),
      ),
    ),
  );
}

/// One id per install, kept in the documents folder. Lets a listening session
/// move to another device and back (MUS-19).
Future<String> _loadDeviceId() async {
  final dir = await getApplicationDocumentsDirectory();
  final file = File(p.join(dir.path, 'device_id.txt'));
  if (await file.exists()) {
    final existing = (await file.readAsString()).trim();
    if (existing.isNotEmpty) return existing;
  }
  final id = const Uuid().v4();
  await file.writeAsString(id);
  return id;
}
