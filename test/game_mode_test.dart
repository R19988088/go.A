import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/app.dart';
import 'package:mygo_flutter/data/api.dart';
import 'package:mygo_flutter/data/models.dart';
import 'package:mygo_flutter/data/onsets.dart';
import 'package:mygo_flutter/data/settings.dart';
import 'package:mygo_flutter/data/shelf.dart';
import 'package:mygo_flutter/features/player/player_controller.dart';
import 'package:mygo_flutter/game/game_page.dart';
import 'package:mygo_flutter/widgets/capsule.dart';
import 'package:mygo_flutter/widgets/game_orb.dart';
import 'package:mygo_flutter/widgets/glyphs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  // No decoder in a widget test: the chart falls back to lyrics or tempo, and
  // no platform channel timer is left behind by the 25 s decode limit.
  const noAttacks = _NoAttacks();

  const tracks = <Track>[
    Track(name: '第一首', artist: '测试歌手', ms: 120000),
  ];

  final shelf = Shelf(
    playlists: <Item>[
      const Item(
        id: 'p1',
        kind: Kind.playlist,
        name: '晨间歌单',
        sub: '1 首 · 5万',
        cover: '',
        tracks: tracks,
      ),
    ],
    albums: <Item>[],
    podcasts: <Item>[],
    favorites: tracks,
  );

  Future<(MyGoApp, PlayerController)> build(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SettingsStore.game = false;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final player = PlayerController(
      api: Api(),
      audio: FakeAudioOutput(),
      persist: false,
    );
    addTearDown(player.dispose);
    // A local file is a playable source, so the game button is allowed to open.
    player.playLocal('C:/test.mp3', '本地测试');

    final app = MyGoApp(
      api: Api(),
      player: player,
      account: null,
      shelf: shelf,
      onsets: noAttacks,
    );
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFFFFFFFF),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
        ),
        home: app,
      ),
    );
    await tester.pump();
    return (app, player);
  }

  testWidgets('the game switch lives in the top menu and only adds the button', (
    tester,
  ) async {
    final (_, player) = await build(tester);
    expect(find.byType(GameOrb), findsNothing);
    expect(find.byType(Capsule), findsOneWidget);

    await tester.tap(find.byType(GlyphMore));
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('游戏模式'), findsOneWidget);

    await tester.tap(find.text('游戏模式'));
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byType(GameOrb), findsOneWidget);
    expect(SettingsStore.game, isTrue);

    // The bar gives the button its own space instead of covering it.
    final capsule = tester.getRect(find.byType(Capsule));
    final orb = tester.getRect(find.byType(GameOrb));
    expect(orb.left, greaterThan(capsule.right));
    expect(orb.center.dy, capsule.center.dy);
    expect(orb.right, lessThanOrEqualTo(400));
    expect(capsule.left, 12);

    player.pause();
    await tester.pump();
  });

  testWidgets('the button opens the game and the bar steps out of the way', (
    tester,
  ) async {
    final (_, player) = await build(tester);
    await tester.tap(find.byType(GlyphMore));
    await tester.pump(const Duration(milliseconds: 220));
    await tester.tap(find.text('游戏模式'));
    await tester.pump(const Duration(milliseconds: 260));

    await tester.tap(find.byType(GameOrb));
    await tester.pump();
    await tester.pump();
    expect(find.byType(GamePage), findsOneWidget);
    expect(find.byType(Capsule), findsNothing);
    expect(find.byType(GameOrb), findsNothing);

    await tester.tap(find.text('×'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(GamePage), findsNothing);
    expect(find.byType(Capsule), findsOneWidget);
    expect(find.byType(GameOrb), findsOneWidget);

    player.pause();
    await tester.pump();
  });
}

class _NoAttacks implements OnsetReader {
  const _NoAttacks();

  @override
  Future<OnsetRead> read(
    String key, {
    required String source,
    Map<String, String> headers = const <String, String>{},
    int maxMs = 240000,
  }) async => OnsetRead.none;
}
