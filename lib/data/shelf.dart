/// Everything the four tabs show, loaded once per sign-in.
library;

import 'api.dart';
import 'library.dart';
import 'models.dart';

class Shelf {
  const Shelf({
    required this.playlists,
    required this.albums,
    required this.podcasts,
    required this.favorites,
    this.likedId,
    this.cloud = const <Track>[],
  });

  final List<Item> playlists;
  final List<Item> albums;
  final List<Item> podcasts;
  final List<Track> favorites;
  final String? likedId;
  final List<Track> cloud;

  List<Item> of(Tab tab) => switch (tab) {
    Tab.playlists => playlists,
    Tab.albums => albums,
    Tab.podcasts => podcasts,
    Tab.favorites => const <Item>[],
  };

  /// Loads the four shelves in the same order as the Kotlin build: lists first
  /// (they are what the tabs paint), then the liked id and its tracks, then the
  /// two weapi subscriptions and the cloud drive. Each step that can fail alone
  /// is caught alone, so one broken endpoint does not blank the library.
  static Future<Shelf> load(Api api, int userId) async {
    final lists = await api.playlists(userId);
    final likedId = await api.likedPlaylistId(userId);
    List<Track> liked = const <Track>[];
    if (likedId != null) {
      try {
        liked = await api.playlistTracks(likedId);
      } catch (_) {
        liked = const <Track>[];
      }
    }
    List<Item> albums = const <Item>[];
    try {
      albums = await api.albums(userId);
    } catch (_) {}
    List<Item> podcasts = const <Item>[];
    try {
      podcasts = await api.podcasts(userId);
    } catch (_) {}
    List<Track> cloud = const <Track>[];
    try {
      cloud = await api.cloud();
    } catch (_) {}
    return Shelf(
      playlists: lists.where((i) => !i.name.contains('我喜欢的音乐')).toList(),
      albums: albums,
      podcasts: podcasts,
      favorites: liked,
      likedId: likedId,
      cloud: cloud,
    );
  }

  /// Used by the "先逛逛" path so the shell still has something to draw.
  static Shelf mock() => Shelf(
    playlists: Library.of(Tab.playlists),
    albums: Library.of(Tab.albums),
    podcasts: Library.of(Tab.podcasts),
    favorites: Library.favorites,
  );
}
