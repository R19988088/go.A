/// Startup: resolve directories, inherit the Compose build's session and quality,
/// read the cached library, load both glass shaders before the first frame, then
/// hand everything to the shell. Impeller is the only renderer; there is no
/// fallback path to disable it.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/api.dart';
import 'data/appearance.dart';
import 'data/audio_bridge.dart';
import 'data/cache.dart';
import 'data/paths.dart';
import 'data/platform.dart';
import 'data/player_session.dart';
import 'data/session.dart';
import 'data/settings.dart';
import 'data/shelf.dart';
import 'data/store.dart';
import 'features/player/player_controller.dart';
import 'theme/tokens.dart';
import 'widgets/glass.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PlatformBridge.install();
  // A quarter of a 512 MB phone heap, as the Coil loader used: a screenful of
  // covers stays decoded while the grid flings, without letting the cache grow
  // until the process is killed.
  PaintingBinding.instance.imageCache
    ..maximumSizeBytes = 128 * 1024 * 1024
    ..maximumSize = 1000;

  await AppPaths.init();
  await SettingsStore.load();
  await GlassSettings.load();
  Tok.apply(SettingsStore.dark);
  await SessionCache.load();
  final session = await SessionStore.load();

  Shelf? cached;
  if (session != null) {
    final stored = await Store.read(session.account.userId);
    cached = stored?.shelf;
  }

  final api = Api()..cookie = session?.cookie ?? '';
  final savedPlayer = await PlayerSession.load();
  final player = PlayerController(
    api: api,
    audio: NativeAudioOutput(),
    restore: savedPlayer,
  );

  await GlassShaders.load();

  final pending = await PlatformBridge.initialPath();
  await PlatformBridge.loadStatusBarHeight();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Color(0x00000000),
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Color(0x00000000),
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ),
  );

  runApp(
    WidgetsApp(
      color: Tok.bg,
      // The sash sits over the top-right corner, on top of the glass rim and the
      // tab bar: it is a build artifact, not part of the app.
      debugShowCheckedModeBanner: false,
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
      ),
      home: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Color(0x00000000),
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: Color(0x00000000),
          systemNavigationBarIconBrightness: Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        ),
        child: _SteadyTopInset(
          height: PlatformBridge.statusBarHeight ?? 44,
          child: MyGoApp(
            api: api,
            player: player,
            account: session?.account,
            shelf: cached,
            pendingPath: pending,
          ),
        ),
      ),
    ),
  );
}

/// The status bar is hidden, and a hidden bar reports no inset — every page here
/// lays itself out from that inset, so they would all climb. This puts the
/// number back, unchanged, and fullscreen only changes what is painted in that
/// row: the app's own clock and one battery cell.
class _SteadyTopInset extends StatelessWidget {
  const _SteadyTopInset({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.padding.top >= height) return child;
    final top = height;
    return MediaQuery(
      data: media.copyWith(
        padding: media.padding.copyWith(top: top),
        viewPadding: media.viewPadding.copyWith(top: top),
      ),
      child: child,
    );
  }
}
