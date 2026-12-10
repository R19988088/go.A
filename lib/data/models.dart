/// Everything a list row needs, with the same field names and meanings as the
/// Compose build's `Library.kt`, so the JSON on disk stays readable by both.
library;

enum Kind { playlist, album, podcast }

/// What the top capsule is showing: the library's four tabs, or one of the
/// pages beside it. The menu picks between them.
enum HomeMode {
  recommend('为你推荐'),
  library('资料库'),
  fm('私人 FM'),
  charts('排行榜');

  const HomeMode(this.label);

  final String label;
}

class Track {
  const Track({
    required this.name,
    required this.artist,
    this.dur = '',
    this.cover,
    this.vip = false,
    this.alias,
    this.id = '',
    this.ms = 0,
    this.cloud = false,
    this.size = '',
    this.path = '',
  });

  final String name;
  final String artist;
  final String dur;
  final String? cover;
  final bool vip;
  final String? alias;
  final String id;
  final int ms;

  /// From the cloud drive: the stream is a plain download, decoded by the alac player.
  final bool cloud;

  /// "48.8 MB", "9.4 MB" for cloud uploads.
  final String size;

  /// Original file name in the cloud drive, e.g. "02. Sicily.m4a".
  final String path;

  Track copyWith({
    String? name,
    String? artist,
    String? dur,
    String? cover,
    bool? vip,
    String? alias,
    String? id,
    int? ms,
    bool? cloud,
    String? size,
    String? path,
    bool clearCover = false,
  }) {
    return Track(
      name: name ?? this.name,
      artist: artist ?? this.artist,
      dur: dur ?? this.dur,
      cover: clearCover ? null : (cover ?? this.cover),
      vip: vip ?? this.vip,
      alias: alias ?? this.alias,
      id: id ?? this.id,
      ms: ms ?? this.ms,
      cloud: cloud ?? this.cloud,
      size: size ?? this.size,
      path: path ?? this.path,
    );
  }
}

class Item {
  const Item({
    required this.id,
    required this.kind,
    required this.name,
    required this.sub,
    required this.cover,
    this.plays,
    this.tracks = const <Track>[],
    this.preview = const <Track>[],
    this.kindLabel,
  });

  final String id;
  final Kind kind;
  final String name;
  final String sub;
  final String cover;
  final String? plays;
  final List<Track> tracks;

  /// A chart's top songs, as its card lists them. Empty for everything else.
  final List<Track> preview;

  /// Overrides the kind label a collection page shows: a chart is a playlist
  /// underneath, but its page says 榜单, and the daily picks say 每日推荐.
  final String? kindLabel;
}

/// The four library tabs: the whole app is the library, nothing else.
enum Tab {
  playlists('歌单'),
  albums('专辑'),
  podcasts('播客'),
  favorites('收藏');

  const Tab(this.label);

  final String label;
}
