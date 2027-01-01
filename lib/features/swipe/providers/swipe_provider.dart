import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/media_item.dart';
import '../../../core/services/discovery_service.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';
import '../../../core/services/tmdb_service.dart';
import '../../watchlist/providers/watchlist_provider.dart';
import '../../watchlist/providers/watched_vault_provider.dart';

enum SwipeAction { skip, save, heart, watched }

/// The deck without [mediaKey] among the cards from [from] on. Swiped cards
/// stay, so Undo still finds the film that was swiped.
List<MediaItem> deckWithoutAhead(List<MediaItem> deck, int from, String mediaKey) => [
      ...deck.take(from),
      ...deck.skip(from).where((m) => m.mediaKey != mediaKey),
    ];

/// Manages the swipe deck — loading, state, and swipe gate.
class SwipeDeckState {
  final List<MediaItem> deck;
  final bool isLoading;
  final String? error;
  final int swipeCount;
  final MediaFilter filter;
  /// Hidden gems mode. It lasts for this app run only.
  final bool gems;
  final bool gateShown;

  const SwipeDeckState({
    this.deck = const [],
    this.isLoading = false,
    this.error,
    this.swipeCount = 0,
    this.filter = MediaFilter.both,
    this.gems = false,
    this.gateShown = false,
  });

  SwipeDeckState copyWith({
    List<MediaItem>? deck,
    bool? isLoading,
    String? error,
    int? swipeCount,
    MediaFilter? filter,
    bool? gems,
    bool? gateShown,
  }) {
    return SwipeDeckState(
      deck: deck ?? this.deck,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      swipeCount: swipeCount ?? this.swipeCount,
      filter: filter ?? this.filter,
      gems: gems ?? this.gems,
      gateShown: gateShown ?? this.gateShown,
    );
  }

  bool get hasReachedSwipeGate => swipeCount >= 5 && !gateShown;
  bool get isDeckEmpty => swipeCount >= deck.length && !isLoading;
}

class SwipeDeckNotifier extends StateNotifier<SwipeDeckState> {
  final Ref ref;
  SwipeDeckNotifier(this.ref) : super(const SwipeDeckState(filter: MediaFilter.both));

  static const _loadError = 'Something went wrong. Tap to retry.';

  int _currentPage = 1;
  int _deckIndex = 0;

  /// Cards already swiped in the current deck.
  int get deckIndex => _deckIndex;
  bool _loadingMore = false;
  // Counts deck loads, so a late answer never replaces a newer deck.
  int _load = 0;
  // Titles taken out of the deck from their details page, kept out of later pages.
  final Set<String> _removed = {};
  // The signed-in account's lists, so taste follows the user to a new phone.
  List<Map<String, dynamic>> _accountRows = const [];

  // Every title in the account's lists, hidden from Discover even when Reset
  // has stopped it teaching.
  Set<String> _accountKeys = const {};

  /// After Reset recommendations only what is saved from now on shapes the
  /// picks, also after a restart.
  Future<void> forgetAccountTaste() async {
    final user = ref.read(currentUserProvider);
    await HiveService.setTasteResetAt(
        user == null || user.isAnonymous ? null : user.id, DateTime.now());
  }

  DateTime? get _resetAt =>
      HiveService.getTasteResetAt(ref.read(currentUserProvider)?.id);

  /// The account's lists as taste rows, for Discover. Rows from
  /// before the last Reset are left out.
  Future<List<Map<String, dynamic>>> accountLikes() async {
    _accountKeys = const {};
    final user = ref.read(currentUserProvider);
    if (user == null) return const [];
    final resetAt = _resetAt;
    try {
      final rows = await ref.read(supabaseDbServiceProvider).getWatchlist(user.id);
      _accountKeys = {for (final r in rows) '${r['media_type']}_${r['media_id']}'};
      return [
        for (final r in rows)
          if (resetAt == null ||
              (DateTime.tryParse('${r['created_at']}')?.isAfter(resetAt) ?? false))
            {
              'mediaType': r['media_type'],
              'id': r['media_id'],
              'action': r['is_watched'] == true ? 'watched' : 'save',
              'rating': r['rating'],
              'timestamp': r['created_at'],
            },
      ];
    } catch (e) {
      debugPrint('Supabase taste fetch failed, using local Hive: $e');
      return const [];
    }
  }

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

