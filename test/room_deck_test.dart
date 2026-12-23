import 'dart:convert';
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

MovieModel _film(int id) => MovieModel(
      id: id,
      title: 'Film $id',
      overview: '',
      voteAverage: 8,
      popularity: 10,
      genreIds: const [80, 18],
    );

void main() {
  final catalog = FakeCatalog.generate();
  late FakeTmdbAdapter tmdb;
  late Directory dir;

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('pickd_room_deck');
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

  /// Likes, a skip and saved Watchable Tonight filters, as a used phone has.
  Future<void> usePhone({bool filters = true}) async {
    await HiveService.addToSwipeHistory(MediaItem.movie(_film(1)), 'save');
    await HiveService.addToSwipeHistory(MediaItem.movie(_film(2)), 'skip');
    if (!filters) return;
    await HiveService.setStreamingProviderIds([8]);
    await HiveService.setWatchRegion('KE');
    await HiveService.setShortRuntimeOnly(true);
  }

  Future<List<String>> keys({
    List<int> favourites = const [],
    List<Map<String, dynamic>>? history,
    List<int>? providerIds,
    String? watchRegion,
    bool? shortRuntimeOnly,
  }) async {
    DiscoveryService.clearCache();
    tmdb.calls.clear();
    tmdb.discovers.clear();
    final cards = await DiscoveryService.buildDeck(
      tasteSeedMovieIds: favourites,
      tasteSeedTvIds: const [],
      moodIds: const [],
      seenKeys: const {},
      history: history,
      providerIds: providerIds,
      watchRegion: watchRegion,
      shortRuntimeOnly: shortRuntimeOnly,
    );
    return [for (final c in cards) c.mediaKey];
  }

  Future<List<String>> roomKeys() => keys(
        history: const [],
        providerIds: const [],
        watchRegion: 'US',
        shortRuntimeOnly: false,
      );

  test('the room deck ignores this phone\'s history and saved filters',
      () async {
    final neutral = await roomKeys();
    final neutralAsked = [...tmdb.discovers];
    final neutralPaths = [...tmdb.calls];

    await usePhone();
    expect(await roomKeys(), neutral);
    expect(tmdb.discovers, neutralAsked);
    expect(tmdb.calls, neutralPaths);
  });

  test('the room\'s own filters are used and the saved ones stay', () async {
    await HiveService.setWatchRegion('KE');
    // A favourite would normally add its recommendations.
    await keys(
      favourites: const [3],
      history: const [],
      providerIds: const [8, 9],
      watchRegion: 'GB',
      shortRuntimeOnly: true,
    );
    expect(tmdb.discovers, isNotEmpty);
    for (final q in tmdb.discovers) {
      expect(q['with_watch_providers'], '8|9');
      expect(q['watch_region'], 'GB');
      expect(q['with_runtime.lte'], 95);
    }
    // Watchable Tonight comes from the room's choice: no unfiltered sources.
    expect(tmdb.calls.where((p) => p.contains('/recommendations')), isEmpty);
    expect(tmdb.calls.where((p) => p.contains('/trending')), isEmpty);
    expect(HiveService.getStreamingProviderIds(), isEmpty);
    expect(HiveService.getWatchRegion(), 'KE');
    expect(HiveService.getShortRuntimeOnly(), isFalse);
  });

  test('a room build keeps Discover\'s reasons', () async {
    await usePhone(filters: false);
    final cards = await DiscoveryService.buildDeck(
      tasteSeedMovieIds: const [],
      tasteSeedTvIds: const [],
      moodIds: const [],
      seenKeys: const {},
    );
    final key = cards
        .map((c) => c.mediaKey)
        .firstWhere((k) => DiscoveryService.reasonFor(k) != null);
    final reason = DiscoveryService.reasonFor(key);
    await DiscoveryService.buildDeck(
      tasteSeedMovieIds: const [],
      tasteSeedTvIds: const [],
      moodIds: const [],
      seenKeys: const {},
      history: const [],
    );
    expect(DiscoveryService.reasonFor(key), reason);
  });

  // Recorded from the code before buildDeck took the optional arguments.
  group('without arguments the deck is as before', () {
    test('with no saved filters', () async {
      await usePhone(filters: false);
      expect(
        (await keys(favourites: const [3])).join(','),
        'movie_250,movie_63,movie_115,movie_172,movie_262,movie_299,movie_295,'
        'movie_4,movie_389,movie_62,movie_216,movie_95,movie_132,movie_21,'
        'movie_84,movie_363,movie_86,movie_361,movie_236,movie_46',
      );
      expect(tmdb.calls, [
        '/movie/3',
        '/movie/1/recommendations',
        '/movie/3/recommendations',
        '/discover/movie',
        '/discover/movie',
      ]);
      for (final q in tmdb.discovers) {
        expect(q.keys, isNot(contains('with_watch_providers')));
        expect(q.keys, isNot(contains('watch_region')));
        expect(q.keys, isNot(contains('with_runtime.lte')));
      }
    });

    test('with saved filters', () async {
      await usePhone();
      expect(
        (await keys(favourites: const [3])).join(','),
        'movie_250,movie_172,movie_274,movie_81,movie_62,movie_29,movie_171,'
        'movie_363,movie_175,movie_336,movie_353,movie_320,movie_25,movie_266,'
        'movie_237,movie_143,movie_97,movie_191,movie_316,movie_211',
      );
      expect(tmdb.calls, ['/movie/3', '/discover/movie', '/discover/movie']);
      for (final q in tmdb.discovers) {
        expect(
          (q['with_watch_providers'], q['watch_region'], q['with_runtime.lte']),
          ('8', 'KE', 95),
        );
      }
    });
  });

  group('cards', () {
    test('survive save and load', () {
      final cards = [
        MediaItem.movie(MovieModel(
          id: 7,
          title: 'Heat',
          overview: 'Cops and robbers.',
          posterPath: '/p.jpg',
          backdropPath: '/b.jpg',
          releaseDate: '1995-12-15',
          voteAverage: 8.3,
          popularity: 41.5,
          genreIds: const [80, 18],
        )),
        MediaItem.tv(TvModel(
          id: 9,
          name: 'Dark',
          overview: '',
          voteAverage: 8,
          popularity: 3,
          genreIds: const [],
        )),
      ];
      for (final card in cards) {
        final back = HiveService.cardFromJson(
            jsonDecode(jsonEncode(HiveService.cardToJson(card)))
                as Map<String, dynamic>);
        expect(HiveService.cardToJson(back), HiveService.cardToJson(card));
        expect(back.mediaKey, card.mediaKey);
        expect(back.year, card.year);
      }
    });

    // The text is what 1.x and 2.0 builds wrote, so renaming a key would fail.
    const saved = '[{"id":7,"mediaType":"movie","title":"Heat",'
        '"overview":"o","posterPath":"/p.jpg","backdropPath":"/b.jpg",'
        '"voteAverage":8.3,"popularity":41.5,"genreIds":[80],"year":1995},'
        '{"id":9,"mediaType":"tv","title":"Dark","overview":"",'
        '"posterPath":null,"backdropPath":null,"voteAverage":8,'
        '"popularity":3,"genreIds":[],"year":2017}]';

    for (final (name, raw, key) in [
      ('an offline deck', '{"key":"k","items":$saved}', 'k'),
      ('an old list-only offline deck', saved, null),
    ]) {
      test('$name saved earlier still loads', () async {
        await Hive.box<String>('appPrefs').put('cachedDeck', raw);
        final cards = HiveService.getCachedDeck(cacheKey: key);
        expect([for (final c in cards) c.mediaKey], ['movie_7', 'tv_9']);
        expect(
          (cards.first.title, cards.first.year, cards.first.posterPath,
              cards.first.backdropPath, cards.first.genreIds.single),
          ('Heat', 1995, '/p.jpg', '/b.jpg', 80),
        );
        expect((cards.last.title, cards.last.year), ('Dark', 2017));
      });
    }
  });
}
