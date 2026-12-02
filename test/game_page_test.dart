import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/data/api.dart';
import 'package:mygo_flutter/data/models.dart';
import 'package:mygo_flutter/data/onsets.dart';
import 'package:mygo_flutter/features/player/player_controller.dart';
import 'package:mygo_flutter/game/game_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// Records what the game asked to hear and answers with a fixed list, so the
/// chart never waits on Android in a test.
class FixedOnsets implements OnsetReader {
  FixedOnsets(this.attacks, {this.env = const <int>[], this.envRate = 0});

  final List<Onset> attacks;
  final List<int> env;
  final double envRate;
  final List<(String, String)> calls = <(String, String)>[];

  @override
  Future<OnsetRead> read(
    String key, {
    required String source,
    Map<String, String> headers = const <String, String>{},
    int maxMs = 240000,
  }) async {
    calls.add((key, source));
    return OnsetRead(notes: attacks, env: env, envRate: envRate);
  }
}

/// Hosts the game page for a 12-second local file, so the end of the run can
/// be reached without waiting for a real song.
Future<PlayerController> host(
  WidgetTester tester,
  FakeAudioOutput audio, {
  OnsetReader? onsets,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final player = PlayerController(api: Api(), audio: audio, persist: false);
  addTearDown(player.dispose);
  player.playLocal('C:/test.mp3', '本地测试');

  await tester.pumpWidget(
    WidgetsApp(
      color: const Color(0xFF000000),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
      ),
      home: GamePage(
        player: player,
        track: const Track(name: '本地测试', artist: '本地文件', ms: 12000),
        api: Api(),
        lyricsLoader: () async => null,
        onsets: onsets ?? FixedOnsets(const <Onset>[]),
        onClose: () {},
      ),
    ),
  );
  // Three asynchronous steps: the score sheet, the lyrics, the attacks.
  await tester.pump();
  await tester.pump();
  await tester.pump();
  return player;
}

void main() {
  testWidgets('the chart is ready and the lane line is on screen', (
    tester,
  ) async {
    final player = await host(tester, FakeAudioOutput());
    expect(find.text('正在听这首曲子…'), findsNothing);
    expect(find.text('本地测试'), findsOneWidget);
    expect(find.text('×'), findsOneWidget);
    expect(find.text('专家难度'), findsNothing);

    // Tapping a lane at a moment with no note must not throw or end the run.
    await tester.tapAt(const Offset(120, 500));
    await tester.pump();
    expect(find.text('再来一局'), findsNothing);

    player.pause();
    await tester.pump();
  });

  testWidgets('the song clock runs the chart to a result sheet', (tester) async {
    final audio = FakeAudioOutput();
    final player = await host(tester, audio);

    audio.progress?.call(12000, 12000);
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('再来一局'), findsOneWidget);
    expect(find.text('最大连击'), findsOneWidget);
    expect(find.text('准确率'), findsOneWidget);
    expect(find.text('专家难度'), findsOneWidget);

    await tester.tap(find.text('再来一局'));
    await tester.pump();
    expect(find.text('再来一局'), findsNothing);

    player.pause();
    await tester.pump();
  });

  testWidgets('the chart asks for the attacks in the file being played', (
    tester,
  ) async {
    final onsets = FixedOnsets(<Onset>[
      for (var t = 3000; t < 11000; t += 400)
        Onset(t, 0.8, 55 + (t ~/ 800) % 20, 500 + (t % 700)),
    ]);
    final player = await host(tester, FakeAudioOutput(), onsets: onsets);

    // Keyed by the track, read from the same path the player opened.
    expect(onsets.calls.single.$1, '本地测试');
    expect(onsets.calls.single.$2, 'C:/test.mp3');
    expect(find.text('正在听这首曲子…'), findsNothing);

    player.pause();
    await tester.pump();
  });
}
