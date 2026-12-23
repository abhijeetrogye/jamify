import 'package:flutter_test/flutter_test.dart';
import 'package:jamify/domain/youtube_link.dart';

void main() {
  group('parseYoutubeLink', () {
    test('parses standard watch, short, shorts, embed, and live URLs', () {
      expect(
        parseYoutubeLink('https://www.youtube.com/watch?v=dQw4w9WgXcQ')
            ?.videoId,
        'dQw4w9WgXcQ',
      );
      expect(
        parseYoutubeLink('https://youtu.be/dQw4w9WgXcQ')?.videoId,
        'dQw4w9WgXcQ',
      );
      expect(
        parseYoutubeLink('https://youtube.com/shorts/dQw4w9WgXcQ')?.videoId,
        'dQw4w9WgXcQ',
      );
      expect(
        parseYoutubeLink('https://m.youtube.com/embed/dQw4w9WgXcQ')?.videoId,
        'dQw4w9WgXcQ',
      );
      expect(
        parseYoutubeLink('https://music.youtube.com/watch?v=dQw4w9WgXcQ')
            ?.videoId,
        'dQw4w9WgXcQ',
      );
    });

    test('parses start timestamps', () {
      expect(
        parseYoutubeLink('https://youtu.be/dQw4w9WgXcQ?t=90')?.startSeconds,
        90,
      );
      expect(
        parseYoutubeLink('https://youtu.be/dQw4w9WgXcQ?t=1m30s')?.startSeconds,
        90,
      );
      expect(
        parseYoutubeLink('https://www.youtube.com/watch?v=dQw4w9WgXcQ&start=45')
            ?.startSeconds,
        45,
      );
    });

    test('rejects non-YouTube URLs and plain text', () {
      expect(parseYoutubeLink('hello world'), isNull);
      expect(
        parseYoutubeLink('https://example.com/watch?v=dQw4w9WgXcQ'),
        isNull,
      );
    });
  });

  group('isPlaylistLink', () {
    test('detects playlist links without a single video', () {
      expect(
        isPlaylistLink('https://www.youtube.com/playlist?list=PL123'),
        isTrue,
      );
      expect(isPlaylistLink('https://youtu.be/dQw4w9WgXcQ'), isFalse);
    });
  });
}
