/// The whole shell: login gate, three view levels (library → collection → song),
/// the progressive top blur on every level, the capsule over everything, and the
/// player sheet above all of it. Navigation and back handling live here so the
/// pages stay pure.
library;

import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'data/api.dart';
import 'data/appearance.dart';
import 'data/cache.dart';
import 'data/discovery.dart';
import 'data/models.dart';
import 'data/onsets.dart';
import 'data/platform.dart';
import 'data/player_session.dart';
import 'data/session.dart';
import 'data/settings.dart';
import 'data/shelf.dart';
import 'data/store.dart';
import 'features/collection/collection_page.dart';
import 'features/home/home_page.dart';
import 'features/login/login_page.dart';
import 'features/player/player_controller.dart';
import 'features/player/player_sheet.dart';
import 'features/song/immersive_song_page.dart';
import 'game/game_page.dart';
import 'theme/tokens.dart';
import 'widgets/app_menu.dart';
import 'widgets/capsule.dart';
import 'widgets/edge_glass.dart';
import 'widgets/game_orb.dart';
import 'widgets/nav_bar.dart';

class MyGoApp extends StatefulWidget {
  const MyGoApp({
    super.key,
    required this.api,
    required this.player,
    required this.account,
    required this.shelf,
    this.pendingPath,
    this.onsets = const NativeOnsetReader(),
  });

  final Api api;
  final PlayerController player;
  final Account? account;
  final Shelf? shelf;
  final String? pendingPath;

  /// Where the game's chart comes from; tests replace the decoder with a fixed
  /// list so no platform channel is touched.
  final OnsetReader onsets;

  @override
  State<MyGoApp> createState() => _MyGoAppState();
}

class _Layer {
  _Layer(this.item, [this.track]);

  final Item item;
  final Track? track;

  /// One level's identity for as long as it is open: the widget under it keeps
  /// its state across every push and pop around it.
  final Key key = UniqueKey();
}

class _MyGoAppState extends State<MyGoApp> with WidgetsBindingObserver {
  Account? _account;
  bool _guest = false;
  Shelf? _shelf;
  final List<_Layer> _stack = <_Layer>[];
  Tab _tab = Tab.playlists;
  HomeMode _homeMode = HomeMode.library;
  int _themeMode = 0;
  bool _syncing = false;
  String? _fail;
  String? _loginNote;

  /// Game mode is only the capsule's gamepad button; the game itself opens on
  /// top of everything and leaves the app exactly as it was.
  bool _gameMode = SettingsStore.game;
  bool _game = false;

