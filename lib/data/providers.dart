import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/env.dart';
import '../core/errors/app_failure.dart';
import '../core/result/result.dart';
import '../domain/room.dart';
import 'repositories.dart';
import 'supabase_repositories.dart';

/// Repositories read the Supabase client lazily, so nothing touches
/// Supabase.instance before initialization.
final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return SupabaseAccountRepository(Supabase.instance.client);
});

final roomsRepositoryProvider = Provider<RoomsRepository>((ref) {
  return SupabaseRoomsRepository(Supabase.instance.client);
});

/// Startup check: is there a session, and does the profile have a name and a username?
/// Invalidate after signing in, signing out, or saving the profile.
final accountStateProvider = FutureProvider<Result<AccountState>>((ref) async {
  try {
    return await ref.watch(accountRepositoryProvider).loadState();
  } catch (_) {
    // A build without --dart-define-from-file never initializes Supabase, so
    // explain that instead of crashing the first screen.
    if (Env.isSupabaseConfigured) rethrow;
    return const Err(
      AppFailure(
        FailureKind.config,
        'This build is missing server settings. Rebuild with config/local.json.',
      ),
    );
  }
});

/// The display name once setup is complete; null while the user still has to sign in or
/// finish setup. Screens that only need the name read this.
final entryProvider = FutureProvider<Result<String?>>((ref) async {
  final state = await ref.watch(accountStateProvider.future);
  return switch (state) {
    Ok<AccountState>(:final value) => Ok<String?>(
      value.ready ? value.name : null,
    ),
    Err<AccountState>(:final failure) => Err<String?>(failure),
  };
});

final roomsListProvider = FutureProvider.autoDispose<Result<List<Room>>>((ref) {
  return ref.watch(roomsRepositoryProvider).listRooms();
});

final roomProvider = FutureProvider.autoDispose.family<Result<Room?>, String>((
  ref,
  roomId,
) {
  return ref.watch(roomsRepositoryProvider).fetchRoom(roomId);
});
