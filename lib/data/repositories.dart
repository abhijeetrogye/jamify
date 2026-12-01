import '../core/errors/app_failure.dart';
import '../core/logging/app_log.dart';
import '../core/result/result.dart';
import '../domain/room.dart';
import '../services/supabase/failure_mapper.dart';

/// Interfaces the UI depends on. Supabase implementations live in
/// supabase_repositories.dart; tests use fakes.

/// Where the person is in sign-in and setup.
class AccountState {
  const AccountState({
    required this.signedIn,
    this.name,
    this.username,
    this.isGuest = false,
    this.email,
    this.suggestedName,
  });

  static const signedOut = AccountState(signedIn: false);

  final bool signedIn;
  final String? name;
  final String? username;

  /// Signed in without an email or Google account (anonymous).
  final bool isGuest;
  final String? email;

  /// Name from the Google account, to prefill the setup screen.
  final String? suggestedName;

  /// Signed in, with a display name and a username.
  bool get ready =>
      signedIn &&
      (name?.isNotEmpty ?? false) &&
      (username?.isNotEmpty ?? false);
}

/// Result of creating an account or linking an email.
enum EmailOutcome {
  /// Signed in now.
  signedIn,

  /// A confirmation email was sent. They must open it, then sign in.
  confirmEmail,
}

/// Result of saving the profile at setup.
enum ProfileSaveOutcome { saved, usernameTaken, usernameInvalid }

abstract interface class AccountRepository {
  /// Reads the session and the profile. Never signs in by itself.
  Future<Result<AccountState>> loadState();

  /// Signs in without an account (anonymous). Sessions persist (AUTH-3).
  Future<Result<void>> signInAsGuest();

  /// Native Google account picker. False when the person closed it.
  Future<Result<bool>> signInWithGoogle();

  Future<Result<EmailOutcome>> signUpWithEmail(String email, String password);

  Future<Result<void>> signInWithEmail(String email, String password);

  /// Sends a "reset your password" email.
  Future<Result<void>> sendPasswordReset(String email);

  /// Adds an email and password to the current guest account, keeping its friends and rooms.
  Future<Result<EmailOutcome>> linkEmail(String email, String password);

  Future<Result<void>> signOut();

  /// True when nobody else has the username (and it is allowed).
  Future<Result<bool>> usernameAvailable(String username);

  /// Saves the name and the unique username together.
  Future<Result<ProfileSaveOutcome>> saveProfile(String name, String username);

  /// Changes only the username of a finished profile.
  Future<Result<ProfileSaveOutcome>> changeUsername(String username);
}

abstract interface class RoomsRepository {
  /// Rooms the signed-in user belongs to (ROOM-3). RLS limits the result.
  Future<Result<List<Room>>> listRooms();

  Future<Result<Room>> createRoom();

  Future<Result<JoinResult>> joinRoom(String code);

  /// Null when the room does not exist or the user is not a member.
  Future<Result<Room?>> fetchRoom(String roomId);

  Future<Result<LeaveOutcome>> leaveRoom(String roomId);
}

/// Runs a backend call and turns any error into a [Result]. Shared by the
/// Supabase implementations.
Future<Result<T>> guardCall<T>(String tag, Future<T> Function() action) async {
  try {
    return Ok(await action());
  } catch (error, stack) {
    final failure = mapToFailure(error);
    AppLog.error(
      tag,
      'Backend call failed: ${failure.kind.name}',
      error: error,
      stackTrace: stack,
    );
    return Err(failure);
  }
}

/// Used when a call needs a signed-in user but there is none.
const AppFailure notSignedIn = AppFailure(
  FailureKind.auth,
  'Your session has expired. Please sign in again.',
);
