import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/env.dart';
import 'tmdb_service.dart';

/// One score from another site, ready to show, such as ('IMDb', '8.7/10').
typedef OutsideRating = ({String source, String score});

/// IMDb, Rotten Tomatoes and Metacritic scores from the Open Movie Database.
class OmdbService {
  static Dio _dio = Dio(BaseOptions(
    baseUrl: 'https://www.omdbapi.com',
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
  ));

  // shortcut: kept until the app closes, store them if the daily limit is reached
  static final _cache = <String, List<OutsideRating>>{};

  static String _key = Env.omdbApiKey;

  /// Tests use it to answer without the network, and to stand in for a key.
  @visibleForTesting
  static void useClient(Dio client, {String apiKey = Env.omdbApiKey}) {
    _dio = client;
    _key = apiKey;
    _cache.clear();
  }

  static const _names = {
    'Internet Movie Database': 'IMDb',
    'Rotten Tomatoes': 'Rotten Tomatoes',
    'Metacritic': 'Metacritic',
  };

  /// Empty when there is no key, no match or no connection, so the page simply
  /// leaves the scores out.
  static Future<List<OutsideRating>> ratings(
    int tmdbId, {
    required bool isTv,
    String? apiKey,
  }) async {
    apiKey ??= _key;
    if (apiKey.isEmpty) return const [];
    final cacheKey = '${isTv ? 'tv' : 'movie'}_$tmdbId';
    final hit = _cache[cacheKey];
    if (hit != null) return hit;
    final imdbId = await TmdbService.getImdbId(tmdbId, isTv: isTv);
    if (imdbId == null) return const [];
    try {
      final response = await _dio.get(
        '/',
        queryParameters: {'i': imdbId, 'apikey': apiKey},
      );
      final data = response.data as Map<String, dynamic>;
      if (data['Response'] != 'True') return const [];
      return _cache[cacheKey] = [
        for (final r in data['Ratings'] as List? ?? const [])
          if (_names[r['Source']] case final source?)
            (source: source, score: '${r['Value']}'),
      ];
    } catch (_) {
      // The error holds the address with the key in it, so it is not logged.
      return const [];
    }
  }
}
