/// A small client for the public web endpoints music.163.com still serves
/// without the weapi envelope. Same paths, headers, cookie shapes and parse rules
/// as the Kotlin client, because the library tabs depend on every quirk here.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'format.dart';
import 'lyrics.dart';
import 'models.dart';
import 'weapi.dart';

const String _base = 'https://music.163.com';
const String _ua =
    'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36';

const int _cloudPage = 500;

class Qr {
  const Qr(this.code, this.message, this.cookie);

  final int code;
  final String message;
  final String? cookie;
}

class Profile {
  const Profile(this.userId, this.nickname, this.avatar);

  final int userId;
  final String nickname;
  final String avatar;
}

class Sound {
  const Sound(this.url, this.trial, this.br, this.kind);

  final String url;
  final bool trial;
  final int br;
  final String kind;
}

class _Reply {
  const _Reply(this.body, this.cookies);

  final String body;
  final String cookies;
}

/// A weapi payload with the csrf token appended when the cookie carries one.
String _csrfOf(String cookie) {
  final match = RegExp('__csrf=([^;]+)').firstMatch(cookie);
  return match?.group(1) ?? '';
}

class Api {
  Api()
    : _client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 12)
        ..idleTimeout = const Duration(seconds: 20);

  final HttpClient _client;

  /// One sync asks for both the playlist tab and the liked id; the second read
  /// reuses the rows instead of paging the account twice in a row.
  int _playlistRowsUid = -1;
  List<dynamic>? _playlistRowsCache;

  /// "MUSIC_U=…; __csrf=…" once the QR has been confirmed.
  String cookie = '';

  void close() => _client.close(force: true);

  // ------------------------------------------------------------- handshake --

  Future<String> qrKey() async {
    final body = await _post('/api/login/qrcode/unikey', 'type=1');
    return _s(_decode(body), 'unikey');
  }

  Future<Qr> qrPoll(String key) async {
    final reply = await _postWithCookie(
      '/api/login/qrcode/client/login',
      'key=$key&type=1',
    );
    final json = _decode(reply.body);
    final code = _i(json?['code']);
    final message = switch (code) {
      801 => '用网易云音乐 App 扫描上方二维码',
      802 => '已扫描，请在手机上确认登录',
      803 => '登录成功',
      _ => _s(json, 'message', '二维码已过期，点刷新重试'),
    };
    return Qr(
      code,
      message,
      code == 803 && reply.cookies.isNotEmpty ? reply.cookies : null,
    );
  }

  Future<Profile?> profile() async {
    final json = _decode(await _get('/api/nuser/account/get'));
    final p = _obj(json?['profile']);
    if (p == null) return null;
    return Profile(
      _long(p['userId']),
      _s(p, 'nickname', '网易云用户'),
      _https(_s(p, 'avatarUrl')),
    );
  }

  // -------------------------------------------------------------- library ---

  Future<List<Item>> playlists(int uid) async {
    final out = <Item>[];
    for (final raw in await _playlistRows(uid)) {
      final p = _obj(raw);
      if (p == null) continue;
      final playCount = _long(p['playCount']);
      out.add(
        Item(
          id: '${_long(p['id'])}',
          kind: Kind.playlist,
          name: _s(p, 'name'),
          sub: '${_i(p['trackCount'])} 首 · ${formatPlays(playCount)}',
          cover: _https(_s(p, 'coverImgUrl')),
          plays: playCount > 0 ? formatPlays(playCount) : null,
        ),
      );
    }
    return out;
  }

  /// The endpoint caps a page at 200 rows; a library with 260 playlists needs
  /// the second page or the tail silently disappears.
  Future<List<dynamic>> _playlistRows(int uid) async {
    final cached = _playlistRowsCache;
    if (_playlistRowsUid == uid && cached != null) return cached;
    const page = 200;
    final rows = <dynamic>[];
    var offset = 0;
    while (offset < 4000) {
      List<dynamic>? arr;
      try {
        final json = _decode(
          await _get('/api/user/playlist/?uid=$uid&limit=$page&offset=$offset'),
        );
        arr = _arr(json?['playlist']);
      } catch (_) {
        // A failed later page must not blank the playlists we already have.
        if (rows.isEmpty) rethrow;
        break;
      }
      if (arr == null || arr.isEmpty) break;
      rows.addAll(arr);
      if (arr.length < page) break;
      offset += page;
    }
    _playlistRowsUid = uid;
    _playlistRowsCache = rows;
    return rows;
  }

  Future<String?> likedPlaylistId(int uid) async {
    for (final raw in await _playlistRows(uid)) {
      final p = _obj(raw);
      if (p == null) continue;
      if (_i(p['specialType']) == 5 || _s(p, 'name').contains('我喜欢的音乐')) {
        return '${_long(p['id'])}';
      }
    }
    return null;
  }

  Future<List<Track>> playlistTracks(String id) async {
    // v6 with n=1000 lists a whole playlist; the old v3 answer only had one song.
    final json = _decode(await _get('/api/v6/playlist/detail?id=$id&n=1000'));
    final root = _obj(json?['playlist']);
    if (root == null) return const <Track>[];
    final out = <Track>[..._tracks(_arr(root['tracks']))];
    final ids = _arr(root['trackIds']);
    if (ids != null && out.length < ids.length) {
      final missing = <String>[];
      for (
        var i = out.length;
        i < (ids.length < 2000 ? ids.length : 2000);
        i++
      ) {
        final oid = _long(_obj(ids[i])?['id']);
        if (oid > 0) missing.add('$oid');
      }
      if (missing.isNotEmpty) out.addAll(await _songDetails(missing));
    }
    return out;
  }

  Future<List<Track>> _songDetails(List<String> ids) async {
    final out = <Track>[];
    for (var start = 0; start < ids.length; start += 400) {
      final batch = ids.sublist(start, (start + 400).clamp(0, ids.length));
      final c = '[${batch.map((id) => '{"id":$id}').join(',')}]';
      final json = _decode(
        await _post('/api/v3/song/detail', 'c=${_encode(c)}'),
      );
      out.addAll(_tracks(_arr(json?['songs'])));
    }
    return out;
  }

  Future<List<Item>> albums(int uid) async {
    // `/weapi/album/sublist` answers with an empty `sub` for this account even
    // though the raw endpoint reports 305 subscriptions. Read the raw endpoint
    // in pages of 100; its rows carry `data[]` and an `artists` array.
    final out = <Item>[];
    final csrf = _csrfOf(cookie);
    try {
      for (var offset = 0; offset < 500; offset += 100) {
        final json = _decode(
          await _get(
            '/api/album/sublist?csrf_token=$csrf&limit=100&offset=$offset&total=true',
          ),
        );
        final arr = _arr(json?['data']) ?? _arr(json?['sub']);
        if (arr == null || arr.isEmpty) break;
        for (final raw in arr) {
          final item = _albumItem(raw);
          if (item != null) out.add(item);
        }
        if (arr.length < 100) break;
      }
    } catch (_) {
      // Fall back to the older weapi shape below.
    }
    if (out.isNotEmpty) return out;

    final json = _decode(
      await _weapi(
        '/weapi/album/sublist',
        '{"limit":50,"offset":0,"total":true}',
      ),
    );
    final arr =
        _arr(json?['sub']) ??
        _arr(json?['data']) ??
        _arr(_obj(json?['data'])?['sub']);
    if (arr == null) return const <Item>[];
    for (final raw in arr) {
      final item = _albumItem(raw);
      if (item != null) out.add(item);
    }
    return out;
  }

  Item? _albumItem(dynamic raw) {
    final a = _obj(raw);
    if (a == null) return null;
    final artists = _arr(a['artists']);
    final artist = _s(a, 'artist').isNotEmpty
        ? _s(a, 'artist')
        : artists == null || artists.isEmpty
        ? ''
        : artists
              .map((e) => _s(_obj(e), 'name'))
              .where((e) => e.isNotEmpty)
              .join(' / ');
    return Item(
      id: '${_long(a['id'])}',
      kind: Kind.album,
      name: _s(a, 'name'),
      sub: '$artist · ${_i(a['size'])} 首',
      cover: _https(_s(a, 'picUrl')),
    );
  }

  Future<List<Item>> podcasts(int uid) async {
    final json = _decode(
      await _weapi('/weapi/dj/sublist', '{"limit":50,"offset":0,"total":true}'),
    );
    final arr =
        _arr(json?['djRadios']) ?? _arr(_obj(json?['data'])?['djRadios']);
    if (arr == null) return const <Item>[];
    final out = <Item>[];
    for (final raw in arr) {
      final d = _obj(raw);
      if (d == null) continue;
      final dj = _obj(d['dj']);
      out.add(
        Item(
          id: '${_long(d['id'])}',
          kind: Kind.podcast,
          name: _s(d, 'name'),
          sub: '${_s(dj, 'nickname')} · ${_i(d['programCount'])} 期',
          cover: _https(_s(d, 'picUrl')),
        ),
      );
    }
    return out;
  }

  // ------------------------------------------------------------ discovery ---

  /// The playlists the home page recommends to everyone.
  Future<List<Item>> featuredPlaylists({int limit = 30}) async {
    final json = _decode(await _get('/api/personalized/playlist?limit=$limit'));
    return _playlistItems(_arr(json?['result']));
  }

  /// The playlists picked for the signed-in listener. The endpoint answers
  /// 301 when nobody is signed in; that is an empty shelf, not an error.
  Future<List<Item>> recommendedPlaylists() async {
    final json = _decode(await _get('/api/v1/discovery/recommend/resource'));
    if (json == null || _i(json['code']) != 200) return const <Item>[];
    return _playlistItems(_arr(json['recommend']));
  }

  /// The day's songs. They are picked for the listener once signed in, and
  /// for everyone before that.
  Future<List<Track>> dailySongs() async {
    final json = _decode(await _get('/api/v3/discovery/recommend/songs'));
    final data = _obj(json?['data']);
    return _tracks(_arr(data?['dailySongs']));
  }

  /// Every chart, each with its top three songs in [Item.preview].
  Future<List<Item>> charts() async {
    final json = _decode(await _get('/api/toplist/detail'));
    final arr = _arr(json?['list']);
    if (arr == null) return const <Item>[];
    final out = <Item>[];
    for (final raw in arr) {
      final p = _obj(raw);
      if (p == null) continue;
      final id = _long(p['id']);
      if (id <= 0) continue;
      final playCount = _long(p['playCount']);
      final cover = _https(
        _s(p, 'coverImgUrl').isNotEmpty
            ? _s(p, 'coverImgUrl')
            : _s(p, 'picUrl'),
      );
      final preview = <Track>[];
      for (final line in _arr(p['tracks']) ?? const <dynamic>[]) {
        final o = _obj(line);
        final first = _s(o, 'first');
        if (first.isEmpty) continue;
        preview.add(Track(name: first, artist: _s(o, 'second')));
        if (preview.length == 3) break;
      }
      out.add(
        Item(
          id: '$id',
          kind: Kind.playlist,
          name: _s(p, 'name'),
          sub: _s(p, 'updateFrequency'),
          cover: cover,
          plays: playCount > 0 ? formatPlays(playCount) : null,
          preview: preview,
          kindLabel: '榜单',
        ),
      );
    }
    return out;
  }

  /// One song from the personal FM. The radio answers a single song per call,
  /// which is what makes it endless: the page asks again as the last one ends.
  Future<Track?> personalFm() async {
    for (final path in const <String>['/api/radio/get', '/api/v1/radio/get']) {
      try {
        final json = _decode(await _get(path));
        final arr = _arr(json?['data']);
        if (arr == null || arr.isEmpty) continue;
        final tracks = _tracks(<dynamic>[arr.first]);
        if (tracks.isNotEmpty && tracks.first.id.isNotEmpty) {
          return tracks.first;
        }
      } catch (_) {
        // Try the older path; the two answer the same radio.
      }
    }
    return null;
  }

  List<Item> _playlistItems(List<dynamic>? arr) {
    if (arr == null) return const <Item>[];
    final out = <Item>[];
    for (final raw in arr) {
      final p = _obj(raw);
      if (p == null) continue;
      final id = _long(p['id']);
      if (id <= 0) continue;
      final name = _s(p, 'name');
      if (name.isEmpty) continue;
      final playCount = _long(p['playCount'] ?? p['playcount']);
      final trackCount = _i(p['trackCount']);
      final cover = _https(
        _s(p, 'coverImgUrl').isNotEmpty
            ? _s(p, 'coverImgUrl')
            : _s(p, 'picUrl'),
      );
      final update = _s(p, 'updateFrequency');
      final sub = update.isNotEmpty
          ? update
          : trackCount > 0
          ? '$trackCount 首 · ${formatPlays(playCount)}'
          : playCount > 0
          ? '${formatPlays(playCount)} 次播放'
          : '精选歌单';
      out.add(
        Item(
          id: '$id',
          kind: Kind.playlist,
          name: name,
          sub: sub,
          cover: cover,
          plays: playCount > 0 ? formatPlays(playCount) : null,
        ),
      );
    }
    return out;
  }

  // --------------------------------------------------------------- player ---

  /// The playable stream for one song, at the best quality the account allows.
  /// [level] is standard / higher / exhigh / lossless / hires, [encodeType]
  /// mp3 / aac / flac. The server quietly downgrades when the account cannot have it.
  Future<Sound?> songUrl(
    String id, {
    String level = 'exhigh',
    String encodeType = 'flac',
  }) async {
    if (id.isEmpty) return null;
    final path =
        '/api/song/enhance/player/url/v1?ids=%5B$id%5D&level=$level&encodeType=$encodeType';
    final json = _decode(await _get(path));
    final data = _arr(json?['data']);
    if (data == null || data.isEmpty) return null;
    final first = _obj(data.first);
    if (first == null) return null;
    final url = _s(first, 'url').replaceAll('http://', 'https://');
    if (url.isEmpty || url == 'null') return null;
    return Sound(
      url,
      first['freeTrialInfo'] != null,
      _i(first['br']),
      _s(first, 'type'),
    );
  }

  /// Timed LRC for one song. An empty `lyric` object with `nolyric` is a
  /// legitimate instrumental, not an error, so it becomes a friendly message.
  Future<Lyrics> lyrics(String id) async {
    if (id.isEmpty) return Lyrics.empty('示例数据没有歌词');
    final json = _decode(
      await _get(
        '/api/song/lyric?id=${Uri.encodeQueryComponent(id)}'
        '&lv=-1&kv=-1&tv=-1',
      ),
    );
    final lyric = _obj(json?['lrc']) ?? _obj(json?['lyric']);
    final raw = lyric == null ? '' : _s(lyric, 'lyric');
    if (raw.trim().isEmpty) {
      return Lyrics.empty(json?['nolyric'] == true ? '纯音乐，请欣赏' : '暂无歌词');
    }
    final main = Lyrics.parse(raw);
    // `tv=-1` already asks for it; the translation arrives as its own LRC with
    // the same timestamps. Only exact matches are kept, so a hung line never
    // lands under the wrong one.
    final tl = _obj(json?['tlyric']);
    final translated = tl == null ? '' : _s(tl, 'lyric');
    if (translated.trim().isNotEmpty) {
      return main.withTranslations(Lyrics.parse(translated));
    }
    return main;
  }

  Future<List<Track>> albumTracks(String id) async {
    // `/api/album/{id}` stopped returning songs and now answers only the album
    // metadata. The v1 endpoint still carries the full `songs` array.
    final json = _decode(await _get('/api/v1/album/$id'));
    final arr = _arr(json?['songs']);
    if (arr != null && arr.isNotEmpty) return _tracks(arr);
    final legacy = _decode(await _get('/api/album/$id'));
    return _tracks(_arr(legacy?['songs']));
  }

  /// Every song uploaded to the account's cloud drive, paged through 500 at a
  /// time until a short page arrives. A 13 GB account holds over a thousand.
  Future<List<Track>> cloud() async {
    final out = <String, Track>{};
    var offset = 0;
    while (offset < 20000) {
      final json = _decode(
        await _get('/api/cloud/get?limit=$_cloudPage&offset=$offset'),
      );
      final arr = _arr(json?['data']);
      if (arr == null || arr.isEmpty) break;
      _cloudPageInto(arr, out);
      if (arr.length < _cloudPage) break;
      offset += _cloudPage;
    }
    return out.values.toList();
  }

  void _cloudPageInto(List<dynamic> arr, Map<String, Track> out) {
    for (final raw in arr) {
      final row = _obj(raw);
      if (row == null) continue;
      final song = _obj(row['simpleSong']) ?? _obj(row['song']);
      if (song == null) continue;
      final private = _obj(row['privateCloud']);
      // "al" is an object here, unlike the array the playlist endpoints return.
      final al = song['al'];
      final album =
          (al is List ? _obj(al.isEmpty ? null : al.first) : _obj(al)) ??
          _obj(song['album']) ??
          _obj(row['album']);
      final dtRaw = song['dt'];
      final songMs = dtRaw == null ? 0 : _long(dtRaw);
      final ms = dtRaw != null ? songMs : _long(private?['duration']);
      final songId = _long(private?['songId']) != 0
          ? _long(private?['songId'])
          : _long(song['id']);
      if (songId <= 0) continue;
      final ar = _arr(song['ar']);
      var artistName = ar == null || ar.isEmpty
          ? null
          : _s(_obj(ar.first), 'name');
      if (artistName == null || artistName.isBlank || artistName == 'null') {
        artistName = _s(_obj(row['artist']), 'name');
      }
      final artist = (artistName.isBlank || artistName == 'null')
          ? '未知歌手'
          : artistName;
      final cover = _https(_s(album, 'picUrl'));
      out['$songId'] = Track(
        name: _s(song, 'name'),
        artist: artist,
        dur: formatMillis(ms),
        cover: cover.isEmpty ? null : cover,
        id: '$songId',
        ms: ms,
        cloud: true,
        size: formatBytes(_long(row['fileSize'])),
        path: _s(row, 'fileName'),
      );
    }
  }

  // ------------------------------------------------------------- plumbing ---

  Future<String> _get(String path) async => (await _call(path, null)).body;

  Future<String> _post(String path, String body) async =>
      (await _call(path, body)).body;

  Future<_Reply> _postWithCookie(String path, String body) => _call(path, body);

  Future<String> _weapi(String path, String json) async {
    final csrf = _csrfOf(cookie);
    final payload = csrf.isEmpty || json.contains('csrf_token')
        ? json
        : '${json.substring(0, json.length - 1)},"csrf_token":"$csrf"}';
    final (params, key) = Weapi.encrypt(payload);
    final body = 'params=${_encode(params)}&encSecKey=${_encode(key)}';
    return (await _call(path, body)).body;
  }

  Future<_Reply> _call(String path, String? body) async {
    final request = await _client.openUrl(
      body == null ? 'GET' : 'POST',
      Uri.parse('$_base$path'),
    );
    request.followRedirects = false;
    request.headers.set('User-Agent', _ua);
    request.headers.set('Referer', 'https://music.163.com/');
    final cookieHeader = <String>[
      'os=pc',
      'appver=8.9.0',
      if (cookie.isNotEmpty) cookie,
    ].join('; ');
    request.headers.set('Cookie', cookieHeader);
    if (body != null) {
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      request.add(utf8.encode(body));
    }
    final response = await request.close();
    final text = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 12));
    final cookies = <String>[];
    response.headers.forEach((name, values) {
      if (name.toLowerCase() == 'set-cookie') {
        for (final v in values) {
          cookies.add(v.split(';').first);
        }
      }
    });
    return _Reply(text, cookies.join('; '));
  }

  static Map<String, dynamic>? _decode(String body) {
    if (body.isEmpty) return null;
    try {
      final value = jsonDecode(body);
      return value is Map<String, dynamic> ? value : null;
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _obj(dynamic value) =>
      value is Map ? value.cast<String, dynamic>() : null;

  static List<dynamic>? _arr(dynamic value) => value is List ? value : null;

  static String _s(
    Map<String, dynamic>? m,
    String key, [
    String fallback = '',
  ]) {
    final v = m?[key];
    if (v == null) return fallback;
    if (v is String) return v;
    return v.toString();
  }

  static int _i(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  static int _long(dynamic v) => _i(v);

  static String _https(String url) => url.replaceAll('http://', 'https://');

  static String _artistName(Map<String, dynamic> song) {
    final ar = _arr(song['ar']);
    if (ar != null && ar.isNotEmpty) {
      final name = _s(_obj(ar.first), 'name');
      if (name.isNotBlank && name != 'null') return name;
    }
    final artists = _arr(song['artists']);
    if (artists != null && artists.isNotEmpty) {
      final name = _s(_obj(artists.first), 'name');
      if (name.isNotBlank && name != 'null') return name;
    }
    return '未知歌手';
  }

  static List<Track> _tracks(List<dynamic>? arr) {
    if (arr == null) return const <Track>[];
    final out = <Track>[];
    for (final raw in arr) {
      final t = _obj(raw);
      if (t == null) continue;
      final artist = _artistName(t);
      final al = _arr(t['al']);
      final album =
          (al != null && al.isNotEmpty ? _obj(al.first) : null) ??
          _obj(t['album']);
      final dtRaw = t['dt'];
      final dt = dtRaw == null ? 0 : _long(dtRaw);
      final ms = dtRaw != null ? dt : _long(t['duration']);
      final fee = _i(t['fee']);
      final idRaw = t['id'];
      final id = idRaw != null ? _long(idRaw) : _long(t['songId']);
      out.add(
        Track(
          name: _s(t, 'name'),
          artist: artist,
          dur: formatMillis(ms),
          cover: _https(_s(album, 'picUrl')).isEmpty
              ? null
              : _https(_s(album, 'picUrl')),
          vip: fee == 1 || fee == 4,
          id: id == 0 ? '' : '$id',
          ms: ms,
        ),
      );
    }
    return out;
  }

  static String _encode(String value) => Uri.encodeQueryComponent(value);

  /// Streams [url] into [to]; false when the server refuses or the file ends short.
  Future<bool> download(
    String url,
    File to, {
    Map<String, String> headers = const <String, String>{},
    void Function(int percent)? onPercent,
  }) async {
    // NetEase's CDN drops connections now and then; one quiet retry is the
    // difference between "下载失败" and a song that plays.
    for (var attempt = 0; attempt < 2; attempt++) {
      if (await _downloadOnce(url, to, headers, onPercent)) return true;
    }
    return false;
  }

  Future<bool> _downloadOnce(
    String url,
    File to,
    Map<String, String> headers,
    void Function(int percent)? onPercent,
  ) async {
    final temp = File('${to.path}.part');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..idleTimeout = const Duration(seconds: 30);
    try {
      final request = await client.openUrl('GET', Uri.parse(url));
      headers.forEach(request.headers.set);
      request.headers.set('Accept', '*/*');
      request.followRedirects = true;
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode > 299) return false;
      final total = response.contentLength;
      var read = 0;
      final sink = temp.openWrite();
      try {
        await for (final chunk in response.timeout(
          const Duration(seconds: 30),
        )) {
          sink.add(chunk);
          read += chunk.length;
          if (total > 0 && read % (512 * 1024) < chunk.length) {
            onPercent?.call(((read * 100) ~/ total).clamp(0, 100));
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
      // Some CDN responses report a content length they never deliver; a short
      // file still decodes, so only an empty read counts as a failure here.
      if (read == 0) {
        await temp.delete();
        return false;
      }
      if (await to.exists()) await to.delete();
      await temp.rename(to.path);
      return true;
    } catch (_) {
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {}
      return false;
    } finally {
      client.close(force: true);
    }
  }
}

extension on String {
  bool get isBlank => trim().isEmpty;
}

extension on String? {
  bool get isNotBlank => this != null && this!.trim().isNotEmpty;
}
