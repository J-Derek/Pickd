import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';

/// Titles not out yet never reach a deck, whichever list they came from.
void main() {
  setUpAll(() async {
    Hive.registerAdapter(UserProfileModelAdapter());
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
  });
  tearDownAll(Hive.close);

  String day(int fromToday) => DateTime.now()
      .add(Duration(days: fromToday))
      .toIso8601String()
      .substring(0, 10);

  // By the last digit of the id.
  final dates = <int, String?>{
    1: '2010-01-01',
    2: day(0),
    3: day(1),
    4: day(400),
    5: '',
    6: null,
  };

  /// Each list answers with its own ids: `base + 1` to `base + 6`.
  final bases = {'/recommendations': 100, '/discover': 200, '/trending': 300};

  setUp(() {
    DiscoveryService.clearCache();
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, handler) {
      final base = bases.entries
          .where((e) => o.path.contains(e.key))
          .map((e) => e.value)
          .firstOrNull;
      handler.resolve(Response(requestOptions: o, statusCode: 200, data: {
        'results': [
          if (base != null)
            for (final MapEntry(:key, :value) in dates.entries)
              {
                'id': base + key,
                'title': 'F$key',
                'name': 'S$key',
                'poster_path': '/p.jpg',
                'release_date': value,
                'first_air_date': value,
                'genre_ids': [18],
              },
        ],
      }));
    }));
    TmdbService.useClient(dio);
  });

  Future<Set<int>> deck(MediaFilter filter,
          {List<int> seeds = const [],
          List<String> moods = const [],
          bool gems = false}) async =>
      {
        for (final item in await DiscoveryService.buildDeck(
          tasteSeedMovieIds: filter == MediaFilter.tvOnly ? const [] : seeds,
          tasteSeedTvIds: filter == MediaFilter.tvOnly ? seeds : const [],
          moodIds: moods,
          filter: filter,
          gemsMode: gems,
          seenKeys: const {},
          history: const [],
          providerIds: const [],
          watchRegion: 'US',
          shortRuntimeOnly: false,
        ))
          item.id
      };

  for (final filter in [MediaFilter.moviesOnly, MediaFilter.tvOnly]) {
    test('${filter.name}: only what is out, from every list', () async {
      // Recommendations, /discover and, as the deck is short, trending.
      expect(await deck(filter, seeds: [7], moods: ['18']),
          {101, 102, 201, 202, 301, 302});
    });
  }

  test('a title with no date stays out of gems with older films on', () async {
    HiveService.getProfile().allowOldMovies = true;
    addTearDown(() => HiveService.getProfile().allowOldMovies = false);
    final ids = await deck(MediaFilter.moviesOnly, moods: ['18'], gems: true);
    expect(ids.map((id) => id % 10), isNot(anyOf(contains(5), contains(6))));
    expect(ids, contains(201));
  });
}
