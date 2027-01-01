import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';


import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';

final migrationServiceProvider = Provider<MigrationService>((ref) {
  return MigrationService(ref);
});

/// This phone's rows as the account stores them: `swipe_history` first, then
/// `watchlists`. Each keeps its own time, or rows from before a Reset would
/// count as new.
(List<Map<String, dynamic>>, List<Map<String, dynamic>>) transferRows(
    String userId, List<Map<String, dynamic>> history) {
  final swipeRows = <Map<String, dynamic>>[];
  final watchlistRows = <Map<String, dynamic>>[];
  for (final row in history) {
    // The database knows no 'heart'.
    final action = row['action'] == 'heart' ? 'save' : row['action'];
    final time = DateTime.tryParse('${row['timestamp']}') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    final shared = {
      'user_id': userId,
      'media_id': row['id'],
      'media_type': row['mediaType'],
      'title': row['title'] ?? 'Unknown',
      'poster_path': row['posterPath'],
      'created_at': time.toUtc().toIso8601String(),
    };
    swipeRows.add({...shared, 'action': action});
    if (action == 'save' || action == 'watched') {
      watchlistRows.add({
        ...shared,
        'is_watched': action == 'watched',
        if (row['rating'] != null) 'rating': row['rating'],
      });
    }
  }
  return (swipeRows, watchlistRows);
}

class MigrationService {
  final Ref ref;

  MigrationService(this.ref);

  Future<void> migrateGuestDataToSupabase() async {
    final user = ref.read(supabaseClientProvider).auth.currentUser;
    if (user == null) return;

    final db = ref.read(supabaseDbServiceProvider);
    final profile = HiveService.getProfile();

    try {
      debugPrint('Starting Guest -> Supabase Migration...');

      // 1. Sync Taste Seeds
      if (profile.tasteSeedMovieIds.isNotEmpty || profile.tasteSeedTvIds.isNotEmpty) {
        await db.syncTasteSeeds(
          user.id,
          profile.tasteSeedMovieIds,
          profile.tasteSeedTvIds,
        );
      }
      // Also update allowOldMovies
      await db.updateAllowOldMovies(user.id, profile.allowOldMovies);

      // 2. Batch Sync Swipe History & Watchlists
      final (swipeRows, watchlistRows) =
          transferRows(user.id, HiveService.getSwipeHistoryList());

      await db.batchUpsertSwipeHistory(swipeRows);
      await db.batchUpsertWatchlists(watchlistRows);

      debugPrint('Migration Complete!');
      
    } catch (e) {
      debugPrint('Migration Error: $e');
    }
  }

  Future<void> flushPendingSync() async {
    final user = ref.read(supabaseClientProvider).auth.currentUser;
    if (user == null) return;

    final db = ref.read(supabaseDbServiceProvider);
    final pending = HiveService.getPendingSyncSwipes();
    if (pending.isEmpty) return;

    debugPrint('Flushing ${pending.length} pending swipes to Supabase...');

    final (swipeRows, watchlistRows) = transferRows(user.id, pending);

    try {
      await db.batchUpsertSwipeHistory(swipeRows);
      await db.batchUpsertWatchlists(watchlistRows);

      for (final row in pending) {
        final key = row['_key'];
        if (key != null) {
          await HiveService.markSynced(key);
        }
      }
      debugPrint('Flush Complete!');
    } catch (e) {
      debugPrint('Flush Error: $e');
    }
  }
}
