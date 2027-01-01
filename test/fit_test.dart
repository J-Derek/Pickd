import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/config/mood_config.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/core/widgets/media_deck.dart';
import 'package:pickd/features/detail/screens/movie_detail_screen.dart';
import 'package:pickd/features/onboarding/screens/mood_selection_screen.dart';

import 'support/real_fonts.dart';

const _long = 'Doctor Strange in the Multiverse of Madness';

/// Longer than four lines on a narrow phone, but under 180 characters.
const _story = 'Doctor Strange, with the help of mystical allies both old and '
    'new, travels through strange and dangerous other realities to stop a new '
    'enemy.';

MediaItem _film(int id, String title) => MediaItem.movie(MovieModel(
    id: id,
    title: title,
    overview: _story,
    voteAverage: 7,
    popularity: 1,
    genreIds: const [28]));

/// One film's details and its cast; everything else is not found.
class _Tmdb implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final data = switch (options.path) {
      '/movie/1' => {
          'id': 1,
          'title': 'Film',
          'overview': _story,
          'vote_average': 7,
          'popularity': 1,
        },
      '/movie/1/credits' => {
          'cast': [
            {'id': 1, 'name': 'Benedict Cumberbatch', 'character': 'Stephen'},
            {'id': 2, 'name': 'Rachel', 'character': 'Christine'},
          ],
          'crew': [],
        },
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

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadRealFonts();
    Hive.registerAdapter(UserProfileModelAdapter());
  });

  void phone(WidgetTester tester, Size size, double scale) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  bool cut(WidgetTester tester, String text) => tester
      .renderObject<RenderParagraph>(find.text(text))
      .didExceedMaxLines;

  testWidgets('"Seen it" is whole and the buttons stay under a long title',
      (tester) async {
    phone(tester, const Size(360, 800), 1.3);
    Future<Offset> skipAt(String title) async {
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.theme,
        home: Scaffold(
          body: MediaDeck(
            header: const SizedBox(height: 48),
            items: [_film(1, title)],
            allDirections: true,
            onSwipe: (_, __) {},
            onUndo: (_, __) {},
            end: const SizedBox(),
          ),
        ),
      ));
      await tester.pump(const Duration(seconds: 1));
      return tester.getTopLeft(find.text('Skip'));
    }

    final short = await skipAt('Film');
    expect(cut(tester, 'Seen it'), isFalse);
    expect(await skipAt(_long), short);
    // Two lines of the long title.
    expect(tester.getSize(find.text(_long).last).height, greaterThan(50));
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Documentary" is whole on a 320 phone with large text',
      (tester) async {
    phone(tester, const Size(320, 640), 1.3);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        body: Builder(
          builder: (context) => GridView(
            padding: const EdgeInsets.all(20),
            gridDelegate: MoodCard.grid(context),
            children: [
              for (final genre in kGenres.where((g) => g.label == 'Documentary'))
                MoodCard(genre: genre, selected: false, onTap: () {}),
            ],
          ),
        ),
      ),
    ));
    expect(cut(tester, 'Documentary'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the scores share a line when one name takes two',
      (tester) async {
    phone(tester, const Size(360, 800), 1.3);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: const Scaffold(
        body: OutsideRatings([
          (source: 'IMDb', score: '6.9/10'),
          (source: 'Rotten Tomatoes', score: '73%'),
          (source: 'Metacritic', score: '60/100'),
        ]),
      ),
    ));
    final tops = {
      for (final score in ['6.9/10', '73%', '60/100'])
        tester.getTopLeft(find.text(score)).dy
    };
    expect(tops, hasLength(1));
  });

  testWidgets('details: "Read more" opens a cut overview, and roles line up',
      (tester) async {
    phone(tester, const Size(320, 640), 1.3);
    await tester.runAsync(() async {});
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
    addTearDown(Hive.close);
    TmdbService.useClient(Dio(BaseOptions(baseUrl: 'https://tmdb.test'))
      ..httpClientAdapter = _Tmdb());
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserProvider.overrideWithValue(null)],
      child: MaterialApp(
        theme: AppTheme.theme,
        home: MovieDetailScreen(movieId: 1, movieExtra: _film(1, 'Film')),
      ),
    ));
    await tester.pumpAndSettle();

    expect(cut(tester, _story), isTrue);
    await tester.ensureVisible(find.text('Read more'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read more'));
    await tester.pumpAndSettle();
    expect(cut(tester, _story), isFalse);
    expect(find.text('Show less'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Christine'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(tester.getTopLeft(find.text('Christine')).dy,
        tester.getTopLeft(find.text('Stephen')).dy);
    expect(tester.takeException(), isNull);
  });
}
