import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Profile pictures by user id, shared by every avatar in the app. Screens that load profiles
/// call [put]; avatars repaint when a picture shows up or changes.
class AvatarDirectory extends ChangeNotifier {
  AvatarDirectory._();

  static final AvatarDirectory instance = AvatarDirectory._();

  static const bucket = 'avatars';

  final Map<String, String?> _paths = {};

  /// Storage path of the user's picture, or null when they have none (or it is unknown).
  String? pathOf(String userId) => _paths[userId];

  void put(String userId, String? path) {
    if (_paths.containsKey(userId) && _paths[userId] == path) return;
    _paths[userId] = path;
    notifyListeners();
  }

  /// Records `id` and `avatar_path` from profile rows.
  void putRows(Iterable<dynamic> rows) {
    var changed = false;
    for (final row in rows) {
      final map = row as Map;
      final id = map['id'] as String?;
      if (id == null || !map.containsKey('avatar_path')) continue;
      final path = map['avatar_path'] as String?;
      if (_paths.containsKey(id) && _paths[id] == path) continue;
      _paths[id] = path;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Clears cached paths (call on sign-out so the next account never sees old pictures).
  void clear() {
    if (_paths.isEmpty) return;
    _paths.clear();
    notifyListeners();
  }

  /// Public URL for a stored picture, or null if storage is not available (tests).
  String? urlFor(String? path) {
    if (path == null || path.isEmpty) return null;
    try {
      return Supabase.instance.client.storage.from(bucket).getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }
}
