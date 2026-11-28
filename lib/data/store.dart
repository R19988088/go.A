/// The library on disk, in the exact schema the Compose build wrote at
/// `files/library/<uid>.json`. An update installs over the old app with the same
/// application id, so this reader sees the last sync before the network answers.
library;

import 'dart:convert';
import 'dart:io';

import 'paths.dart';
import 'shelf.dart';
import 'models.dart';

class CachedShelf {
  const CachedShelf(this.shelf, this.at);

  final Shelf shelf;
  final int at;
}

class Store {
  static Future<File> _file(int userId) async {
    final dir = Directory('${AppPaths.support}/library');
    await dir.create(recursive: true);
    return File('${dir.path}/$userId.json');
  }

  static Future<CachedShelf?> read(int userId) async {
    try {
      final f = await _file(userId);
      if (!await f.exists()) return null;
      final root = jsonDecode(await f.readAsString());
      if (root is! Map) return null;
      return CachedShelf(
        _shelf(root.cast<String, dynamic>()),
        _long(root['at']),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(int userId, Shelf shelf) async {
    try {
      final root = <String, dynamic>{
        'at': DateTime.now().millisecondsSinceEpoch,
        'likedId': shelf.likedId ?? '',
        'playlists': _items(shelf.playlists),
        'albums': _items(shelf.albums),
        'podcasts': _items(shelf.podcasts),
        'favorites': _tracks(shelf.favorites),
        'cloud': _tracks(shelf.cloud),
      };
      final f = await _file(userId);
      final temp = File('${f.path}.part');
      await temp.writeAsString(jsonEncode(root), flush: true);
      if (await f.exists()) await f.delete();
      await temp.rename(f.path);
    } catch (_) {
      // A failed cache write must never take the app down; the next sync retries.
    }
  }

  static Future<void> clear() async {
    try {
      final dir = Directory('${AppPaths.support}/library');
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        if (entity is File) await entity.delete();
      }
    } catch (_) {}
  }

  static Shelf _shelf(Map<String, dynamic> root) => Shelf(
    playlists: _itemList(root['playlists']),
    albums: _itemList(root['albums']),
    podcasts: _itemList(root['podcasts']),
    favorites: _trackList(root['favorites']),
    likedId: _str(root['likedId']).isEmpty ? null : _str(root['likedId']),
    cloud: _trackList(root['cloud']),
  );

  static List<Item> _itemList(dynamic value) {
    if (value is! List) return const <Item>[];
    final out = <Item>[];
    for (final raw in value) {
      if (raw is! Map) continue;
      final o = raw.cast<String, dynamic>();
      out.add(
        Item(
          id: _str(o['id']),
          kind: switch (_str(o['kind'])) {
            'ALBUM' => Kind.album,
            'PODCAST' => Kind.podcast,
            _ => Kind.playlist,
          },
          name: _str(o['name']),
          sub: _str(o['sub']),
          cover: _str(o['cover']),
          plays: _str(o['plays']).isEmpty ? null : _str(o['plays']),
          tracks: _trackList(o['tracks']),
        ),
      );
    }
    return out;
  }

  static List<Track> _trackList(dynamic value) {
    if (value is! List) return const <Track>[];
    final out = <Track>[];
    for (final raw in value) {
      if (raw is! Map) continue;
      final o = raw.cast<String, dynamic>();
      out.add(
        Track(
          name: _str(o['n']),
          artist: _str(o['a']),
          dur: _str(o['d']),
          cover: _str(o['c']).isEmpty ? null : _str(o['c']),
          vip: o['v'] == true,
          alias: _str(o['x']).isEmpty ? null : _str(o['x']),
          id: _str(o['i']),
          ms: _long(o['m']),
          cloud: o['k'] == true,
          size: _str(o['s']),
          path: _str(o['p']),
        ),
      );
    }
    return out;
  }

  static List<Map<String, dynamic>> _items(List<Item> list) {
    return [
      for (final item in list)
        <String, dynamic>{
          'id': item.id,
          'kind': switch (item.kind) {
            Kind.playlist => 'PLAYLIST',
            Kind.album => 'ALBUM',
            Kind.podcast => 'PODCAST',
          },
          'name': item.name,
          'sub': item.sub,
          'cover': item.cover,
          'plays': item.plays ?? '',
          if (item.tracks.isNotEmpty) 'tracks': _tracks(item.tracks),
        },
    ];
  }

  static List<Map<String, dynamic>> _tracks(List<Track> list) {
    return [
      for (final t in list)
        <String, dynamic>{
          'n': t.name,
          'a': t.artist,
          'd': t.dur,
          'c': t.cover ?? '',
          'v': t.vip,
          'x': t.alias ?? '',
          'i': t.id,
          'm': t.ms,
          'k': t.cloud,
          's': t.size,
          'p': t.path,
        },
    ];
  }

  static String _str(dynamic v) {
    if (v == null) return '';
    if (v is String) return v;
    return v.toString();
  }

  static int _long(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }
}
