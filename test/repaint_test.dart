import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/core/widgets/media_deck.dart';
import 'package:pickd/features/detail/screens/movie_detail_screen.dart';

// No poster paths, so nothing is loaded from the network.
MediaItem _film(int id) => MediaItem.movie(MovieModel(
      id: id,
      title: 'Film $id',
      overview: 'A long story. ' * 120,
      voteAverage: 7,
      popularity: 0,
      genreIds: const [18],
      releaseDate: '2020-01-01',
    ));

/// Fails every request at once, so a page shows only what it was given.
class _Offline implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) =>
      Future.value(ResponseBody.fromString('{}', 404));

  @override
  void close({bool force = false}) {}
}

/// How many things are painted again while a finger moves from [from] by [step]
/// for a few frames, per frame.
Future<double> _paintsWhileMoving(
    WidgetTester tester, Offset from, Offset step) async {
  final finger = await tester.startGesture(from);
  // Past the slop first, so every counted frame really moves.
  await finger.moveBy(step * 3);
  await tester.pump(const Duration(milliseconds: 16));
  var painted = 0;
  debugOnProfilePaint = (_) => painted++;
  for (var i = 0; i < 5; i++) {
    await finger.moveBy(step);
    await tester.pump(const Duration(milliseconds: 16));
  }
  debugOnProfilePaint = null;
  await finger.up();
  await tester.pumpAndSettle();
  return painted / 5;
}

void main() {
  setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
  setUp(() async {
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
    TmdbService.useClient(Dio(BaseOptions(baseUrl: 'https://tmdb.test'))
      ..httpClientAdapter = _Offline());
  });
  tearDown(Hive.close);

  testWidgets('scrolling a details page does not repaint its contents',
      (tester) async {
    tester.view.physicalSize = const Size(480, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final film = _film(1);
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserProvider.overrideWithValue(null)],
      child: MaterialApp(
        theme: AppTheme.theme,
        home: MovieDetailScreen(movieId: film.id, movieExtra: film),
      ),
    ));
    await tester.pumpAndSettle();

    final painted = await _paintsWhileMoving(
        tester, const Offset(240, 330), const Offset(0, -12));

    expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels,
        greaterThan(0));
    expect(painted, lessThan(30));
  });

  testWidgets('dragging a card does not repaint the rest of the page',
      (tester) async {
    tester.view.physicalSize = const Size(360, 806);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        body: MediaDeck(
          header: const SizedBox(height: 48),
          items: [for (var i = 1; i <= 3; i++) _film(i)],
          onSwipe: (_, __) {},
          onUndo: (_, __) {},
          end: const Text('The end'),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final painted = await _paintsWhileMoving(
        tester, const Offset(180, 300), const Offset(9, 0));

    expect(painted, lessThan(60));
  });
}
