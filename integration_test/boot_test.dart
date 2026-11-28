/// Device smoke test: the real startup path, with a library already on disk.
/// It must run on an Android phone with Impeller (`flutter test integration_test`
/// or `flutter drive`), never on the host, because the glass shaders only exist
/// on the device renderer. It proves the shaders load before the first frame and
/// that the cached library paints without waiting for the network.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mygo_flutter/data/models.dart';
import 'package:mygo_flutter/data/paths.dart';
import 'package:mygo_flutter/data/session.dart';
import 'package:mygo_flutter/data/shelf.dart';
import 'package:mygo_flutter/data/store.dart';
import 'package:mygo_flutter/main.dart' as app;
import 'package:mygo_flutter/widgets/capsule.dart';
import 'package:mygo_flutter/widgets/glass.dart';
import 'package:mygo_flutter/widgets/top_blur.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a cached library paints on the first frame, with glass mounted',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await AppPaths.init();
      await SessionStore.save(
        'MUSIC_U=integration-test',
        const Account(424242, '设备测试', ''),
      );
      await Store.save(
        424242,
        const Shelf(
          playlists: <Item>[
            Item(
              id: 'p1',
              kind: Kind.playlist,
              name: '启动歌单',
              sub: '2 首 · 5万',
              cover: '',
            ),
          ],
          albums: <Item>[],
          podcasts: <Item>[],
          favorites: <Track>[],
        ),
      );

      await app.main();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('启动歌单'), findsOneWidget);
      expect(find.text('歌单'), findsOneWidget);
      expect(find.text('收藏'), findsOneWidget);
      expect(find.byType(Capsule), findsOneWidget);
      expect(find.byType(TopBlur), findsOneWidget);
      expect(GlassShaders.blur, isNotNull);
      expect(GlassShaders.refraction, isNotNull);

      await SessionStore.clear();
      await Store.clear();
    },
  );
}
