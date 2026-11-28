/// What is playing, in what order, and how far along. The sound itself lives in
/// the native player; this class only decides which track comes next, steps the
/// quality ladder, mirrors progress into values and keeps the UI honest.
///
/// Same split as the Compose `PlayerState`: queue / index / quality / UI state
/// stay in Dart, so the migration cannot stall the sound.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/api.dart';
import '../../data/audio_bridge.dart';
import '../../data/format.dart';
import '../../data/library.dart';
import '../../data/models.dart';
import '../../data/paths.dart';
import '../../data/player_session.dart';
import '../../data/settings.dart';

class PlayerController extends ChangeNotifier {
  PlayerController({
    required this.api,
    required this.audio,
    PlayerSnapshot? restore,
    this.persist = true,
  }) {
    track = restore?.track ?? Library.favorites.first;
    cover = restore?.cover ?? track.cover;
    queue = restore?.queue ?? const <Track>[];
    index = queue.isEmpty
        ? -1
        : (restore?.index ?? 0).clamp(0, queue.length - 1);
    source = restore?.source;
    localPath = restore?.localPath;
    local = localPath != null;
    position.value = restore?.positionMs ?? 0;
    duration.value = restore?.durationMs ?? secondsOf(track) * 1000;
    audio.bind(
      onProgress: _onProgress,
      onEnd: () => skip(1),
      onError: _onError,
      onPlaying: _onPlaying,
      onSystemCommand: _onSystemCommand,
    );
    _announceMetadata();
  }

  final Api api;
  final AudioOutput audio;
  final bool persist;

  late Track track;
  bool now = false;
  String? cover;
  bool sheet = false;

  /// True when the opened full player is showing timed lyrics instead of the
  /// artwork page. The bar's cover opens straight into this mode.
  bool sheetLyrics = false;
  String? source;
  String? notice;
  List<Track> queue = const <Track>[];
  int index = -1;
  Quality quality = SettingsStore.quality;
  bool local = false;
  String? localPath;

  /// Position in milliseconds, updated at 60 Hz while playing by interpolating
  /// between the native progress reports. Only progress widgets listen to it,
  /// so a tick never rebuilds a list or a cover.
  final ValueNotifier<int> position = ValueNotifier<int>(0);
  final ValueNotifier<int> duration = ValueNotifier<int>(0);

  Timer? _ticker;
  Timer? _saveTimer;
  int _basePosition = 0;
  int _baseAt = 0;
  int _token = 0;
  bool _prepared = false;
  int _rung = 0;
  bool _lastAutoplay = true;

