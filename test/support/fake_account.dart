import 'package:pickd/core/services/supabase_db_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

User fakeUser(String id) => User(
      id: id,
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    );

/// The account's lists, kept in memory. Nothing reaches Supabase.
class FakeAccountDb implements SupabaseDbService {
  final List<Map<String, dynamic>> watchlist;
  int watchlistReads = 0;

  FakeAccountDb(this.watchlist);

  static Map<String, dynamic> row(int movieId, DateTime created) => {
        'media_type': 'movie',
        'media_id': movieId,
        'is_watched': false,
        'rating': null,
        'created_at': created.toUtc().toIso8601String(),
      };

  @override
  Future<List<Map<String, dynamic>>> getWatchlist(String userId) async {
    watchlistReads++;
    return watchlist;
  }

  @override
  Future<Set<String>> getSwipedMediaKeys(String userId) async => {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
