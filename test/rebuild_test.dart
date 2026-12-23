import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/widgets/media_deck.dart';
import 'package:pickd/core/widgets/poster.dart';

// No poster paths, so nothing is loaded from the network.
MediaItem _film(int id) => MediaItem.movie(MovieModel(
      id: id,
      title: 'Film $id',
      overview: '',
      voteAverage: 7,
      popularity: 0,
      genreIds: const [18],
      releaseDate: '2020-01-01',
    ));

void main() {
  testWidgets('dragging a card does not rebuild its posters', (tester) async {
    tester.view.physicalSize = const Size(360, 806);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
            body: MediaDeck(
          header: const SizedBox(height: 48),
          items: [for (var i = 1; i <= 5; i++) _film(i)],
          onSwipe: (_, __) {},
          onUndo: (_, __) {},
          end: const Text('end'),
        ))));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(const Offset(180, 350));
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    var rebuilt = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is Poster) rebuilt++;
    };
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(4, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    debugOnRebuildDirtyWidget = null;
    await gesture.up();
    await tester.pumpAndSettle();

    expect(rebuilt, 0);
  });
}
