import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/media_item.dart';

void main() {
  group('SwipeDeckState Core Logic', () {
    final mockDeck = <MediaItem>[
      MediaItem.movie(MovieModel(
        id: 1,
        title: 'Movie 1',
        overview: 'Overview 1',
        voteAverage: 0.0,
        popularity: 0.0,
        genreIds: [28, 12],
        releaseDate: '2023-01-01',
      )),
      MediaItem.movie(MovieModel(
        id: 2,
        title: 'Movie 2',
        overview: 'Overview 2',
        voteAverage: 0.0,
        popularity: 0.0,
        genreIds: [35],
        releaseDate: '2023-02-01',
      )),
    ];

    test('isDeckEmpty returns true ONLY when swipeCount >= deck length', () {
      var state = SwipeDeckState(deck: mockDeck, swipeCount: 0);
      expect(state.isDeckEmpty, false);

      state = state.copyWith(swipeCount: 1);
      expect(state.isDeckEmpty, false);

      // Reached the end
      state = state.copyWith(swipeCount: 2);
      expect(state.isDeckEmpty, true);

      // Past the end
      state = state.copyWith(swipeCount: 5);
      expect(state.isDeckEmpty, true);
    });

    test('isDeckEmpty returns false if isLoading is true', () {
      var state = SwipeDeckState(
        deck: mockDeck,
        swipeCount: 2, // Would normally be empty
        isLoading: true, // But we are currently loading more
      );
      expect(state.isDeckEmpty, false);
    });

    test('hasReachedSwipeGate triggers at 5+ swipes until gateShown is true', () {
      var state = const SwipeDeckState(swipeCount: 4);
      expect(state.hasReachedSwipeGate, false);

      state = state.copyWith(swipeCount: 5);
      expect(state.hasReachedSwipeGate, true);

      state = state.copyWith(swipeCount: 6);
      expect(state.hasReachedSwipeGate, true);

      state = state.copyWith(gateShown: true);
      expect(state.hasReachedSwipeGate, false);
    });

    test('removing a card keeps the swiped ones, so Undo can find them', () {
      final deck = [for (var i = 1; i <= 3; i++) _movie(i)];
      // Nothing swiped yet: the front card goes.
      expect(deckWithoutAhead(deck, 0, 'movie_1').map((m) => m.id), [2, 3]);
      // Card 1 was swiped; removing card 1 leaves it in place.
      expect(deckWithoutAhead(deck, 1, 'movie_1').map((m) => m.id), [1, 2, 3]);
      expect(deckWithoutAhead(deck, 1, 'movie_3').map((m) => m.id), [1, 2]);
    });

    test('a new account clears the old deck and the swipe count', () async {
      final container = ProviderContainer(overrides: [
        swipeDeckProvider.overrideWith(
            (ref) => _SeededDeck(ref, mockDeck, swipeCount: 3)),
      ]);
      addTearDown(container.dispose);
      final notifier = container.read(swipeDeckProvider.notifier);
      expect(container.read(swipeDeckProvider).deck, hasLength(2));
      expect(container.read(swipeDeckProvider).swipeCount, 3);

      notifier.resetForAccount();
      final state = container.read(swipeDeckProvider);
      expect(state.deck, isEmpty);
      expect(state.swipeCount, 0);
    });

    test('removeMedia takes the front title out without counting a swipe', () {
      // Six cards, so the deck is not short and no page is fetched.
      final deck = [for (var i = 1; i <= 6; i++) _movie(i)];
      final container = ProviderContainer(overrides: [
        swipeDeckProvider.overrideWith((ref) => _SeededDeck(ref, deck)),
      ]);
      addTearDown(container.dispose);
      container.read(swipeDeckProvider.notifier).removeMedia('movie_1');
      final state = container.read(swipeDeckProvider);
      expect(state.deck.map((m) => m.id), [2, 3, 4, 5, 6]);
      expect(state.swipeCount, 0);
    });
  });
}

MediaItem _movie(int id) => MediaItem.movie(MovieModel(
      id: id,
      title: 'Movie $id',
      overview: '',
      voteAverage: 0,
      popularity: 0,
      genreIds: const [18],
      releaseDate: '2023-01-01',
    ));

/// A notifier that starts with [deck] in place, so no network or storage is used.
class _SeededDeck extends SwipeDeckNotifier {
  _SeededDeck(super.ref, List<MediaItem> deck, {int swipeCount = 0}) {
    state = state.copyWith(deck: deck, swipeCount: swipeCount);
  }
}
