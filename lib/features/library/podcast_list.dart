/// Subscribed podcasts with their covers, then a "latest episodes" run — the
/// same arrangement as the Compose `PodcastList`, including the sample episode
/// rows when a real show has no episodes wired up yet.
library;

import 'package:flutter/widgets.dart';

import '../../data/cache.dart';
import '../../data/library.dart';
import '../../data/models.dart';
import '../../theme/tokens.dart';
import '../../widgets/cover_art.dart';

class PodcastList extends StatelessWidget {
  const PodcastList({
    super.key,
    required this.shows,
    required this.onOpen,
    required this.headTop,
  });

  final List<Item> shows;
  final ValueChanged<Item> onOpen;
  final double headTop;

  @override
  Widget build(BuildContext context) {
    final episodes = <(Item, Track)>[
      for (final p in Library.of(Tab.podcasts))
        for (final t in p.tracks) (p, t),
    ];
    final headerCount = 2;
    return ListView.builder(
      controller: SessionCache.list('podcasts'),
      padding: EdgeInsets.fromLTRB(16, headTop, 16, 132),
      itemCount: headerCount + shows.length + episodes.length,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('订阅的播客', style: tokText(11.5, color: Tok.faint)),
          );
        }
        if (index <= shows.length) {
          final p = shows[index - 1];
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onOpen(p),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: <Widget>[
                  CoverArt(url: p.cover, seed: p.id, size: 62, radius: 10),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          p.name,
                          style: tokText(16, weight: FontWeight.w600),
                        ),
                        const SizedBox(height: 5),
                        Text(p.sub, style: tokText(11.5, color: Tok.faint)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final episodeIndex = index - shows.length - 1;
        if (episodeIndex == 0) {
          return Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 8),
            child: Text('最新单集', style: tokText(11.5, color: Tok.faint)),
          );
        }
        final (p, t) = episodes[episodeIndex - 1];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: <Widget>[
              CoverArt(url: p.cover, seed: p.id + t.name, size: 52, radius: 10),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(t.name, style: tokText(14, weight: FontWeight.w500)),
                    const SizedBox(height: 4),
                    Text(
                      '${p.name} · ${t.dur}',
                      style: tokText(11.5, color: Tok.faint),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
