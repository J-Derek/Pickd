import 'dart:async';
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
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/core/widgets/ambient_backdrop.dart';
import 'package:pickd/features/detail/screens/movie_detail_screen.dart';

Map<String, dynamic> _json(int id) => {
      'id': id,
      'title': 'Film $id',
      'overview': 'A story.',
      'poster_path': '/p.jpg',
      'backdrop_path': '/b.jpg',
      'vote_average': 7,
      'popularity': 0,
      'genre_ids': [18],
      'release_date': '2020-01-01',
    };

/// Answers at once, except credits while [credits] is held.
class _Tmdb implements HttpClientAdapter {
  Completer<void>? credits;
  bool down = false;

  /// Added to a film's details, such as its age ratings.
  Map<String, dynamic> extra = {};

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final path = options.path;
    final id = int.parse(RegExp(r'\d+').firstMatch(path)![0]!);
    Object? data;
    if (path.endsWith('/credits')) {
      await credits?.future;
      data = {
        'cast': [],
        'crew': [
          {'id': 1, 'name': 'Jane Doe', 'job': 'Director'}
        ],
      };
    } else if (path.endsWith('/recommendations')) {
      data = {
        'results': [_json(id + 1)]
      };
    } else if (path.endsWith('/videos')) {
      data = {
        'results': [
          {'key': 'abc', 'site': 'YouTube', 'type': 'Trailer', 'name': 'T'}
        ]
      };
    } else if (path == '/movie/$id') {
      data = {..._json(id), ...extra};
    }
    if (down) data = null;
    return ResponseBody.fromString(
        jsonEncode(data ?? {}), data == null ? 404 : 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        });
  }

  @override
  void close({bool force = false}) {}
}

final _director = find.text('Jane Doe');
final _more = find.text('MORE LIKE THIS', skipOffstage: false);
final _still = find.byType(ShaderMask);

String? _glow(WidgetTester tester) =>
    tester.widget<AmbientBackdrop>(find.byType(AmbientBackdrop)).imageUrl;

void main() {
  late _Tmdb tmdb;
  final nav = GlobalKey<NavigatorState>();

  setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
  setUp(() async {
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
    tmdb = _Tmdb();
    TmdbService.useClient(Dio(BaseOptions(baseUrl: 'https://tmdb.test'))
      ..httpClientAdapter = tmdb);
  });
  tearDown(Hive.close);

  Future<void> open(WidgetTester tester, int id,
      {bool passed = true, bool animated = true}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserProvider.overrideWithValue(null)],
      child: MaterialApp(
          navigatorKey: nav, theme: AppTheme.theme, home: const SizedBox()),
    ));
    final page = MovieDetailScreen(
        movieId: id,
        movieExtra: passed
            ? MediaItem.movie(
                MovieModel.fromJson({..._json(id), ...tmdb.extra}))
            : null);
    unawaited(nav.currentState!.push(animated
        ? MaterialPageRoute(builder: (_) => page)
        : PageRouteBuilder(
            transitionDuration: Duration.zero,
            pageBuilder: (_, __, ___) => page)));
    await tester.pump();
  }

  /// Most of the way through the slide, with every answer in.
  Future<void> midSlide(WidgetTester tester) async {
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets(
      'nothing fetched or heavy is drawn during the slide, '
      'then it all arrives in one update', (tester) async {
    await open(tester, 10);
    await midSlide(tester);
    expect(find.text('Film 10'), findsOneWidget);
    expect(_director, findsNothing);
    expect(_more, findsNothing);
    expect(_still, findsNothing);
    expect(_glow(tester), isNull);
    Rect button() => tester
        .getRect(find.text('Seen it'))
        .shift(-tester.getTopLeft(find.byType(Scaffold).last));
    final seenIt = button();
    Rect at(String label) => tester
        .getRect(find.text(label))
        .shift(-tester.getTopLeft(find.byType(Scaffold).last));
    final actions = [at('Play trailer'), at('Save')];

    var updates = 0;
    debugOnRebuildDirtyWidget = (e, _) {
      if (e.widget is MovieDetailScreen) updates++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    await tester.pumpAndSettle();
    debugOnRebuildDirtyWidget = null;

    expect(updates, 1);
    expect(_director, findsOneWidget);
    expect(_more, findsOneWidget);
    expect(_still, findsOneWidget);
    expect(_glow(tester), isNotNull);
    expect(button(), seenIt);
    expect([at('Play trailer'), at('Save')], actions);
  });

  testWidgets('an age rating the film came with also waits for the slide',
      (tester) async {
    tmdb.extra = {
      'release_dates': {
        'results': [
          {
            'iso_3166_1': 'US',
            'release_dates': [
              {'certification': 'PG-13', 'type': 3}
            ],
          }
        ]
      }
    };
    await open(tester, 15);
    await midSlide(tester);
    expect(find.text('PG-13'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('PG-13'), findsOneWidget);
  });

  testWidgets('a slow answer is added when it comes', (tester) async {
    tmdb.credits = Completer();
    await open(tester, 20);
    await tester.pumpAndSettle();
    expect(_more, findsOneWidget);
    expect(_director, findsNothing);
    tmdb.credits!.complete();
    await tester.pumpAndSettle();
    expect(_director, findsOneWidget);
  });

  testWidgets('without a slide the page is complete at once', (tester) async {
    await open(tester, 30, animated: false);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_director, findsOneWidget);
    expect(_still, findsOneWidget);
  });

  testWidgets('leaving before the slide ends throws nothing', (tester) async {
    tmdb.credits = Completer();
    await open(tester, 40);
    await tester.pump(const Duration(milliseconds: 100));
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    tmdb.credits!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(MovieDetailScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with animations turned off the content still arrives',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester, 60);
    await tester.pumpAndSettle();
    expect(_director, findsOneWidget);
    expect(_still, findsOneWidget);
  });

  testWidgets('covering and uncovering the page does not rebuild it',
      (tester) async {
    await open(tester, 70);
    await tester.pumpAndSettle();
    var rebuilds = 0;
    debugOnRebuildDirtyWidget = (e, _) {
      if (e.widget is MovieDetailScreen) rebuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    unawaited(nav.currentState!
        .push(MaterialPageRoute(builder: (_) => const Scaffold())));
    await tester.pumpAndSettle();
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    debugOnRebuildDirtyWidget = null;
    expect(rebuilds, 0);
  });

  testWidgets('a link with no film loads, and can be retried', (tester) async {
    tmdb.down = true;
    await open(tester, 50, passed: false);
    await tester.pumpAndSettle();
    tmdb.down = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Film 50'), findsOneWidget);
    expect(_director, findsOneWidget);
  });
}
