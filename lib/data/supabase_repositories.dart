import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/env.dart';
import '../core/errors/app_failure.dart';
import '../core/result/result.dart';
import '../domain/room.dart';
import '../domain/validation.dart';
import 'repositories.dart';

class SupabaseAccountRepository implements AccountRepository {
  SupabaseAccountRepository(this._client);

  static const _tag = 'account';

  final SupabaseClient _client;

  static bool _googleReady = false;

  String? get _userId => _client.auth.currentUser?.id;

  @override
  Future<Result<AccountState>> loadState() => guardCall(_tag, () async {
    final user = _client.auth.currentUser;
    if (user == null || _client.auth.currentSession == null) {
      return AccountState.signedOut;
    }
    final row = await _client
        .from('profiles')
        .select('name, username')
        .eq('id', user.id)
        .maybeSingle();
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final suggested = (meta['full_name'] ?? meta['name']) as String?;
    return AccountState(
      signedIn: true,
      name: row?['name'] as String?,
      username: row?['username'] as String?,
      isGuest: user.isAnonymous,
      email: user.email,
      suggestedName: suggested,
    );
  });

  @override
  Future<Result<void>> signInAsGuest() => guardCall(_tag, () async {
    if (_client.auth.currentSession != null) return;
    try {
      await _client.auth.signInAnonymously();
    } on AuthException catch (error) {
      // Owner setting: Auth > Providers > Anonymous must be enabled.
      if (error.code == 'anonymous_provider_disabled') {
        throw const AppFailure(
          FailureKind.config,
          'Guest sign-in is not available yet. Please try again later.',
        );
      }
      throw _authFailure(error);
    }
  });

  @override
  Future<Result<bool>> signInWithGoogle() => guardCall(_tag, () async {
    if (!Env.isGoogleConfigured) {
      throw const AppFailure(
        FailureKind.config,
        'Google sign-in is not set up yet.',
      );
    }
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(serverClientId: Env.googleWebClientId);
      _googleReady = true;
    }
    final GoogleSignInAccount account;
    try {
      account = await google.authenticate(
        scopeHint: const ['email', 'profile'],
      );
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        return false;
      }
      // Common on Android when the OAuth client's SHA-1 is missing or wrong.
      final detail = error.description?.trim();
      throw AppFailure(
        FailureKind.unknown,
        detail != null && detail.isNotEmpty ? 'Google sign-in failed: $detail' : 'Google sign-in did not work. Check Play Services and that this app\'s SHA-1 is on the Android OAuth client.',
        cause: error,
      );
    }
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      // Typical on a release APK when the upload-key SHA-1 is missing from the
      // Google Cloud Android OAuth client (picker shows, then nothing useful).
      throw const AppFailure(
        FailureKind.config,
        'Google did not return a sign-in token. Add this app\'s release SHA-1 to the Android OAuth client in Google Cloud, and keep Skip nonce checks on in Supabase Auth > Google.',
      );
    }
    try {
      // idToken alone is enough with Skip nonce checks. Do not wait on access-token
      // scopes — that call can hang after the account picker on some phones.
      await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
    } on AuthException catch (error) {
      if (error.code == 'provider_disabled') {
        throw const AppFailure(
          FailureKind.config,
          'Google sign-in is not turned on yet.',
        );
      }
      throw _authFailure(error);
    }
    return true;
  });

  @override
  Future<Result<EmailOutcome>> signUpWithEmail(String email, String password) =>
      guardCall(_tag, () async {
        try {
          final response = await _client.auth.signUp(
            email: email.trim(),
            password: password,
          );
          // Confirmation on: no session until they open the email.
          if (response.session == null) {
            // An address that already has an account looks the same as a new one when
            // confirmation is on, but the identities list comes back empty.
            if (response.user?.identities?.isEmpty ?? false) {
              throw const AppFailure(
                FailureKind.auth,
                'That email already has an account. Sign in instead.',
              );
            }
            return EmailOutcome.confirmEmail;
          }
          return EmailOutcome.signedIn;
        } on AuthException catch (error) {
          throw _authFailure(error);
        }
      });

  @override
  Future<Result<void>> signInWithEmail(String email, String password) =>
      guardCall(_tag, () async {
        try {
          await _client.auth.signInWithPassword(
            email: email.trim(),
            password: password,
          );
        } on AuthException catch (error) {
          throw _authFailure(error);
        }
      });

  @override
  Future<Result<void>> sendPasswordReset(String email) =>
      guardCall(_tag, () async {
        try {
          await _client.auth.resetPasswordForEmail(email.trim());
        } on AuthException catch (error) {
          throw _authFailure(error);
        }
      });

  @override
  Future<Result<EmailOutcome>> linkEmail(
    String email,
    String password,
  ) => guardCall(_tag, () async {
    try {
      final response = await _client.auth.updateUser(
        UserAttributes(email: email.trim(), password: password),
      );
      // With confirmation on, the email becomes active once they open the link.
      final confirmed = response.user?.emailConfirmedAt != null;
      return confirmed ? EmailOutcome.signedIn : EmailOutcome.confirmEmail;
    } on AuthException catch (error) {
      throw _authFailure(error);
    }
  });

  @override
  Future<Result<void>> signOut() => guardCall(_tag, () async {
    try {
      if (_googleReady) await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Not signed in with Google: nothing to clear.
    }
    await _client.auth.signOut();
  });

  @override
  Future<Result<bool>> usernameAvailable(String username) =>
      guardCall(_tag, () async {
        final value = normalizeUsername(username);
        if (validateUsername(value) != null) return false;
        final ok = await _client.rpc(
          'username_available',
          params: {'p_username': value},
        );
        return ok == true;
      });

  @override
  Future<Result<ProfileSaveOutcome>> saveProfile(
    String name,
    String username,
  ) => guardCall(_tag, () async {
    final userId = _userId;
    if (userId == null) throw notSignedIn;
    await _client.from('profiles').upsert({'id': userId, 'name': name});
    return _setUsername(username);
  });

  @override
  Future<Result<ProfileSaveOutcome>> changeUsername(String username) =>
      guardCall(_tag, () async {
        if (_userId == null) throw notSignedIn;
        return _setUsername(username);
      });

  Future<ProfileSaveOutcome> _setUsername(String username) async {
    final status = await _client.rpc(
      'set_username',
      params: {'p_username': normalizeUsername(username)},
    );
    return switch (status) {
      'ok' => ProfileSaveOutcome.saved,
      'taken' => ProfileSaveOutcome.usernameTaken,
      _ => ProfileSaveOutcome.usernameInvalid,
    };
  }

  /// Sign-in errors in words people can act on.
  static AppFailure _authFailure(AuthException error) {
    final code = error.code ?? '';
    final text = error.message.toLowerCase();
    String message;
    if (code == 'invalid_credentials' || text.contains('invalid login')) {
      message = 'Wrong email or password.';
    } else if (code == 'email_not_confirmed' ||
        text.contains('not confirmed')) {
      message =
          'Confirm your email first. Open the link we sent you, then sign in.';
    } else if (code == 'user_already_exists' ||
        text.contains('already registered')) {
      message = 'That email already has an account. Sign in instead.';
    } else if (code == 'weak_password' || text.contains('password should')) {
      message = 'Choose a stronger password (at least 8 characters).';
    } else if (code == 'over_email_send_rate_limit' ||
        code == 'over_request_rate_limit') {
      message = 'Too many attempts. Wait a few minutes and try again.';
    } else if (code == 'email_provider_disabled' || code == 'signup_disabled') {
      message = 'Email sign-in is not turned on yet.';
    } else if (code == 'email_address_invalid' ||
        text.contains('invalid email')) {
      message = 'That email address is not valid.';
    } else if (code == 'same_password' || code == 'email_exists') {
      message = 'That email is already used by another account.';
    } else if (error.statusCode == '0' ||
        text.contains('socket') ||
        text.contains('failed host')) {
      message = "Can't reach the server. Check your connection and try again.";
    } else {
      message = 'Sign-in did not work. Please try again.';
    }
    return AppFailure(FailureKind.auth, message, cause: error);
  }
}

