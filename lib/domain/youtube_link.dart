/// Pasted-link parsing (logic.md 11.3). Pure Dart, no network.
library;

final RegExp _videoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

/// Result of reading a pasted link.
class ParsedLink {
  const ParsedLink({required this.videoId, this.startSeconds = 0});

  final String videoId;
  final int startSeconds;
}

/// Returns the video id and start time, or null when the text is not a single-video link.
/// Playlist-only links return null (use [isPlaylistLink] for the friendly message).
ParsedLink? parseYoutubeLink(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  if (uri == null) return null;

  final host = uri.host.toLowerCase().replaceFirst(
    RegExp(r'^(www\.|m\.|music\.)'),
    '',
  );
  String? id;
  if (host == 'youtu.be') {
    id = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
  } else if (host == 'youtube.com' || host == 'youtube-nocookie.com') {
    if (uri.path == '/watch') {
      id = uri.queryParameters['v'];
    } else if (uri.pathSegments.length >= 2 &&
        const {'shorts', 'embed', 'live', 'v'}.contains(uri.pathSegments[0])) {
      id = uri.pathSegments[1];
    }
  } else {
    return null;
  }

  if (id == null || !_videoIdPattern.hasMatch(id)) return null;
  return ParsedLink(videoId: id, startSeconds: _startSeconds(uri));
}

/// True for a link with a playlist and no single video.
bool isPlaylistLink(String input) {
  final uri = Uri.tryParse(
    input.trim().contains('://') ? input.trim() : 'https://${input.trim()}',
  );
  return uri != null &&
      uri.queryParameters.containsKey('list') &&
      parseYoutubeLink(input) == null;
}

/// Reads `t=` or `start=`: plain seconds ("90"), or "1m30s", "1h2m3s".
int _startSeconds(Uri uri) {
  final raw = uri.queryParameters['t'] ?? uri.queryParameters['start'];
  if (raw == null || raw.isEmpty) return 0;
  final plain = int.tryParse(raw);
  if (plain != null) return plain < 0 ? 0 : plain;
  final m = RegExp(r'^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$').firstMatch(raw);
  if (m == null) return 0;
  return int.parse(m.group(1) ?? '0') * 3600 +
      int.parse(m.group(2) ?? '0') * 60 +
      int.parse(m.group(3) ?? '0');
}
