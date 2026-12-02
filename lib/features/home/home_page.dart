/// Level one: the library. Four tabs (歌单 / 专辑 / 播客 / 收藏), a centred tab
/// strip in the glass bar, horizontal drag to change tabs, and the page sliding
/// underneath the progressive blur instead of being hidden by a white plate.
library;

import 'package:flutter/widgets.dart';

import '../../data/models.dart';
import '../../data/session.dart';
import '../../data/settings.dart';
import '../../data/shelf.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_menu.dart';
import '../../widgets/glyphs.dart';
import '../../widgets/top_blur.dart';
import '../library/favorite_list.dart';
import '../library/item_grid.dart';
import '../library/podcast_list.dart';
import '../player/player_controller.dart';
import 'for_you_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.tab,
    required this.onTab,
    required this.player,
    required this.shelf,
    required this.account,
    required this.dark,
    required this.onToggleTheme,
    required this.themeMode,
    required this.onThemeMode,
    required this.onAppearance,
    required this.onOpen,
    required this.onSignOut,
    required this.onSignIn,
    required this.onPickFile,
    required this.onCloud,
    required this.onOpenSheet,
    this.gameMode = false,
    this.onGameMode,
  });

  final Tab tab;
  final ValueChanged<Tab> onTab;
  final PlayerController player;
  final Shelf shelf;
  final Account? account;
  final bool dark;
  final VoidCallback onToggleTheme;
  final int themeMode;
  final ValueChanged<int> onThemeMode;
  final VoidCallback onAppearance;
  final ValueChanged<Item> onOpen;
  final VoidCallback onSignOut;
  final VoidCallback onSignIn;
  final VoidCallback onPickFile;
  final VoidCallback onCloud;
  final VoidCallback onOpenSheet;
  final bool gameMode;
  final ValueChanged<bool>? onGameMode;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  double _drag = 0;
  bool _forYou = SettingsStore.forYou;

  void _pickMode(bool value) {
    if (_forYou == value) return;
    setState(() => _forYou = value);
    SettingsStore.saveForYou(value);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final headTop = top + 96;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final limit = 56 / dpr;
    final contentTop = _forYou ? top + 56.0 : headTop;
    final blurHeight = _forYou ? top + 56.0 : headTop + 36;

    return Stack(
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) => _drag = 0,
          onHorizontalDragUpdate: (details) => _drag += details.delta.dx,
          onHorizontalDragEnd: (_) {
            if (_forYou) return;
            final tabs = Tab.values;
            final i = tabs.indexOf(widget.tab);
            if (_drag < -limit && i < tabs.length - 1) {
              widget.onTab(tabs[i + 1]);
            }
            if (_drag > limit && i > 0) {
              widget.onTab(tabs[i - 1]);
            }
            _drag = 0;
          },
          child: SizedBox.expand(
            child: _forYou
                ? ForYouPage(
                    shelf: widget.shelf,
                    player: widget.player,
                    account: widget.account,
                    headTop: contentTop,
                    onOpen: widget.onOpen,
                    onOpenSheet: widget.onOpenSheet,
                  )
                : switch (widget.tab) {
                    Tab.favorites => FavoriteList(
                      player: widget.player,
                      headTop: headTop,
                      favorites: widget.shelf.favorites,
                      account: widget.account,
                      onSignIn: widget.onSignIn,
                      onSignOut: widget.onSignOut,
                      onPickFile: widget.onPickFile,
                      cloud: widget.shelf.cloud,
                      onCloud: widget.onCloud,
                    ),
                    Tab.podcasts => PodcastList(
                      shows: widget.shelf.podcasts,
                      onOpen: widget.onOpen,
                      headTop: headTop,
                    ),
                    _ => ItemGrid(
                      tab: widget.tab,
                      items: widget.shelf.of(widget.tab),
                      onOpen: widget.onOpen,
                      headTop: headTop,
                    ),
                  },
          ),
        ),

        // The white top edge: content melts into it as it scrolls underneath.
        Align(
          alignment: Alignment.topCenter,
          child: TopBlur(height: blurHeight, dark: widget.dark),
        ),

        Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.only(top: top),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 2, right: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      _ModeButton(
                        forYou: _forYou,
                        onTap: () => showHomeMode(
                          context,
                          forYou: _forYou,
                          onPick: _pickMode,
                        ),
                      ),
                      const SizedBox(width: 3),
                      _TopIcon(
                        onTap: () {},
                        child: GlyphSearch(color: Tok.ink),
                      ),
                      _TopIcon(
                        onTap: () => showTopMenu(
                          context,
                          account: widget.account,
                          dark: widget.dark,
                          onToggleTheme: widget.onToggleTheme,
                          onSignOut: widget.onSignOut,
                          themeMode: widget.themeMode,
                          onThemeMode: widget.onThemeMode,
                          onAppearance: widget.onAppearance,
                          gameMode: widget.gameMode,
                          onGameMode: widget.onGameMode,
                        ),
                        child: GlyphMore(color: Tok.ink),
                      ),
                    ],
                  ),
                ),
                if (!_forYou) TabStrip(tab: widget.tab, onTab: widget.onTab),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TopIcon extends StatelessWidget {
  const _TopIcon({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(width: 42, height: 42, child: Center(child: child)),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({required this.forYou, required this.onTap});

  final bool forYou;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 30,
        padding: const EdgeInsets.only(left: 11, right: 7),
        decoration: BoxDecoration(
          color: Tok.chip,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              forYou ? '为你推荐' : '资料库',
              style: tokText(11.5, weight: FontWeight.w600, color: Tok.ink),
            ),
            const SizedBox(width: 3),
            GlyphChevronDown(size: 11, color: Tok.muted),
          ],
        ),
      ),
    );
  }
}

class TabStrip extends StatelessWidget {
  const TabStrip({super.key, required this.tab, required this.onTab});

  final Tab tab;
  final ValueChanged<Tab> onTab;

  @override
  Widget build(BuildContext context) {
    final tabs = Tab.values;
    return SizedBox(
      height: 50,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            for (var i = 0; i < tabs.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 30),
              _TabButton(
                tab: tabs[i],
                selected: tabs[i] == tab,
                onTap: () => onTab(tabs[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final Tab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              tab.label,
              style: tokText(
                15,
                weight: selected ? FontWeight.w700 : FontWeight.w400,
                color: selected ? Tok.ink : Tok.muted,
              ),
            ),
            const SizedBox(height: 5),
            Container(
              width: 22,
              height: 3,
              decoration: BoxDecoration(
                color: selected ? Tok.red : const Color(0x00000000),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
