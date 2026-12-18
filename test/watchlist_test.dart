import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/features/watchlist/providers/watched_vault_provider.dart';
import 'package:pickd/features/watchlist/providers/watchlist_provider.dart';

/// Guests have no account, so their lists must survive a restart on the phone.
void main() {
  final movie = MediaItem.movie(MovieModel(
    id: 7,
    title: 'Movie 7',
    overview: '',
    voteAverage: 7,
    popularity: 0,
    genreIds: const [],
    releaseDate: '2020-01-01',
  ));
  late Directory dir;

  // A new container reads everything from storage, like a fresh start.
  ProviderContainer start() {
    final container = ProviderContainer(
        overrides: [currentUserProvider.overrideWithValue(null)]);
    addTearDown(container.dispose);
    return container;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pickd_test');
    Hive.init(dir.path);
    await Hive.openBox<String>('swipeHistoryV2');
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('a saved title is still there after a restart', () async {
    await start().read(watchlistProvider.notifier).addMedia(movie);
    expect(start().read(watchlistProvider).single.mediaKey, movie.mediaKey);
  });

  test('a swipe waiting to sync keeps its flag when it is saved', () async {
    await HiveService.addToSwipeHistory(movie, 'save', pendingSync: true);
    await start().read(watchlistProvider.notifier).addMedia(movie);
    expect(HiveService.getSwipeHistoryList().single['pendingSync'], true);
  });

  test('moving a title between lists survives a restart', () async {
    var app = start();
    await app.read(watchlistProvider.notifier).addMedia(movie);
    await app.read(watchlistProvider.notifier).remove(movie.mediaKey);
    await app.read(watchedVaultProvider.notifier).addMedia(movie);

    app = start();
    expect(app.read(watchlistProvider), isEmpty);
    expect(app.read(watchedVaultProvider).single.mediaKey, movie.mediaKey);

    await app.read(watchedVaultProvider.notifier).remove(movie.mediaKey);
    await app.read(watchlistProvider.notifier).addMedia(movie);

    app = start();
    expect(app.read(watchedVaultProvider), isEmpty);
    expect(app.read(watchlistProvider).single.mediaKey, movie.mediaKey);
  });
}
