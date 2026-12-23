import 'package:jamify/core/errors/app_failure.dart';
import 'package:jamify/core/result/result.dart';
import 'package:jamify/data/repositories.dart';
import 'package:jamify/domain/room.dart';

/// In-memory account repository for widget tests. Signed in by default; pass
/// [signedIn] false to start at the sign-in screen.
class FakeAccountRepository implements AccountRepository {
  FakeAccountRepository({
    this.displayName,
    String? username,
    this.signedIn = true,
    this.stateFailure,
    Set<String>? takenUsernames,
  }) : username = username ?? (displayName == null ? null : 'tester'),
       takenUsernames = takenUsernames ?? {'taken_name'};

  String? displayName;
  String? username;
  bool signedIn;
  AppFailure? stateFailure;
  final Set<String> takenUsernames;

  String? savedName;
  String? savedUsername;
  bool guestSignedIn = false;
  String? emailSignedIn;
  bool signedOut = false;

  @override
  Future<Result<AccountState>> loadState() async {
    final failure = stateFailure;
    if (failure != null) return Err(failure);
    if (!signedIn) return const Ok(AccountState.signedOut);
    return Ok(
      AccountState(
        signedIn: true,
        name: displayName,
        username: username,
        isGuest: guestSignedIn,
      ),
    );
  }

  @override
  Future<Result<void>> signInAsGuest() async {
    signedIn = true;
    guestSignedIn = true;
    return const Ok<void>(null);
  }

  @override
  Future<Result<bool>> signInWithGoogle() async {
    signedIn = true;
    return const Ok(true);
  }

  @override
  Future<Result<EmailOutcome>> signUpWithEmail(
    String email,
    String password,
  ) async {
    emailSignedIn = email;
    signedIn = true;
    return const Ok(EmailOutcome.signedIn);
  }

  @override
  Future<Result<void>> signInWithEmail(String email, String password) async {
    emailSignedIn = email;
    signedIn = true;
    return const Ok<void>(null);
  }

  @override
  Future<Result<void>> sendPasswordReset(String email) async =>
      const Ok<void>(null);

  @override
  Future<Result<EmailOutcome>> linkEmail(String email, String password) async {
    emailSignedIn = email;
    return const Ok(EmailOutcome.signedIn);
  }

  @override
  Future<Result<void>> signOut() async {
    signedIn = false;
    signedOut = true;
    return const Ok<void>(null);
  }

  @override
  Future<Result<bool>> usernameAvailable(String username) async =>
      Ok(!takenUsernames.contains(username.toLowerCase()));

  @override
  Future<Result<ProfileSaveOutcome>> saveProfile(
    String name,
    String username,
  ) async {
    if (takenUsernames.contains(username.toLowerCase())) {
      return const Ok(ProfileSaveOutcome.usernameTaken);
    }
    savedName = name;
    savedUsername = username;
    displayName = name;
    this.username = username;
    return const Ok(ProfileSaveOutcome.saved);
  }

  @override
  Future<Result<ProfileSaveOutcome>> changeUsername(String username) async {
    this.username = username;
    return const Ok(ProfileSaveOutcome.saved);
  }
}

/// In-memory rooms repository for widget tests.
class FakeRoomsRepository implements RoomsRepository {
  FakeRoomsRepository({
    List<Room>? rooms,
    this.joinResult = const Ok(JoinResult(JoinOutcome.invalidCode)),
  }) : rooms = rooms ?? [];

  final List<Room> rooms;
  Result<JoinResult> joinResult;
  final List<String> joinedCodes = [];

  @override
  Future<Result<List<Room>>> listRooms() async => Ok(List.of(rooms));

  @override
  Future<Result<Room>> createRoom() async {
    final room = Room(
      id: 'new-room',
      code: '654321',
      lastActivityAt: DateTime.now(),
    );
    rooms.add(room);
    return Ok(room);
  }

  @override
  Future<Result<JoinResult>> joinRoom(String code) async {
    joinedCodes.add(code);
    return joinResult;
  }

  @override
  Future<Result<Room?>> fetchRoom(String roomId) async {
    for (final room in rooms) {
      if (room.id == roomId) return Ok(room);
    }
    return const Ok(null);
  }

  @override
  Future<Result<LeaveOutcome>> leaveRoom(String roomId) async {
    rooms.removeWhere((room) => room.id == roomId);
    return const Ok(LeaveOutcome.left);
  }
}

/// Failure used by tests that need a specific error message.
const AppFailure fakeNetworkFailure = AppFailure(
  FailureKind.network,
  "Can't reach the server. Check your connection and try again.",
);
