/// 排行榜: the four big charts with their top songs, then every other chart
/// as a cover grid. The data is the same [Discovery] the 为你推荐 page holds,
/// so opening this page after that one never asks the network again.
library;

import 'package:flutter/widgets.dart';

import '../../data/api.dart';
import '../../data/cache.dart';
import '../../data/discovery.dart';
import '../../data/models.dart';
import '../../data/session.dart';
import '../../theme/tokens.dart';
import '../../widgets/discovery_cards.dart';

class ChartsPage extends StatefulWidget {
  const ChartsPage({
    super.key,
    required this.api,
    required this.account,
    required this.headTop,
    required this.onOpen,
  });

  final Api api;
  final Account? account;
  final double headTop;
  final ValueChanged<Item> onOpen;

  @override
  State<ChartsPage> createState() => _ChartsPageState();
}

class _ChartsPageState extends State<ChartsPage> {
  Discovery? _data;
  bool _loading = true;
  String? _error;

  String get _key => widget.account?.userId.toString() ?? 'guest';

  @override
  void initState() {
    super.initState();
    final cached = Discovery.cached(_key);
    if (cached != null) {
      _data = cached;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Discovery.load(
        widget.api,
        _key,
        signedIn: widget.account != null,
        force: force,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '检查一下网络再试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final charts = _data?.charts ?? const <Item>[];
    return ListView(
      controller: SessionCache.list('charts-$_key'),
      padding: EdgeInsets.fromLTRB(16, widget.headTop, 16, 132),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: Text(
                '排行榜',
                style: tokText(
                  22,
                  weight: FontWeight.w700,
                  color: Tok.ink,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text('每日更新', style: tokText(11.5, color: Tok.faint)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text('官方榜单，每天同一时间更新', style: tokText(12, color: Tok.muted)),
        const SizedBox(height: 18),
        if (charts.isEmpty)
          _ChartsState(
            loading: _loading,
            error: _error,
            onRetry: () => _load(force: true),
          )
        else ...<Widget>[
          for (final chart in charts.take(4)) ...<Widget>[
            ChartCard(item: chart, onTap: () => widget.onOpen(chart)),
            const SizedBox(height: 10),
          ],
          if (charts.length > 4) ...<Widget>[
            const SizedBox(height: 16),
            SectionTitle('全部榜单', trailing: '共 ${charts.length} 个'),
            const SizedBox(height: 12),
            for (var i = 4; i < charts.length; i += 2) ...<Widget>[
              if (i > 4) const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: PlaylistCard(
                      item: charts[i],
                      onTap: () => widget.onOpen(charts[i]),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: i + 1 < charts.length
                        ? PlaylistCard(
                            item: charts[i + 1],
                            onTap: () => widget.onOpen(charts[i + 1]),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ],
          ],
        ],
      ],
    );
  }
}

class _ChartsState extends StatelessWidget {
  const _ChartsState({
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading && error == null) {
      return Text('正在拉取榜单…', style: tokText(12, color: Tok.faint));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '榜单加载失败',
          style: tokText(14, weight: FontWeight.w600, color: Tok.ink),
        ),
        const SizedBox(height: 6),
        Text(error ?? '', style: tokText(11.5, color: Tok.faint)),
        const SizedBox(height: 10),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onRetry,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Tok.red,
              borderRadius: BorderRadius.circular(50),
            ),
            child: Text(
              '重试',
              style: tokText(
                12.5,
                weight: FontWeight.w600,
                color: const Color(0xFFFFFFFF),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