class SupabaseRoomsRepository implements RoomsRepository {
  SupabaseRoomsRepository(this._client);

  static const _tag = 'rooms';
  static const _roomColumns = 'id, code, last_activity_at';

  final SupabaseClient _client;

  @override
  Future<Result<List<Room>>> listRooms() => guardCall(_tag, () async {
    final rows = await _client
        .from('rooms')
        .select(_roomColumns)
        .order('last_activity_at', ascending: false);
    return rows.map(Room.fromRow).toList();
  });

  @override
  Future<Result<Room>> createRoom() => guardCall(_tag, () async {
    final rows = await _client.rpc('create_room');
    final row = (rows as List).single as Map<String, dynamic>;
    return Room(
      id: row['out_room_id'] as String,
      code: row['out_code'] as String,
      lastActivityAt: DateTime.now(),
    );
  });

  @override
  Future<Result<JoinResult>> joinRoom(String code) => guardCall(_tag, () async {
    final rows = await _client.rpc('join_room', params: {'p_code': code});
    final row = (rows as List).single as Map<String, dynamic>;
    return JoinResult(
      parseJoinOutcome(row['out_status'] as String),
      roomId: row['out_room_id'] as String?,
      code: row['out_code'] as String?,
    );
  });

  @override
  Future<Result<Room?>> fetchRoom(String roomId) => guardCall(_tag, () async {
    final row = await _client
        .from('rooms')
        .select(_roomColumns)
        .eq('id', roomId)
        .maybeSingle();
    return row == null ? null : Room.fromRow(row);
  });

  @override
  Future<Result<LeaveOutcome>> leaveRoom(String roomId) => guardCall(
    _tag,
    () async {
      final rows = await _client.rpc('leave_room', params: {'p_room': roomId});
      final row = (rows as List).single as Map<String, dynamic>;
      return parseLeaveOutcome(row['out_status'] as String);
    },
  );
}
