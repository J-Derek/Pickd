import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/supabase_db_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/features/onboarding/screens/mood_selection_screen.dart';
import 'package:pickd/features/shell/main_shell.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';
import 'package:pickd/features/swipe/screens/filters_sheet.dart';
import 'package:pickd/features/swipe/screens/swipe_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/fake_account.dart';
import 'support/fake_tmdb.dart';
import 'support/real_fonts.dart';

/// Records what the screen asks for, without building a deck.
class _Deck extends SwipeDeckNotifier {
  _Deck(super.ref, this.cards, {bool gems = false}) {
    state = SwipeDeckState(deck: cards, gems: gems);
  }

  final List<MediaItem> cards;
  final asked = <(bool?, MediaFilter?)>[];

  /// Every card is already swiped.
  @override
  int get deckIndex => cards.length;

  @override
  Future<void> loadDeck({bool? gems, MediaFilter? filter}) async {
    asked.add((gems, filter));
    state = state.copyWith(gems: gems, filter: filter);
  }
}

class _Db extends FakeAccountDb {
  _Db({this.answer}) : super([]);

  final Future<void> Function()? answer;
  final saved = <bool>[];

  @override
  Future<void> updateAllowOldMovies(String userId, bool allow) async {
    saved.add(allow);
    await answer?.call();
  }
}

final _film = MediaItem.movie(MovieModel(
  id: 1, title: 'Film', overview: '', voteAverage: 7, popularity: 0,
  genreIds: const [18], releaseDate: '2020-01-01',
));

