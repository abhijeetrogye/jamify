import 'dart:convert';

import 'package:http/http.dart' as http;

class VideoMeta {
  const VideoMeta({required this.title, required this.author});

  final String title;
  final String author;
}

final Map<String, VideoMeta> _cache = {};
final Map<String, Future<VideoMeta?>> _pending = {};

/// Title and channel for a public video from YouTube's oEmbed endpoint (no API key, no quota).
/// Null when the video is private, removed, or the network fails.
Future<VideoMeta?> videoMeta(String videoId) {
  final cached = _cache[videoId];
  if (cached != null) return Future.value(cached);
  return _pending[videoId] ??= _fetch(videoId)
      .whenComplete(() => _pending.remove(videoId));
}

Future<VideoMeta?> _fetch(String videoId) async {
  try {
    final uri = Uri.https('www.youtube.com', '/oembed', {
      'url': 'https://www.youtube.com/watch?v=$videoId',
      'format': 'json',
    });
    final response = await http.get(uri).timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) return null;
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final meta = VideoMeta(
      title: (json['title'] as String?) ?? '',
      author: (json['author_name'] as String?) ?? '',
    );
    _cache[videoId] = meta;
    return meta;
  } catch (_) {
    return null;
  }
}
