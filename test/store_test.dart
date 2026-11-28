import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/data/models.dart';
import 'package:mygo_flutter/data/paths.dart';
import 'package:mygo_flutter/data/shelf.dart';
import 'package:mygo_flutter/data/store.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('mygo_store_');
    AppPaths.support = temp.path;
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('writes and reads the Compose library schema', () async {
    const tracks = <Track>[
      Track(
        name: 'Rue',
        artist: 'Sicily',
        dur: '3:12',
        cover: 'https://example.test/cover.jpg',
        vip: true,
        alias: 'Alias',
        id: '42',
        ms: 192000,
      ),
      Track(
        name: '02. Rue.m4a',
        artist: '未知歌手',
        id: '7',
        cloud: true,
        size: '48.8 MB',
        path: '02. Rue.m4a',
      ),
    ];
    final shelf = Shelf(
      playlists: <Item>[
        Item(
          id: '100',
          kind: Kind.playlist,
          name: '夜航',
          sub: '2 首 · 5万',
          cover: 'https://example.test/list.jpg',
          plays: '5万',
          tracks: tracks,
        ),
      ],
      albums: <Item>[],
      podcasts: <Item>[],
      favorites: tracks,
      likedId: '100',
      cloud: <Track>[tracks[1]],
    );

    await Store.save(9, shelf);
    final cached = await Store.read(9);
    expect(cached, isNotNull);
    expect(cached!.shelf.likedId, '100');
    expect(cached.shelf.playlists.single.name, '夜航');
    expect(cached.shelf.playlists.single.kind, Kind.playlist);
    expect(cached.shelf.playlists.single.tracks.first.alias, 'Alias');
    expect(cached.shelf.favorites.first.ms, 192000);
    expect(cached.shelf.cloud.single.path, '02. Rue.m4a');
    expect(cached.shelf.cloud.single.size, '48.8 MB');

    final raw =
        jsonDecode(await File('${temp.path}/library/9.json').readAsString())
            as Map<String, dynamic>;
    expect(raw['at'], isA<int>());
    final first =
        (raw['playlists'] as List<dynamic>).first as Map<String, dynamic>;
    expect(first['kind'], 'PLAYLIST');
    final track =
        (first['tracks'] as List<dynamic>).first as Map<String, dynamic>;
    expect(
      track.keys,
      containsAll(<String>[
        'n',
        'a',
        'd',
        'c',
        'v',
        'x',
        'i',
        'm',
        'k',
        's',
        'p',
      ]),
    );
  });

  test(
    'a missing or corrupt cache reads as absent instead of throwing',
    () async {
      expect(await Store.read(12345), isNull);
      final dir = Directory('${temp.path}/library')
        ..createSync(recursive: true);
      await File('${dir.path}/8.json').writeAsString('{ not json');
      expect(await Store.read(8), isNull);
    },
  );
}
