import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/features/together/screens/together_screen.dart';

import 'support/fake_tmdb.dart';

FakeFilm _show(int id, List<int> genres) => FakeFilm(
    id: id,
    genres: genres,
    year: 2010,
    vote: 7,
    popularity: 5,
    keywords: const [],
    director: 1,
    lead: 1);

/// TV has no Horror or Thriller, and only a few shows marked Romance.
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
        shows: [_show(1, [35]), _show(2, [10749])],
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

  test('names the moods only when no series has any of them', () {
    expect(DiscoveryService.missingOnTv(['27']), ['Horror']);
    expect(DiscoveryService.missingOnTv(['27', '53']), ['Horror', 'Thriller']);
    expect(DiscoveryService.missingOnTv(['27', '35']), isEmpty);
    expect(DiscoveryService.missingOnTv(['10749']), isEmpty);
    expect(DiscoveryService.missingOnTv([]), isEmpty);
  });

  test('a TV deck of missing moods is empty and asks for nothing', () async {
    for (final gems in [false, true]) {
      expect(await deck(['27', '53'], MediaFilter.tvOnly, gems: gems), isEmpty);
    }
    expect(tmdb.calls, isEmpty);
  });

  test('with All, missing moods bring films only', () async {
    final keys = await deck(['27'], MediaFilter.both);
    expect(keys, isNotEmpty);
    expect(keys.where((k) => k.startsWith('tv_')), isEmpty);
  });

  test('a mix keeps the shows that fit, and never fills with others', () async {
    expect(await deck(['27', '35'], MediaFilter.tvOnly), ['tv_1']);
    expect(await deck(['10749'], MediaFilter.tvOnly), ['tv_2']);
  });

  test('when the few that fit are seen, no others take their place', () async {
    for (final moods in [
      ['27'],
      ['10749'],
      ['27', '35'],
    ]) {
      DiscoveryService.clearCache();
      expect(
          await deck(moods, MediaFilter.tvOnly, seen: {'tv_1', 'tv_2'}), isEmpty,
          reason: '$moods');
    }
    // A mood TV has still falls back, as before.
    expect(await deck(['35'], MediaFilter.tvOnly, seen: {'tv_1'}), ['tv_9']);
  });

  test('the room deck is empty at once', () async {
    final build = roomDeckBuilder((
      filter: MediaFilter.tvOnly,
      moodIds: ['27'],
      providerIds: const [],
      watchRegion: 'US',
      shortRuntimeOnly: false,
    ), () => {});
    expect(await build({}), isEmpty);
    expect(tmdb.calls, isEmpty);
  });
}
