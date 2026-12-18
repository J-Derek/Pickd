import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/widgets/media_deck.dart';
import 'package:pickd/features/profile/screens/swipe_history_screen.dart';

// No poster paths, so nothing is loaded from the network.
MediaItem _movie(int id) => MediaItem.movie(MovieModel(
      id: id,
      title: 'Movie $id',
      overview: '',
      voteAverage: 7,
      popularity: 0,
      genreIds: const [18],
      releaseDate: '2020-01-01',
    ));

void main() {
  late List<String> log;

  Future<void> pumpDeck(
    WidgetTester tester, {
    int count = 3,
    bool allDirections = true,
    Size size = const Size(360, 806),
    double textScale = 1,
  }) async {
    log = [];
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: MediaQuery(
        data: MediaQueryData(
            size: size, textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: MediaDeck(
            header: const SizedBox(height: 48),
            items: [for (var i = 1; i <= count; i++) _movie(i)],
            allDirections: allDirections,
            onSwipe: (item, d) => log.add('swipe ${item.id} ${d.name}'),
            onUndo: (item, d) => log.add('undo ${item.id} ${d.name}'),
            end: const Text('The end'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.bySemanticsLabel(label));
    await tester.pumpAndSettle();
  }

  testWidgets('buttons report the card on top, then the deck ends',
      (tester) async {
    await pumpDeck(tester);
    await tap(tester, 'Save');
    await tap(tester, 'Skip');
    await tap(tester, 'Seen it');
    expect(log, ['swipe 1 right', 'swipe 2 left', 'swipe 3 top']);
    expect(find.text('The end'), findsOneWidget);
  });

  testWidgets('undo reverses the film that was swiped, not the one on top',
      (tester) async {
    await pumpDeck(tester);
    await tap(tester, 'Save');
    await tap(tester, 'Undo');
    expect(log, ['swipe 1 right', 'undo 1 right']);
    // The same card is on top again.
    await tap(tester, 'Skip');
    expect(log.last, 'swipe 1 left');
  });

  testWidgets('dragging works in every direction', (tester) async {
    await pumpDeck(tester, count: 5);
    for (final offset in const [
      Offset(250, 0),
      Offset(-250, 0),
      Offset(0, -250),
      Offset(0, 250),
    ]) {
      await tester.drag(find.byType(CardSwiper), offset);
      await tester.pumpAndSettle();
    }
    expect(log, [
      'swipe 1 right',
      'swipe 2 left',
      'swipe 3 top',
      'swipe 4 bottom',
    ]);
  });

  testWidgets('gems ignore up and down', (tester) async {
    await pumpDeck(tester, allDirections: false);
    await tester.drag(find.byType(CardSwiper), const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(log, isEmpty);
    expect(find.bySemanticsLabel('Seen it'), findsNothing);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    await pumpDeck(tester, size: const Size(360, 568), textScale: 1.3);
    expect(tester.takeException(), isNull);
  });

  test('history entries keep their media type', () {
    final show = mediaFromHistory({'id': 1, 'title': 'A', 'mediaType': 'tv'});
    final film =
        mediaFromHistory({'id': 1, 'title': 'A', 'mediaType': 'movie'});
    expect(show.mediaKey, 'tv_1');
    expect(film.mediaKey, 'movie_1');
  });
}