  PlayerController get _player => widget.player;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _account = widget.account;
    _shelf = widget.shelf;
    _tab = SessionCache.tab ?? Tab.playlists;
    _homeMode = SettingsStore.home;
    _themeMode = SettingsStore.themeMode;
    Tok.apply(SettingsStore.dark);
    _guest = widget.account == null && widget.shelf != null;
    _player.addListener(_onPlayer);
    PlatformBridge.onOpenFile = _openFile;
    final pending = widget.pendingPath;
    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openFile(pending));
    }
    if (_account != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _player.removeListener(_onPlayer);
    PlatformBridge.onOpenFile = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _player.saveState();
      // SharedPreferences writes are async; flush the glass dials when the app
      // goes to the background so a swipe-away does not lose the last taps.
      GlassSettings.save();
    }
  }

  @override
  void didChangePlatformBrightness() {
    if (_themeMode == 2 && mounted) setState(() {});
  }

  void _onPlayer() {
    if (mounted) setState(() {});
  }

  Future<void> _sync() async {
    final who = _account;
    if (who == null) return;
    setState(() {
      _syncing = true;
      _fail = null;
    });
    try {
      final shelf = await Shelf.load(widget.api, who.userId);
      if (!mounted) return;
      setState(() {
        _shelf = shelf;
        _syncing = false;
      });
      await Store.save(who.userId, shelf);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _syncing = false;
        _fail = error.toString();
      });
    }
  }

  Future<void> _onLogin(String cookie) async {
    widget.api.cookie = cookie;
    setState(() => _loginNote = null);
    try {
      final profile = await widget.api.profile();
      if (!mounted) return;
      if (profile == null) {
        setState(() => _loginNote = '二维码已确认，但取资料失败，重试一次');
        return;
      }
      final account = Account(profile.userId, profile.nickname, profile.avatar);
      await SessionStore.save(cookie, account);
      Discovery.clear();
      final cached = await Store.read(account.userId);
      if (!mounted) return;
      setState(() {
        _account = account;
        _guest = false;
        _shelf = cached?.shelf;
        _fail = null;
        _stack.clear();
      });
      await _sync();
    } catch (error) {
      if (mounted) setState(() => _loginNote = '登录失败：$error');
    }
  }

  Future<void> _signOut() async {
    _setSheet(false);
    widget.api.cookie = '';
    await SessionStore.clear();
    SessionCache.clear();
    Discovery.clear();
    await PlayerSession.clear();
    await Store.clear();
    if (!mounted) return;
    setState(() {
      _account = null;
      _guest = false;
      _shelf = null;
      _stack.clear();
      _fail = null;
    });
  }

  void _setSheet(bool open, {bool lyrics = false}) =>
      _player.showSheet(open, lyrics: lyrics);

  bool _darkNow() {
    if (_themeMode == 2) {
      return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    }
    return _themeMode == 1;
  }

  void _toggleTheme() => _setThemeMode(_darkNow() ? 0 : 1);

  void _setThemeMode(int mode) {
    setState(() {
      _themeMode = mode;
      Tok.apply(
        mode == 1 ||
            (mode == 2 &&
                MediaQuery.platformBrightnessOf(context) == Brightness.dark),
      );
    });
    SettingsStore.saveTheme(mode);
  }

  void _setTab(Tab tab) {
    SessionCache.setTab(tab);
    setState(() => _tab = tab);
  }

  void _openMenu() {
    final dark = _darkNow();
    showTopMenu(
      context,
      account: _account,
      dark: dark,
      onToggleTheme: _toggleTheme,
      onSignOut: _signOut,
      themeMode: _themeMode,
      onThemeMode: _setThemeMode,
      onAppearance: () => setState(() {}),
      gameMode: _gameMode,
      onGameMode: _setGameMode,
      mode: _homeMode,
      onMode: _setHomeMode,
    );
  }

  /// Picking a page from the menu also leaves whatever collection or song page
  /// was open: the new page belongs at the top of the app, not under a song.
  void _setHomeMode(HomeMode mode) {
    SettingsStore.saveHome(mode);
    setState(() {
      _homeMode = mode;
      _stack.clear();
    });
  }

  void _setGameMode(bool value) {
    setState(() => _gameMode = value);
    SettingsStore.saveGame(value);
  }

  /// Opens the chart from the top. A song with no source at all (the sample
  /// library before login) has no clock to run a chart against, so it is kept
  /// out instead of dropping the player into a frozen screen.
  void _openGame() {
    if (_game) return;
    final playable = _player.localPath != null || _player.track.id.isNotEmpty;
    if (!playable) {
      _player.say('游戏需要能播放的音源，登录或播放本地文件后再玩');
      return;
    }
    _setSheet(false);
    setState(() => _game = true);
  }

  void _closeGame() {
    if (!_game) return;
    setState(() => _game = false);
  }

  void _back() {
    if (_game) {
      _closeGame();
      return;
    }
    if (_player.sheet) {
      _setSheet(false);
      return;
    }
    if (_stack.isNotEmpty) setState(_stack.removeLast);
  }

  void _open(Item item) {
    setState(() => _stack.add(_Layer(item)));
  }

  void _openTrack(Track track, Item item) {
    setState(() => _stack.add(_Layer(item, track)));
  }

  Future<void> _pickFile() async {
    final path = await PlatformBridge.pickAudio();
    if (path != null) _openFile(path);
  }

  void _openFile(String path) {
    final label = path.split('/').last.split('\\').last;
    _player.playLocal(path, label.isEmpty ? '本地音频' : label);
    _setSheet(false);
  }

  void _playAll(Item item, List<Track> tracks) {
    if (tracks.isEmpty) return;
    _player.playQueue(tracks, 0, item.cover, item.name);
  }

  void _openCloud() {
    final cloud = _shelf?.cloud ?? const <Track>[];
    if (cloud.isEmpty) return;
    _open(
      Item(
        id: 'cloud',
        kind: Kind.playlist,
        name: '云盘',
        sub: '${cloud.length} 首 · 上传的原始文件',
        cover:
            cloud
                .firstWhere((t) => t.cover != null, orElse: () => cloud.first)
                .cover ??
            '',
        tracks: cloud,
      ),
    );
  }

  /// The capsule's middle goes to level three as a list of what is playing —
  /// the same synthetic collection the Compose shell opened.
  void _openQueue() {
    final queue = _player.queue;
    if (queue.isEmpty) return;
    final item = Item(
      id: 'queue-${DateTime.now().microsecondsSinceEpoch}',
      kind: Kind.playlist,
      name: '正在播放',
      sub: '${queue.length} 首 · ${_player.source ?? '我的收藏'}',
      cover: _player.cover ?? '',
      tracks: queue,
    );
    setState(() {
      // The queue belongs beside the song, not on top of it: opened from a song
      // page it replaces that page, so closing the list lands on the album or
      // playlist it came from instead of the song page again.
      if (_stack.isNotEmpty && _stack.last.track != null) _stack.removeLast();
      _stack.add(_Layer(item));
    });
  }

  /// The capsule's cover is the shortcut into level three for whatever is
  /// playing: the same immersive page the collection rows open.
  void _openNowPlaying() {
    if (_player.queue.isEmpty) return;
    final track = _player.track;
    // Already on that song's page: the tap should do nothing rather than stack
    // a second copy of it.
    if (_stack.isNotEmpty &&
        _stack.last.track != null &&
        _stack.last.track!.id.isNotEmpty &&
        _stack.last.track!.id == track.id) {
      return;
    }
    final item = Item(
      id: 'now-playing',
      kind: Kind.playlist,
      name: _player.source ?? '正在播放',
      sub: '',
      cover: _player.cover ?? track.cover ?? '',
      tracks: _player.queue,
    );
    setState(() => _stack.add(_Layer(item, track)));
  }

  @override
  Widget build(BuildContext context) {
    // The palette is a mutable global. Re-apply it here so a page built after a
    // route pop cannot paint the old theme onto the new background.
    final dark = _darkNow();
    if (Tok.dark != dark) Tok.apply(dark);
    final showMain = _account != null || _guest;
    final intercept = _player.sheet || _stack.isNotEmpty || _game;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        EdgeGlass(
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: (_player.sheet || _game || dark) ? _lightIcons : _darkIcons,
            child: PopScope(
              canPop: !intercept,
              onPopInvokedWithResult: (didPop, result) {
                if (!didPop) _back();
              },
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  ColoredBox(color: Tok.bg, child: _shell(showMain, dark)),
                  if (_player.sheet)
                    Positioned.fill(
                      child: _player.sheetLyrics
                          ? LyricsSheet(
                              player: _player,
                              onClose: () => _setSheet(false),
                            )
                          : PlayerSheet(
                              player: _player,
                              onClose: () => _setSheet(false),
                            ),
                    ),
                  if (_game)
                    Positioned.fill(
                      child: GamePage(
                        player: _player,
                        track: _player.track,
                        api: widget.api,
                        onsets: widget.onsets,
                        onClose: _closeGame,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        // The home's chrome rides above the glass. Built inside the page it
        // would be part of the backdrop, and the rim would bend the clock, the
        // battery and the tabs as they approach the edge. Out here they stay
        // crisp to the pixel, and only the covers and titles scrolling beneath
        // the band are distorted.
        if (showMain && _stack.isEmpty && !_player.sheet && !_game)
          HomeChrome(
            mode: _homeMode,
            tab: _tab,
            onTab: _setTab,
            onMenu: _openMenu,
            dark: dark,
          ),
        // The same rule for the page a level up: its back bar is chrome, so it
        // rides above the rim instead of being bent by it. The page keeps the
        // empty slot, so nothing shifts when the app owns the bar.
        if (showMain && _stack.isNotEmpty && !_player.sheet && !_game)
          if (_stack.last.track == null)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Padding(
                padding: EdgeInsets.only(
                  top: MediaQuery.paddingOf(context).top,
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: NavBar(
                    title: _stack.last.item.name,
                    onBack: _back,
                  ),
                ),
              ),
            ),
        // One bar for the whole app, pinned to the bottom and drawn above the
        // glass: the bevel runs behind it, so the rim passes under the capsule
        // instead of fading its corner out as it leaves the pane. Level three
        // shows the same capsule as the library instead of a transport row of
        // its own. In game mode the bar makes room for its button.
        if (showMain && !_player.sheet && !_game) _bottomBar(),
      ],
    );
  }

  /// The capsule plus, in game mode, its gamepad button: the bar shrinks by
  /// exactly the button's width and gap so nothing else on screen moves.
  ///
  /// It is drawn above [EdgeGlass], so its numbers are the screen's: the page
  /// sits [EdgeGlass.inset] dp in from every edge, and both the bar and the
  /// lens's rectangle have to add that margin back or the bar hangs a few dp
  /// up and left of the page's own margin.
  Widget _bottomBar() {
    const height = 66.0;
    const orb = 48.0;
    const gap = 10.0;
    final edge = GlassSettings.edge ? EdgeGlass.metricsOf(context).inset : 0.0;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final screen = MediaQuery.sizeOf(context);
    final page = Size(screen.width - edge * 2, screen.height - edge * 2);
    final extra = _gameMode ? orb + gap : 0.0;
    final barLeft = 12.0;
    final barWidth = page.width - 24 - extra;
    final top = page.height - bottom - 14 - height;
    final bar = ui.Rect.fromLTWH(
      barLeft + edge,
      top + edge,
      barWidth,
      height,
    );
    final orbRect = ui.Rect.fromLTWH(
      bar.left + bar.width + gap,
      bar.top + (height - orb) / 2,
      orb,
      orb,
    );
    return Positioned(
      left: 0,
      right: 0,
      bottom: bottom + 14 + edge,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned(
            left: bar.left,
            top: 0,
            width: barWidth,
            height: height,
            child: Capsule(
              rect: bar,
              player: _player,
              onOpenSheet: () => _setSheet(true),
              onOpenLyrics: () => _setSheet(true, lyrics: true),
              onOpenList: _openQueue,
              onOpenSong: _openNowPlaying,
            ),
          ),
          if (_gameMode)
            Positioned(
              left: orbRect.left,
              top: orbRect.top - bar.top,
              width: orb,
              height: orb,
              child: GameOrb(rect: orbRect, onTap: _openGame),
            ),
        ],
      ),
    );
  }

  static const SystemUiOverlayStyle _darkIcons = SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );

  /// The full player is near black, so the clock and the home bar must turn white.
  static const SystemUiOverlayStyle _lightIcons = SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );

  /// The three levels, all of them mounted: the ones below the top only stop
  /// painting. Coming back to a list must not rebuild it — rebuilding it
  /// re-runs its fetch and re-fades every cover, which is the "refresh" you saw
  /// every time you came back from a song.
  Widget _shell(bool showMain, bool dark) {
    if (!showMain) {
      return KeyedSubtree(
        key: const ValueKey<String>('login'),
        child: LoginPage(
          api: widget.api,
          note: _loginNote,
          onLogin: _onLogin,
          onSkip: () {
            setState(() {
              _guest = true;
              _shelf ??= Shelf.mock();
            });
          },
        ),
      );
    }
    if (_shelf == null) {
      return KeyedSubtree(
        key: const ValueKey<String>('sync'),
        child: (!_syncing && _fail != null)
            ? _Failed(message: _fail!, onRetry: _sync)
            : _Loading(account: _account),
      );
    }
    final layers = _stack;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        _Level(
          key: const ValueKey<String>('home'),
          active: layers.isEmpty,
          enter: false,
          child: HomePage(
            api: widget.api,
            mode: _homeMode,
            onMode: _setHomeMode,
            tab: _tab,
            onTab: _setTab,
            player: _player,
            shelf: _shelf!,
            account: _account,
            dark: dark,
            onToggleTheme: _toggleTheme,
            themeMode: _themeMode,
            onThemeMode: _setThemeMode,
            onAppearance: () => setState(() {}),
            onOpen: _open,
            onSignOut: _signOut,
            onSignIn: () => setState(() => _guest = false),
            onPickFile: _pickFile,
            onCloud: _openCloud,
            onOpenSheet: () => _setSheet(true),
            gameMode: _gameMode,
            onGameMode: _setGameMode,
          ),
        ),
        for (final layer in layers)
          _Level(
            key: layer.key,
            active: identical(layer, layers.last),
            child: _page(layer, dark),
          ),
      ],
    );
  }

  Widget _page(_Layer layer, bool dark) {
    if (layer.track != null) {
      return ImmersiveSongPage(
        track: layer.track!,
        item: layer.item,
        player: _player,
        onBack: _back,
        onMenu: _openMenu,
        onQueue: _openQueue,
      );
    }
    return CollectionPage(
      api: widget.api,
      item: layer.item,
      player: _player,
      onBack: _back,
      onTrack: (track) => _openTrack(track, layer.item),
      onPlayAll: _playAll,
      onMenu: _openMenu,
      ownNav: false,
    );
  }
}

