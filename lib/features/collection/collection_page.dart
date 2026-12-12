/// Level two: one playlist, album or podcast. Hero cover, kind label, the two
/// pills, then the lazy track list. The wash behind the hero is a blurred cover,
/// not a flat colour, exactly as in the Compose `CollectionScreen`.
library;

import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../data/api.dart';
import '../../data/appearance.dart';
import '../../data/cache.dart';
import '../../data/models.dart';
import '../../theme/tokens.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/nav_bar.dart';
import '../../widgets/pill.dart';
import '../../widgets/top_blur.dart';
import '../../widgets/track_row.dart';
import '../player/player_controller.dart';

class CollectionPage extends StatefulWidget {
  const CollectionPage({
    super.key,
    required this.api,
    required this.item,
    required this.player,
    required this.onBack,
    required this.onTrack,
    required this.onPlayAll,
    this.onMenu,
    this.ownNav = true,
  });

  final Api api;
  final Item item;
  final PlayerController player;
  final VoidCallback onBack;
  final ValueChanged<Track> onTrack;
  final void Function(Item item, List<Track> tracks) onPlayAll;
  final VoidCallback? onMenu;

  /// The app builds this page's bar above the glass rim so the bevel never
  /// bends it; the page then leaves the slot empty. Standalone use keeps it.
  final bool ownNav;

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  late List<Track> _tracks;
  bool _fetching = false;
  String? _fetchError;

  String get _cacheKey =>
      '${widget.item.kind.name.toUpperCase()}-${widget.item.id}';

  @override
  void initState() {
    super.initState();
    final cached = SessionCache.tracks(_cacheKey);
    _tracks = cached ?? widget.item.tracks;
    _load();
  }

  Future<void> _load() async {
    final cached = SessionCache.tracks(_cacheKey);
    if (cached != null && cached.isNotEmpty) {
      if (cached != _tracks) setState(() => _tracks = cached);
      return;
    }
    if (_tracks.isNotEmpty || widget.item.kind == Kind.podcast) return;
    setState(() {
      _fetching = true;
      _fetchError = null;
    });
    try {
      final tracks = widget.item.kind == Kind.album
          ? await widget.api.albumTracks(widget.item.id)
          : await widget.api.playlistTracks(widget.item.id);
      if (!mounted) return;
      setState(() => _tracks = tracks);
      if (tracks.isNotEmpty) SessionCache.putTracks(_cacheKey, tracks);
    } catch (error) {
      if (!mounted) return;
      setState(() => _fetchError = error.toString());
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final headTop = top + 48;

    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: Stack(
            children: <Widget>[
              CoverWash(
                cover: widget.item.cover,
                height: 250,
                tint: Tok.bg,
                strength: 0.20,
              ),
              ListView.builder(
                controller: SessionCache.list(_cacheKey),
                padding: EdgeInsets.only(top: headTop, bottom: 130),
                itemCount: 1 + _tracks.length,
                itemBuilder: (context, index) {
                  if (index == 0) return _hero();
                  final i = index - 1;
                  final t = _tracks[i];
                  return TrackRow(
                    index: widget.item.kind == Kind.podcast ? null : i + 1,
                    track: t,
                    playing: t.name == widget.player.track.name,
                    onTap: () {
                      // Tapping the song that is already up must not restart
                      // it from zero: it just opens the page.
                      final current = widget.player.track;
                      final same = (t.id.isNotEmpty && current.id.isNotEmpty)
                          ? t.id == current.id
                          : t.name == current.name;
                      if (!same) {
                        widget.player.playQueue(
                          _tracks,
                          i,
                          widget.item.cover,
                          widget.item.name,
                        );
                      }
                      widget.onTrack(t);
                    },
                  );
                },
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: TopBlur(
            height: headTop + 30,
            dark: Tok.dark,
            // The frost and the scrim are the theme's dial, not this page's
            // own decision: turning them off in the appearance sheet has to
            // clear this header too.
            haze: GlassSettings.topHaze,
            blur: GlassSettings.topBlur,
            opacity: GlassSettings.topHazeOpacity,
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.only(top: top),
            child: widget.ownNav
                ? NavBar(title: widget.item.name, onBack: widget.onBack)
                : const SizedBox(height: NavBar.size + NavBar.top * 2),
          ),
        ),
      ],
    );
  }

  Widget _hero() {
    final kindLabel =
        widget.item.kindLabel ??
        switch (widget.item.kind) {
          Kind.playlist => '歌单',
          Kind.album => '专辑',
          Kind.podcast => '播客',
        };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CoverArt(
                url: widget.item.cover,
                seed: widget.item.id + widget.item.name,
                size: 116,
                radius: 12,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        kindLabel,
                        style: tokText(
                          11,
                          weight: FontWeight.w600,
                          color: Tok.red,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.item.name,
                        style: tokText(
                          24,
                          weight: FontWeight.w700,
                          lineHeight: 28,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.item.sub,
                        style: tokText(12, color: Tok.faint),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16, top: 18),
          child: Row(
            children: <Widget>[
              Pill(
                text: '播放全部',
                filled: true,
                glyph: true,
                onTap: () => widget.onPlayAll(widget.item, _tracks),
              ),
              const SizedBox(width: 10),
              Pill(
                text: '随机播放',
                filled: false,
                shuffle: true,
                onTap: () {
                  if (_tracks.isEmpty) return;
                  widget.player.playQueue(
                    _tracks,
                    _tracks.length > 1 ? Random().nextInt(_tracks.length) : 0,
                    widget.item.cover,
                    widget.item.name,
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (_fetching)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 10, bottom: 10),
            child: Text('正在同步曲目…', style: tokText(12, color: Tok.faint)),
          )
        else if (_fetchError != null)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 10, bottom: 10),
            child: Text(
              '曲目同步失败：$_fetchError',
              style: tokText(12, color: Tok.red),
            ),
          )
        else if (_tracks.isEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 10, bottom: 10),
            child: Text(
              widget.item.kind == Kind.podcast ? '播客单集暂未接入' : '这个条目还没有曲目',
              style: tokText(12, color: Tok.faint),
            ),
          ),
      ],
    );
  }
}
