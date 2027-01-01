import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/features/together/screens/together_screen.dart';

import 'support/fake_tmdb.dart';

FakeFilm _show(int id, List<int> genres, [List<int> keywords = const []]) =>
    FakeFilm(
    id: id,
    genres: genres,
    year: 2010,
    vote: 7,
    popularity: 5,
    keywords: keywords,
    director: 1,
    lead: 1);

/// TV has no Horror or Thriller genre, so those are found by keyword. It has
/// only a few shows marked Romance.
void main() {
  late FakeTmdbAdapter tmdb;

  setUpAll(() async {
    Hive.registerAdapter(UserProfileModelAdapter());
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
  });
  tearDownAll(Hive.close);

  setUp(() {
    DiscoveryService.clearCache();
    tmdb = FakeTmdbAdapter(FakeCatalog.generate(),
        shows: [
          _show(1, [35]),
          _show(2, [10749]),
          // As FROM: Mystery, Drama and Sci-Fi, found by the horror keyword.
          _show(3, [9648, 18, 10765], [315058]),
          _show(4, [80], [316362]),
          _show(5, [18], [12565]),
        ],
        trendingShows: [_show(9, [18])]);
    TmdbService.useClient(Dio()..httpClientAdapter = tmdb);
  });

  Future<List<String>> deck(List<String> moods, MediaFilter filter,
          {bool gems = false, Set<String> seen = const {}}) async =>
      [
        for (final item in await DiscoveryService.buildDeck(
          tasteSeedMovieIds: const [],
          tasteSeedTvIds: const [],
          moodIds: moods,
          filter: filter,
          gemsMode: gems,
          seenKeys: seen,
          history: const [],
          providerIds: const [],
          watchRegion: 'US',
          shortRuntimeOnly: false,
        ))
          item.mediaKey
      ];

  test('Horror and Thriller shows are found by keyword, gems too', () async {
    for (final gems in [false, true]) {
      DiscoveryService.clearCache();
      expect(await deck(['27'], MediaFilter.tvOnly, gems: gems), ['tv_3']);
      expect((await deck(['53'], MediaFilter.tvOnly, gems: gems)).toSet(),
          {'tv_4', 'tv_5'});
      expect((await deck(['27', '53'], MediaFilter.tvOnly, gems: gems)).toSet(),
          {'tv_3', 'tv_4', 'tv_5'});
    }
    expect(
        tmdb.discovers.where((q) =>
            q['with_genres'] != null && q['with_keywords'] != null),
        isEmpty);
  });

  test('the show keeps its own genres', () async {
    final items = await DiscoveryService.buildDeck(
      tasteSeedMovieIds: const [],
      tasteSeedTvIds: const [],
      moodIds: ['27'],
      filter: MediaFilter.tvOnly,
      seenKeys: const {},
      history: const [],
      providerIds: const [],
      watchRegion: 'US',
      shortRuntimeOnly: false,
    );
    expect(items.single.genreIds, [9648, 18, 10765]);
  });

  test('with All, Horror brings shows as well as films', () async {
    final keys = await deck(['27'], MediaFilter.both);
    expect(keys.where((k) => k.startsWith('movie_')), isNotEmpty);
    expect(keys, contains('tv_3'));
  });

  test('Comedy + Horror takes turns, so comedies do not push horror out',
      () async {
    tmdb = FakeTmdbAdapter(FakeCatalog.generate(), shows: [
      for (var id = 100; id < 120; id++) _show(id, [35]),
      _show(3, [18], [315058]),
    ]);
    TmdbService.useClient(Dio()..httpClientAdapter = tmdb);
    final keys = await deck(['27', '35'], MediaFilter.tvOnly);
    expect(keys.take(2), contains('tv_3'));
    expect(keys, hasLength(20));
  });

  test('a later page asks by keyword for that page', () async {
    await DiscoveryService.buildDeck(
      tasteSeedMovieIds: const [],
      tasteSeedTvIds: const [],
      moodIds: ['27'],
      filter: MediaFilter.tvOnly,
      page: 2,
      seenKeys: const {},
      history: const [],
      providerIds: const [],
      watchRegion: 'US',
      shortRuntimeOnly: false,
    );
    final asked = tmdb.discovers.single;
    expect(asked['with_keywords'], '315058');
    expect(asked['page'], 2);
  });

  test('a mix keeps the shows that fit, and never fills with others', () async {
    expect((await deck(['27', '35'], MediaFilter.tvOnly)).toSet(),
        {'tv_1', 'tv_3'});
    expect(await deck(['10749'], MediaFilter.tvOnly), ['tv_2']);
  });

  test('when the few that fit are seen, no others take their place', () async {
    for (final moods in [
      ['27'],
      ['10749'],
      ['27', '35'],
    ]) {
      // Every show that fits one of these moods has been seen.
      DiscoveryService.clearCache();
      expect(
          await deck(moods, MediaFilter.tvOnly,
              seen: {'tv_1', 'tv_2', 'tv_3'}),
          isEmpty,
          reason: '$moods');
    }
    // A mood TV has still falls back, as before.
    expect(await deck(['35'], MediaFilter.tvOnly, seen: {'tv_1'}), ['tv_9']);
  });

  test('a room gets Horror shows, and an empty deck when all are shown',
      () async {
    final build = roomDeckBuilder((
      filter: MediaFilter.tvOnly,
      moodIds: ['27'],
      providerIds: const [],
      watchRegion: 'US',
      shortRuntimeOnly: false,
    ), () => {});
    expect([for (final m in await build({})) m.mediaKey], ['tv_3']);
    expect(await build({'tv_3'}), isEmpty);
  });
}