class _Level extends StatefulWidget {
  const _Level({
    super.key,
    required this.active,
    required this.child,
    this.enter = true,
  });

  /// Whether this level is the one on screen. Only that one paints and takes
  /// touches; the others keep their state and their scroll position.
  final bool active;

  final Widget child;

  /// A level that arrives on screen slides in. The library at startup does not.
  final bool enter;

  @override
  State<_Level> createState() => _LevelState();
}

class _LevelState extends State<_Level> with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1,
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0.06, 0),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _animation, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    if (widget.enter && widget.active) _animation.forward(from: 0);
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    return Offstage(
      offstage: !active,
      child: TickerMode(
        enabled: active,
        child: IgnorePointer(
          ignoring: !active,
          child: FadeTransition(
            opacity: _animation,
            child: SlideTransition(position: _slide, child: widget.child),
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.account});

  final Account? account;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(
            '正在同步资料库',
            style: tokText(15, weight: FontWeight.w600, color: Tok.ink),
          ),
          const SizedBox(height: 8),
          Text(
            account == null ? '…' : '${account!.nickname} · 歌单、专辑、播客、收藏',
            style: tokText(12, color: Tok.faint),
          ),
        ],
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              '资料库同步失败',
              style: tokText(16, weight: FontWeight.w700, color: Tok.ink),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: tokText(12, color: Tok.faint),
            ),
            const SizedBox(height: 18),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Tok.red,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  '重试',
                  style: tokText(
                    13,
                    weight: FontWeight.w600,
                    color: const Color(0xFFFFFFFF),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
