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
      onEnd: _onEnd,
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

  /// The game owns the song while its chart runs: reaching the end must stop
  /// there instead of advancing the queue out from under the lanes.
  bool holdAtEnd = false;

  /// True when the opened full player is showing timed lyrics instead of the
  /// artwork page. The bar's cover opens straight into this mode.
  bool sheetLyrics = false;
  String? source;
  String? notice;
  List<Track> queue = const <Track>[];
  int index = -1;

  /// Called when a forward skip would wrap the queue back to its first song.
  /// The personal FM page uses it to fetch the next song instead, so the
  /// radio ends only when the listener stops it.
  VoidCallback? onQueueEnd;
  Quality quality = SettingsStore.quality;
  bool local = false;
  String? localPath;

  /// The url the native player is reading, kept public so the game's audio
  /// reader can analyse the same file without asking the API again.
  String? get streamUrl => _streamUrl;

  /// The headers every NetEase stream requires.
  Map<String, String> get streamHeaders => _streamHeaders;

  /// A file on this device, when the queue is not what is playing.
  String? get localFile => local ? localPath : null;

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

  /// Set once per track, when every ExoPlayer rung failed and the file goes
  /// through our own decoder instead.
  bool _ownDecoderTried = false;

  /// The track id whose stream only our own decoder can play, remembered so
  /// later plays and quality switches skip the failing streams.
  String? _ownDecoderForId;

  /// The stream this track resolved to, kept so the system player can be given
  /// the same url without asking the API again.
  String? _streamUrl;

  /// This stream is an upload: every quality rung hands back the same file, so
  /// stepping the ladder only fails four times and delays the start.
  bool _upload = false;

  /// The system player has already been tried on this stream.
  bool _platformTried = false;

  /// A quality switch is in flight, and this is the level to go back to if the
  /// new one cannot be played.
  bool _switching = false;
  Quality? _revertQuality;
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

  void _onEnd() {
    if (holdAtEnd) {
      now = false;
      _stopTicker();
      _scheduleSave();
      notifyListeners();
      return;
    }
    skip(1);
  }

  void _onPlaying(bool playing) {
    var changed = false;
    if (playing) {
      _baseAt = DateTime.now().millisecondsSinceEpoch;
      _switching = false;
      _revertQuality = null;
      _ensureTicker();
      // The engine is really running: whatever we said while switching engines
      // ("换用内置解码器…", "正在下载…") has done its job and must go away.
      final said = notice;
      if (said != null &&
          (said.startsWith('换用') ||
              said.startsWith('正在') ||
              said.startsWith('下载'))) {
        notice = null;
        changed = true;
      }
    } else {
      _basePosition = position.value;
      _stopTicker();
      _scheduleSave();
    }
    if (now != playing || changed) {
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
    // The platform player refused this stream too (negative code): no other
    // rung will help, so fetch the file and decode it ourselves.
    if (code < 0) {
      if (!_ownDecoderTried) {
        _ownDecoderTried = true;
        _playThroughOwnDecoder();
        return;
      }
      notice = message;
      now = false;
      _stopTicker();
      notifyListeners();
      return;
    }
    if (undecodable) {
      // An upload answers every rung with the same file: walking the ladder just
      // fails four times and makes the start look like a download.
      if (!_upload && _rung < _ladder().length - 1) {
        _rung += 1;
        notice = null;
        fetch(track, _lastAutoplay);
        return;
      }
      // Before giving up on the stream, hand the same url to the platform
      // player: it reads the codec configuration from the container itself,
      // which is exactly what Xiaomi's alac decoder insists on.
      if (!local &&
          track.id.isNotEmpty &&
          _streamUrl != null &&
          !_platformTried) {
        _platformTried = true;
        _playOnPlatformStream();
        return;
      }
      if (!local && track.id.isNotEmpty && !_ownDecoderTried) {
        _ownDecoderTried = true;
        _playThroughOwnDecoder();
        return;
      }
    }
    // Losing the song because one quality does not decode is not acceptable:
    // step back to the level that was playing and start it again.
    if (_switching) {
      _failSwitch();
      return;
    }
    notice = message;
    now = false;
    _stopTicker();
    notifyListeners();
  }

  /// ExoPlayer could not hand this stream to any codec; our own decoder reads
  /// the same url off the network as it plays, so the sound starts now instead
  /// of after a download.
  Future<void> _playOnPlatformStream() async {
    final url = _streamUrl;
    if (url == null) {
      _playThroughOwnDecoder();
      return;
    }
    notice = '换用内置解码器…';
    _prepared = true;
    notifyListeners();
    await audio.playStream(
      url,
      headers: _streamHeaders,
      autoplay: _lastAutoplay,
    );
    notifyListeners();
  }

  /// A quality switch could not produce a stream: put the old level back and
  /// resume it, so the page keeps playing instead of showing an error.
  void _failSwitch() {
    final back = _revertQuality;
    _switching = false;
    _revertQuality = null;
    if (back == null) return;
    quality = back;
    SettingsStore.save(quality);
    _rung = 0;
    _ownDecoderTried = false;
    final label = back.label;
    notice = '这个音质放不了，已回到 $label';
    notifyListeners();
    Timer(const Duration(seconds: 3), () {
      if (notice == '这个音质放不了，已回到 $label') {
        notice = null;
        notifyListeners();
      }
    });
    fetch(track, true);
  }

  /// Last resort for a stream no phone codec takes: fetch it once and decode it
  /// ourselves. Slower to start (it downloads first), but it is the only route
  /// for alac uploads and other files the platform refuses.
  Future<void> _playThroughOwnDecoder() async {
    final mine = _token;
    _ownDecoderForId = track.id;
    notice = '换用内置解码器…';
    // The broken stream must not keep running underneath the download.
    audio.stop();
    notifyListeners();
    final sound = await _songUrl(track.id, 'standard', 'flac');
    if (mine != _token) return;
    if (sound == null) {
      notice = '这首歌取不到地址';
      notifyListeners();
      return;
    }
    await _openUpload(track, sound, mine, _lastAutoplay);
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

  /// Adds one song to the end of the queue and plays it. The personal FM
  /// grows its queue this way, so prev still walks the songs already heard.
  void appendAndPlay(Track t) {
    queue = <Track>[...queue, t];
    index = queue.length - 1;
    load(t.cover, autoplay: true);
  }

  void toggle() {
    if (track.id.isEmpty) return;
    if (now) {
      pause();
    } else if (_prepared) {
      // Resume is confirmed by the engine too: if focus is gone the stream will
      // not start, and the button must say so instead of showing "playing".
      _baseAt = DateTime.now().millisecondsSinceEpoch;
      audio.play();
    } else if (local && localPath != null) {
      playLocal(localPath!, track.name);
    } else {
      load(cover, autoplay: true);
    }
  }

  /// Stops the sound without unloading it. Separate from [toggle] because the
  /// game pauses on its own when the app leaves the foreground.
  void pause() {
    if (!now) return;
    audio.pause();
    now = false;
    _stopTicker();
    _scheduleSave();
    notifyListeners();
  }

  /// One-off line for the pages that show [notice], without touching the queue.
  void say(String text) {
    notice = text;
    notifyListeners();
  }

  void skip(int step) {
    if (queue.isEmpty) return;
    if (step > 0 && index >= queue.length - 1 && onQueueEnd != null) {
      onQueueEnd!();
      return;
    }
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
    if (_switching) return;
    final previous = quality;
    quality = quality.next;
    SettingsStore.save(quality);
    final label = quality.label;
    notice = label;
    notifyListeners();
    // The new level is a confirmation, not a status: it clears itself, so it
    // never sits on the page looking like a problem.
    Timer(const Duration(seconds: 2), () {
      if (notice == label) {
        notice = null;
        notifyListeners();
      }
    });
    if (!local && track.id.isNotEmpty) {
      _rung = 0;
      // A switch is a fresh attempt at this track, so the own-decoder route is
      // open again: without this the second switch on a track the platform
      // cannot decode would fail where the first one succeeded.
      _ownDecoderTried = false;
      _prepared = false;
      now = false;
      _stopTicker();
      _switching = true;
      _revertQuality = previous;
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
    _ownDecoderTried = false;
    _switching = false;
    _revertQuality = null;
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
    _upload = false;
    _platformTried = false;
    _streamUrl = null;
    // A file a previous play already downloaded starts at once and needs no
    // network: that is the fast route once a track has gone through our decoder.
    if (!local &&
        _ownDecoderForId == t.id &&
        await _playOwnedFile(t, autoplay)) {
      if (mine != _token) return;
      notifyListeners();
      return;
    }
    // The cloud drive always wants the original file at full quality; everything
    // else walks the quality ladder from wherever the last attempt stopped.
    final runs = t.cloud ? <(String, String)>[('lossless', 'flac')] : _ladder();
    final (level, type) = runs[_rung.clamp(0, runs.length - 1)];
    final sound = await _songUrl(t.id, level, type);
    if (mine != _token) return;
    if (sound == null) {
      if (_switching) {
        _failSwitch();
        return;
      }
      notice = '这首歌暂无版权';
      now = false;
      notifyListeners();
      return;
    }
    if (sound.trial) notice = 'VIP 专享，仅能试听片段';
    // An upload turns up inside ordinary playlists too, and every level hands
    // back the same file: stream it like any other song and only fall back when
    // the phone really cannot decode it.
    _upload = _isUpload(sound.url);
    _streamUrl = sound.url;
    _prepared = true;
    await audio.load(
      sound.url,
      cacheKey: t.id,
      headers: _streamHeaders,
      autoplay: autoplay,
    );
    if (mine != _token) return;
    // The transport follows the engine, not the request: `now` turns true only
    // when the native player reports it is actually playing. Otherwise a stream
    // the system silences (a ringing phone mutes every media player) would still
    // show a pause button and a moving bar with no sound behind it.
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

  /// A file a previous play left on disk: playing it needs no network at all,
  /// which is the only fast route for a codec no phone engine takes.
  Future<bool> _playOwnedFile(Track t, bool autoplay) async {
    final file = File(AppPaths.alacFile(t.id));
    if (!await file.exists() || await file.length() < 1024 * 1024) return false;
    notice = null;
    _prepared = true;
    await audio.playAlacFile(file.path, autoplay);
    return true;
  }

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
      notice = '正在下载这首上传…';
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
        if (_switching) {
          _failSwitch();
          return;
        }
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
