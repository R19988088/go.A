/// The rotating pool of real tracks and the sample shelf the app shows before
/// a login exists ("先逛逛"). Same titles, artists, covers and lengths as the
/// Compose build's `Library.kt`.
library;

import 'models.dart';

const String _p1 = 'https://p1.music.126.net';
const String _p2 = 'https://p2.music.126.net';
const String _q = '?param=400y400';

const List<Track> _pool = <Track>[
  Track(
    name: '愛して愛して愛して',
    artist: 'きくお, 初音ミク',
    dur: '4:27',
    cover: '$_p2/_aiEWS_WypBnn0JmzBYHHg==/109951165761726247.jpg$_q',
    alias: 'アイシテアイシテアイシテ',
  ),
  Track(
    name: 'しかばねの踊り',
    artist: 'きくお',
    dur: '3:49',
    cover: '$_p2/I3XunOL3IGvZeEuT6ZtXkQ==/7923080790859517.jpg$_q',
  ),
  Track(
    name: '天国へ行こう',
    artist: 'きくお, 初音ミク',
    dur: '4:40',
    cover: '$_p2/O_-Q_NEGD1koajtQX0UOgA==/109951165761727730.jpg$_q',
    vip: true,
  ),
  Track(
    name: '幸福な死を',
    artist: 'きくお',
    dur: '4:02',
    cover: '$_p2/TNeEpSwp4tXZI_4xPa-ZIw==/109951165761724330.jpg$_q',
  ),
  Track(
    name: 'まっくらクラクラ',
    artist: 'きくお',
    dur: '3:11',
    cover: '$_p2/qqo0A0PWLF05vyZfsUBxCA==/109951165759680754.jpg$_q',
  ),
  Track(
    name: 'ふたつの木馬',
    artist: 'きくお, 初音ミク',
    dur: '3:58',
    cover: '$_p2/0ErUNx0pD-gSlsQKN5Sqpw==/109951168484216482.jpg$_q',
  ),
  Track(
    name: '君はできない子',
    artist: 'きくお',
    dur: '4:28',
    cover: '$_p2/_aiEWS_WypBnn0JmzBYHHg==/109951165761726247.jpg$_q',
  ),
  Track(
    name: '深い森のなかで',
    artist: 'きくお, 綺萱',
    dur: '3:51',
    cover: '$_p2/TNeEpSwp4tXZI_4xPa-ZIw==/109951165761724330.jpg$_q',
  ),
  Track(
    name: '陽差しはつかの間',
    artist: 'きくお, si_ku',
    dur: '3:25',
    cover: '$_p2/O_-Q_NEGD1koajtQX0UOgA==/109951165761727730.jpg$_q',
  ),
  Track(
    name: 'おやすみなさい',
    artist: 'きくお',
    dur: '2:54',
    cover: '$_p2/I3XunOL3IGvZeEuT6ZtXkQ==/7923080790859517.jpg$_q',
  ),
];

List<Track> _slice(int count, [int offset = 0]) =>
    List<Track>.generate(count, (i) => _pool[(i + offset) % _pool.length]);

final List<Item> _playlists = <Item>[
  Item(
    id: 'pl1',
    kind: Kind.playlist,
    name: 'kikuo',
    sub: '93 首 · 5.3 万次播放',
    cover: '$_p1/APCryJDrGU_NJJRqJLyOyw==/109951165889189311.jpg$_q',
    plays: '5.3万',
    tracks: _slice(12),
  ),
  Item(
    id: 'pl2',
    kind: Kind.playlist,
    name: 'きくお(kikuo)',
    sub: '44 首 · 16 万次播放',
    cover: '$_p1/j1pEMwQWXCiAlHwgL8lOTA==/109951164188591052.jpg$_q',
    plays: '16万',
    tracks: _slice(11, 1),
  ),
  Item(
    id: 'pl3',
    kind: Kind.playlist,
    name: '不听kikuo纯音乐的人生是不完整的',
    sub: '120 首 · 1099 次播放',
    cover: '$_p1/Iv2v9sRRJm0WnkC3TtBBfA==/109951169587969196.jpg$_q',
    plays: '1099',
    tracks: _slice(10, 2),
  ),
  Item(
    id: 'pl4',
    kind: Kind.playlist,
    name: 'Kikuo 神的孩子在编曲',
    sub: '60 首 · 632 次播放',
    cover: '$_p1/vDL5Gq_MiDxgrlJtHeNP7Q==/109951169369736429.jpg$_q',
    plays: '632',
    tracks: _slice(13, 3),
  ),
  Item(
    id: 'pl5',
    kind: Kind.playlist,
    name: 'kikuo的黑色童话',
    sub: '37 首 · 4 万次播放',
    cover: '$_p1/R2xg2lZiw4hcZAIzrBSGbA==/1374389538553350.jpg$_q',
    plays: '4万',
    tracks: _slice(14, 4),
  ),
  Item(
    id: 'pl6',
    kind: Kind.playlist,
    name: 'KIKUO／きくお的世界＿',
    sub: '88 首 · 1.8 万次播放',
    cover: '$_p1/FfsKqvbb-nejfZnFoQStdA==/109951166042950644.jpg$_q',
    plays: '1.8万',
    tracks: _slice(12, 5),
  ),
];

