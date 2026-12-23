import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/widgets/media_deck.dart';
import 'package:pickd/core/widgets/poster.dart';
import 'package:pickd/core/models/stored_media.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';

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

/// Keeps a deck and the number of cards swiped, the way the swipe notifier does.
class _DeckHost extends StatefulWidget {
  final List<String> log;
  final int count;

  const _DeckHost({super.key, required this.log, required this.count});

  @override
  State<_DeckHost> createState() => _DeckHostState();
}

class _DeckHostState extends State<_DeckHost> {
  late List<MediaItem> items = [for (var i = 1; i <= widget.count; i++) _movie(i)];
  int swiped = 0;

  List<String> get log => widget.log;

  /// The next batch of a room, at the end of the same list.
  void add(List<MediaItem> more) => setState(() => items = [...items, ...more]);

  /// The next page of cards arriving.
  void addCards(int to) => setState(() => items = [
        ...items,
        for (var i = items.length + 1; i <= to; i++) _movie(i)
      ]);

  /// Seen it or Save on the details page.
  void removeMedia(String mediaKey) =>
      setState(() => items = deckWithoutAhead(items, swiped, mediaKey));

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        body: MediaDeck(
          header: const SizedBox(height: 48),
          items: items,
          allDirections: true,
          onSwipe: (item, d) {
            widget.log.add('swipe ${item.id} ${d.name}');
            swiped++;
          },
          onUndo: (item, d) {
            widget.log.add('undo ${item.id} ${d.name}');
            swiped--;
          },
          end: const Text('The end'),
        ),
      ),
    );
  }
}

