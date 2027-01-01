import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/core/widgets/media_meta.dart';

Map<String, dynamic> _country(String code, List<(String, int)> releases) => {
      'iso_3166_1': code,
      'release_dates': [
        for (final (rating, type) in releases)
          {'certification': rating, 'type': type},
      ],
    };

void main() {
  /// Answers a film or show request with [rating], and notes what was asked.
  final asked = <String>[];
  void answer(Map<String, dynamic> rating) {
    asked.clear();
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, handler) {
      asked.add('${o.path} ${o.queryParameters['append_to_response']}');
      handler.resolve(Response(requestOptions: o, statusCode: 200, data: {
        'id': 1,
        'title': 'Film',
        'name': 'Show',
        ...rating,
      }));
    }));
    TmdbService.useClient(dio);
  }

  Future<String?> film(List<Map<String, dynamic>> countries) async {
    answer({
      'release_dates': {'results': countries}
    });
    return (await TmdbService.getMovieDetails(1))!.certification;
  }

  Future<String?> show(List<(String, String)> ratings) async {
    answer({
      'content_ratings': {
        'results': [
          for (final (code, rating) in ratings)
            {'iso_3166_1': code, 'rating': rating},
        ]
      }
    });
    return (await TmdbService.getTvDetails(1))!.certification;
  }

  test('a film takes the US cinema rating, in the one details request',
      () async {
    expect(
        await film([
          _country('GB', [('15', 3)]),
          _country('US', [('', 1), ('R', 4), ('PG-13', 3)]),
        ]),
        'PG-13');
    expect(asked, ['/movie/1 release_dates']);
    expect(await film([_country('US', [('R', 4), ('PG', 2), ('', 3)])]), 'PG');
    expect(await film([_country('US', [('', 3), ('R', 4)])]), 'R');
  });

  test('a show takes the US rating, in the one details request', () async {
    expect(await show([('DE', '16'), ('US', 'TV-MA')]), 'TV-MA');
    expect(asked, ['/tv/1 content_ratings']);
    // 5 of 60 shows checked had an NR entry beside a real one.
    expect(await show([('US', 'NR'), ('US', 'TV-PG')]), 'TV-PG');
  });

  test('missing, empty and NR are no rating', () async {
    expect(await film([]), isNull);
    expect(await film([_country('GB', [('15', 3)])]), isNull);
    expect(await film([_country('US', [('', 3)])]), isNull);
    expect(await film([_country('US', [('NR', 3)])]), isNull);
    expect(await show([]), isNull);
    expect(await show([('US', '')]), isNull);
    expect(await show([('US', 'NR')]), isNull);
    answer({});
    expect((await TmdbService.getMovieDetails(1))!.certification, isNull);
  });

  testWidgets('the label shows the rating and says what it means',
      (tester) async {
    final semantics = tester.ensureSemantics();
    answer({
      'release_dates': {
        'results': [_country('US', [('PG-13', 3)])]
      }
    });
    final movie = await tester.runAsync(
        () async => (await TmdbService.getMovieDetails(1))!);
    final rated = MediaItem.movie(movie!);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
            body: MediaMeta(rated, ageRating: rated.certification))));
    expect(find.text('PG-13'), findsOneWidget);
    expect(
        find.bySemanticsLabel(
            'Age rating PG-13, may not suit children under 13'),
        findsOneWidget);
    semantics.dispose();
  });
}
