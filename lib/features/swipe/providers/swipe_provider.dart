import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/media_item.dart';
import '../../../core/services/discovery_service.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';
import '../../watchlist/providers/watchlist_provider.dart';
import '../../watchlist/providers/watched_vault_provider.dart';

enum SwipeAction { skip, save, heart, watched }

/// Manages the swipe deck — loading, state, and swipe gate.
class SwipeDeckState {
  final List<MediaItem> deck;
  final bool isLoading;
  final String? error;
  final int swipeCount;
  final MediaFilter filter;
  final bool gateShown;

  const SwipeDeckState({
    this.deck = const [],
    this.isLoading = false,
    this.error,
    this.swipeCount = 0,
    this.filter = MediaFilter.both,
    this.gateShown = false,
  });

  SwipeDeckState copyWith({
    List<MediaItem>? deck,
    bool? isLoading,
    String? error,
    int? swipeCount,
    MediaFilter? filter,
    bool? gateShown,
  }) {
    return SwipeDeckState(
      deck: deck ?? this.deck,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      swipeCount: swipeCount ?? this.swipeCount,
      filter: filter ?? this.filter,
      gateShown: gateShown ?? this.gateShown,
    );
  }

  bool get hasReachedSwipeGate => swipeCount >= 5 && !gateShown;
  bool get isDeckEmpty => swipeCount >= deck.length && !isLoading;
}

class SwipeDeckNotifier extends StateNotifier<SwipeDeckState> {
  final Ref ref;
  SwipeDeckNotifier(this.ref) : super(const SwipeDeckState(filter: MediaFilter.both));

  int _currentPage = 1;
  int _deckIndex = 0;
  bool _loadingMore = false;
  // Counts deck loads, so a late answer never replaces a newer deck.
  int _load = 0;

  Future<Set<String>> _seenKeys() async {
    final seen = HiveService.getSwipedKeys();
    final user = ref.read(currentUserProvider);
    if (user == null) return seen;
    try {
      return {
        ...seen,
        ...await ref.read(supabaseDbServiceProvider).getSwipedMediaKeys(user.id),
      };
    } catch (e) {
      debugPrint('Supabase seen-keys fetch failed, using local Hive: $e');
      return seen;
    }
  }

  Future<void> loadDeck({bool gemsMode = false, MediaFilter? filter}) async {
    final load = ++_load;
    final activeFilter = filter ?? state.filter;
    _currentPage = 1;
    _deckIndex = 0;
    _loadingMore = false;
    state = state.copyWith(isLoading: true, error: null, filter: activeFilter, deck: const []);
    try {
      final profile = HiveService.getProfile();
      final seenKeys = await _seenKeys();
      final deck = await DiscoveryService.buildDeck(
        tasteSeedMovieIds: profile.tasteSeedMovieIds,
        tasteSeedTvIds: profile.tasteSeedTvIds,
        moodIds: profile.selectedMoodIds,
        gemsMode: gemsMode,
        filter: activeFilter,
        seenKeys: seenKeys,
      );
      if (!mounted || load != _load) return;
      state = state.copyWith(deck: deck, isLoading: false);
    } catch (e) {
      if (!mounted || load != _load) return;
      state = state.copyWith(
        isLoading: false,
        error: 'Something went wrong. Tap to retry.',
      );
    }
  }

  Future<void> loadMore({bool gemsMode = false}) async {
    if (_loadingMore) return;
    _loadingMore = true;
    final load = _load;
    try {
      final profile = HiveService.getProfile();
      final seenKeys = await _seenKeys();
      // Moves on only when a page brings cards, so pages that failed without a
      // connection are asked for again.
      var page = _currentPage;
      do {
        page++;
        final newCards = await DiscoveryService.buildDeck(
          tasteSeedMovieIds: profile.tasteSeedMovieIds,
          tasteSeedTvIds: profile.tasteSeedTvIds,
          moodIds: profile.selectedMoodIds,
          gemsMode: gemsMode,
          filter: state.filter,
          page: page,
          seenKeys: seenKeys,
        );
        if (!mounted || load != _load) return;
        final shown = state.deck.map((e) => e.mediaKey).toSet();
        final fresh =
            newCards.where((m) => !shown.contains(m.mediaKey)).toList();
        if (fresh.isNotEmpty) {
          _currentPage = page;
          state = state.copyWith(deck: [...state.deck, ...fresh]);
          return;
        }
      } while (page < 10);
    } catch (e) {
      // Silently fail for background pagination
    } finally {
      if (load == _load) _loadingMore = false;
    }
  }

