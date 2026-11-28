import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/data/format.dart';
import 'package:mygo_flutter/data/models.dart';

void main() {
  test(
    'formats clock and millisecond durations the way the rows print them',
    () {
      expect(formatClock(0), '0:00');
      expect(formatClock(61), '1:01');
      expect(formatClock(3599), '59:59');
      expect(formatMillis(0), '');
      expect(formatMillis(61000), '1:01');
    },
  );

  test('reads a track length from milliseconds first, then from m:ss', () {
    expect(secondsOf(const Track(name: 'a', artist: 'b', ms: 61000)), 61);
    expect(secondsOf(const Track(name: 'a', artist: 'b', dur: '2:03')), 123);
    expect(secondsOf(const Track(name: 'a', artist: 'b', dur: '')), 0);
  });

  test('formats play counts and cloud file sizes', () {
    expect(formatPlays(0), '0');
    expect(formatPlays(53200), '5万');
    expect(formatPlays(160000000), '1亿');
    expect(formatBytes(1024 * 1024), '1.0 MB');
    expect(formatBytes(1200 * 1024 * 1024), '1.2 GB');
  });

  test('java string hash matches the seed values the Compose build used', () {
    // "abc" is 96354 in Java; a value above 2^31 proves the signed wrap.
    expect(javaStringHash('abc'), 96354);
    expect(javaStringHash('hello'), 99162322);
  });
}
