import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/data/api.dart';
import 'package:mygo_flutter/data/models.dart';
import 'package:mygo_flutter/data/settings.dart';
import 'package:mygo_flutter/features/player/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  late FakeAudioOutput audio;
  late PlayerController player;

  const tracks = <Track>[
    Track(name: '第一首', artist: 'A', ms: 120000),
    Track(name: '第二首', artist: 'B', ms: 60000),
    Track(name: '第三首', artist: 'C', ms: 90000),
  ];

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SettingsStore.quality = Quality.exhigh;
    audio = FakeAudioOutput();
    player = PlayerController(api: Api(), audio: audio, persist: false);
  });

  tearDown(() => player.dispose());

  test('playing a list keeps the queue, index and duration in step', () {
    player.playQueue(tracks, 1, null, '测试');
    expect(player.queue.length, 3);
    expect(player.index, 1);
    expect(player.track.name, '第二首');
    expect(player.duration.value, 60000);
    expect(player.position.value, 0);
  });

  test('next and previous wrap around the queue', () {
    player.playQueue(tracks, 0, null, '测试');
    player.skip(1);
    expect(player.index, 1);
    expect(player.track.name, '第二首');
    player.skip(-1);
    expect(player.index, 0);
    player.skip(-1);
    expect(player.index, 2);
    expect(player.track.name, '第三首');
  });

  test(
    'a forward skip at the end asks for the next batch, not the first song',
    () {
      player.playQueue(tracks, 2, null, '私人 FM');
      var asked = 0;
      player.onQueueEnd = () => asked++;
      player.skip(1);
      expect(asked, 1);
      expect(player.index, 2);
      expect(player.track.name, '第三首');
    },
  );

  test('seeking updates the position and asks the native player to seek', () {
    player.playQueue(tracks, 0, null, '测试');
    player.seek(0.5);
    expect(player.position.value, 60000);
    expect(audio.calls, contains('seek:60000'));
    expect(player.progress, 0.5);
  });

  test('previous restarts the track once it is past the intro', () {
    player.playQueue(tracks, 0, null, '测试');
    player.seek(0.4);
    player.rewind();
    expect(player.position.value, 0);
    expect(player.index, 0);
    expect(audio.calls, contains('play'));
  });

  test('previous at the very start goes to the previous track', () {
    player.playQueue(tracks, 0, null, '测试');
    player.rewind();
    expect(player.index, 2);
  });

  test('the quality pill cycles and remembers the choice', () {
    player.playQueue(tracks, 0, null, '测试');
    final before = player.quality;
    player.cycleQuality();
    expect(player.quality, before.next);
    expect(player.notice, player.quality.label);
  });

  test('a local file replaces the queue and shows as a local track', () {
    player.playQueue(tracks, 0, null, '测试');
    player.playLocal('content://audio/1', '本地.m4a');
    expect(player.queue, isEmpty);
    expect(player.index, -1);
    expect(player.track.name, '本地.m4a');
    expect(player.track.artist, '本地文件');
    expect(audio.lastLocal, 'content://audio/1');
  });

  test('the sheet flag is the single source of truth for the overlay', () {
    expect(player.sheet, isFalse);
    player.showSheet(true);
    expect(player.sheet, isTrue);
    player.showSheet(false);
    expect(player.sheet, isFalse);
  });

  test('system next and previous drive the same queue as the app buttons', () {
    player.playQueue(tracks, 0, null, '测试');
    audio.systemCommand?.call('next');
    expect(player.index, 1);
    expect(player.track.name, '第二首');
    audio.systemCommand?.call('previous');
    expect(player.index, 0);
    expect(player.track.name, '第一首');
  });

  test('the track metadata reaches the system media session', () {
    player.playQueue(tracks, 1, null, '测试');
    expect(audio.lastMetadata?['title'], '第二首');
    expect(audio.lastMetadata?['artist'], 'B');
    expect(audio.lastMetadata?['album'], '测试');
    expect(audio.lastMetadata?['durationMs'], 60000);
  });
}
