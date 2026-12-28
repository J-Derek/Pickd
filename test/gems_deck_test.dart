import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/env.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';
import 'package:pickd/features/together/screens/together_screen.dart';

import 'support/fake_tmdb.dart';

/// No connection: every call fails, the reachability check too.
class _Offline implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) =>
      throw const SocketException('offline');

  @override
  void close({bool force = false}) {}
}

FakeFilm _title(int id, List<int> genres, {double popularity = 5}) => FakeFilm(
      id: id,
      genres: genres,
      year: 2005,
      // Gems are asked for best rated first.
      vote: popularity < 30 ? 8 : 6,
      popularity: popularity,
      keywords: const [],
      director: 1,
      lead: 2,
    );

/// Hidden gems is one mode of the Discover deck.
void main() {
  // Three comedy gems among many well known films and thriller gems.
  final catalog = FakeCatalog([
    for (var id = 1; id <= 40; id++) _title(id, const [35], popularity: 80),
    for (var id = 101; id <= 103; id++) _title(id, const [35]),
    for (var id = 201; id <= 260; id++) _title(id, const [53]),
  ]);
  late FakeTmdbAdapter tmdb;

  setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
  setUp(() async {
    // In memory, so no test leaves files behind.
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
    DiscoveryService.clearCache();
    tmdb = FakeTmdbAdapter(catalog,
        shows: [for (var id = 301; id <= 310; id++) _title(id, const [35])]);
    TmdbService.useClient(Dio()..httpClientAdapter = tmdb);
  });
  tearDown(Hive.close);

  ProviderContainer app() {
    final container = ProviderContainer(
        overrides: [currentUserProvider.overrideWithValue(null)]);
    addTearDown(container.dispose);
    return container;
  }

  Future<void> saveMoods(List<String> ids) => HiveService.saveProfile(
      HiveService.getProfile()..selectedMoodIds = ids);

  void expectGems(List<MediaItem> deck) {
    for (final m in deck) {
      expect(m.popularity, lessThan(Env.hiddenGemMaxPopularity));
      expect(m.year, lessThan(Env.hiddenGemMaxYear));
    }
  }

  test('a mood never brings a film outside it, even with few gems', () async {
    await saveMoods(['35']);
    final container = app();
    final notifier = container.read(swipeDeckProvider.notifier);
    await notifier.loadDeck(gems: true, filter: MediaFilter.moviesOnly);
    final deck = container.read(swipeDeckProvider).deck;
    expect(deck.map((m) => m.id).toSet(), {101, 102, 103});
    expectGems(deck);
    expect(tmdb.calls.where((c) => c.contains('/trending')), isEmpty);
    for (final q in tmdb.discovers) {
      expect(q['with_genres'], '35');
      expect(q['primary_release_date.gte'], '1991-01-01');
      expect(q['primary_release_date.lte'], '2019-12-31');
    }
  });

  test('a mood with no gems leaves the deck empty', () async {
    await saveMoods(['99']);
    final container = app();
    await container.read(swipeDeckProvider.notifier).loadDeck(gems: true);
    final state = container.read(swipeDeckProvider);
    expect(state.deck, isEmpty);
    expect(state.error, isNull);
  });

  test('gems stays on through more cards, Undo and retry', () async {
    final container = app();
    final notifier = container.read(swipeDeckProvider.notifier);
    await notifier.loadDeck(gems: true);
    final first = container.read(swipeDeckProvider).deck;
    expectGems(first);

    await notifier.loadMore();
    final more = container.read(swipeDeckProvider).deck;
    expect(more.length, greaterThan(first.length));
    expectGems(more);

    await notifier.onSwiped(first.first, SwipeAction.skip);
    await notifier.onUndo(first.first, SwipeAction.skip);
    expect(container.read(swipeDeckProvider).gems, isTrue);

    await notifier.loadDeck();
    expect(container.read(swipeDeckProvider).gems, isTrue);
    expectGems(container.read(swipeDeckProvider).deck);
  });

  test('gems is off after a restart, a sign-out or another account', () async {
    final container = app();
    final notifier = container.read(swipeDeckProvider.notifier);
    await notifier.loadDeck(gems: true, filter: MediaFilter.tvOnly);
    expect(app().read(swipeDeckProvider).gems, isFalse);

    await notifier.resetForAccount();
    final state = container.read(swipeDeckProvider);
    expect(state.gems, isFalse);
    expect(state.filter, MediaFilter.both);
    expect(state.deck.any((m) => m.popularity >= 30), isTrue);
  });

  test('no connection is an error, never an empty gems deck', () async {
    final container = app();
    final notifier = container.read(swipeDeckProvider.notifier);
    await notifier.loadDeck(); // leaves a saved deck behind
    DiscoveryService.clearCache();
    TmdbService.useClient(Dio()..httpClientAdapter = _Offline());

    await notifier.loadDeck(gems: true);
    final state = container.read(swipeDeckProvider);
    expect(state.error, isNotNull);
    expect(state.deck, isEmpty);
  });

  test('a gems deck is never saved for offline', () async {
    final container = app();
    final notifier = container.read(swipeDeckProvider.notifier);
    await notifier.loadDeck(gems: true);
    expect(container.read(swipeDeckProvider).deck, isNotEmpty);
    DiscoveryService.clearCache();
    TmdbService.useClient(Dio()..httpClientAdapter = _Offline());

    await notifier.loadDeck(gems: false);
    expect(container.read(swipeDeckProvider).deck, isEmpty);
    expect(container.read(swipeDeckProvider).error, isNotNull);
  });

  test('with no connection and nothing saved, Discover shows an error',
      () async {
    TmdbService.useClient(Dio()..httpClientAdapter = _Offline());
    final container = app();
    await container.read(swipeDeckProvider.notifier).loadDeck();
    expect(container.read(swipeDeckProvider).error, isNotNull);
  });

  test('gems works for TV, keeping to the mood', () async {
    await saveMoods(['35']);
    final container = app();
    await container
        .read(swipeDeckProvider.notifier)
        .loadDeck(gems: true, filter: MediaFilter.tvOnly);
    final deck = container.read(swipeDeckProvider).deck;
    expect(deck.map((m) => m.id).toSet(), {for (var id = 301; id <= 310; id++) id});
    expect(deck.every((m) => m.isTv), isTrue);
    expectGems(deck);
  });

  test('a room built while gems is on is the same as with it off', () async {
    await saveMoods(['35']);
    const RoomChoices choices = (
      filter: MediaFilter.moviesOnly,
      moodIds: ['35'],
      providerIds: <int>[],
      watchRegion: 'US',
      shortRuntimeOnly: false,
    );
    Future<List<String>> room(ProviderContainer container) async {
      DiscoveryService.clearCache();
      final build = container.read(roomDeckProvider)(choices, () => {});
      return [for (final m in await build({})) m.mediaKey];
    }

    final container = app();
    final off = await room(container);
    await container.read(swipeDeckProvider.notifier).loadDeck(gems: true);
    expect(await room(container), off);
    expect(off.length, greaterThan(3)); // not a gems deck
  });
}