final List<Item> _albums = <Item>[
  Item(
    id: 'al1',
    kind: Kind.album,
    name: 'きくおミク6',
    sub: '2020 · 12 首',
    cover: '$_p2/_aiEWS_WypBnn0JmzBYHHg==/109951165761726247.jpg$_q',
    tracks: _slice(12),
  ),
  Item(
    id: 'al2',
    kind: Kind.album,
    name: 'きくおミク3',
    sub: '2015 · 13 首',
    cover: '$_p2/I3XunOL3IGvZeEuT6ZtXkQ==/7923080790859517.jpg$_q',
    tracks: _slice(11, 1),
  ),
  Item(
    id: 'al3',
    kind: Kind.album,
    name: 'きくおミク5',
    sub: '2018 · 10 首',
    cover: '$_p2/O_-Q_NEGD1koajtQX0UOgA==/109951165761727730.jpg$_q',
    tracks: _slice(10, 2),
  ),
  Item(
    id: 'al4',
    kind: Kind.album,
    name: 'きくおミク2',
    sub: '2013 · 11 首',
    cover: '$_p2/TNeEpSwp4tXZI_4xPa-ZIw==/109951165761724330.jpg$_q',
    tracks: _slice(11, 3),
  ),
  Item(
    id: 'al5',
    kind: Kind.album,
    name: 'KIKUOWORLD',
    sub: '2019 · 11 首',
    cover: '$_p2/qqo0A0PWLF05vyZfsUBxCA==/109951165759680754.jpg$_q',
    tracks: _slice(11, 4),
  ),
  Item(
    id: 'al6',
    kind: Kind.album,
    name: 'きくおミク7',
    sub: '2023 · 11 首',
    cover: '$_p2/0ErUNx0pD-gSlsQKN5Sqpw==/109951168484216482.jpg$_q',
    tracks: _slice(11, 5),
  ),
];

final List<Item> _podcasts = <Item>[
  Item(
    id: 'pc1',
    kind: Kind.podcast,
    name: 'Kikuo自用',
    sub: '无机质的冥王星 · 28 期',
    cover: '$_p1/oZcsCYtB6lKS8qzMpaWgwQ==/109951171930328742.jpg$_q',
    tracks: const <Track>[
      Track(name: '第 28 期 · 把曲子拆成零件', artist: '无机质的冥王星', dur: '42:18'),
      Track(name: '第 27 期 · 关于和声的怪癖', artist: '无机质的冥王星', dur: '38:04'),
      Track(name: '第 26 期 · 深夜的合成器', artist: '无机质的冥王星', dur: '51:30'),
      Track(name: '第 25 期 · 听众来信', artist: '无机质的冥王星', dur: '29:12'),
    ],
  ),
  Item(
    id: 'pc2',
    kind: Kind.podcast,
    name: '声音设计',
    sub: 'Inrealis · 10 期',
    cover: '$_p1/DoH-TFrOsTcY5uyX9YnMIw==/109951169913148360.jpg$_q',
    tracks: const <Track>[
      Track(name: 'EP10 混响里的空间感', artist: 'Inrealis', dur: '24:07'),
      Track(name: 'EP09 采样与版权', artist: 'Inrealis', dur: '31:40'),
    ],
  ),
  Item(
    id: 'pc3',
    kind: Kind.podcast,
    name: '饭后设计师',
    sub: '别闹了昆汀 · 73 期',
    cover: '$_p1/c-PjOOIhLcM7wbJkQ2P3Vw==/109951164611031424.jpg$_q',
    tracks: const <Track>[
      Track(name: 'Vol.73 雨天适合听什么', artist: '别闹了昆汀', dur: '58:22'),
      Track(name: 'Vol.72 一个人的通勤', artist: '别闹了昆汀', dur: '46:15'),
    ],
  ),
];

final List<Track> _favorites = _pool;

class Library {
  static List<Item> of(Tab tab) => switch (tab) {
    Tab.playlists => _playlists,
    Tab.albums => _albums,
    Tab.podcasts => _podcasts,
    Tab.favorites => const <Item>[],
  };

  static List<Track> get favorites => _favorites;

  static Item? find(String id) {
    for (final item in [..._playlists, ..._albums, ..._podcasts]) {
      if (item.id == id) return item;
    }
    return null;
  }
}
