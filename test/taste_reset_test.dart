import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:pickd/features/auth/services/migration_service.dart';
import 'package:pickd/features/profile/screens/profile_screen.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';
import 'package:pickd/features/swipe/screens/filters_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/fake_account.dart';
import 'support/fake_tmdb.dart';

/// Reset forgets what swipes taught Pickd and nothing else.
void main() {
  late FakeTmdbAdapter tmdb;

  setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
  setUp(() async {
    // In memory, as file writes never finish inside a widget test.
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
    DiscoveryService.clearCache();
    tmdb = FakeTmdbAdapter(FakeCatalog.generate());
    TmdbService.useClient(Dio()..httpClientAdapter = tmdb);
  });
  tearDown(Hive.close);

  final before = DateTime(2026, 1, 1);
  final reset = DateTime(2026, 2, 1);
  final after = DateTime(2026, 3, 1);

  Box<String> history() => Hive.box<String>('swipeHistoryV2');

  Future<void> swiped(int id, String action, DateTime time) => history().put(
      'movie_$id',
      jsonEncode({
        'id': id,
        'mediaType': 'movie',
        'action': action,
        'title': 'Film $id',
        'genreIds': [18],
        'timestamp': time.toIso8601String(),
      }));

  Future<void> everyKind() async {
    await swiped(1, 'skip', before);
    await swiped(2, 'save', before);
    await swiped(3, 'heart', before);
    await swiped(4, 'watched', before);
  }

  /// Whether the last deck was built from [movieId].
  bool learnedFrom(int movieId) =>
      tmdb.calls.contains('/movie/$movieId/recommendations');

  User anonymous() =>
      User.fromJson({...fakeUser('a').toJson(), 'is_anonymous': true})!;

  ProviderContainer app(User? user, [_Db? db]) {
    final container = ProviderContainer(overrides: [
      currentUserProvider.overrideWithValue(user),
      if (db != null) supabaseDbServiceProvider.overrideWithValue(db),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<List<String>> deck(ProviderContainer container) async {
    DiscoveryService.clearCache();
    tmdb.calls.clear();
    await container.read(swipeDeckProvider.notifier).loadDeck();
    return [
      for (final item in container.read(swipeDeckProvider).deck) item.mediaKey
    ];
  }

  group('the button in Profile', () {
    Future<void> press(WidgetTester tester, User? user, _Db db) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      HiveService.getProfile().totalSwipeCount = 4;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user),
          supabaseDbServiceProvider.overrideWithValue(db),
          swipeDeckProvider.overrideWith((ref) => _Quiet(ref)),
        ],
        child: MaterialApp(theme: AppTheme.theme, home: const ProfileScreen()),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset recommendations'));
      await tester.pumpAndSettle();
      expect(find.textContaining('favorites stay'), findsOneWidget);
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
    }

    for (final (name, user) in [
      ('with no account at all', null),
      ('as a guest', anonymous()),
      ('with an account', fakeUser('a')),
    ]) {
      testWidgets('$name, keeps saved and watched titles', (tester) async {
        await everyKind();
        final db = _Db();
        await press(tester, user, db);

        expect(history().keys, ['movie_2', 'movie_3', 'movie_4']);
        expect(db.skipsCleared, user == null ? 0 : 1);
        expect(HiveService.getProfile().totalSwipeCount, 0);
        // A guest's mark follows them; an account's is its own.
        final isAccount = user != null && !user.isAnonymous;
        expect(HiveService.getTasteResetAt('a'), isNotNull);
        expect(HiveService.getTasteResetAt('b') == null, isAccount);
      });
    }

    testWidgets('offline, changes nothing', (tester) async {
      await everyKind();
      await press(tester, fakeUser('a'), _Db(null, true));

      expect(history(), hasLength(4));
      expect(HiveService.getTasteResetAt('a'), isNull);
      expect(HiveService.getProfile().totalSwipeCount, 4);
      expect(find.textContaining('Could not reset'), findsOneWidget);
    });
  });

  group('after a reset', () {
    test('kept titles stay hidden but teach nothing', () async {
      final guest = app(null);
      final hidden = (await deck(guest)).first;
      final id = int.parse(hidden.split('_').last);
      await swiped(id, 'save', before);
      await HiveService.setTasteResetAt(null, reset);

      expect(await deck(guest), isNot(contains(hidden)));
      expect(learnedFrom(id), isFalse);
    });

    test('what is liked afterwards teaches again', () async {
      await swiped(7, 'save', before);
      await swiped(8, 'save', after);
      await HiveService.setTasteResetAt(null, reset);

      await deck(app(null));
      expect(learnedFrom(7), isFalse);
      expect(learnedFrom(8), isTrue);
    });

    test('a newer like in the account is not blocked by an old swipe here',
        () async {
      await swiped(7, 'save', before);
      await HiveService.setTasteResetAt('a', reset);

      await deck(app(fakeUser('a'), _Db([FakeAccountDb.row(7, after)])));
      expect(learnedFrom(7), isTrue);
    });

    test('the account\'s older lists stay hidden from Discover', () async {
      final db = _Db();
      final account = app(fakeUser('a'), db);
      final hidden = (await deck(account)).first;
      db.watchlist
          .add(FakeAccountDb.row(int.parse(hidden.split('_').last), before));
      await HiveService.setTasteResetAt('a', reset);

      expect(await deck(account), isNot(contains(hidden)));
    });

    test('undo still takes a kept title back', () async {
      await swiped(2, 'save', before);
      final guest = app(null);
      await HiveService.removeSkips();
      final kept = MediaItem.movie(MovieModel(
          id: 2,
          title: 'Film 2',
          overview: '',
          voteAverage: 7,
          popularity: 0,
          genreIds: const [18],
          releaseDate: '2020-01-01'));

      await guest
          .read(swipeDeckProvider.notifier)
          .forget(kept, SwipeAction.save);
      expect(history(), isEmpty);
    });
  });

  group('the account', () {
    test('rows are sent with their own time', () async {
      await everyKind();
      final (swipes, lists) =
          transferRows('a', HiveService.getSwipeHistoryList());
      final time = before.toUtc().toIso8601String();
      expect([for (final r in swipes) r['created_at']], everyElement(time));
      expect([for (final r in lists) r['created_at']], everyElement(time));
      expect(lists, hasLength(3));
      expect(swipes.map((r) => r['action']), isNot(contains('heart')));

      final (unreadable, _) = transferRows('a', [
        {'id': 1, 'mediaType': 'movie', 'action': 'save'}
      ]);
      expect(unreadable.single['created_at'],
          DateTime.fromMillisecondsSinceEpoch(0).toUtc().toIso8601String());
    });

    test('a guest who reset, then signed up, keeps the old taste forgotten',
        () async {
      await swiped(7, 'save', before);
      await HiveService.setTasteResetAt(null, reset);
      final (_, lists) = transferRows('a', HiveService.getSwipeHistoryList());
      final db = _Db([...lists]);

      await deck(app(fakeUser('a'), db));
      expect(learnedFrom(7), isFalse);

      // Also after signing out, which clears this phone, and in again.
      await HiveService.clearAllUserData(userId: 'a');
      expect(HiveService.getTasteResetAt(), isNull);
      await deck(app(fakeUser('a'), db));
      expect(learnedFrom(7), isFalse);
    });

    test('the later mark wins', () async {
      await HiveService.setTasteResetAt('a', after);
      await HiveService.setTasteResetAt(null, reset);
      expect(HiveService.getTasteResetAt('a'), after.toUtc());
      expect(HiveService.getTasteResetAt(), reset.toUtc());
    });

    test('is asked to move no older row, and to delete only skips', () async {
      // Widget tests answer every request themselves; this one is for real,
      // to a server on this computer.
      final overrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = overrides);
      final requests = <(String, Uri, String, String)>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        requests.add((
          request.method,
          request.uri,
          request.headers.value('prefer') ?? '',
          await utf8.decodeStream(request),
        ));
        request.response.statusCode = 204;
        await request.response.close();
      });
      addTearDown(() => server.close(force: true));
      final client = SupabaseClient(
          'http://127.0.0.1:${server.port}', 'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false));
      addTearDown(client.dispose);
      final db = SupabaseDbService(client);

      await db.batchUpsertWatchlists([
        {'user_id': 'a', 'media_id': 1, 'created_at': '2026-01-01T00:00:00Z'}
      ]);
      expect(requests, hasLength(2));
      expect(requests[0].$3, contains('resolution=ignore-duplicates'));
      expect(requests[0].$4, contains('created_at'));
      expect(requests[1].$3, contains('resolution=merge-duplicates'));
      expect(requests[1].$4, isNot(contains('created_at')));

      requests.clear();
      await db.clearSkips('a');
      expect(requests.single.$1, 'DELETE');
      expect(requests.single.$2.path, endsWith('/swipe_history'));
      expect(requests.single.$2.queryParameters,
          {'user_id': 'eq.a', 'action': 'eq.skip'});
    });
  });

  testWidgets('Filters opens the favorites picker and keeps the choices',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    HiveService.getProfile()
      ..selectedMoodIds = ['18']
      ..tasteSeedMovieIds = [1];
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold()),
      GoRoute(
          path: '/filters',
          builder: (_, __) => const Scaffold(body: FiltersSheet())),
      GoRoute(
          path: '/onboarding/taste',
          builder: (_, state) => Scaffold(body: Text('picker ${state.extra}'))),
    ]);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.theme, routerConfig: router));
    router.push('/filters');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Hidden gems'));
    await tester.tap(find.text('Your favorites'));
    await tester.pumpAndSettle();
    expect(find.text('picker true'), findsOneWidget);
    HiveService.getProfile().tasteSeedMovieIds = [2];
    router.pop();
    await tester.pumpAndSettle();

    expect(
        tester
            .widget<SwitchListTile>(
                find.widgetWithText(SwitchListTile, 'Hidden gems'))
            .value,
        isTrue);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(HiveService.getProfile().tasteSeedMovieIds, [2]);
  });
}

class _Db extends FakeAccountDb {
  _Db([List<Map<String, dynamic>>? rows, this.offline = false])
      : super(rows ?? []);

  final bool offline;
  int skipsCleared = 0;

  @override
  Future<void> clearSkips(String userId) async {
    if (offline) throw const SocketException('offline');
    skipsCleared++;
  }
}

/// Builds no deck, so the button can be tested on its own.
class _Quiet extends SwipeDeckNotifier {
  _Quiet(super.ref);

  @override
  Future<void> loadDeck({bool? gems, MediaFilter? filter}) async {}
}
