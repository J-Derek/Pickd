import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/supabase_db_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';
import 'package:pickd/features/watchlist/providers/watched_vault_provider.dart';
import 'package:pickd/features/watchlist/providers/watchlist_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

/// An account whose list loads but that refuses every change.
class _OfflineDb implements SupabaseDbService {
  final List<Map<String, dynamic>> rows;
  _OfflineDb(this.rows);

  @override
  Future<List<Map<String, dynamic>>> getWatchlist(String userId) async => rows;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<void>.error('no connection');
}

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

  ProviderContainer startSignedIn(List<Map<String, dynamic>> rows) {
    final container = ProviderContainer(overrides: [
      currentUserProvider.overrideWithValue(const User(
        id: 'user',
        appMetadata: {},
        userMetadata: {},
        aud: '',
        createdAt: '',
      )),
      supabaseDbServiceProvider.overrideWithValue(_OfflineDb(rows)),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pickd_test');
    Hive.init(dir.path);
    await HiveService.openBoxes();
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

  test('Love it stays loved and is in the watchlist after a restart', () async {
    final app = start();
    await app
        .read(swipeDeckProvider.notifier)
        .record(movie, SwipeAction.heart);
    expect(HiveService.getSwipeHistoryList().single['action'], 'heart');
    expect(start().read(watchlistProvider).single.mediaKey, movie.mediaKey);

    await app
        .read(swipeDeckProvider.notifier)
        .forget(movie, SwipeAction.heart);
    expect(start().read(watchlistProvider), isEmpty);
  });

  test('a watched swipe waiting to sync keeps its flag', () async {
    await HiveService.addToSwipeHistory(movie, 'watched', pendingSync: true);
    await start().read(watchedVaultProvider.notifier).addMedia(movie);
    expect(HiveService.getSwipeHistoryList().single['pendingSync'], true);
  });

  test('an account list keeps the rating and year this phone knows', () async {
    await HiveService.addToSwipeHistory(movie, 'watched');
    final app = startSignedIn([
      {
        'media_id': 7,
        'media_type': 'movie',
        'title': 'Movie 7',
        'is_watched': true,
        'rating': 3,
      },
    ]);
    app.read(watchedVaultProvider);
    await pumpEventQueue();
    final item = app.read(watchedVaultProvider).single;
    expect((item.voteAverage, item.year), (7.0, 2020));
  });

  test('Seen it shows at once and is taken back when the account fails',
      () async {
    final app = startSignedIn([]);
    final vault = app.read(watchedVaultProvider.notifier);
    await pumpEventQueue();
    final saving = vault.addMedia(movie);
    expect(app.read(watchedVaultProvider), hasLength(1));
    await saving;
    expect(app.read(watchedVaultProvider), isEmpty);
  });

  test('credits name the director and at most ten cast members', () {
    final credits = MediaCredits.fromJson({
      'crew': [
        {'id': 1, 'job': 'Producer', 'name': 'P'},
        {'id': 42, 'job': 'Director', 'name': 'D'},
      ],
      'cast': [
        for (var i = 0; i < 12; i++)
          {'id': 100 + i, 'name': 'A$i', 'profile_path': null},
      ],
    });
    expect(credits.director, 'D');
    expect(credits.directors.first.id, 42);
    expect(credits.cast, hasLength(10));
    expect(credits.cast.first.id, 100);
    expect(credits.cast.first.photoUrl, isNull);
  });
}
