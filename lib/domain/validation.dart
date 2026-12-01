/// Input rules shared by the UI. The database enforces the same limits
/// (profiles name check 2 to 24; room code is six digits).
library;

const int minDisplayNameLength = 2;
const int maxDisplayNameLength = 24;
const int roomCodeLength = 6;

/// Returns an error message, or null when the name is valid. Trims spaces first.
String? validateDisplayName(String raw) {
  final name = raw.trim();
  if (name.length < minDisplayNameLength) {
    return 'Use at least $minDisplayNameLength characters.';
  }
  if (name.length > maxDisplayNameLength) {
    return 'Use at most $maxDisplayNameLength characters.';
  }
  return null;
}

/// Trimmed display name. Call only after [validateDisplayName] passes.
String normalizeDisplayName(String raw) => raw.trim();

const int minUsernameLength = 3;
const int maxUsernameLength = 20;
const int minPasswordLength = 8;

/// Lowercase, without a leading @. Call before [validateUsername].
String normalizeUsername(String raw) {
  final value = raw.trim().toLowerCase();
  return value.startsWith('@') ? value.substring(1) : value;
}

/// Returns an error message, or null when the username is allowed
/// (3 to 20 letters, digits, or underscores). The database enforces the same rule.
String? validateUsername(String raw) {
  final value = normalizeUsername(raw);
  if (value.length < minUsernameLength) {
    return 'Use at least $minUsernameLength characters.';
  }
  if (value.length > maxUsernameLength) {
    return 'Use at most $maxUsernameLength characters.';
  }
  if (!RegExp(r'^[a-z0-9_]+$').hasMatch(value)) {
    return 'Use only letters, numbers, and underscores.';
  }
  return null;
}

/// A starting suggestion for the username field from a display name.
String suggestUsername(String name) {
  var value = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]+'), '_');
  value = value.replaceAll(RegExp(r'^_+|_+$'), '');
  if (value.length > maxUsernameLength) {
    value = value.substring(0, maxUsernameLength);
  }
  return value.length >= minUsernameLength ? value : '';
}

String? validateEmail(String raw) {
  final value = raw.trim();
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(value)) {
    return 'Enter a valid email address.';
  }
  return null;
}

String? validatePassword(String raw) {
  if (raw.length < minPasswordLength) {
    return 'Use at least $minPasswordLength characters.';
  }
  return null;
}

/// Returns an error message, or null when the code is six digits.
/// Spaces are allowed so people can paste `048 213`.
String? validateRoomCode(String raw) {
  final digits = raw.replaceAll(' ', '');
  if (!RegExp(r'^[0-9]{6}$').hasMatch(digits)) {
    return 'Enter the 6-digit code.';
  }
  return null;
}

/// Six digits with no spaces. Call only after [validateRoomCode] passes.
String normalizeRoomCode(String raw) => raw.replaceAll(' ', '');