  /// The snapshot written on track changes and on app pause. The queue can be
  /// large (a 1333-track cloud drive), so writes are coalesced.
  void _scheduleSave() {
    if (!persist) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 350), () {
      _saveTimer = null;
      saveState();
    });
  }

  Future<void> saveState() {
    if (!persist) return Future<void>.value();
    return PlayerSession.save(
      PlayerSnapshot(
        track: track,
        queue: queue,
        index: index,
        source: source,
        cover: cover,
        positionMs: position.value,
        durationMs: duration.value,
        localPath: localPath,
      ),
    );
  }

  double get progress {
    final total = duration.value;
    if (total <= 0) return 0;
    return (position.value.toDouble() / total).clamp(0.0, 1.0);
  }

  int get elapsedSec => position.value ~/ 1000;
  int get totalSec => duration.value ~/ 1000;

  List<(String, String)> _ladder() {
    final top = quality.level;
    final runs = <(String, String)>[
      (top, 'flac'),
      ('exhigh', 'flac'),
      ('standard', 'aac'),
      ('standard', 'mp3'),
    ];
    return runs.toSet().toList();
  }

  void _setDuration(int ms) {
    if (ms <= 0) return;
    if (duration.value != ms) duration.value = ms;
  }

  void _onProgress(int at, int total) {
    _basePosition = at;
    _baseAt = DateTime.now().millisecondsSinceEpoch;
    _setDuration(total);
    if (position.value != at) position.value = at;
  }

  void _onPlaying(bool playing) {
    if (playing) {
      _baseAt = DateTime.now().millisecondsSinceEpoch;
      _ensureTicker();
    } else {
      _basePosition = position.value;
      _stopTicker();
      _scheduleSave();
    }
    if (now != playing) {
      now = playing;
      notifyListeners();
    }
  }

  /// Notification/lock-screen/Bluetooth transport buttons. Play and pause are
  /// handled natively; queue movement has to come back here where the queue is.
  void _onSystemCommand(String command) {
    switch (command) {
      case 'next':
        skip(1);
      case 'previous':
        rewind();
    }
  }

  void _announceMetadata() {
    audio.setMetadata(
      title: track.name,
      artist: track.artist,
      album: source,
      cover: cover ?? track.cover,
      durationMs: duration.value,
    );
  }

  /// The 60 Hz interpolation timer only exists while something is actually
  /// playing: idle pages must not ask for frames they would throw away.
  void _ensureTicker() {
    _ticker ??= Timer.periodic(const Duration(milliseconds: 16), _tick);
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  void _onError(int code, String message, bool undecodable) {
    // A container or codec the phone cannot decode: drop a rung and retry.
    if (undecodable && _rung < _ladder().length - 1) {
      _rung += 1;
      notice = null;
      fetch(track, _lastAutoplay);
    } else {
      notice = message;
      now = false;
      _stopTicker();
      notifyListeners();
    }
  }

  void _tick(Timer timer) {
    if (!now) {
      _stopTicker();
      return;
    }
    final elapsed = DateTime.now().millisecondsSinceEpoch - _baseAt;
    var at = _basePosition + elapsed;
    final total = duration.value;
    if (total > 0 && at > total) at = total;
    if (at != position.value) position.value = at;
  }

  void play(Track t, String? c, [String? from]) {
    final at = queue.indexWhere(
      (it) => it.name == t.name && it.artist == t.artist,
    );
    if (at >= 0) {
      index = at;
      source = from ?? source;
      load(c, autoplay: true);
    } else {
      playQueue(<Track>[t], 0, c, from);
    }
  }

  /// Starts [list] at [at]; the queue keeps next/prev working inside that list.
  void playQueue(List<Track> list, int at, String? c, String? from) {
    if (list.isEmpty) return;
    queue = list;
    index = at.clamp(0, list.length - 1);
    source = from;
    load(c, autoplay: true);
  }

  void toggle() {
    if (track.id.isEmpty) return;
    if (now) {
      audio.pause();
      now = false;
      _stopTicker();
      _scheduleSave();
      notifyListeners();
    } else if (_prepared) {
      _baseAt = DateTime.now().millisecondsSinceEpoch;
      audio.play();
      now = true;
      _ensureTicker();
      _scheduleSave();
      notifyListeners();
    } else if (local && localPath != null) {
      playLocal(localPath!, track.name);
    } else {
      load(cover, autoplay: true);
    }
  }

  void skip(int step) {
    if (queue.isEmpty) return;
    index = ((index + step) % queue.length + queue.length) % queue.length;
    load(null, autoplay: true);
  }

  /// Previous, unless you are already a few seconds in: then it restarts the track.
  void rewind() {
    if (progress > 0.02 && totalSec > 15) {
      seek(0);
      _baseAt = DateTime.now().millisecondsSinceEpoch;
      audio.play();
      now = true;
      _ensureTicker();
      notifyListeners();
    } else {
      skip(-1);
    }
  }

  void seek(double frac) {
    if (duration.value <= 0) return;
    final at = (frac.clamp(0.0, 1.0) * duration.value).toInt();
    _basePosition = at;
    _baseAt = DateTime.now().millisecondsSinceEpoch;
    position.value = at;
    audio.seekTo(at);
    _scheduleSave();
  }

  /// Steps the quality up one rung: 标准 → 较高 → 极高 → 无损 → Hi-Res → 标准.
  void cycleQuality() {
    quality = quality.next;
    SettingsStore.save(quality);
    notice = quality.label;
    notifyListeners();
    if (!local && track.id.isNotEmpty) {
      _rung = 0;
      _prepared = false;
      now = false;
      _stopTicker();
      fetch(track, true);
    }
  }

  /// Opens or closes the full player without every page having to know the flag.
  /// [lyrics] selects the timed-lyrics screen; opening the artwork page clears it.
  void showSheet(bool open, {bool lyrics = false}) {
    final changed = sheet != open || (open && sheetLyrics != lyrics);
    sheet = open;
    sheetLyrics = open && lyrics;
    if (changed) notifyListeners();
  }

  /// Plays a file picked from the phone: mp3, m4a, alac, flac, ogg, wav…
  void playLocal(String path, String label) {
    _token++;
    local = true;
    localPath = path;
    now = false;
    queue = const <Track>[];
    index = -1;
    track = Track(name: label, artist: '本地文件', path: path);
    cover = null;
    source = '本地文件';
    notice = null;
    position.value = 0;
    duration.value = 0;
    _basePosition = 0;
    _prepared = true;
    _scheduleSave();
    audio.loadLocal(path, true);
    now = true;
    _ensureTicker();
    _announceMetadata();
    notifyListeners();
  }

  void load(String? c, {required bool autoplay}) {
    _lastAutoplay = autoplay;
    local = false;
    localPath = null;
    final t = (index >= 0 && index < queue.length) ? queue[index] : track;
    track = t;
    cover = c ?? t.cover;
    notice = null;
    position.value = 0;
    _basePosition = 0;
    _baseAt = DateTime.now().millisecondsSinceEpoch;
    duration.value = secondsOf(t) * 1000;
    _prepared = false;
    now = false;
    _rung = 0;
    _stopTicker();
    _scheduleSave();
    _announceMetadata();
    notifyListeners();

    if (t.id.isEmpty) {
      notice = '示例数据没有音源，扫码登录后即可播放';
      notifyListeners();
      return;
    }
    fetch(t, autoplay);
  }

  Future<void> fetch(Track t, bool autoplay) async {
    final mine = ++_token;
    if (t.cloud) {
      // The whole drive wants the original file at full quality.
      audio.stop();
      final sound = await _songUrl(t.id, 'lossless', 'flac');
      if (mine != _token) return;
      if (sound == null) {
        notice = '这首歌取不到地址';
        notifyListeners();
        return;
      }
      await _openUpload(t, sound, mine, autoplay);
      return;
    }
    final runs = _ladder();
    final (level, type) = runs[_rung.clamp(0, runs.length - 1)];
    final sound = await _songUrl(t.id, level, type);
    if (mine != _token) return;
    if (sound == null) {
      notice = '这首歌暂无版权';
      now = false;
      notifyListeners();
      return;
    }
    if (sound.trial) notice = 'VIP 专享，仅能试听片段';
    // An upload also turns up inside ordinary playlists, and it comes back as an
    // m4a whose audio may be alac — no phone codec takes it. Route by the stream
    // itself instead of by which tab it was opened from.
    if (_isUpload(sound.url)) {
      audio.stop();
      await _openUpload(t, sound, mine, autoplay);
      return;
    }
    _prepared = true;
    await audio.load(
      sound.url,
      cacheKey: t.id,
      headers: _streamHeaders,
      autoplay: autoplay,
    );
    if (mine != _token) return;
    if (autoplay) {
      now = true;
      _ensureTicker();
    }
    notifyListeners();
  }

  Future<Sound?> _songUrl(String id, String level, String type) async {
    try {
      return await api.songUrl(id, level: level, encodeType: type);
    } catch (_) {
      return null;
    }
  }

  bool _isUpload(String url) => url.contains('privatecloud');

  /// An upload: download once, then hand the file to the built-in decoder, which
  /// plays alac and falls back to the platform player for anything else.
  Future<void> _openUpload(
    Track t,
    Sound sound,
    int mine,
    bool autoplay,
  ) async {
    final file = File(AppPaths.alacFile(t.id));
    if (!await file.exists() || await file.length() < 1024 * 1024) {
      notice = '准备中…';
      notifyListeners();
      final ok = await api.download(
        sound.url,
        file,
        headers: _streamHeaders,
        onPercent: (p) {
          if (p < 100) {
            notice = '下载 $p%';
            notifyListeners();
          }
        },
      );
      if (mine != _token) return;
      if (!ok) {
        notice = '下载失败，检查一下网络';
        notifyListeners();
        return;
      }
      await _pruneUploads(t.id);
    }
    if (mine != _token) return;
    notice = null;
    _prepared = true;
    await audio.playAlacFile(file.path, autoplay);
    if (mine != _token) return;
    if (autoplay) {
      now = true;
      _ensureTicker();
    }
    notifyListeners();
  }

  /// Downloaded uploads are large; keep the recent ones, drop the oldest past 1.2 GB.
  Future<void> _pruneUploads(String keepId) async {
    try {
      final dir = AppPaths.cloudDir();
      final files = await dir
          .list()
          .where((e) => e is File && e.path.endsWith('.m4a'))
          .cast<File>()
          .toList();
      var total = 0;
      for (final f in files) {
        total += await f.length();
      }
      if (total <= 1200 * 1024 * 1024) return;
      final stamps = <File, int>{};
      for (final f in files) {
        stamps[f] = (await f.lastModified()).millisecondsSinceEpoch;
      }
      files.sort((a, b) => stamps[a]!.compareTo(stamps[b]!));
      for (final f in files) {
        if (total <= 1200 * 1024 * 1024) return;
        if (f.uri.pathSegments.isEmpty) continue;
        if (f.uri.pathSegments.last == '$keepId.m4a') continue;
        total -= await f.length();
        try {
          await f.delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  static const Map<String, String> _streamHeaders = <String, String>{
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36',
    'Referer': 'https://music.163.com/',
  };

  @override
  void dispose() {
    _stopTicker();
    _saveTimer?.cancel();
    saveState();
    position.dispose();
    duration.dispose();
    super.dispose();
  }
}