/// The Filters panel on Discover: nothing changes until Apply.
void main() {
  setUpAll(() async {
    await loadRealFonts();
    Hive.registerAdapter(UserProfileModelAdapter());
  });
  setUp(() async {
    // In memory, as file writes never finish inside a widget test.
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
    HiveService.getProfile().selectedMoodIds = ['35', '18'];
    TmdbService.useClient(
        Dio()..httpClientAdapter = FakeTmdbAdapter(FakeCatalog(const [])));
  });
  tearDown(Hive.close);

  late _Deck deck;

  Future<void> open(WidgetTester tester,
      {List<MediaItem>? cards,
      bool gems = false,
      _Db? db,
      bool anonymous = false}) async {
    final user = db == null
        ? null
        : anonymous
            ? User.fromJson({...fakeUser('a').toJson(), 'is_anonymous': true})
            : fakeUser('a');
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(user),
        if (db != null) supabaseDbServiceProvider.overrideWithValue(db),
        swipeDeckProvider.overrideWith(
            (ref) => deck = _Deck(ref, cards ?? [_film], gems: gems)),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: const SwipeScreen()),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openPanel(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    expect(find.byType(FiltersSheet), findsOneWidget);
  }

  testWidgets('Apply with no change does not reload', (tester) async {
    await open(tester);
    await openPanel(tester);
    // Off and on again, so the moods are the same in another order.
    await tap(tester, find.widgetWithText(MoodCard, 'Comedy'));
    await tap(tester, find.widgetWithText(MoodCard, 'Comedy'));
    await tap(tester, find.text('Apply'));
    expect(find.byType(FiltersSheet), findsNothing);
    expect(deck.asked, isEmpty);
    expect(HiveService.getProfile().selectedMoodIds, ['35', '18']);
  });

  testWidgets('several changes reload once', (tester) async {
    await open(tester);
    await openPanel(tester);
    await tap(tester, find.text('TV'));
    await tap(tester, find.text('Hidden gems'));
    await tap(tester, find.text('Drama'));
    await tap(tester, find.text('~90 min or less'));
    await tap(tester, find.text('Include films from 1990 and older'));
    await tap(tester, find.text('Apply'));
    expect(deck.asked, [(true, MediaFilter.tvOnly)]);
    expect(HiveService.getProfile().selectedMoodIds, ['35']);
    expect(HiveService.getProfile().allowOldMovies, isTrue);
    expect(HiveService.getShortRuntimeOnly(), isTrue);
    expect(find.text('TV gems · '), findsOneWidget);
  });

  testWidgets('closing the panel drops the edits', (tester) async {
    await open(tester);
    await openPanel(tester);
    await tap(tester, find.text('Hidden gems'));
    await tap(tester, find.text('Drama'));
    await tap(tester, find.text('Include films from 1990 and older'));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(FiltersSheet), findsNothing);
    expect(deck.asked, isEmpty);
    expect(HiveService.getProfile().selectedMoodIds, ['35', '18']);
    expect(HiveService.getProfile().allowOldMovies, isFalse);
  });

  testWidgets('the panel leaves page above it on a small phone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    await openPanel(tester);
    expect(tester.getTopLeft(find.byType(BottomSheet)).dy,
        greaterThanOrEqualTo(64 - .01));
    expect(tester.getBottomLeft(find.text('Apply')).dy, lessThan(640));
    expect(tester.takeException(), isNull);
  });

  // The panel opens inside the tabs, so the status and tab bars take room.
  for (final (size, scale) in [
    (const Size(360, 806), 1.0),
    (const Size(320, 640), 1.3),
  ]) {
    testWidgets('in the tabs, page stays above the panel at $size',
        (tester) async {
      const status = 32.0;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: status);
      tester.view.viewPadding = const FakeViewPadding(top: status);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // No look for a new version from here.
      await HiveService.setLastUpdateCheckAt(DateTime.now());
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          swipeDeckProvider
              .overrideWith((ref) => deck = _Deck(ref, [_film])),
        ],
        child: MaterialApp.router(
          theme: AppTheme.theme,
          routerConfig: GoRouter(initialLocation: '/swipe', routes: [
            StatefulShellRoute.indexedStack(
              builder: (_, __, shell) => MainShell(navigationShell: shell),
              branches: [
                for (final path in ['/swipe', '/a', '/b', '/c'])
                  StatefulShellBranch(routes: [
                    GoRoute(path: path, builder: (_, __) => const SwipeScreen()),
                  ]),
              ],
            ),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
      await openPanel(tester);
      final top = tester.getTopLeft(find.byType(BottomSheet)).dy;
      expect(top - status, greaterThanOrEqualTo(64 - .01));
      expect(find.text('Apply').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tapAt(Offset(size.width / 2, status + 32));
      await tester.pumpAndSettle();
      expect(find.byType(FiltersSheet), findsNothing);
    });
  }

  for (final gems in [false, true]) {
    testWidgets('TV without the mood says so and offers Movies, gems $gems',
        (tester) async {
      HiveService.getProfile().selectedMoodIds = ['27'];
      await open(tester, cards: [], gems: gems);
      await deck.loadDeck(filter: MediaFilter.tvOnly);
      await tester.pumpAndSettle();
      expect(find.text('TV has no Horror'), findsOneWidget);
      expect(find.text('Try Movies instead.'), findsOneWidget);
      deck.asked.clear();
      await tap(tester, find.text('Try Movies'));
      expect(deck.asked, [(null, MediaFilter.moviesOnly)]);
      expect(find.text('TV has no Horror'), findsNothing);
    });
  }

  Future<void> allowOldFilms(WidgetTester tester) async {
    await openPanel(tester);
    await tap(tester, find.text('Include films from 1990 and older'));
    await tap(tester, find.text('Apply'));
    expect(find.byType(FiltersSheet), findsNothing);
    expect(deck.asked, hasLength(1));
  }

  testWidgets('older films reaches the account', (tester) async {
    final db = _Db();
    await open(tester, db: db);
    await allowOldFilms(tester);
    expect(db.saved, [true]);
  });

  testWidgets('a failed account save does not block Apply', (tester) async {
    final db = _Db(answer: () async => throw StateError('no connection'));
    await open(tester, db: db);
    await allowOldFilms(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Apply does not wait for the account', (tester) async {
    final db = _Db(answer: () => Completer<void>().future);
    await open(tester, db: db);
    await allowOldFilms(tester);
    expect(db.saved, [true]);
  });

  testWidgets('a guest has no account to save to', (tester) async {
    final db = _Db();
    await open(tester, db: db, anonymous: true);
    await allowOldFilms(tester);
    expect(db.saved, isEmpty);
  });

  testWidgets('an empty gems deck offers the way back', (tester) async {
    await open(tester, cards: const [], gems: true);
    expect(find.text('No hidden gems to show'), findsOneWidget);
    await tap(tester, find.text('Turn off Hidden gems'));
    expect(deck.asked.last, (false, null));
    expect(find.text('No films to show'), findsOneWidget);
  });

  testWidgets('a finished gems deck offers the way back', (tester) async {
    await open(tester, gems: true);
    expect(find.text('That is a wrap'), findsOneWidget);
    await tap(tester, find.text('Turn off Hidden gems'));
    expect(deck.asked, [(false, null)]);
    expect(find.text('Find more'), findsOneWidget);
  });
}
