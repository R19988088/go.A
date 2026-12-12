/// Level one: the four library tabs, or one of the pages beside them. The top
/// is a single large capsule — the tabs of the library, or the name of the
/// page, with search at its right edge; the three dots beside it hold the
/// menu that switches between them. Content slides under the capsule, which
/// blurs it as it goes.
library;

import 'package:flutter/widgets.dart';

import '../../data/api.dart';
import '../../data/appearance.dart';
import '../../data/models.dart';
import '../../data/session.dart';
import '../../data/shelf.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_menu.dart';
import '../../widgets/edge_glass.dart';
import '../../widgets/glass_lens.dart';
import '../../widgets/glyphs.dart';
import '../../widgets/status_strip.dart';
import '../../widgets/top_blur.dart';
import '../charts/charts_page.dart';
import '../fm/fm_page.dart';
import '../library/favorite_list.dart';
import '../library/item_grid.dart';
import '../library/podcast_list.dart';
import '../player/player_controller.dart';
import 'for_you_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.api,
    required this.mode,
    required this.onMode,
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

  final Api api;
  final HomeMode mode;
  final ValueChanged<HomeMode> onMode;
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

  void _openMenu() {
    showTopMenu(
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
      mode: widget.mode,
      onMode: widget.onMode,
    );
  }

  @override
  Widget build(BuildContext context) {
    // The system strip is hidden, and [main] puts its inset back before any page
    // builds, so this is the same number it always was: nothing moves.
    final top = MediaQuery.paddingOf(context).top;
    final screen = MediaQuery.sizeOf(context);
    final contentTop = top + 58;

    // The capsule is the player bar's material at a smaller size: both are the
    // same [GlassLens], so it needs the same screen-space rectangle the bar
    // gets in app.dart. The menu button beside it is the round version, the
    // way game mode adds its own glass button next to the bar.
    const barLeft = 12.0;
    const barGap = 4.0;
    const dots = 46.0;
    const barHeight = 46.0;
    // `MediaQuery` still reports the whole screen, but this page is inset from
    // it by the glass edge. Ending the row at the screen instead of the page
    // made the capsule and its menu button run past the right rim, which reads
    // as the whole strip sitting to the right. Equal insets both sides keep the
    // menu bead the same 12 dp from the page edge the capsule is.
    final pageWidth =
        screen.width - (GlassSettings.edge ? EdgeGlass.inset * 2 : 0);
    final bar = Rect.fromLTWH(
      barLeft,
      top + 4,
      pageWidth - barLeft * 2 - barGap - dots,
      barHeight,
    );
    final dotsRect = Rect.fromLTWH(
      bar.right + barGap,
      top + 4,
      dots,
      barHeight,
    );

    return Stack(
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) => _drag = 0,
          onHorizontalDragUpdate: (details) => _drag += details.delta.dx,
          onHorizontalDragEnd: (_) {
            if (widget.mode != HomeMode.library) return;
            final tabs = Tab.values;
            final i = tabs.indexOf(widget.tab);
            const limit = 56.0;
            if (_drag < -limit && i < tabs.length - 1) {
              widget.onTab(tabs[i + 1]);
            }
            if (_drag > limit && i > 0) {
              widget.onTab(tabs[i - 1]);
            }
            _drag = 0;
          },
          child: SizedBox.expand(child: _body(contentTop)),
        ),

        // One pane from the screen's top to just under the capsule: frosted at
        // an even strength, shaded by a black scrim, both gone by the foot.
        Align(
          alignment: Alignment.topCenter,
          child: TopBlur(
            height: top + 4 + barHeight + 26,
            haze: GlassSettings.topHaze,
            blur: GlassSettings.topBlur,
            opacity: GlassSettings.topHazeOpacity,
          ),
        ),

        // The row the system strip used to occupy: the time on the left, one
        // battery cell on the right. Nothing else — no operator, no icons.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: top,
          child: StatusStrip(height: top, dark: widget.dark),
        ),

        Positioned(
          left: 0,
          right: 0,
          top: top + 4,
          height: barHeight,
          // The type on the strip reads [GlassSettings.textBrightness], so it
          // has to rebuild when that dial moves; the lens below it rebuilds
          // itself from the revision, this is the other half.
          child: ListenableBuilder(
            listenable: GlassSettings.changes,
            builder: (context, _) => Row(
              children: <Widget>[
                const SizedBox(width: barLeft),
                GlassLens(
                  rect: bar,
                  // The corner dial reads the same way the player bar's does:
                  // 1 is a true capsule, lower values square it off.
                  radius: GlassSettings.corner * (barHeight / 2),
                  bevel: barHeight,
                  // No pinned plate: the plate, the blur, the pull and the
                  // contour all come from [GlassSettings], so one dial moves both
                  // this capsule and the player bar. `bevel` is the face's own
                  // height, which keeps every radius the same fraction of it.
                  // No drop shadow of the player bar's size: a 40 dp blur of black
                  // around a bar that hangs over covers reads as a smudge, so the
                  // strip takes half of it.
                  shadow: true,
                  shadowScale: 0.175,
                  // The glass is only a surface: a tap that misses a tab or the
                  // search glyph must stop here instead of reaching the grid
                  // scrolling underneath.
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    child: _TopCapsule(
                      mode: widget.mode,
                      tab: widget.tab,
                      onTab: widget.onTab,
                      onMenu: _openMenu,
                      onSearch: () {},
                    ),
                  ),
                ),
                const SizedBox(width: barGap),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openMenu,
                  child: GlassLens(
                    rect: dotsRect,
                    radius: dots / 2,
                    bevel: GlassLens.beadBevel,
                    pull: GlassLens.beadPull,
                    shadow: true,
                    shadowScale: 0.175,
                    child: Center(child: GlyphMore(color: GlassLens.ink())),
                  ),
                ),
                const SizedBox(width: barLeft),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _body(double headTop) {
    return switch (widget.mode) {
      HomeMode.recommend => ForYouPage(
        api: widget.api,
        shelf: widget.shelf,
        player: widget.player,
        account: widget.account,
        headTop: headTop,
        onOpen: widget.onOpen,
        onOpenSheet: widget.onOpenSheet,
      ),
      HomeMode.fm => FmPage(
        api: widget.api,
        player: widget.player,
        account: widget.account,
        headTop: headTop,
      ),
      HomeMode.charts => ChartsPage(
        api: widget.api,
        account: widget.account,
        headTop: headTop,
        onOpen: widget.onOpen,
      ),
      HomeMode.library => switch (widget.tab) {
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
    };
  }
}

/// The big capsule at the top, cut from the same glass as the player bar. In
/// the library it is the four tabs, the chosen one on a raised pill; on the
/// other pages it is their name, with a chevron for the menu that switches
/// pages. Search sits at its right edge either way.
class _TopCapsule extends StatelessWidget {
  const _TopCapsule({
    required this.mode,
    required this.tab,
    required this.onTab,
    required this.onMenu,
    required this.onSearch,
  });

  final HomeMode mode;
  final Tab tab;
  final ValueChanged<Tab> onTab;
  final VoidCallback onMenu;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    // The type reads the same brightness dial as the bars and the round
    // buttons, so the top strip can go light or dark with them instead of
    // being pinned to the theme's ink.
    final ink = GlassLens.ink();
    final dim = GlassLens.ink();
    return Row(
      children: <Widget>[
        if (mode == HomeMode.library) ...<Widget>[
          const SizedBox(width: 4),
          Expanded(
            child: Row(
              children: <Widget>[
                for (final t in Tab.values)
                  Expanded(
                    child: _Segment(
                      label: t.label,
                      selected: t == tab,
                      onTap: () => onTab(t),
                    ),
                  ),
              ],
            ),
          ),
        ] else ...<Widget>[
          const SizedBox(width: 16),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onMenu,
              child: Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      mode.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokText(
                        15,
                        weight: FontWeight.w700,
                        color: ink,
                      ).copyWith(shadows: GlassLens.typeShadow),
                    ),
                  ),
                  const SizedBox(width: 3),
                  GlyphChevronDown(size: 11, color: dim),
                ],
              ),
            ),
          ),
        ],
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onSearch,
          child: SizedBox(
            width: 42,
            height: 46,
            child: Center(child: GlyphSearch(size: 19, color: GlassLens.ink())),
          ),
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The selected tab sinks into the glass as a dark plate. It used to be a
    // lit one — 18% white plus a white hairline — which read as a faint glow
    // on an already light bar and left the chosen tab hard to find.
    final fill = Tok.dark ? const Color(0x33FFFFFF) : const Color(0xE6141416);
    // One ink for every label, the player bar's own white: the tabs differ by
    // weight, not by opacity, so the strip and the bar can never read as two
    // different whites. The chip behind the chosen tab is what marks it.
    final onFill = GlassLens.ink();
    final offFill = GlassLens.ink();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 32,
        margin: const EdgeInsets.symmetric(vertical: 7, horizontal: 1.5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? fill : const Color(0x00000000),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: tokText(
            13.5,
            weight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? onFill : offFill,
          ).copyWith(shadows: GlassLens.typeShadow),
        ),
      ),
    );
  }
}
