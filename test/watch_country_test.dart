import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/features/detail/screens/movie_detail_screen.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';
import 'package:pickd/features/swipe/screens/filters_sheet.dart';
import 'package:pickd/features/swipe/screens/swipe_screen.dart';

const _congo = 'Democratic Republic of the Congo (Kinshasa)';

/// Answers the streaming calls for a few countries, as TMDB does.
class _Tmdb implements HttpClientAdapter {
  bool offline = false;
  final List<Map<String, dynamic>> discovers = [];

  static final _services = {
    'US': [(8, 'Netflix', 2), (15, 'Hulu', 9), (1899, 'HBO Max', 185)],
    'KE': [(232, 'Zee5', 3), (8, 'Netflix', 1)],
    'CD': [(8, 'Netflix', 1), (190, 'A streaming service with a long name', 2)],
    'IN': <(int, String, int)>[],
    'GB': [
      (2, 'Apple TV Store', 0),
      (10, 'Amazon Video', 1),
      (2784, 'JustWatch TV Store', 2),
      for (var i = 0; i < 9; i++) (6000 + i, 'Service $i', 3 + i),
    ],
  };

  Object? _answer(RequestOptions o) {
    final region = o.queryParameters['watch_region'];
    if (o.path == '/watch/providers/regions') {
      return {
        'results': [
          for (final (code, name) in [
            ('US', 'United States of America'),
            ('KE', 'Kenya'),
            ('IN', 'India'),
            ('GB', 'United Kingdom'),
            ('CD', _congo),
          ])
            {'iso_3166_1': code, 'english_name': name},
        ],
      };
    }
    if (o.path == '/watch/providers/movie') {
      return {
        'results': [
          // Filler that TMDB ranks between the best known services.
          if (region == 'US')
            for (var i = 0; i < 40; i++)
              {
                'provider_id': 5000 + i,
                'provider_name': 'Small $i',
                'display_priorities': {'US': 20 + i},
              },
          for (final (id, name, rank) in _services[region] ?? const [])
            {
              'provider_id': id,
              'provider_name': name,
              'display_priorities': {region: rank},
            },
        ],
      };
    }
    if (o.path == '/movie/1/watch/providers') {
      return {
        'results': {
          'US': {
            'flatrate': [{'provider_name': 'Hulu'}],
          },
          'KE': {
            'flatrate': [{'provider_name': 'Zee5'}],
          },
        },
      };
    }
    if (o.path.startsWith('/discover')) {
      discovers.add(o.queryParameters);
      return {'results': <Object>[]};
    }
    return null;
  }

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final data = offline ? null : _answer(options);
    return ResponseBody.fromString(
      jsonEncode(data ?? {}),
      data == null ? 404 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Deck extends SwipeDeckNotifier {
  _Deck(super.ref);
  int loads = 0;

  @override
  Future<void> loadDeck({bool? gems, MediaFilter? filter}) async {
    loads++;
    state = state.copyWith(isLoading: false, deck: [_film]);
  }
}

final _film = MediaItem.movie(MovieModel(
  id: 1, title: 'Film', overview: '', voteAverage: 7, popularity: 0,
  genreIds: const [18], releaseDate: '2020-01-01',
));

void main() {
  late _Tmdb tmdb;

  setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
  setUp(() async {
    // In memory, as file writes never finish inside a widget test.
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
    HiveService.getProfile().selectedMoodIds = ['28'];
    tmdb = _Tmdb();
    TmdbService.useClient(Dio()..httpClientAdapter = tmdb);
  });
  tearDown(Hive.close);

  Future<void> saveRegion(String code) =>
      Hive.box<String>('appPrefs').put('watchRegion', code);

  Future<void> open(WidgetTester tester, Widget screen,
      {List<Override> overrides = const []}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(null),
        ...overrides,
      ],
      child: MaterialApp(theme: AppTheme.theme, home: screen),
    ));
    await tester.pumpAndSettle();
  }

  const sheet = Scaffold(body: FiltersSheet());

  /// The panel scrolls, so a row is brought into view before it is tapped.
  Future<void> tapRow(WidgetTester tester, Finder row) async {
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  testWidgets("the sheet names the country and lists its services by rank",
      (tester) async {
    await saveRegion('KE');
    await open(tester, sheet);
    expect(find.text('Kenya'), findsOneWidget);
    expect(find.text('Hulu'), findsNothing);
    expect(tester.getTopLeft(find.text('Netflix')).dx,
        lessThan(tester.getTopLeft(find.text('Zee5')).dx));
  });

  testWidgets('a long list is cut short but keeps the best known and chosen',
      (tester) async {
    await saveRegion('US');
    await HiveService.setStreamingProviderIds([5030]);
    await open(tester, sheet);
    expect(find.text('Hulu'), findsOneWidget);
    expect(find.text('HBO Max'), findsOneWidget); // ranked last by TMDB
    expect(find.text('Small 30'), findsOneWidget); // chosen earlier
    expect(find.text('Small 29'), findsNothing);
  });

  testWidgets('shops are left out, and dropped if chosen earlier',
      (tester) async {
    await saveRegion('GB');
    await HiveService.setStreamingProviderIds([2, 6000]);
    expect(HiveService.getStreamingProviderIds(), [6000]); // what decks use
    await open(tester, sheet);
    for (final shop in ['Apple TV Store', 'Amazon Video', 'JustWatch TV Store']) {
      expect(find.text(shop), findsNothing);
    }
    // The shops do not use up any of the eight places.
    expect(find.text('Service 7'), findsOneWidget);
    expect(find.text('Service 8'), findsNothing);
  });

  testWidgets('a new country drops services it does not have, and reloads',
      (tester) async {
    await saveRegion('US');
    await HiveService.setStreamingProviderIds([8, 15]);
    late _Deck deck;
    await open(tester, const SwipeScreen(), overrides: [
      swipeDeckProvider.overrideWith((ref) => deck = _Deck(ref)),
    ]);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(SwipeScreen)));
    expect(deck.loads, 1);

    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await tapRow(tester, find.text('United States of America'));
    await tester.tap(find.text('Kenya'));
    await tester.pumpAndSettle();
    expect(find.text('Zee5'), findsOneWidget);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(HiveService.getWatchRegion(), 'KE');
    expect(HiveService.getStreamingProviderIds(), [8]);
    expect(deck.loads, 2);
    expect(container.read(gemsRefreshProvider), 1);

    await tester.runAsync(() => DiscoveryService.buildDeck(
          tasteSeedMovieIds: const [],
          tasteSeedTvIds: const [],
          moodIds: const ['28'],
          seenKeys: const {},
        ));
    expect(tmdb.discovers, isNotEmpty);
    for (final q in tmdb.discovers) {
      expect((q['watch_region'], q['with_watch_providers']), ('KE', '8'));
    }
  });

  testWidgets('a country without services says so', (tester) async {
    await saveRegion('IN');
    await open(tester, sheet);
    expect(find.text('No streaming services are listed for India yet.'),
        findsOneWidget);
    expect(find.text('Netflix'), findsNothing);
  });

  testWidgets('without a connection the usual list shows and nothing is lost',
      (tester) async {
    await saveRegion('KE');
    await HiveService.setStreamingProviderIds([8, 232]);
    tmdb.offline = true;
    await open(tester, sheet);
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('Hulu'), findsOneWidget);

    await tapRow(tester, find.text('KE'));
    expect(find.text('Countries did not load'), findsOneWidget);
    tmdb.offline = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Kenya'), findsOneWidget);
    Navigator.of(tester.element(find.text('Kenya'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(HiveService.getStreamingProviderIds(), [8, 232]);
  });

  testWidgets('Where to watch follows the chosen country', (tester) async {
    await saveRegion('KE');
    await open(tester, MovieDetailScreen(movieId: 1, movieExtra: _film));
    expect(find.text('Zee5'), findsOneWidget);
    expect(find.text('Hulu'), findsNothing);
  });

  testWidgets('the longest country name fits a small phone with large text',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await saveRegion('CD');
    await open(tester, sheet);
    expect(find.text(_congo), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tapRow(tester, find.text(_congo));
    expect(find.text('Your country'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