  /// Loads a new deck. A choice left out stays as it is.
  Future<void> loadDeck({bool? gems, MediaFilter? filter}) async {
    final load = ++_load;
    final activeFilter = filter ?? state.filter;
    final gemsOn = gems ?? state.gems;
    _currentPage = 1;
    _deckIndex = 0;
    _loadingMore = false;
    _removed.clear();
    state = state.copyWith(
        isLoading: true,
        error: null,
        filter: activeFilter,
        gems: gemsOn,
        deck: const []);
    String? cacheKey;
    try {
      final profile = HiveService.getProfile();
      cacheKey = HiveService.deckCacheKey(
        filter: activeFilter.name,
        moodIds: profile.selectedMoodIds,
        providerIds: HiveService.getStreamingProviderIds(),
        watchRegion: HiveService.getWatchRegion(),
        shortRuntimeOnly: HiveService.getShortRuntimeOnly(),
        allowOldMovies: profile.allowOldMovies,
      );
      final likes = accountLikes();
      final swiped = await _seenKeys();
      _accountRows = await likes;
      // `seenKeys` is used again below, should the deck fail to load.
      final seenKeys = {...swiped, ..._accountKeys};
      final deck = await DiscoveryService.buildDeck(
        tasteSeedMovieIds: profile.tasteSeedMovieIds,
        tasteSeedTvIds: profile.tasteSeedTvIds,
        moodIds: profile.selectedMoodIds,
        gemsMode: gemsOn,
        filter: activeFilter,
        seenKeys: seenKeys,
        accountRows: _accountRows,
        tasteSince: _resetAt,
      );
      if (!mounted || load != _load) return;
      if (!gemsOn && deck.isNotEmpty) {
        HiveService.saveCachedDeck(deck, cacheKey: cacheKey);
      }
      if (deck.isEmpty) {
        // The film calls answer nothing when offline, so ask which it is.
        final reachable = await TmdbService.isReachable();
        if (!mounted || load != _load) return;
        if (!reachable) {
          final cached = gemsOn
              ? const <MediaItem>[]
              : HiveService.getCachedDeck(cacheKey: cacheKey)
                  .where((m) => !seenKeys.contains(m.mediaKey))
                  .toList();
          state = state.copyWith(
            deck: cached,
            isLoading: false,
            error: cached.isEmpty ? _loadError : null,
          );
          return;
        }
      }
      state = state.copyWith(deck: deck, isLoading: false);
    } catch (e) {
      if (!mounted || load != _load) return;
      if (!gemsOn && cacheKey != null) {
        try {
          final seen = HiveService.getSwipedKeys();
          final cached = HiveService.getCachedDeck(cacheKey: cacheKey)
              .where((m) => !seen.contains(m.mediaKey))
              .toList();
          if (cached.isNotEmpty) {
            state = state.copyWith(deck: cached, isLoading: false);
            return;
          }
        } catch (_) {}
      }
      state = state.copyWith(
        isLoading: false,
        error: _loadError,
      );
    }
  }

  Future<void> loadMore() async {
    if (_loadingMore) return;
    _loadingMore = true;
    final load = _load;
    try {
      final profile = HiveService.getProfile();
      final seenKeys = {...await _seenKeys(), ..._accountKeys};
      // Moves on only when a page brings cards, so pages that failed without a
      // connection are asked for again.
      var page = _currentPage;
      do {
        page++;
        // Shown and removed titles are left out, so the next page brings new cards.
        final shown = state.deck.map((e) => e.mediaKey).toSet();
        final newCards = await DiscoveryService.buildDeck(
          tasteSeedMovieIds: profile.tasteSeedMovieIds,
          tasteSeedTvIds: profile.tasteSeedTvIds,
          moodIds: profile.selectedMoodIds,
          gemsMode: state.gems,
          filter: state.filter,
          page: page,
          seenKeys: seenKeys,
          excludeKeys: {...shown, ..._removed},
          accountRows: _accountRows,
          tasteSince: _resetAt,
        );
        if (!mounted || load != _load) return;
        final fresh = newCards
            .where((m) => !shown.contains(m.mediaKey) && !_removed.contains(m.mediaKey))
            .toList();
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
      loadMore();
    }
  }

  /// Takes a title out of the cards still to come, after Seen it or Save on its
  /// details page. Cards already swiped stay, so Undo still works.
  void removeMedia(String mediaKey) {
    final deck = deckWithoutAhead(state.deck, _deckIndex, mediaKey);
    if (deck.length == state.deck.length) return;
    _removed.add(mediaKey);
    state = state.copyWith(deck: deck);
    if (state.deck.length - _deckIndex < 5) {
      loadMore();
    }
  }

  /// Starts again for a new account: the old deck is dropped and a new one loads.
  Future<void> resetForAccount() {
    state = state.copyWith(swipeCount: 0, gateShown: false);
    // Signing out clears the moods, so gems could not be switched off again.
    return loadDeck(gems: false, filter: MediaFilter.both);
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
    bool undone() => !HiveService.getSwipedKeys().contains(item.mediaKey);
    if (user != null && !undone()) {
      try {
        await ref
            .read(supabaseDbServiceProvider)
            .recordSwipe(user.id, item, action.name);
      } catch (e) {
        debugPrint('Supabase swipe error: $e');
        if (!undone()) {
          await HiveService.addToSwipeHistory(item, action.name, pendingSync: true);
        }
      }
    }
    // Tabs stay alive, so listeners such as Profile must hear the new count.
    state = state.copyWith();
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
    if (user != null) {
      try {
        await ref
            .read(supabaseDbServiceProvider)
            .removeFromSwipeHistory(user.id, item.id, item.isTv ? 'tv' : 'movie');
      } catch (e) {
        debugPrint('Supabase undo error: $e');
      }
    }
    state = state.copyWith();
  }

  void resetSwipeGate() {
    state = state.copyWith(gateShown: true);
  }
}

final swipeDeckProvider =
    StateNotifierProvider<SwipeDeckNotifier, SwipeDeckState>(
  (ref) => SwipeDeckNotifier(ref),
);
