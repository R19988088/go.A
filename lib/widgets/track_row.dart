/// One track row: optional index, title (red while playing), a VIP tag, the
/// artist / cloud-file line and the duration. Same metrics as `TrackRow`.
library;

import 'package:flutter/widgets.dart';

import '../data/models.dart';
import '../theme/tokens.dart';

class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.index,
    required this.track,
    required this.playing,
    required this.onTap,
  });

  final int? index;
  final Track track;
  final bool playing;
  final VoidCallback onTap;

  String get _sub {
    if (!track.cloud) return track.artist;
    if (track.artist == '未知歌手') return track.size.isEmpty ? '未知歌手' : track.size;
    if (track.size.isNotEmpty) return '${track.artist} · ${track.size}';
    return track.artist;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (index != null)
              SizedBox(
                width: 22,
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    index.toString(),
                    style: tokText(11, color: Tok.faint),
                  ),
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          track.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokText(
                            15,
                            weight: FontWeight.w500,
                            color: playing ? Tok.red : Tok.ink,
                          ),
                        ),
                      ),
                      if (track.vip) ...<Widget>[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            border: Border.all(
                              width: 1,
                              color: Tok.red.withValues(alpha: 0.5),
                            ),
                            borderRadius: BorderRadius.circular(2.5),
                          ),
                          child: Text(
                            'VIP',
                            maxLines: 1,
                            softWrap: false,
                            style: tokText(
                              9,
                              weight: FontWeight.w700,
                              color: Tok.red,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokText(11.5, color: Tok.faint),
                  ),
                ],
              ),
            ),
            if (track.dur.isNotEmpty) ...<Widget>[
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(track.dur, style: tokText(11.5, color: Tok.faint)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
