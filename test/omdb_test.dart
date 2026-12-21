import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/services/omdb_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/features/detail/screens/movie_detail_screen.dart';

/// Answers every call with [body] and counts the calls.
class _Fake implements HttpClientAdapter {
  final Object body;
  final int status;
  int calls = 0;
  _Fake(this.body, {this.status = 200});

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls++;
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

  testWidgets('three scores fit a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: const Scaffold(
        body: OutsideRatings([
          (source: 'IMDb', score: '8.7/10'),
          (source: 'Rotten Tomatoes', score: '100%'),
          (source: 'Metacritic', score: '100/100'),
        ]),
      ),
    ));
    expect(find.text('Rotten Tomatoes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
