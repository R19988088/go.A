/// Two-column playlist / album grid: 16 dp margins, 12 dp between columns,
/// 18 dp between rows, square covers and a play-count badge.
library;

import 'package:flutter/widgets.dart';

import '../../data/cache.dart';
import '../../data/models.dart';
import '../../theme/tokens.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/glyphs.dart';

class ItemGrid extends StatelessWidget {
  const ItemGrid({
    super.key,
    required this.tab,
    required this.items,
    required this.onOpen,
    required this.headTop,
  });

  final Tab tab;
  final List<Item> items;
  final ValueChanged<Item> onOpen;
  final double headTop;

  @override
  Widget build(BuildContext context) {
    final rows = (items.length + 1) ~/ 2;
    return ListView.builder(
      controller: SessionCache.list('grid-${tab.name}'),
      padding: EdgeInsets.fromLTRB(16, headTop + 6, 16, 132),
      itemCount: rows,
      itemBuilder: (context, row) {
        final left = items[row * 2];
        final right = row * 2 + 1 < items.length ? items[row * 2 + 1] : null;
        return Padding(
          padding: EdgeInsets.only(bottom: row == rows - 1 ? 0 : 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _Cell(item: left, onOpen: onOpen),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: right == null
                    ? const SizedBox.shrink()
                    : _Cell(item: right, onOpen: onOpen),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.item, required this.onOpen});

  final Item item;
  final ValueChanged<Item> onOpen;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onOpen(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Stack(
            children: <Widget>[
              AspectRatio(
                aspectRatio: 1,
                child: CoverArt(
                  url: item.cover,
                  seed: item.id + item.name,
                  width: double.infinity,
                  height: double.infinity,
                  radius: 10,
                  decodeWidth: 360,
                ),
              ),
              if (item.plays != null)
                Positioned(
                  top: 7,
                  right: 7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x57000000),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const GlyphPlay(size: 9, color: Color(0xFFFFFFFF)),
                        const SizedBox(width: 3),
                        Text(
                          item.plays!,
                          style: tokText(
                            10.5,
                            weight: FontWeight.w500,
                            color: const Color(0xFFFFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tokText(13.5, weight: FontWeight.w600, lineHeight: 17),
          ),
          const SizedBox(height: 4),
          Text(
            item.sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokText(11.5, color: Tok.faint),
          ),
        ],
      ),
    );
  }
}
