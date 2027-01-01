import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/omdb_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/features/detail/screens/movie_detail_screen.dart';

/// Answers every call with [body] and keeps the paths asked for.
class _Fake implements HttpClientAdapter {
  final Object body;
  final int status;
  final paths = <String>[];
  int get calls => paths.length;
  _Fake(this.body, {this.status = 200});

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    paths.add(options.path);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _scores = {
  'Response': 'True',
  'Ratings': [
    {'Source': 'Internet Movie Database', 'Value': '8.7/10'},
    {'Source': 'Rotten Tomatoes', 'Value': '83%'},
    {'Source': 'Metacritic', 'Value': '73/100'},
    {'Source': 'Somewhere else', 'Value': '1'},
  ],
};

/// TMDB for the details page of film 603, which can be offline.
class _Tmdb implements HttpClientAdapter {
  bool offline = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final data = offline
        ? null
        : switch (options.path) {
            '/movie/603' => {'id': 603, 'title': 'The Matrix', 'overview': ''},
            '/movie/603/external_ids' => {'imdb_id': 'tt0133093'},
            _ => null,
          };
    return ResponseBody.fromString(
        jsonEncode(data ?? {}), data == null ? 404 : 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        });
  }

  @override
  void close({bool force = false}) {}
}

// The two shapes the live service sends.
const _film = {
  'Response': 'True',
  'Ratings': [
    {'Source': 'Internet Movie Database', 'Value': '8.8/10'},
    {'Source': 'Rotten Tomatoes', 'Value': '86%'},
    {'Source': 'Metacritic', 'Value': '74/100'},
  ],
};
const _show = {
  'Response': 'True',
  'Ratings': [
    {'Source': 'Internet Movie Database', 'Value': '8.8/10'},
    {'Source': 'Rotten Tomatoes', 'Value': '86%'},
  ],
};

Future<void> _loadFonts() async {
  for (final family in ['PlusJakartaSans', 'BricolageGrotesque']) {
    final bytes = File('assets/fonts/$family.ttf').readAsBytesSync();
    await (FontLoader(family)
          ..addFont(Future.value(ByteData.sublistView(bytes))))
        .load();
  }
}

void main() {
  _Fake wire(Object body, {int status = 200, String? imdbId = 'tt0133093'}) {
    final omdb = _Fake(body, status: status);
    TmdbService.useClient(
        Dio()..httpClientAdapter = _Fake({'imdb_id': imdbId}));
    OmdbService.useClient(
        Dio(BaseOptions(baseUrl: 'https://omdb.test'))..httpClientAdapter = omdb);
    return omdb;
  }

  Future<List<OutsideRating>> ask({String key = 'k'}) =>
      OmdbService.ratings(603, isTv: false, apiKey: key);

  test('reads the three known scores and asks only once', () async {
    final omdb = wire(_scores);
    expect(await ask(), [
      (source: 'IMDb', score: '8.7/10'),
      (source: 'Rotten Tomatoes', score: '83%'),
      (source: 'Metacritic', score: '73/100'),
    ]);
    await ask();
    expect(omdb.calls, 1);
  });

  test('stays quiet without a key or an IMDb id', () async {
    final omdb = wire(_scores);
    expect(await ask(key: ''), isEmpty);
    wire(_scores, imdbId: null);
    expect(await ask(), isEmpty);
    expect(omdb.calls, 0);
  });

  test('a refused key gives no scores and is asked again later', () async {
    final omdb = wire({'Response': 'False', 'Error': 'Invalid API key!'},
        status: 401);
    expect(await ask(), isEmpty);
    expect(await ask(), isEmpty);
    expect(omdb.calls, 2);
  });

  test('a film reply gives all three scores', () async {
    wire(_film);
    expect(await ask(), [
      (source: 'IMDb', score: '8.8/10'),
      (source: 'Rotten Tomatoes', score: '86%'),
      (source: 'Metacritic', score: '74/100'),
    ]);
  });

  test('a TV reply gives its two scores, looked up as a show', () async {
    wire(_show);
    final tmdb = _Fake({'imdb_id': 'tt0903747'});
    TmdbService.useClient(Dio()..httpClientAdapter = tmdb);
    expect(await OmdbService.ratings(1396, isTv: true, apiKey: 'k'), [
      (source: 'IMDb', score: '8.8/10'),
      (source: 'Rotten Tomatoes', score: '86%'),
    ]);
    expect(tmdb.paths, ['/tv/1396/external_ids']);
  });

  // The app's own fonts: the test font is far wider than what a phone shows.
  testWidgets('three scores fit and line up on a small phone with large text',
      (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const scores = ['10.0/10', '100%', '100/100'];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: const Scaffold(
        body: Padding(
          padding: EdgeInsets.symmetric(horizontal: AppTheme.gutter),
          child: OutsideRatings([
            (source: 'IMDb', score: '10.0/10'),
            (source: 'Rotten Tomatoes', score: '100%'),
            (source: 'Metacritic', score: '100/100'),
          ]),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    for (final score in scores) {
      expect(
          tester.renderObject<RenderParagraph>(find.text(score))
              .didExceedMaxLines,
          isFalse,
          reason: score);
    }
    expect({for (final s in scores) tester.getTopLeft(find.text(s)).dy},
        hasLength(1));
  });

  group('on the details page', () {
    late _Tmdb tmdb;

    setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
    setUp(() async {
      // In memory, as file writes never finish inside a widget test.
      await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
      for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
        await Hive.openBox<String>(box, bytes: Uint8List(0));
      }
      tmdb = _Tmdb();
      TmdbService.useClient(Dio()..httpClientAdapter = tmdb);
    });
    tearDown(() async {
      OmdbService.useClient(Dio());
      await Hive.close();
    });

    Future<void> open(WidgetTester tester, Object reply) async {
      OmdbService.useClient(Dio()..httpClientAdapter = _Fake(reply),
          apiKey: 'k');
      await tester.pumpWidget(ProviderScope(
        overrides: [currentUserProvider.overrideWithValue(null)],
        child: MaterialApp(
            theme: AppTheme.theme,
            home: const MovieDetailScreen(movieId: 603)),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the scores', (tester) async {
      await open(tester, _film);
      expect(find.text('8.8/10'), findsOneWidget);
    });

    testWidgets('leaves the strip out when there is no match', (tester) async {
      await open(tester, {'Response': 'False', 'Error': 'Movie not found!'});
      expect(find.text('The Matrix'), findsWidgets);
      expect(find.byType(OutsideRatings), findsNothing);
    });

    testWidgets('Try again brings the scores too', (tester) async {
      tmdb.offline = true;
      await open(tester, _film);
      expect(find.byType(OutsideRatings), findsNothing);
      tmdb.offline = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('8.8/10'), findsOneWidget);
    });
  });
}
