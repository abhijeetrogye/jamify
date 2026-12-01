import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final Map<String, Color> _cache = {};

/// [artworkColor] as a provider, for widgets that rebuild often.
final artworkColorProvider = FutureProvider.autoDispose.family<Color?, String>(
  (ref, id) => artworkColor(id),
);

/// The thumbnail URL YouTube serves for every public video.
String artworkUrl(String videoId, {bool large = false}) =>
    'https://i.ytimg.com/vi/$videoId/${large ? 'hqdefault' : 'mqdefault'}.jpg';

/// The artwork's dominant vivid color, darkened so white text stays readable on it
/// (the full player's background, like Spotify's now playing). Null when it cannot load.
Future<Color?> artworkColor(String videoId) async {
  final cached = _cache[videoId];
  if (cached != null) return cached;
  try {
    final image = await _load(
      ResizeImage(NetworkImage(artworkUrl(videoId)), width: 32, height: 18),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    double r = 0, g = 0, b = 0, weight = 0;
    double ar = 0, ag = 0, ab = 0;
    final count = data.lengthInBytes ~/ 4;
    for (var i = 0; i < count; i++) {
      final pr = data.getUint8(i * 4).toDouble();
      final pg = data.getUint8(i * 4 + 1).toDouble();
      final pb = data.getUint8(i * 4 + 2).toDouble();
      ar += pr;
      ag += pg;
      ab += pb;
      final hsv = HSVColor.fromColor(
        Color.fromARGB(255, pr.round(), pg.round(), pb.round()),
      );
      if (hsv.value < 0.15) continue;
      final w = hsv.saturation * hsv.saturation * hsv.value;
      r += pr * w;
      g += pg * w;
      b += pb * w;
      weight += w;
    }
    final base = weight > count * 0.02
        ? Color.fromARGB(
            255,
            (r / weight).round(),
            (g / weight).round(),
            (b / weight).round(),
          )
        : Color.fromARGB(
            255,
            (ar / count).round(),
            (ag / count).round(),
            (ab / count).round(),
          );
    final hsv = HSVColor.fromColor(base);
    final tuned = hsv
        .withSaturation(
          hsv.saturation < 0.12
              ? hsv.saturation
              : hsv.saturation.clamp(0.35, 0.75),
        )
        .withValue(hsv.value.clamp(0.28, 0.52))
        .toColor();
    _cache[videoId] = tuned;
    return tuned;
  } catch (_) {
    return null;
  }
}

Future<ui.Image> _load(ImageProvider provider) {
  final completer = Completer<ui.Image>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      if (!completer.isCompleted) completer.complete(info.image);
      stream.removeListener(listener);
    },
    onError: (error, stack) {
      if (!completer.isCompleted) completer.completeError(error, stack);
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  return completer.future.timeout(const Duration(seconds: 6));
}
