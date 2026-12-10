import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/app.dart';
import 'package:mygo_flutter/data/api.dart';
import 'package:mygo_flutter/data/models.dart';
import 'package:mygo_flutter/data/shelf.dart';
import 'package:mygo_flutter/features/collection/collection_page.dart';
import 'package:mygo_flutter/features/player/player_controller.dart';
import 'package:mygo_flutter/features/player/player_sheet.dart';
import 'package:mygo_flutter/widgets/capsule.dart';
import 'package:mygo_flutter/widgets/glyphs.dart';

import 'fakes.dart';

void main() {
  const tracks = <Track>[
    Track(name: '第一首', artist: '测试歌手', ms: 120000),
    Track(name: '第二首', artist: '测试歌手', ms: 60000),
  ];

  final shelf = Shelf(
    playlists: <Item>[
      const Item(
        id: 'p1',
        kind: Kind.playlist,
        name: '晨间歌单',
        sub: '2 首 · 5万',
        cover: '',
        plays: '5万',
        tracks: tracks,
      ),
    ],
    albums: <Item>[
      const Item(
        id: 'a1',
        kind: Kind.album,
        name: '夜间专辑',
        sub: '测试歌手 · 2 首',
        cover: '',
        tracks: tracks,
      ),
    ],
    podcasts: <Item>[
      const Item(
        id: 'd1',
        kind: Kind.podcast,
        name: '深夜播客',
        sub: '主播 · 3 期',
        cover: '',
      ),
    ],
    favorites: tracks,
  );

  Future<(MyGoApp, PlayerController)> build(WidgetTester tester) async {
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
    player.playQueue(tracks, 0, null, '测试');
    final app = MyGoApp(
      api: Api(),
      player: player,
      account: null,
      shelf: shelf,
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

  testWidgets('the guest shell shows the four tabs and switches by tap', (
    tester,
  ) async {
    await build(tester);
    expect(find.text('歌单'), findsOneWidget);
    expect(find.text('收藏'), findsOneWidget);
    expect(find.text('晨间歌单'), findsOneWidget);
    expect(find.byType(GlyphSearch), findsOneWidget);

    await tester.tap(find.text('专辑'));
    await tester.pump();
    expect(find.text('夜间专辑'), findsOneWidget);

    await tester.tap(find.text('播客'));
    await tester.pump();
    expect(find.text('深夜播客'), findsOneWidget);
  });

  testWidgets('the top menu switches to 私人 FM and back to the library', (
    tester,
  ) async {
    await build(tester);
    await tester.tap(find.byType(GlyphMore));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('为你推荐'), findsOneWidget);
    expect(find.text('私人 FM'), findsOneWidget);
    expect(find.text('排行榜'), findsOneWidget);
    expect(find.text('资料库'), findsOneWidget);

    await tester.tap(find.text('私人 FM'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('开始播放'), findsOneWidget);
    expect(find.text('歌单'), findsNothing);

    await tester.tap(find.byType(GlyphMore));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('资料库'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('歌单'), findsOneWidget);
    expect(find.text('开始播放'), findsNothing);
  });

  testWidgets('opening a collection, a song, and going back peels the stack', (
    tester,
  ) async {
    await build(tester);
    await tester.tap(find.text('专辑'));
    await tester.pump();

    await tester.tap(find.text('夜间专辑'));
    await tester.pump();
    expect(find.text('夜间专辑'), findsNWidgets(2));

    await tester.tap(find.text('第一首').first);
    await tester.pump();
    expect(find.byType(GlyphBack), findsOneWidget);
    // The song page, plus the capsule still naming what is playing; the list
    // underneath is offstage and does not build its rows.
    expect(find.text('第一首'), findsNWidgets(2));

    await tester.tap(find.byType(GlyphBack));
    await tester.pump();
    expect(find.text('夜间专辑'), findsNWidgets(2));

    await tester.tap(find.byType(GlyphBack));
    await tester.pump();
    expect(find.text('夜间专辑'), findsOneWidget);
  });

  testWidgets('the system back also closes a collection instead of the app', (
    tester,
  ) async {
    await build(tester);
    await tester.tap(find.text('专辑'));
    await tester.pump();
    await tester.tap(find.text('夜间专辑'));
    await tester.pump();

    await _systemBack(tester);
    expect(find.text('夜间专辑'), findsOneWidget);
  });

  testWidgets('long-pressing the capsule cover opens the player sheet', (
    tester,
  ) async {
    final (_, player) = await build(tester);
    expect(find.byType(Capsule), findsOneWidget);
    expect(find.byType(PlayerSheet), findsNothing);

    final capsule = find.byType(Capsule);
    final rect = tester.getRect(capsule);
    await tester.longPressAt(Offset(rect.left + 31, rect.center.dy));
    await tester.pump();
    expect(find.byType(PlayerSheet), findsOneWidget);

    final scrubber = find.byKey(const Key('player-progress'));
    final bar = tester.getRect(scrubber);
    await tester.tapAt(Offset(bar.left + bar.width * 0.5, bar.center.dy));
    await tester.pump();
    expect(player.position.value, closeTo(player.duration.value / 2, 1000));

    await tester.drag(scrubber, Offset(bar.width * 0.25, 0));
    await tester.pump();
    expect(player.position.value, closeTo(player.duration.value * 0.75, 1500));
    expect(player.sheet, isTrue);

    await tester.tap(find.text('下滑收起'));
    await tester.pump();
    expect(find.byType(PlayerSheet), findsNothing);
    expect(player.sheet, isFalse);
  });

  testWidgets('tapping cover opens what is playing, title opens the queue', (
    tester,
  ) async {
    final (_, player) = await build(tester);
    expect(player.queue.length, 2);

    final rect = tester.getRect(find.byType(Capsule));
    await tester.tapAt(Offset(rect.left + 31, rect.center.dy));
    await tester.pump();
    await tester.pump();
    // The cover is the shortcut into level three, not the full player sheet.
    expect(player.sheet, isFalse);
    expect(find.byType(LyricsSheet), findsNothing);
    expect(find.byType(PlayerSheet), findsNothing);
    expect(find.text('第一首'), findsNWidgets(2));

    await _systemBack(tester);
    expect(find.text('第一首'), findsOneWidget);
    expect(player.sheet, isFalse);

    await tester.tapAt(Offset(rect.center.dx, rect.center.dy));
    await tester.pump();
    expect(find.byType(CollectionPage), findsOneWidget);
    expect(find.text('正在播放'), findsNWidgets(2));
  });
}

Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    SystemChannels.navigation.codec.encodeMethodCall(
      const MethodCall('popRoute'),
    ),
    (ByteData? data) {},
  );
  await tester.pump();
}
