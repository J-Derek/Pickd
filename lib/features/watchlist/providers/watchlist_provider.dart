import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/movie_model.dart';
import '../../../core/models/tv_model.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';
import '../../../core/models/stored_media.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/tmdb_service.dart';

final isWatchlistLoadingProvider = StateProvider<bool>((ref) => true);

class WatchlistNotifier extends StateNotifier<List<MediaItem>> {
  final Ref ref;

  WatchlistNotifier(this.ref) : super([]) {
    _load();
  }

  Future<void> _load() async {
    Future.microtask(() {
      if (mounted) ref.read(isWatchlistLoadingProvider.notifier).state = true;
    });

    try {
      final user = ref.read(currentUserProvider);
      
      // If no user or anonymous user, fallback to local Hive storage
      if (user == null || user.isAnonymous) {
        state = [
          for (final row in HiveService.getSwipeHistoryList())
            if (row['action'] == 'save' || row['action'] == 'heart')
              mediaFromHistory(row),
        ];
        return;
      }

      final rows =
          await ref.read(supabaseDbServiceProvider).getWatchlist(user.id);
      if (!mounted) return;
      state = mediaFromAccount(
        rows.where((row) => row['is_watched'] != true),
        HiveService.getSwipeHistoryList(),
      );
      _fillMissing();
    } catch (e) {
      debugPrint('Supabase load error: $e');
      if (mounted) state = [];
    } finally {
      Future.microtask(() {
        if (mounted) ref.read(isWatchlistLoadingProvider.notifier).state = false;
      });
    }
  }

  /// Looks up the rating and year of titles saved on another phone.
  Future<void> _fillMissing() async {
    // shortcut: one request per title at each start, store them if lists get long
    for (final item in state.where((i) => i.year == 0).toList()) {
      final full = await TmdbService.getFull(item);
      if (!mounted) return;
      if (full == null) continue;
      state = [for (final i in state) i.mediaKey == item.mediaKey ? full : i];
    }
  }

  Future<void> addMedia(MediaItem item) async {
    // Optimistic state update
    if (!state.any((i) => i.mediaKey == item.mediaKey)) {
      state = [item, ...state]; // newest first, as it loads
    }
    
    try {
      final user = ref.read(currentUserProvider);
      if (user != null && !user.isAnonymous) {
        await ref.read(supabaseDbServiceProvider).addToWatchlist(user.id, item);
      } else if (!HiveService.getSwipeHistoryList().any((row) =>
          (row['action'] == 'save' || row['action'] == 'heart') &&
          '${row['mediaType']}_${row['id']}' == item.mediaKey)) {
        // Saved outside Discover. Rewriting a swipe would drop its sync flag.
        await HiveService.addToSwipeHistory(item, 'save');
      }
    } catch (e) {
      debugPrint('Supabase add error: $e');
    }
  }

  Future<void> add(MovieModel movie) => addMedia(MediaItem.movie(movie));
  Future<void> addTv(TvModel show) => addMedia(MediaItem.tv(show));

  Future<void> remove(String mediaKey) async {
    final itemIdx = state.indexWhere((i) => i.mediaKey == mediaKey);
    if (itemIdx == -1) return;
    final item = state[itemIdx];

    // Optimistic state update
    state = state.where((i) => i.mediaKey != mediaKey).toList();

    try {
      final user = ref.read(currentUserProvider);
      if (user == null || user.isAnonymous) {
        await HiveService.removeFromSwipeHistory(item);
      } else {
        await ref.read(supabaseDbServiceProvider).removeFromWatchlist(
          user.id,
          item.id,
          item.isTv ? 'tv' : 'movie',
        );
      }
    } catch (e) {
      debugPrint('Supabase remove error: $e');
    }
  }

  Future<void> clear() async {
    final oldState = state;
    // Optimistic state update
    state = [];

    try {
      final user = ref.read(currentUserProvider);
      if (user == null || user.isAnonymous) {
        for (final item in oldState) {
          await HiveService.removeFromSwipeHistory(item);
        }
      } else {
        final db = ref.read(supabaseDbServiceProvider);
        for (final item in oldState) {
          final mediaType = item.isTv ? 'tv' : 'movie';
          await db.removeFromWatchlist(user.id, item.id, mediaType);
        }
      }
    } catch (e) {
      debugPrint('Supabase clear error: $e');
      state = oldState; // revert on failure
    }
  }

  bool contains(String mediaKey) {
    return state.any((i) => i.mediaKey == mediaKey);
  }
}

final watchlistProvider =
    StateNotifierProvider<WatchlistNotifier, List<MediaItem>>(
  (ref) {
    ref.watch(currentUserProvider); // Rebuild when user changes
    return WatchlistNotifier(ref);
  },
);

final isInWatchlistProvider = Provider.family<bool, String>((ref, mediaKey) {
  final list = ref.watch(watchlistProvider);
  return list.any((m) => m.mediaKey == mediaKey);
});
