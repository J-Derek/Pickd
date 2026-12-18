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

final isWatchedLoadingProvider = StateProvider<bool>((ref) => true);

class WatchedVaultNotifier extends StateNotifier<List<MediaItem>> {
  final Ref ref;

  WatchedVaultNotifier(this.ref) : super([]) {
    _load();
  }

  Future<void> _load() async {
    Future.microtask(() {
      if (mounted) ref.read(isWatchedLoadingProvider.notifier).state = true;
    });

    try {
      final user = ref.read(currentUserProvider);
      
      // If no user or anonymous user, fallback to local Hive storage
      if (user == null || user.isAnonymous) {
        state = [
          for (final row in HiveService.getSwipeHistoryList())
            if (row['action'] == 'watched')
              mediaFromHistory(row),
        ];
        return;
      }

      final rows =
          await ref.read(supabaseDbServiceProvider).getWatchlist(user.id);
      if (!mounted) return;
      state = mediaFromAccount(
        rows.where((row) => row['is_watched'] == true),
        HiveService.getSwipeHistoryList(),
      );
      _fillMissing();
    } catch (e) {
      debugPrint('Supabase watched load error: $e');
      if (mounted) state = [];
    } finally {
      Future.microtask(() {
        if (mounted) ref.read(isWatchedLoadingProvider.notifier).state = false;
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

  Future<void> addMedia(MediaItem item, {double? rating}) async {
    final isNew = !state.any((i) => i.mediaKey == item.mediaKey);
    if (isNew) state = [item, ...state]; // newest first, as it loads

    try {
      final user = ref.read(currentUserProvider);
      if (user == null || user.isAnonymous) {
        // Rewriting a swipe would drop its sync flag.
        if (rating != null ||
            !HiveService.getSwipeHistoryList().any((row) =>
                row['action'] == 'watched' &&
                '${row['mediaType']}_${row['id']}' == item.mediaKey)) {
          await HiveService.addToSwipeHistory(item, 'watched', rating: rating);
        }
        return;
      }
      await ref.read(supabaseDbServiceProvider).addToWatchlist(
            user.id,
            item,
            isWatched: true,
            rating: rating?.toInt(),
          );
    } catch (e) {
      debugPrint('Supabase watched add error: $e');
      if (mounted && isNew) {
        state = state.where((i) => i.mediaKey != item.mediaKey).toList();
      }
    }
  }

  Future<void> add(MovieModel movie, {double? rating}) =>
      addMedia(MediaItem.movie(movie), rating: rating);

  Future<void> addTv(TvModel show, {double? rating}) =>
      addMedia(MediaItem.tv(show), rating: rating);

  Future<void> remove(String mediaKey) async {
    final index = state.indexWhere((i) => i.mediaKey == mediaKey);
    if (index == -1) return;
    final item = state[index];
    state = state.where((i) => i.mediaKey != mediaKey).toList();

    try {
      await _delete(item);
    } catch (e) {
      debugPrint('Supabase watched remove error: $e');
      if (mounted && !state.any((i) => i.mediaKey == mediaKey)) {
        state = [...state]..insert(index.clamp(0, state.length), item);
      }
    }
  }

  Future<void> clear() async {
    final left = [...state];
    state = [];
    try {
      while (left.isNotEmpty) {
        await _delete(left.first);
        left.removeAt(0);
      }
    } catch (e) {
      debugPrint('Supabase watched clear error: $e');
      if (mounted) state = [...state, ...left];
    }
  }

  Future<void> _delete(MediaItem item) async {
    final user = ref.read(currentUserProvider);
    if (user == null || user.isAnonymous) {
      await HiveService.removeFromSwipeHistory(item);
    } else {
      await ref
          .read(supabaseDbServiceProvider)
          .removeFromWatchlist(user.id, item.id, item.isTv ? 'tv' : 'movie');
    }
  }

  Future<void> refresh() async {
    await _load();
  }
}

final watchedVaultProvider =
    StateNotifierProvider<WatchedVaultNotifier, List<MediaItem>>(
  (ref) {
    ref.watch(currentUserProvider); // Rebuild when user changes
    return WatchedVaultNotifier(ref);
  },
);
