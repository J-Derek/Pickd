import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/env.dart';
import '../models/media_item.dart';
import '../models/movie_model.dart';
import '../models/tv_model.dart';
import '../models/tv_season_model.dart';
import 'taste_profile.dart';

/// A YouTube video (trailer, teaser, clip) returned by TMDB.
class MediaVideo {
  final String key;
  final String name;
  final String type;
  final bool official;

  const MediaVideo({
    required this.key,
    required this.name,
    required this.type,
    this.official = false,
  });

  String get thumbnailUrl => 'https://img.youtube.com/vi/$key/hqdefault.jpg';
}

typedef CreditPerson = ({int? id, String name});
typedef CastMember = ({int? id, String name, String character, String? photoUrl});

class MediaCredits {
  final String? director;
  final List<CreditPerson> directors;
  final List<CastMember> cast;

  const MediaCredits({
    this.director,
    this.directors = const [],
    this.cast = const [],
  });

  factory MediaCredits.fromJson(Map<String, dynamic> json) {
    final directors = [
      for (final c in json['crew'] as List? ?? const [])
        if (c['job'] == 'Director' && c['name'] is String)
          (id: (c['id'] as num?)?.toInt(), name: c['name'] as String),
    ];
    return MediaCredits(
      director: directors.isEmpty
          ? null
          : directors.map((d) => d.name).join(', '),
      directors: directors,
      cast: [
        for (final c in (json['cast'] as List? ?? const []).take(10))
          (
            id: (c['id'] as num?)?.toInt(),
            name: c['name'] as String? ?? '',
            character: c['character'] as String? ?? '',
            photoUrl: c['profile_path'] == null
                ? null
                : '${Env.tmdbImageBaseW185}${c['profile_path']}',
          ),
      ],
    );
  }
}

/// All TMDB API calls. Direct client-to-API, no backend.
class TmdbService {
  static Dio _dio = Dio(
    BaseOptions(
      baseUrl: Env.tmdbBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {
        'Authorization': 'Bearer ${Env.tmdbReadAccessToken}',
        'Content-Type': 'application/json',
      },
    ),
  )..interceptors.addAll([
      _CacheInterceptor(),
      // Debug builds only, and never the headers: they hold the access token.
      if (kDebugMode)
        LogInterceptor(requestHeader: false, responseBody: false),
    ]);

  @visibleForTesting
  static Dio get client => _dio;

