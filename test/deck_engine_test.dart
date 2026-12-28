import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/tv_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';

import 'support/fake_tmdb.dart';

void main() {
  final catalog = FakeCatalog.generate();
  late FakeTmdbAdapter tmdb;
  late Directory dir;

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('pickd_deck_test');
    Hive.init(dir.path);
    Hive.registerAdapter(MovieModelAdapter());
    Hive.registerAdapter(TvModelAdapter());
    Hive.registerAdapter(UserProfileModelAdapter());
    await HiveService.openBoxes();
  });

  tearDownAll(() async {
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  setUp(() async {
    await Hive.box<String>('swipeHistoryV2').clear();
    await Hive.box<UserProfileModel>('userProfile').clear();
    await Hive.box<String>('appPrefs').clear();
    DiscoveryService.clearCache();
    tmdb = FakeTmdbAdapter(catalog);
    TmdbService.useClient(Dio()..httpClientAdapter = tmdb);
  });

  Future<void> setTaste({
    List<int> movies = const [],
    List<String> moods = const [],
  }) async {
    final profile = HiveService.getProfile();
    profile.tasteSeedMovieIds = movies;
    profile.selectedMoodIds = moods;
    await HiveService.saveProfile(profile);
  }

  Future<List<MediaItem>> deck({
    Set<String> seen = const {},
    Set<String> exclude = const {},
    MediaFilter filter = MediaFilter.moviesOnly,
    int page = 1,
  }) =>
      DiscoveryService.buildDeck(
        tasteSeedMovieIds: HiveService.getProfile().tasteSeedMovieIds,
        tasteSeedTvIds: const [],
        moodIds: HiveService.getProfile().selectedMoodIds,
        filter: filter,
        page: page,
        seenKeys: seen,
        excludeKeys: exclude,
      );

  test('an empty profile still gets a deck', () async {
    final cards = await deck();
    expect(cards, isNotEmpty);
    expect(cards.length, lessThanOrEqualTo(20));
  });

  test('a cold build stays within 10 calls for films', () async {
    await setTaste(movies: [1, 2, 3]);
    await deck();
    expect(tmdb.calls.length, lessThanOrEqualTo(10));
  });

  test('tracks a reason for seed-suggested picks', () async {
    await HiveService.addToSwipeHistory(
      MediaItem.movie(MovieModel(
        id: 1,
        title: 'Heat',
        overview: '',
        voteAverage: 8.2,
        popularity: 10,
        genreIds: const [80, 18],
      )),
      'save',
    );
    final cards = await deck();
    final reasoned = cards.where((c) => DiscoveryService.reasonFor(c.mediaKey) != null);
    expect(reasoned, isNotEmpty);
  });

  test('a mood is still a filter', () async {
    await setTaste(moods: ['28']); // Action
    final cards = await deck();
    expect(cards, isNotEmpty);
    for (final c in cards) {
      expect(c.genreIds, contains(28), reason: c.mediaKey);
    }
  });

  test('seen, removed and shown titles never return', () async {
    final first = await deck();
    final shown = {for (final c in first.take(10)) c.mediaKey};
    final seen = {'movie_${first.last.id}'};
    final later = await deck(seen: seen, exclude: shown);
    for (final c in later) {
      expect(shown.contains(c.mediaKey), isFalse);
      expect(seen.contains(c.mediaKey), isFalse);
    }
  });

  test('account taste stays after the first swipe on a new phone', () async {
    final rows = [
      for (final id in [1, 2, 3])
        {'mediaType': 'movie', 'id': id, 'action': 'save', 'timestamp': '2026-12-01'},
    ];
    await HiveService.addToSwipeHistory(
      MediaItem.movie(MovieModel(
        id: 399, title: 'x', overview: '', voteAverage: 5, popularity: 1, genreIds: const [99],
      )),
      'skip',
    );
    await DiscoveryService.buildDeck(
      tasteSeedMovieIds: const [],
      tasteSeedTvIds: const [],
      moodIds: const [],
      seenKeys: const {},
      accountRows: rows,
    );
    expect(tmdb.calls, contains('/movie/1/recommendations'));
  });

  test('saving then undoing a title restores the same deck', () async {
    final before = await deck();
    final item = before[2];
    await HiveService.addToSwipeHistory(item, 'save');
    DiscoveryService.clearCache();
    final learned = await deck();
    expect(learned.map((c) => c.mediaKey), isNot(before.map((c) => c.mediaKey)));

    await HiveService.removeFromSwipeHistory(item);
    final undone = await deck();
    expect(undone.map((c) => c.mediaKey), before.map((c) => c.mediaKey));
  });

  test('a malformed or old history row does not stop the deck', () async {
    await Hive.box<String>('swipeHistoryV2').put('movie_999', 'not json');
    await Hive.box<String>('swipeHistoryV2').put(
      'movie_998',
      '{"action":"save","mediaType":"movie","id":998}',
    );
    final cards = await deck();
    expect(cards, isNotEmpty);
  });

  test('pages beyond the first bring new cards', () async {
    final first = await deck();
    final shown = {for (final c in first) c.mediaKey};
    final second = await deck(page: 2, exclude: shown);
    expect(second, isNotEmpty);
    for (final c in second) {
      expect(shown.contains(c.mediaKey), isFalse);
    }
  });

  test('Watchable Tonight never tops up with unfiltered titles', () async {
    await setTaste(movies: [1, 2, 3], moods: ['99']); // a narrow mood
    await HiveService.setStreamingProviderIds([8]);
    for (final gems in [false, true]) {
      await DiscoveryService.buildDeck(
        tasteSeedMovieIds: const [1, 2, 3],
        tasteSeedTvIds: const [],
        moodIds: const ['99'],
        gemsMode: gems,
        seenKeys: {for (var id = 1; id < 390; id++) 'movie_$id'},
      );
    }
    expect(tmdb.calls.where((c) => c.contains('/discover')), isNotEmpty);
    expect(tmdb.calls.where((c) => c.contains('/trending')), isEmpty);
    expect(tmdb.calls.where((c) => c.contains('/recommendations')), isEmpty);
    expect(tmdb.unfilteredDiscovers, 0);
  });

  test('favourites are never suggested', () async {
    final popular = [for (final c in await deck()) c.id];
    final favourites = popular.take(3).toList();
    await setTaste(movies: favourites);
    // Most films are seen, so the popular ones above come round again.
    final cards = await deck(seen: {
      for (var id = 1; id < 350; id++)
        if (!popular.contains(id)) 'movie_$id',
    });
    expect(cards, isNotEmpty);
    expect(cards.where((c) => favourites.contains(c.id)), isEmpty);
  });

  MediaItem seedFilm(int id) => MediaItem.movie(MovieModel(
        id: id, title: 'Film $id', overview: '', voteAverage: 7, popularity: 1,
        genreIds: const [18],
      ));

  test('a spun deck leaves out titles they already have', () async {
    final all = await DiscoveryService.buildMicroDeck(seedFilm(1));
    final owned = {all.first.mediaKey, all[1].mediaKey};
    final cards =
        await DiscoveryService.buildMicroDeck(seedFilm(1), excludeKeys: owned);
    expect(cards, isNotEmpty);
    expect(cards.where((c) => owned.contains(c.mediaKey)), isEmpty);
    expect(cards.where((c) => c.id == 1), isEmpty);
  });

  test('a spun deck reports a failed connection', () async {
    // The catalog answers "not found" for this id, as a dead connection does.
    expect(DiscoveryService.buildMicroDeck(seedFilm(99999)), throwsStateError);
  });

  test('clearing user data forgets the streaming services', () async {
    await HiveService.setStreamingProviderIds([8]);
    await HiveService.setShortRuntimeOnly(true);
    await HiveService.clearAllUserData();
    expect(HiveService.tonightFilterActive, isFalse);
  });
}