void main() {
  late List<String> log;

  Future<void> pumpDeck(
    WidgetTester tester, {
    int count = 3,
    bool allDirections = true,
    Size size = const Size(360, 806),
    double textScale = 1,
    int startIndex = 0,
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
            startIndex: startIndex,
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
    ]) {
      await tester.drag(find.byType(CardSwiper), offset);
      await tester.pumpAndSettle();
    }
    expect(log, [
      'swipe 1 right',
      'swipe 2 left',
      'swipe 3 top',
    ]);
  });

  testWidgets('a swipe down does nothing and the card returns',
      (tester) async {
    await pumpDeck(tester);
    final card = find.byWidgetPredicate(
        (w) => w is Poster && w.item.mediaKey == 'movie_1');
    final start = tester.getCenter(card);
    await tester.drag(find.byType(CardSwiper), const Offset(0, 250));
    await tester.pumpAndSettle();
    expect(log, isEmpty);
    expect(tester.getCenter(card), start);
    expect(find.text('LOVE IT'), findsNothing);
  });

  /// One finger through [moves], a frame of [frame] after each. The first move
  /// is only what it takes for the drag to be noticed.
  Future<TestGesture> drag(WidgetTester tester, List<Offset> moves,
      {int frame = 16}) async {
    final finger =
        await tester.startGesture(tester.getCenter(find.byType(CardSwiper)));
    for (final by in moves) {
      await finger.moveBy(by);
      await tester.pump(Duration(milliseconds: frame));
    }
    return finger;
  }

  for (final (name, frame, steps) in [('slowly', 100, 10), ('quickly', 8, 2)]) {
    for (final wobble in [4.0, 30.0, 80.0]) {
      testWidgets('$wobble down and then up, $name, is Seen it',
          (tester) async {
        await pumpDeck(tester);
        final finger = await drag(
            tester,
            [
              const Offset(0, 40),
              Offset(0, wobble),
              for (var i = 0; i < steps; i++) Offset(0, -(wobble + 240) / steps),
            ],
            frame: frame);
        expect(find.text('SEEN IT'), findsOneWidget);
        await finger.up();
        await tester.pumpAndSettle();
        expect(log, ['swipe 1 top']);
      });
    }
  }

  testWidgets('no stamp shows on a card dragged down', (tester) async {
    await pumpDeck(tester);
    final finger = await drag(tester, const [Offset(0, 40), Offset(0, 250)]);
    for (final stamp in ['SEEN IT', 'SAVED', 'SKIP']) {
      expect(find.text(stamp), findsNothing, reason: stamp);
    }
    await finger.moveBy(const Offset(0, -240)); // still a little below
    await tester.pump();
    expect(find.text('SEEN IT'), findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
    expect(log, isEmpty);
  });

  for (final drift in [12.0, -12.0, 40.0]) {
    testWidgets('no stamp on a drag down that drifts $drift sideways',
        (tester) async {
      await pumpDeck(tester);
      final finger =
          await drag(tester, [const Offset(0, 40), Offset(drift, 250)]);
      for (final stamp in ['SEEN IT', 'SAVED', 'SKIP']) {
        expect(find.text(stamp), findsNothing, reason: stamp);
      }
      await finger.up();
      await tester.pumpAndSettle();
      expect(log, isEmpty);
    });
  }

  testWidgets('down and then right still saves', (tester) async {
    await pumpDeck(tester);
    final finger = await drag(tester, const [
      Offset(0, 40),
      Offset(0, 40),
      Offset(100, 0),
      Offset(100, 0),
    ]);
    expect(find.text('SAVED'), findsOneWidget);
    await finger.up();
    await tester.pumpAndSettle();
    expect(log, ['swipe 1 right']);
  });

  testWidgets('a swipe down leaves the deck ready and nothing to undo',
      (tester) async {
    await pumpDeck(tester);
    final card = find.byWidgetPredicate(
        (w) => w is Poster && w.item.mediaKey == 'movie_1');
    final start = tester.getCenter(card);
    final finger = await drag(tester, const [Offset(0, 40), Offset(0, 250)]);
    await finger.up();
    await tester.pumpAndSettle();
    expect(tester.getCenter(card), start);
    await tester.tap(find.bySemanticsLabel('Undo'));
    await tester.pumpAndSettle();
    expect(log, isEmpty);
    // At once, not after the deck gives up on a card that never left.
    await tester.tap(find.bySemanticsLabel('Save'));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 400));
    expect(log, ['swipe 1 right']);
  });

  testWidgets('a swipe down held while a card is moving is dropped',
      (tester) async {
    await pumpDeck(tester, count: 4);
    await tester.tap(find.bySemanticsLabel('Save'));
    await tester.pump(const Duration(milliseconds: 16));
    final finger = await tester
        .startGesture(tester.getCenter(find.byType(CardSwiper)));
    for (var i = 0; i < 4; i++) {
      await finger.moveBy(const Offset(0, 60));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(log, ['swipe 1 right']);
  });

  testWidgets('a rebuilt deck starts on the card the provider left off',
      (tester) async {
    await pumpDeck(tester, count: 3, startIndex: 1);
    expect(find.byKey(const ValueKey('movie_2')), findsOneWidget);
    await tap(tester, 'Save');
    expect(log, ['swipe 2 right']);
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

  group('at speed', () {
    /// A finger that needs a few frames to cross the card, then lifts.
    Future<void> flick(WidgetTester tester, Offset by) async {
      final finger = await tester
          .startGesture(tester.getCenter(find.byType(CardSwiper)));
      for (var i = 0; i < 4; i++) {
        await finger.moveBy(by / 4);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.up();
      await tester.pump(const Duration(milliseconds: 16));
    }

    for (final gap in [0, 40, 100]) {
      // flick() draws one more frame after lifting, so 0 is one frame.
      testWidgets('a second swipe a frame and $gap ms after the first counts',
          (tester) async {
        await pumpDeck(tester, count: 4);
        await flick(tester, const Offset(200, 0));
        await tester.pump(Duration(milliseconds: gap));
        await flick(tester, const Offset(-200, 0));
        await tester.pumpAndSettle();
        expect(log, ['swipe 1 right', 'swipe 2 left']);
        expect(find.byKey(const ValueKey('movie_3')), findsOneWidget);
      });
    }

    testWidgets('the card leaves the way it was swiped', (tester) async {
      await pumpDeck(tester);
      final card = find.byWidgetPredicate(
          (w) => w is Poster && w.item.mediaKey == 'movie_1');
      final start = tester.getCenter(card).dx;
      await flick(tester, const Offset(200, 0));
      final released = tester.getCenter(card).dx;
      await tester.pump(const Duration(milliseconds: 60));
      expect(released, greaterThan(start));
      expect(tester.getCenter(card).dx, greaterThan(released + 40));
      await tester.pumpAndSettle();
    });

    testWidgets('buttons pressed in a row all count', (tester) async {
      await pumpDeck(tester, count: 5);
      for (final label in ['Save', 'Skip', 'Undo', 'Seen it']) {
        await tester.tap(find.bySemanticsLabel(label));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await tester.pumpAndSettle();
      expect(log,
          ['swipe 1 right', 'swipe 2 left', 'undo 2 left', 'swipe 2 top']);
    });

    testWidgets('a second swipe on the last card ends the deck once',
        (tester) async {
      await pumpDeck(tester, count: 1);
      await flick(tester, const Offset(200, 0));
      await flick(tester, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(log, ['swipe 1 right']);
      expect(find.text('The end'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a refused Undo does not hold back the press after it',
        (tester) async {
      await pumpDeck(tester, count: 5);
      for (final label in ['Save', 'Undo', 'Undo', 'Skip']) {
        await tester.tap(find.bySemanticsLabel(label));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await tester.pumpAndSettle();
      expect(log, ['swipe 1 right', 'undo 1 right', 'swipe 1 left']);
      await tap(tester, 'Save');
      expect(log, hasLength(4));
      expect(log.last, 'swipe 2 right');
    });

    testWidgets('Undo after the deck ran out and refilled locks nothing',
        (tester) async {
      tester.view.physicalSize = const Size(360, 806);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey<_DeckHostState>();
      final seen = <String>[];
      await tester.pumpWidget(_DeckHost(key: key, log: seen, count: 1));
      await tester.pumpAndSettle();
      await tap(tester, 'Save');
      key.currentState!.addCards(3);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Undo'));
      await tester.pump(const Duration(milliseconds: 16));
      await flick(tester, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(seen, ['swipe 1 right', 'swipe 2 right']);
    });

    testWidgets('a swipe made while a card settles back counts',
        (tester) async {
      await pumpDeck(tester);
      await flick(tester, const Offset(70, 0));
      expect(log, isEmpty);
      await flick(tester, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(log, ['swipe 1 left']);
    });

    testWidgets('gems still ignore a quick swipe upwards', (tester) async {
      await pumpDeck(tester, allDirections: false);
      await flick(tester, const Offset(200, 0));
      await flick(tester, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(log, ['swipe 1 right']);
    });
  });

  group('titles taken out from their details page', () {
    Future<GlobalKey<_DeckHostState>> pumpHost(
        WidgetTester tester, int count) async {
      tester.view.physicalSize = const Size(360, 806);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey<_DeckHostState>();
      final log = <String>[];
      await tester.pumpWidget(_DeckHost(key: key, log: log, count: count));
      await tester.pumpAndSettle();
      return key;
    }

    testWidgets('removing the front card shows the next one', (tester) async {
      final host = await pumpHost(tester, 3);
      await tester.tap(find.bySemanticsLabel('Save'));
      await tester.pumpAndSettle();
      host.currentState!.removeMedia('movie_2');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('movie_3')), findsOneWidget);
      expect(find.byKey(const ValueKey('movie_2')), findsNothing);
    });

    testWidgets('removing a later card leaves the front card alone',
        (tester) async {
      final host = await pumpHost(tester, 3);
      host.currentState!.removeMedia('movie_3');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('movie_1')), findsOneWidget);
    });

    testWidgets('removing the last card shows the end', (tester) async {
      final host = await pumpHost(tester, 2);
      await tester.tap(find.bySemanticsLabel('Save'));
      await tester.pumpAndSettle();
      host.currentState!.removeMedia('movie_2');
      await tester.pumpAndSettle();
      expect(find.text('The end'), findsOneWidget);
    });

    testWidgets('Undo still restores the film that was swiped',
        (tester) async {
      final host = await pumpHost(tester, 3);
      await tester.tap(find.bySemanticsLabel('Save'));
      await tester.pumpAndSettle();
      host.currentState!.removeMedia('movie_2');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Undo'));
      await tester.pumpAndSettle();
      expect(host.currentState!.log.last, 'undo 1 right');
      expect(find.byKey(const ValueKey('movie_1')), findsOneWidget);
    });
  });

  test('history entries keep their media type', () {
    final show = mediaFromHistory({'id': 1, 'title': 'A', 'mediaType': 'tv'});
    final film =
        mediaFromHistory({'id': 1, 'title': 'A', 'mediaType': 'movie'});
    expect(show.mediaKey, 'tv_1');
    expect(film.mediaKey, 'movie_1');
  });

  testWidgets('cards added before the end follow on, and undo still works',
      (tester) async {
    log = [];
    final key = GlobalKey<_DeckHostState>();
    await tester.pumpWidget(_DeckHost(key: key, log: log, count: 2));
    await tester.pumpAndSettle();
    await tap(tester, 'Save');
    key.currentState!.add([_movie(3), _movie(4)]);
    await tester.pumpAndSettle();
    await tap(tester, 'Undo');
    await tap(tester, 'Skip');
    await tap(tester, 'Skip');
    await tap(tester, 'Skip');
    expect(log, [
      'swipe 1 right',
      'undo 1 right',
      'swipe 1 left',
      'swipe 2 left',
      'swipe 3 left',
    ]);
    expect(find.text('Movie 4'), findsWidgets);
  });

  testWidgets('cards added after the deck ran out bring it back',
      (tester) async {
    log = [];
    final key = GlobalKey<_DeckHostState>();
    await tester.pumpWidget(_DeckHost(key: key, log: log, count: 2));
    await tester.pumpAndSettle();
    await tap(tester, 'Skip');
    await tap(tester, 'Skip');
    expect(find.text('The end'), findsOneWidget);
    key.currentState!.add([_movie(3), _movie(4)]);
    await tester.pumpAndSettle();
    expect(find.text('The end'), findsNothing);
    await tap(tester, 'Save');
    await tap(tester, 'Save');
    expect(log.sublist(2), ['swipe 3 right', 'swipe 4 right']);
    expect(find.text('The end'), findsOneWidget);
  });

  testWidgets('a room reads Like for a right swipe, other decks Save',
      (tester) async {
    await pumpDeck(tester);
    expect(find.bySemanticsLabel('Save'), findsOneWidget);
    expect(find.text('SAVED'), findsNothing);
    var drag = await tester.startGesture(tester.getCenter(find.byType(CardSwiper)));
    await drag.moveBy(const Offset(40, 0));
    await drag.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(find.text('SAVED'), findsOneWidget);
    await drag.cancel();
    await tester.pumpAndSettle();

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        body: MediaDeck(
          header: const SizedBox(height: 48),
          items: [_movie(1), _movie(2)],
          likeWording: true,
          onSwipe: (_, __) {},
          onUndo: (_, __) {},
          end: const Text('The end'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Like'), findsOneWidget);
    expect(find.bySemanticsLabel('Save'), findsNothing);
    drag = await tester.startGesture(tester.getCenter(find.byType(CardSwiper)));
    await drag.moveBy(const Offset(40, 0));
    await drag.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(find.text('LIKED'), findsOneWidget);
    expect(find.text('SAVED'), findsNothing);
    await drag.cancel();
    await tester.pumpAndSettle();
  });
}