  /// Called when a card is swiped or a button is pressed.
  Future<void> onSwiped(MediaItem item, SwipeAction action) async {
    _deckIndex++;
    state = state.copyWith(swipeCount: state.swipeCount + 1);
    await record(item, action);

    // Reload if running low
    if (state.deck.length - _deckIndex < 5) {
      loadMore(gemsMode: HiveService.getProfile().gemsMode);
    }
  }

  /// Called when a swipe is undone on the deck.
  Future<void> onUndo(MediaItem item, SwipeAction previousAction) async {
    if (_deckIndex > 0) _deckIndex--;
    if (state.swipeCount > 0) {
      state = state.copyWith(swipeCount: state.swipeCount - 1);
    }
    await forget(item, previousAction);
  }

  /// Remembers a swipe, so the title does not come up again, and puts it in the
  /// matching list. The lists change before the account is told, so a quick
  /// Undo finds the title there.
  Future<void> record(MediaItem item, SwipeAction action) async {
    await HiveService.addToSwipeHistory(item, action.name);
    final profile = HiveService.getProfile();
    profile.totalSwipeCount += 1;
    await HiveService.saveProfile(profile);

    if (action == SwipeAction.save || action == SwipeAction.heart) {
      await ref.read(watchlistProvider.notifier).addMedia(item);
    } else if (action == SwipeAction.watched) {
      await ref.read(watchedVaultProvider.notifier).addMedia(item);
    }

    final user = ref.read(currentUserProvider);
    if (user == null) return;
    bool undone() => !HiveService.getSwipedKeys().contains(item.mediaKey);
    if (undone()) return;
    try {
      await ref
          .read(supabaseDbServiceProvider)
          .recordSwipe(user.id, item, action.name);
    } catch (e) {
      debugPrint('Supabase swipe error: $e');
      if (undone()) return;
      await HiveService.addToSwipeHistory(item, action.name, pendingSync: true);
    }
  }

  /// Takes a swipe back, out of the history and out of its list.
  Future<void> forget(MediaItem item, SwipeAction action) async {
    await HiveService.removeFromSwipeHistory(item);
    final profile = HiveService.getProfile();
    if (profile.totalSwipeCount > 0) {
      profile.totalSwipeCount -= 1;
      await HiveService.saveProfile(profile);
    }

    if (action == SwipeAction.save || action == SwipeAction.heart) {
      await ref.read(watchlistProvider.notifier).remove(item.mediaKey);
    } else if (action == SwipeAction.watched) {
      await ref.read(watchedVaultProvider.notifier).remove(item.mediaKey);
    }

    final user = ref.read(currentUserProvider);
    if (user == null) return;
    try {
      await ref
          .read(supabaseDbServiceProvider)
          .removeFromSwipeHistory(user.id, item.id, item.isTv ? 'tv' : 'movie');
    } catch (e) {
      debugPrint('Supabase undo error: $e');
    }
  }

  void resetSwipeGate() {
    state = state.copyWith(gateShown: true);
  }

  /// Switch the media filter and reload the deck.
  Future<void> setFilter(MediaFilter filter) => loadDeck(filter: filter);
}

final swipeDeckProvider =
    StateNotifierProvider<SwipeDeckNotifier, SwipeDeckState>(
  (ref) => SwipeDeckNotifier(ref),
);
