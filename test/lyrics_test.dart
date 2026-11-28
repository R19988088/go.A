import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/data/lyrics.dart';

void main() {
  test('parses LRC timestamps and keeps ascending order', () {
    final lyrics = Lyrics.parse(
      '[ti:Test]\n'
      '[00:12.34]second\n'
      '[00:01.00]first\n'
      '[00:12.34][00:20.00]repeat\n',
    );
    expect(
      lyrics.lines.map((l) => l.text),
      ['first', 'second', 'repeat', 'repeat'],
    );
    expect(lyrics.lines.map((l) => l.atMs), [1000, 12340, 12340, 20000]);
    expect(lyrics.lines.last.atMs, 20000);
  });

  test('finds the line that is playing', () {
    final lyrics = Lyrics.parse('[00:01.00]a\n[00:05.00]b\n[00:09.00]c');
    expect(lyrics.indexAt(0), -1);
    expect(lyrics.indexAt(1000), 0);
    expect(lyrics.indexAt(7000), 1);
    expect(lyrics.indexAt(9000), 2);
  });

  test('returns an empty message for a lyricless answer', () {
    final lyrics = Lyrics.parse('[ti:Instrumental]\n[ar:Nobody]');
    expect(lyrics.isEmpty, isTrue);
    expect(lyrics.message, '暂无歌词');
  });
}
