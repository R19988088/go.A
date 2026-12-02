import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/data/onsets.dart';
import 'package:mygo_flutter/data/paths.dart';

/// Stands in for Android's decoder: answers with a fixed read, or with nothing
/// when asked to fail.
void channel(Map<String, Object> answer, {bool fail = false}) {
  final messenger = TestDefaultBinaryMessengerBinding.instance
      .defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('dev.mygo.cloudmusic/platform'),
    (call) async {
      if (call.method != 'analyzeOnsets') return null;
      if (fail) throw PlatformException(code: 'decode');
      return answer;
    },
  );
  addTearDown(
    () => messenger.setMockMethodCallHandler(
      const MethodChannel('dev.mygo.cloudmusic/platform'),
      null,
    ),
  );
}

Map<String, Object> read(
  List<Map<String, Object>> notes, {
  List<int> env = const <int>[],
  List<Map<String, Object>>? expert,
  List<Map<String, Object>>? veteran,
}) => <String, Object>{
  'notes': notes,
  'env': env,
  'fps': 43.066,
  // A read without a placed chart is stale: the cache refuses it, because the
  // game will not lay notes out itself any more.
  'expert': expert ?? <Map<String, Object>>[
    for (var i = 0; i < notes.length; i++)
      <String, Object>{
        't': notes[i]['t'] as int,
        'x': 0.07 + 0.86 * i / notes.length,
        'k': 'tap',
        'h': 0,
        'b': 0,
      },
  ],
  'veteran': veteran ?? const <Map<String, Object>>[],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AppPaths.cache = Directory.systemTemp.createTempSync('mygo-onsets').path;
  });

  tearDown(() {
    final dir = Directory(AppPaths.cache);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('the attacks come back in order with strength, pitch and brightness', () async {
    channel(
      read(<Map<String, Object>>[
        <String, Object>{'t': 3000, 's': 0.9, 'p': 64, 'c': 820},
        <String, Object>{'t': 3400, 's': 0.2, 'p': 52, 'c': 410},
      ], env: <int>[0, 120, 255, 90]),
    );
    final onsets = await const NativeOnsetReader().read(
      'a1',
      source: 'https://example.test/song.mp3',
    );
    expect(onsets.notes.length, 2);
    expect(onsets.notes.first.atMs, 3000);
    expect(onsets.notes.first.pitch, 64);
    expect(onsets.notes.first.centroid, 820);
    expect(onsets.notes.last.strength, closeTo(0.2, 1e-9));
    // The melody band's loudness comes along: the holds are read off it.
    expect(onsets.env, <int>[0, 120, 255, 90]);
    expect(onsets.envRate, closeTo(43.066, 1e-9));
  });

  test('a second run of the same song reads the cache, not the file', () async {
    var calls = 0;
    final messenger = TestDefaultBinaryMessengerBinding.instance
        .defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.mygo.cloudmusic/platform'),
      (call) async {
        calls++;
        return read(<Map<String, Object>>[
          for (var t = 3000; t < 30000; t += 400)
            <String, Object>{'t': t, 's': 0.7, 'p': 60, 'c': 500},
        ], env: <int>[for (var i = 0; i < 40; i++) i.isEven ? 200 : 40]);
      },
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        const MethodChannel('dev.mygo.cloudmusic/platform'),
        null,
      ),
    );

    final first = await const NativeOnsetReader().read(
      'b2',
      source: 'https://example.test/b.mp3',
    );
    final second = await const NativeOnsetReader().read(
      'b2',
      source: 'https://example.test/b.mp3',
    );
    expect(calls, 1);
    expect(second.notes.length, first.notes.length);
    expect(second.notes.first.atMs, first.notes.first.atMs);
    expect(second.notes.first.pitch, first.notes.first.pitch);
    // The envelope is cached too, or the second run would lose every hold.
    expect(second.env, first.env);
    expect(second.envRate, first.envRate);
  });

  test('a file the decoder refuses answers with nothing, and is not cached', () async {
    channel(read(<Map<String, Object>>[]), fail: true);
    final reader = const NativeOnsetReader();
    expect(
      await reader.read('c3', source: 'https://example.test/c.mp3'),
      isEmpty,
    );
    expect(File('${AppPaths.cache}/onsets/c3.json').existsSync(), isFalse);
  });
}