  /// Returns true when TMDB responds to a live request; false when unreachable.
  static Future<bool> isReachable() async {
    try {
      await _dio.get(
        '/configuration',
        options: Options(
          extra: const {'noCache': true},
          validateStatus: (_) => true,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Search movies and TV series by title — used in taste profile onboarding.
  /// With [failOnError], a failed request throws; otherwise it reads as no results.
  static Future<List<MediaItem>> searchMulti(String query,
      {bool failOnError = false}) async {
    if (query.trim().isEmpty) return [];
    try {
      final response = await _dio.get(
        '/search/multi',
        queryParameters: {
          'query': query,
          'include_adult': false,
          'language': 'en-US',
          'page': 1,
        },
      );
      final results = response.data['results'] as List;
      final out = <MediaItem>[];
      for (final item in results) {
        if (item['poster_path'] == null) continue;
        if (item['media_type'] == 'movie') {
          out.add(MediaItem.movie(MovieModel.fromJson(item as Map<String, dynamic>)));
        } else if (item['media_type'] == 'tv') {
          out.add(MediaItem.tv(TvModel.fromJson(item as Map<String, dynamic>)));
        }
      }
      return out.take(8).toList();
    } catch (e) {
      if (failOnError) rethrow;
      return [];
    }
  }

  /// Get recommendations based on a seed movie ID.
  static Future<List<MovieModel>> getRecommendations(int movieId, {int page = 1}) async {
    try {
      final response = await _dio.get(
        '/movie/$movieId/recommendations',
        queryParameters: {'language': 'en-US', 'page': page},
      );
      final results = response.data['results'] as List;
      return results
          .where((m) => m['poster_path'] != null)
          .map((m) => MovieModel.fromJson(m as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Get similar movies to a seed.
  static Future<List<MovieModel>> getSimilar(int movieId, {int page = 1}) async {
    try {
      final response = await _dio.get(
        '/movie/$movieId/similar',
        queryParameters: {'language': 'en-US', 'page': page},
      );
      final results = response.data['results'] as List;
      return results
          .where((m) => m['poster_path'] != null)
          .map((m) => MovieModel.fromJson(m as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Replaces the HTTP client. Tests use it to answer without the network.
  @visibleForTesting
  static void useClient(Dio client) => _dio = client;

  /// Keywords and credits of a title in one call, for the taste engine.
  static Future<SeedDetails?> getSeedDetails(int id, {required bool isTv}) async {
    try {
      final response = await _dio.get(
        '/${isTv ? 'tv' : 'movie'}/$id',
        queryParameters: {
          'language': 'en-US',
          'append_to_response': 'keywords,credits',
        },
      );
      return SeedDetails.fromJson(
        response.data as Map<String, dynamic>,
        isTv: isTv,
      );
    } catch (e) {
      return null;
    }
  }

  /// Discover movies by genre IDs with optional filters.
  static Future<List<MovieModel>> discoverMovies({
    required List<int> genreIds,
    double? maxPopularity,
    int? maxYear,
    int? minYear,
    int page = 1,
    bool failOnError = false,
    List<int> keywordIds = const [],
    String? allGenres,
    List<int> peopleIds = const [],
    List<int>? watchProviderIds,
    String? watchRegion,
    int? maxRuntimeMinutes,
  }) async {
    try {
      final params = <String, dynamic>{
        'language': 'en-US',
        'sort_by': maxPopularity != null ? 'vote_average.desc' : 'popularity.desc',
        'vote_count.gte': maxPopularity != null ? 50 : 100,
        'include_adult': false,
        'page': page,
      };

      if (genreIds.isNotEmpty) {
        params['with_genres'] = genreIds.join('|');
      }
      if (allGenres != null) {
        // A comma asks for all of them together; the best known come first.
        params['with_genres'] = allGenres;
        if (maxPopularity == null) params['sort_by'] = 'vote_count.desc';
      }
      if (keywordIds.isNotEmpty) {
        params['with_keywords'] = keywordIds.join('|');
      }
      if (watchProviderIds != null && watchProviderIds.isNotEmpty) {
        params['with_watch_providers'] = watchProviderIds.join('|');
        params['watch_region'] = watchRegion ?? 'US';
      }
      if (maxRuntimeMinutes != null) {
        params['with_runtime.lte'] = maxRuntimeMinutes;
      }
      if (peopleIds.isNotEmpty) {
        params['with_people'] = peopleIds.join('|');
      }
      if (maxYear != null) {
        params['primary_release_date.lte'] = '$maxYear-12-31';
      }
      if (minYear != null) {
        params['primary_release_date.gte'] = '$minYear-01-01';
      }

      final response = await _dio.get(
        '/discover/movie',
        queryParameters: params,
      );
      final results = response.data['results'] as List;
      return results
          .where((m) => m['poster_path'] != null)
          .map((m) => MovieModel.fromJson(m as Map<String, dynamic>))
          .toList();
    } catch (e) {
      if (failOnError) rethrow;
      return [];
    }
  }

  /// Get massively popular movies for the visual onboarding grid.
  static Future<List<MovieModel>> getPopularMoviesForOnboarding(int page) async {
    try {
      final response = await _dio.get(
        '/discover/movie',
        queryParameters: {
          'language': 'en-US',
          'sort_by': 'popularity.desc',
          'vote_count.gte': 1000,
          'include_adult': false,
          'page': page,
        },
      );
      final results = response.data['results'] as List;
      return results
          .where((m) => m['poster_path'] != null)
          .map((m) => MovieModel.fromJson(m as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// The title's IMDb id, or null when it has none or the call fails.
  static Future<String?> getImdbId(int id, {required bool isTv}) async {
    try {
      final response =
          await _dio.get('/${isTv ? 'tv' : 'movie'}/$id/external_ids');
      final imdbId = response.data['imdb_id'] as String?;
      return imdbId == null || imdbId.isEmpty ? null : imdbId;
    } catch (_) {
      return null;
    }
  }

  /// Get the full movie detail.
  static Future<MovieModel?> getMovieDetails(int movieId) async {
    try {
      final response = await _dio.get(
        '/movie/$movieId',
        queryParameters: {'language': 'en-US'},
      );
      return MovieModel.fromJson(response.data as Map<String, dynamic>);
    } catch (e) {
      return null;
    }
  }

  /// Get the full TV detail.
  static Future<TvModel?> getTvDetails(int seriesId) async {
    try {
      final response = await _dio.get(
        '/tv/$seriesId',
        queryParameters: {'language': 'en-US'},
      );
      return TvModel.fromJson(response.data as Map<String, dynamic>);
    } catch (e) {
      return null;
    }
  }

  /// Fetch up to 5 YouTube videos for a movie or TV series, official trailers first.
  static Future<List<MediaVideo>> getVideos(int id,
      {required bool isTv}) async {
    try {
      final response = await _dio.get(
        '/${isTv ? 'tv' : 'movie'}/$id/videos',
        queryParameters: {'language': 'en-US'},
      );
      final results = response.data['results'] as List? ?? const [];
      final videos = results
          .where((v) =>
              v['site'] == 'YouTube' &&
              v['key'] is String &&
              (v['key'] as String).isNotEmpty)
          .map((v) => MediaVideo(
                key: v['key'] as String,
                name: (v['name'] as String?) ?? 'Video',
                type: (v['type'] as String?) ?? 'Clip',
                official: v['official'] == true,
              ))
          .toList();
      int rank(MediaVideo v) {
        if (v.type == 'Trailer' && v.official) return 0;
        if (v.type == 'Trailer') return 1;
        if (v.type == 'Teaser') return 2;
        if (v.type == 'Clip') return 3;
        return 4;
      }

      videos.sort((a, b) => rank(a).compareTo(rank(b)));
      return videos.take(5).toList();
    } catch (e) {
      return const [];
    }
  }

  /// Get YouTube trailer key for a movie.
  static Future<String?> getTrailerKey(int movieId) async {
    try {
      final response = await _dio.get(
        '/movie/$movieId/videos',
        queryParameters: {'language': 'en-US'},
      );
      final results = response.data['results'] as List;
      // Prefer official trailer, fallback to any YouTube video
      final trailer = results.firstWhere(
        (v) =>
            v['site'] == 'YouTube' &&
            v['type'] == 'Trailer' &&
            v['official'] == true,
        orElse: () => results.firstWhere(
          (v) => v['site'] == 'YouTube' && v['type'] == 'Trailer',
          orElse: () => results.firstWhere(
            (v) => v['site'] == 'YouTube',
            orElse: () => null,
          ),
        ),
      );
      return trailer?['key'] as String?;
    } catch (e) {
      return null;
    }
  }

  /// Trending movies — used as fallback deck filler.
  static Future<List<MovieModel>> getTrending({int page = 1}) async {
    try {
      final response = await _dio.get(
        '/trending/movie/week',
        queryParameters: {'language': 'en-US', 'page': page},
      );
      final results = response.data['results'] as List;
      return results
          .where((m) => m['poster_path'] != null)
          .map((m) => MovieModel.fromJson(m as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Trending mixed media (movies & TV series)
  static Future<List<MediaItem>> getTrendingMulti({int page = 1}) async {
    try {
      final response = await _dio.get(
        '/trending/all/week',
        queryParameters: {'language': 'en-US', 'page': page},
      );
      final results = response.data['results'] as List;
      final out = <MediaItem>[];
      for (final item in results) {
        if (item['poster_path'] == null) continue;
        if (item['media_type'] == 'movie') {
          out.add(MediaItem.movie(MovieModel.fromJson(item as Map<String, dynamic>)));
        } else if (item['media_type'] == 'tv') {
          out.add(MediaItem.tv(TvModel.fromJson(item as Map<String, dynamic>)));
        }
      }
      return out;
    } catch (e) {
      return [];
    }
  }

  // ─── TV Series Endpoints ──────────────────────────────────────

  /// Get recommendations based on a seed TV show ID.
  static Future<List<TvModel>> getTvRecommendations(int seriesId, {int page = 1}) async {
    try {
      final response = await _dio.get(
        '/tv/$seriesId/recommendations',
        queryParameters: {'language': 'en-US', 'page': page},
      );
      final results = response.data['results'] as List;
      return results
          .where((s) => s['poster_path'] != null)
          .map((s) => TvModel.fromJson(s as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Get similar TV shows to a seed.
  static Future<List<TvModel>> getTvSimilar(int seriesId, {int page = 1}) async {
    try {
      final response = await _dio.get(
        '/tv/$seriesId/similar',
        queryParameters: {'language': 'en-US', 'page': page},
      );
      final results = response.data['results'] as List;
      return results
          .where((s) => s['poster_path'] != null)
          .map((s) => TvModel.fromJson(s as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Get full details and episode list for a specific TV season.
  static Future<TvSeasonModel?> getTvSeasonDetails(
    int seriesId,
    int seasonNumber,
  ) async {
    try {
      final response = await _dio.get(
        '/tv/$seriesId/season/$seasonNumber',
        queryParameters: {'language': 'en-US'},
      );
      return TvSeasonModel.fromJson(response.data as Map<String, dynamic>);
    } catch (e) {
      return null;
    }
  }

  /// Discover TV series by genre IDs with optional filters.
  static Future<List<TvModel>> discoverTv({
    required List<int> genreIds,
    double? maxPopularity,
    int? maxYear,
    int? minYear,
    int page = 1,
    bool failOnError = false,
    List<int> keywordIds = const [],
    String? allGenres,
    List<int>? watchProviderIds,
    String? watchRegion,
    int? maxRuntimeMinutes,
  }) async {
    try {
      final params = <String, dynamic>{
        'language': 'en-US',
        'sort_by': maxPopularity != null ? 'vote_average.desc' : 'popularity.desc',
        'vote_count.gte': maxPopularity != null ? 30 : 50,
        'include_adult': false,
        'page': page,
      };

      if (genreIds.isNotEmpty) {
        params['with_genres'] = genreIds.join('|');
      }
      if (allGenres != null) {
        // A comma asks for all of them together; the best known come first.
        params['with_genres'] = allGenres;
        if (maxPopularity == null) params['sort_by'] = 'vote_count.desc';
      }
      if (keywordIds.isNotEmpty) {
        params['with_keywords'] = keywordIds.join('|');
      }
      if (watchProviderIds != null && watchProviderIds.isNotEmpty) {
        params['with_watch_providers'] = watchProviderIds.join('|');
        params['watch_region'] = watchRegion ?? 'US';
      }
      if (maxRuntimeMinutes != null) {
        params['with_runtime.lte'] = maxRuntimeMinutes;
      }
      if (maxYear != null) params['first_air_date.lte'] = '$maxYear-12-31';
      if (minYear != null) params['first_air_date.gte'] = '$minYear-01-01';

      final response = await _dio.get(
        '/discover/tv',
        queryParameters: params,
      );
      final results = response.data['results'] as List;
      return results
          .where((s) => s['poster_path'] != null)
          .map((s) => TvModel.fromJson(s as Map<String, dynamic>))
          .toList();
    } catch (e) {
      if (failOnError) rethrow;
      return [];
    }
  }

  /// Get YouTube trailer key for a TV series.
  static Future<String?> getTvTrailerKey(int seriesId) async {
    try {
      final response = await _dio.get(
        '/tv/$seriesId/videos',
        queryParameters: {'language': 'en-US'},
      );
      final results = response.data['results'] as List;
      final trailer = results.firstWhere(
        (v) =>
            v['site'] == 'YouTube' &&
            v['type'] == 'Trailer' &&
            v['official'] == true,
        orElse: () => results.firstWhere(
          (v) => v['site'] == 'YouTube' && v['type'] == 'Trailer',
          orElse: () => results.firstWhere(
            (v) => v['site'] == 'YouTube',
            orElse: () => null,
          ),
        ),
      );
      return trailer?['key'] as String?;
    } catch (e) {
      return null;
    }
  }

  /// Trending TV series — fallback filler for TV deck.
  static Future<List<TvModel>> getTrendingTv({int page = 1}) async {
    try {
      final response = await _dio.get(
        '/trending/tv/week',
        queryParameters: {'language': 'en-US', 'page': page},
      );
      final results = response.data['results'] as List;
      return results
          .where((s) => s['poster_path'] != null)
          .map((s) => TvModel.fromJson(s as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  // ─── Watch Providers (powered by JustWatch data via TMDB) ─────

  /// The full record of a title that is only partly known.
  static Future<MediaItem?> getFull(MediaItem item) async {
    if (item.isTv) {
      final show = await getTvDetails(item.id);
      return show == null ? null : MediaItem.tv(show);
    }
    final movie = await getMovieDetails(item.id);
    return movie == null ? null : MediaItem.movie(movie);
  }

  /// The director (movies only) and the ten main cast members.
  static Future<MediaCredits> getCredits(int id, {required bool isTv}) async {
    try {
      final response = await _dio.get(
        '/${isTv ? 'tv' : 'movie'}/$id/credits',
        queryParameters: {'language': 'en-US'},
      );
      return MediaCredits.fromJson(response.data as Map<String, dynamic>);
    } catch (e) {
      return const MediaCredits();
    }
  }

  /// The countries with streaming data as (code, name), in name order. Null when
  /// TMDB cannot be reached.
  static Future<List<(String, String)>?> getWatchRegions() async {
    try {
      final response = await _dio.get(
        '/watch/providers/regions',
        queryParameters: {'language': 'en-US'},
      );
      return [
        for (final r in response.data['results'] as List)
          (r['iso_3166_1'] as String, r['english_name'] as String),
      ]..sort((a, b) => a.$2.compareTo(b.$2));
    } catch (e) {
      return null;
    }
  }

  /// The streaming services of [region] as (id, name), in TMDB's display order.
  /// Null when TMDB cannot be reached, empty when it lists none.
  static Future<List<(int, String)>?> getRegionServices(String region) async {
    try {
      final response = await _dio.get(
        '/watch/providers/movie',
        queryParameters: {'language': 'en-US', 'watch_region': region},
      );
      int rank(dynamic p) =>
          ((p['display_priorities']?[region] ?? p['display_priority'] ?? 9999)
                  as num)
              .toInt();
      final found = [...response.data['results'] as List]
        ..sort((a, b) => rank(a).compareTo(rank(b)));
      return [
        for (final p in found)
          ((p['provider_id'] as num).toInt(), p['provider_name'] as String),
      ];
    } catch (e) {
      return null;
    }
  }

  /// Where a movie can be watched in [region]: service names under flatrate,
  /// rent and buy.
  static Future<Map<String, List<String>>> getMovieWatchProviders(
    int movieId, {
    required String region,
  }) async {
    return _parseWatchProviders(
      await _fetchWatchProviders('/movie/$movieId/watch/providers', region),
    );
  }

  /// Where a TV series can be watched in [region].
  static Future<Map<String, List<String>>> getTvWatchProviders(
    int seriesId, {
    required String region,
  }) async {
    return _parseWatchProviders(
      await _fetchWatchProviders('/tv/$seriesId/watch/providers', region),
    );
  }

  static Future<Map<String, dynamic>?> _fetchWatchProviders(
    String path,
    String region,
  ) async {
    try {
      final response = await _dio.get(path);
      final results = response.data['results'] as Map<String, dynamic>?;
      return results?[region] as Map<String, dynamic>?;
    } catch (e) {
      return null;
    }
  }

  static Map<String, List<String>> _parseWatchProviders(
    Map<String, dynamic>? regionData,
  ) {
    if (regionData == null) return {};
    final out = <String, List<String>>{};

    // flatrate = subscription (Netflix, Disney+, etc.)
    // rent / buy = transactional
    for (final type in ['flatrate', 'rent', 'buy']) {
      final providers = regionData[type] as List?;
      if (providers != null && providers.isNotEmpty) {
        out[type] = providers
            .map((p) => (p['provider_name'] as String?) ?? '')
            .where((name) => name.isNotEmpty)
            .toList();
      }
    }
    return out;
  }
}

class _CacheEntry {
  final dynamic data;
  final DateTime timestamp;
  _CacheEntry(this.data, this.timestamp);
}

class _CacheInterceptor extends Interceptor {
  final Map<String, _CacheEntry> _cache = {};
  static const _maxCacheSize = 200;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.method == 'GET' && options.extra['noCache'] != true) {
      final key = options.uri.toString();
      final entry = _cache[key];
      if (entry != null && DateTime.now().difference(entry.timestamp).inMinutes < 5) {
        return handler.resolve(
          Response(
            requestOptions: options,
            data: entry.data,
            statusCode: 200,
          ),
          true,
        );
      }
    }
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (response.requestOptions.method == 'GET' &&
        response.requestOptions.extra['noCache'] != true &&
        response.statusCode == 200) {
      final key = response.requestOptions.uri.toString();
      if (_cache.length >= _maxCacheSize) {
        final oldest = _cache.entries.reduce((a, b) =>
            a.value.timestamp.isBefore(b.value.timestamp) ? a : b);
        _cache.remove(oldest.key);
      }
      _cache[key] = _CacheEntry(response.data, DateTime.now());
    }
    handler.next(response);
  }
}
