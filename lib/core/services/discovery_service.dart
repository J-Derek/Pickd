import 'package:flutter/foundation.dart';

import '../config/env.dart';
import '../config/mood_config.dart';
import '../models/media_item.dart';
import '../services/hive_service.dart';
import '../services/taste_profile.dart';
import '../services/tmdb_service.dart';

/// Controls which media types are included in the swipe deck.
enum MediaFilter {
  moviesOnly,
  tvOnly,
  both,
}

/// What one deck build needs, passed to the helpers.
class _Ctx {
  final TasteProfile taste;
  final Set<int> moodMovie; // film genre ids chosen by mood, empty when none
  final Set<String> seenKeys;
  final Set<String> excludeKeys;
  final bool gemsMode;
  final bool allowOld;
  final int page;
  final List<int> providerIds;
  final String watchRegion;
  final bool shortRuntimeOnly;

  bool get tonightFilterActive => providerIds.isNotEmpty || shortRuntimeOnly;

  const _Ctx({
    required this.taste,
    required this.moodMovie,
    required this.seenKeys,
    required this.excludeKeys,
    required this.gemsMode,
    required this.allowOld,
    required this.page,
    required this.providerIds,
    required this.watchRegion,
    required this.shortRuntimeOnly,
  });
}

/// The recommendation engine. Learns from swipe history and favourites, then
/// builds a swipe deck from TMDB candidates, a chosen mood, and hidden gem filters.
class DiscoveryService {
  static const _deckSize = 20;
  static const _fewSeeds = 3; // this few seeds are asked for page 2 as well
  static const _detailSeeds = 3; // seeds whose keywords and credits are read
  static const _sideHit = 0.5; // points for a shared theme or person
  static const _mixHit = 2.0; // points for a genre mix they like
  static const _fullPool = 15; // fewer candidates than this adds trending
  static const _gemGenres = [18, 878, 9648, 53];
  // TMDB has no Horror or Thriller genre for series, but it has the keywords
  // (horror; thriller and psychological thriller). A few series carry the
  // Romance genre all the same.
  static const _tvKeywords = {
    27: [315058],
    53: [316362, 12565],
  };
  static const _fewSeries = {10749};

  // Seed answers are the same on every page and every load, so they are kept
  // for this app run. Empty or failed answers are asked again.
  static final Map<String, Future<dynamic>> _cache = {};
  static final Map<String, String> _reasons = {};

  /// Short human-readable reason why [mediaKey] was picked in the latest deck.
  static String? reasonFor(String mediaKey) => _reasons[mediaKey];

  @visibleForTesting
  static void clearCache() {
    _cache.clear();
    _reasons.clear();
  }

  static Future<T> _memo<T>(
    String key,
    Future<T> Function() fetch,
    bool Function(T) keep,
  ) {
    final hit = _cache[key];
    if (hit != null) return hit as Future<T>;
    final future = fetch();
    _cache[key] = future;
    future.then((value) {
      if (!keep(value)) _cache.remove(key);
    });
    return future;
  }

  /// Builds a swipe deck. [excludeKeys] are the titles already shown or removed,
  /// so a later page brings new cards. [accountRows] are the signed-in account's
  /// lists, so taste follows the user to a new phone.
  ///
  /// [history], [providerIds], [watchRegion] and [shortRuntimeOnly] stand in for
  /// this phone's saved ones, which are used when they are left out. A Pick
  /// Together room passes its own, with an empty history.
  ///
  /// Rows of this phone from before [tasteSince], the last Reset, teach nothing.
  static Future<List<MediaItem>> buildDeck({
    required List<int> tasteSeedMovieIds,
    required List<int> tasteSeedTvIds,
    required List<String> moodIds,
    bool gemsMode = false,
    MediaFilter filter = MediaFilter.moviesOnly,
    int page = 1,
    required Set<String> seenKeys,
    Set<String> excludeKeys = const {},
    List<Map<String, dynamic>> accountRows = const [],
    List<Map<String, dynamic>>? history,
    List<int>? providerIds,
    String? watchRegion,
    bool? shortRuntimeOnly,
    DateTime? tasteSince,
  }) async {
    final profile = HiveService.getProfile();
    final swipes = history ?? HiveService.getSwipeHistoryList();
    final taught = [
      for (final r in swipes)
        if (tasteSince == null ||
            (DateTime.tryParse('${r['timestamp']}')?.isAfter(tasteSince) ??
                false))
          r,
    ];
    // This phone's own swipes win over the account's copy of the same title.
    final own = {for (final r in taught) '${r['mediaType']}_${r['id']}'};
    final rows = [
      ...taught,
      for (final r in accountRows)
        if (!own.contains('${r['mediaType']}_${r['id']}')) r,
    ];
    final seedTitles = <String, String>{
      // A favourite keeps its name even when its old swipe no longer teaches.
      for (final r in [...swipes, ...rows])
        if (r['title'] is String && (r['title'] as String).isNotEmpty)
          '${r['mediaType']}_${r['id']}': r['title'] as String,
    };
    final knownGenres = <String>{
      for (final r in rows)
        if (r['genreIds'] is List && (r['genreIds'] as List).isNotEmpty)
          '${r['mediaType']}_${r['id']}',
    };
    final wantMovies = filter != MediaFilter.tvOnly;
    final wantTv = filter != MediaFilter.moviesOnly;

    // On page 1, only look up details for favourites missing genres to keep cold start fast.
    final first = TasteProfile.from(
      history: rows,
      favouriteMovieIds: tasteSeedMovieIds,
      favouriteTvIds: tasteSeedTvIds,
    );
    final lookups = <(bool, int)>[
      if (wantMovies)
        for (final id in {
          if (page >= 2) ...first.seeds(isTv: false).take(_detailSeeds),
          for (final id in tasteSeedMovieIds.take(_detailSeeds))
            if (page >= 2 || !knownGenres.contains('movie_$id')) id,
        })
          (false, id),
      if (wantTv)
        for (final id in {
          if (page >= 2) ...first.seeds(isTv: true).take(_detailSeeds),
          for (final id in tasteSeedTvIds.take(_detailSeeds))
            if (page >= 2 || !knownGenres.contains('tv_$id')) id,
        })
          (true, id),
    ];
    final details = await Future.wait([
      for (final (isTv, id) in lookups) _details(id, isTv),
    ]);
    final detailsByKey = <String, SeedDetails>{};
    final genresByKey = <String, List<int>>{};
    for (var i = 0; i < lookups.length; i++) {
      final d = details[i];
      if (d == null) continue;
      final (isTv, id) = lookups[i];
      final key = '${isTv ? 'tv' : 'movie'}_$id';
      detailsByKey[key] = d;
      genresByKey[key] = d.genreIds;
    }
    final taste = TasteProfile.from(
      history: rows,
      favouriteMovieIds: tasteSeedMovieIds,
      favouriteTvIds: tasteSeedTvIds,
      genresByKey: genresByKey,
    );

    final ctx = _Ctx(
      taste: taste,
      moodMovie: _moodGenres(moodIds),
      seenKeys: seenKeys,
      // Favourites are films they already know, so they are never suggested.
      excludeKeys: {
        ...excludeKeys,
        for (final id in tasteSeedMovieIds) 'movie_$id',
        for (final id in tasteSeedTvIds) 'tv_$id',
      },
      gemsMode: gemsMode,
      allowOld: profile.allowOldMovies,
      page: page,
      providerIds: providerIds ?? HiveService.getStreamingProviderIds(),
      watchRegion: watchRegion ?? HiveService.getWatchRegion(),
      shortRuntimeOnly: shortRuntimeOnly ?? HiveService.getShortRuntimeOnly(),
    );

    // A build from another history is not Discover's, so its reasons stay.
    if (page == 1 && history == null) _reasons.clear();

    final pools = await Future.wait([
      wantMovies
          ? _pool(false, ctx, detailsByKey, seedTitles)
          : Future.value(<MediaItem>[]),
      wantTv
          ? _pool(true, ctx, detailsByKey, seedTitles)
          : Future.value(<MediaItem>[]),
    ]);
    final movieItems = pools[0];
    final tvItems = pools[1];

    // Interleave movies and TV: every 3rd card is a TV show in "both" mode.
    final merged = <MediaItem>[];
    if (filter == MediaFilter.both) {
      int mi = 0, ti = 0;
      while (merged.length < _deckSize) {
        final wantTvCard = (merged.length + 1) % 3 == 0;
        if (wantTvCard && ti < tvItems.length) {
          merged.add(tvItems[ti++]);
        } else if (mi < movieItems.length) {
          merged.add(movieItems[mi++]);
        } else if (ti < tvItems.length) {
          merged.add(tvItems[ti++]);
        } else {
          break; // both lists exhausted
        }
      }
    } else {
      merged.addAll(movieItems);
      merged.addAll(tvItems);
    }

    // De-duplicate by mediaKey and cap at deck size
    final seen = <String>{};
    final finalDeck = <MediaItem>[];
    for (final item in merged) {
      if (seen.add(item.mediaKey)) finalDeck.add(item);
      if (finalDeck.length >= _deckSize) break;
    }
    return finalDeck;
  }

  // ─── Candidates for one media type ───────────────────────────

  static Future<List<MediaItem>> _pool(
    bool isTv,
    _Ctx c,
    Map<String, SeedDetails> details,
    Map<String, String> seedTitles,
  ) async {
    final items = <String, MediaItem>{};
    final agreement = <String, double>{};
    final bestHit = <String, double>{};

    void add(MediaItem item, double hit, [String? reason]) {
      items.putIfAbsent(item.mediaKey, () => item);
      agreement[item.mediaKey] = (agreement[item.mediaKey] ?? 0) + hit;
      if (reason != null && hit >= (bestHit[item.mediaKey] ?? -1)) {
        bestHit[item.mediaKey] = hit;
        _reasons[item.mediaKey] = reason;
      }
    }

    final jobs = <Future<void>>[];
    final tonightFilterActive = c.tonightFilterActive;
    final allSeeds = c.taste.seeds(isTv: isTv, page: c.page);
    final seeds = c.page == 1 ? allSeeds.take(4).toList() : allSeeds;

    // Titles suggested by the liked seeds. Skipped when Watchable Tonight
    // filters are active so every card comes from filtered /discover queries.
    if (!tonightFilterActive) {
      for (final id in seeds) {
        final strength = c.taste.strengthOf(isTv: isTv, id: id);
        final title = seedTitles['${isTv ? 'tv' : 'movie'}_$id'];
        final reason =
            title != null ? 'Because you liked $title' : 'Matches your taste';
        final recPages = c.page > 1 && seeds.length <= _fewSeeds
            ? const [1, 2]
            : const [1];
        for (final page in recPages) {
          jobs.add(_recs(isTv, id, page).then((list) {
            for (final m in list) {
              add(m, strength, reason);
            }
          }));
        }
      }
    }

    // Genres: the mood's, or the top learned genres when there is no mood.
    // A series mood without a genre is asked by keyword, in a request of its
    // own, as TMDB cannot join the two with "or".
    final moodKeywords = [
      if (isTv)
        for (final g in c.moodMovie) ...?_tvKeywords[g],
    ];
    final genres = c.moodMovie.isNotEmpty
        ? _nativeGenres(
            c.moodMovie
                .where((g) => !isTv || !_tvKeywords.containsKey(g)),
            isTv)
        : _nativeGenres(c.taste.topGenres(3), isTv);
    // Shows the keyword brought fit the mood, whatever their genres say.
    final byKeyword = <String>{};
    if (genres.isNotEmpty) {
      jobs.add(_discover(isTv, c, genres: genres.toList()).then((list) {
        for (final m in list) {
          add(m, 0);
        }
      }));
    }

    if (moodKeywords.isNotEmpty) {
      jobs.add(_discover(isTv, c, keywords: moodKeywords).then((list) {
        for (final m in list) {
          byKeyword.add(m.mediaKey);
          add(m, 0);
        }
      }));
    }

    // The two genre mixes they like most, best known first.
    if (c.moodMovie.isEmpty) {
      final pairs = <(int, int, String)>{
        for (final (a, b) in c.taste.topPairs(2))
          (
            a,
            b,
            isTv ? '${toTvGenre(a)},${toTvGenre(b)}' : '$a,$b',
          ),
      };
      for (final (a, b, pair) in pairs) {
        final la = kGenreLabels[a];
        final lb = kGenreLabels[b];
        final reason = (la != null && lb != null) ? '$la · $lb' : 'Matches your taste';
        jobs.add(_discover(isTv, c, allGenres: pair).then((list) {
          for (final m in list) {
            add(m, _mixHit, reason);
          }
        }));
      }
    }

    // Keywords and director calls run from page 2 onwards so page 1 stays fast.
    if (c.page >= 2) {
      final strongest = [
        for (final id in seeds.take(_detailSeeds))
          if (details['${isTv ? 'tv' : 'movie'}_$id'] != null)
            details['${isTv ? 'tv' : 'movie'}_$id']!,
      ];
      if (strongest.isNotEmpty) {
        final counts = <int, int>{};
        for (final d in strongest) {
          for (final k in d.keywordIds.toSet()) {
            counts[k] = (counts[k] ?? 0) + 1;
          }
        }
        final keywords = (counts.entries.toList()
              ..sort((a, b) => a.value != b.value
                  ? b.value.compareTo(a.value)
                  : a.key.compareTo(b.key)))
            .where((e) => e.value > 1 || strongest.length == 1)
            .take(3)
            .map((e) => e.key)
            .toList();
        if (keywords.isNotEmpty) {
          jobs.add(_discover(isTv, c, keywords: keywords).then((list) {
            for (final m in list) {
              add(m, _sideHit, 'Similar vibe to your picks');
            }
          }));
        }
        if (!isTv) {
          final people = strongest.first.directorIds.take(1).toList();
          if (people.isNotEmpty) {
            jobs.add(_discover(isTv, c, people: people).then((list) {
              for (final m in list) {
                add(m, _sideHit, 'From a director you like');
              }
            }));
          }
        }
      }
    }

    await Future.wait(jobs);

    var kept = [for (final m in items.values) if (_passes(m, c, isTv, byKeyword)) m];
    if (c.gemsMode && !isTv && !tonightFilterActive && kept.length < 10) {
      final extra = await TmdbService.discoverMovies(
        genreIds: c.moodMovie.isNotEmpty ? genres.toList() : _gemGenres,
        maxPopularity: Env.hiddenGemMaxPopularity,
        minYear: _minYear(c),
        maxYear: _gemLastYear,
        page: c.page + 1,
      );
      for (final m in extra) {
        add(MediaItem.movie(m), 0);
      }
      kept = [for (final m in items.values) if (_passes(m, c, isTv, byKeyword)) m];
    }

    // Cold-start discover blend before trending when user has no seeds and no
    // genres. It also tops up Watchable Tonight, as it keeps to those filters.
    if (((seeds.isEmpty && genres.isEmpty && moodKeywords.isEmpty) ||
            tonightFilterActive) &&
        !c.gemsMode &&
        kept.length < _fullPool) {
      for (final m in await _discover(isTv, c)) {
        add(m, 0);
      }
      kept = [for (final m in items.values) if (_passes(m, c, isTv, byKeyword)) m];
    }

    // Trending only when little else is left. It knows nothing about services or
    // length, so Watchable Tonight goes without. Gems go without too: better a
    // short deck than a film outside the mood.
    if (!c.gemsMode && !tonightFilterActive && kept.length < _fullPool) {
      for (final m in await _trending(isTv, c.page)) {
        items.putIfAbsent(m.mediaKey, () => m);
      }
      kept = [for (final m in items.values) if (_passes(m, c, isTv, byKeyword)) m];
      // A strict mood must not leave the deck blank: trending ignores it last.
      // Not for series when a chosen mood is one they mostly lack.
      final lacking = isTv &&
          c.moodMovie.any(
              (g) => _tvKeywords.containsKey(g) || _fewSeries.contains(g));
      if (kept.isEmpty && !lacking) {
        kept = [
          for (final m in items.values)
            if (_passes(m, c, isTv, byKeyword, ignoreMood: true)) m,
        ];
      }
    }

    final picks = [
      for (final m in kept)
        Pick(
          key: m.mediaKey,
          year: m.year,
          rating: m.voteAverage,
          votes: m.voteCount,
          genres: m.isTv
              ? [for (final g in m.genreIds) toMovieGenre(g)]
              : m.genreIds,
          agreement: agreement[m.mediaKey] ?? 0,
        ),
    ];
    final byKey = {for (final m in kept) m.mediaKey: m};
    final ranked = [for (final key in c.taste.rank(picks)) byKey[key]!];
    // Turns, or popular comedies push the horror shows out of Comedy + Horror.
    final keyword = [
      for (final m in ranked)
        if (byKeyword.contains(m.mediaKey)) m,
    ];
    final others = [
      for (final m in ranked)
        if (!byKeyword.contains(m.mediaKey)) m,
    ];
    return [
      for (var i = 0; i < ranked.length; i++) ...[
        if (i < keyword.length) keyword[i],
        if (i < others.length) others[i],
      ],
    ];
  }

  /// Whether a candidate may be shown: a poster, not seen or shown, already
  /// released, the release year rules, the chosen mood, and the gem limits.
  static bool _passes(
    MediaItem m,
    _Ctx c,
    bool isTv,
    Set<String> byKeyword, {
    bool ignoreMood = false,
  }) {
    if (m.posterPath == null) return false;
    if (c.seenKeys.contains(m.mediaKey) || c.excludeKeys.contains(m.mediaKey)) {
      return false;
    }
    // No date counts as not out: TMDB has none for much that is only announced.
    final released = DateTime.tryParse(m.releaseDate ?? '');
    if (released == null || released.isAfter(DateTime.now())) return false;
    if (!c.allowOld && m.year <= 1990) return false;
    if (!ignoreMood &&
        c.moodMovie.isNotEmpty &&
        !byKeyword.contains(m.mediaKey)) {
      final mood = _nativeGenres(c.moodMovie, isTv);
      if (!m.genreIds.any(mood.contains)) return false;
    }
    if (c.gemsMode) {
      if (m.popularity >= Env.hiddenGemMaxPopularity) return false;
      if (m.year >= Env.hiddenGemMaxYear) return false;
      if ((m.voteCount ?? 0) > Env.hiddenGemMaxVotes) return false;
    }
    return true;
  }

  // The years [_passes] accepts, so no page is spent on films it refuses.
  static int? _minYear(_Ctx c) => c.allowOld ? null : 1991;
  static const _gemLastYear = Env.hiddenGemMaxYear - 1;

  // ─── Calls (cached where the answer is the same for every page) ──

  static Future<SeedDetails?> _details(int id, bool isTv) => _memo<SeedDetails?>(
        'seed_${isTv ? 'tv' : 'movie'}_$id',
        () => TmdbService.getSeedDetails(id, isTv: isTv),
        (d) => d != null,
      );

  static Future<List<MediaItem>> _recs(bool isTv, int id, int page) =>
      _memo<List<MediaItem>>(
        'rec_${isTv ? 'tv' : 'movie'}_${id}_$page',
        () async => isTv
            ? [
                for (final s in await TmdbService.getTvRecommendations(id, page: page))
                  MediaItem.tv(s),
              ]
            : [
                for (final m in await TmdbService.getRecommendations(id, page: page))
                  MediaItem.movie(m),
              ],
        (list) => list.isNotEmpty,
      );

  static Future<List<MediaItem>> _trending(bool isTv, int page) =>
      _memo<List<MediaItem>>(
        'trend_${isTv ? 'tv' : 'movie'}_$page',
        () async => isTv
            ? [for (final s in await TmdbService.getTrendingTv(page: page)) MediaItem.tv(s)]
            : [for (final m in await TmdbService.getTrending(page: page)) MediaItem.movie(m)],
        (list) => list.isNotEmpty,
      );

  /// Discover by genres, keywords or people, with the usual year and gem limits.
  static Future<List<MediaItem>> _discover(
    bool isTv,
    _Ctx c, {
    List<int> genres = const [],
    List<int> keywords = const [],
    List<int> people = const [],
    String? allGenres,
  }) async {
    final gems = c.gemsMode;
    final minYear = _minYear(c);
    final maxPopularity = gems ? Env.hiddenGemMaxPopularity : null;
    final maxYear = gems ? _gemLastYear : null;
    final providerIds = c.providerIds;
    final watchRegion = c.watchRegion;
    final maxRuntime = c.shortRuntimeOnly ? 95 : null;
    if (isTv) {
      final shows = await TmdbService.discoverTv(
        genreIds: genres,
        allGenres: allGenres,
        keywordIds: keywords,
        maxPopularity: maxPopularity,
        maxYear: maxYear,
        minYear: minYear,
        page: c.page,
        watchProviderIds: providerIds.isEmpty ? null : providerIds,
        watchRegion: watchRegion,
        maxRuntimeMinutes: maxRuntime,
      );
      return [for (final s in shows) MediaItem.tv(s)];
    }
    final movies = await TmdbService.discoverMovies(
      genreIds: genres,
      allGenres: allGenres,
      keywordIds: keywords,
      peopleIds: people,
      maxPopularity: maxPopularity,
      maxYear: maxYear,
      minYear: minYear,
      page: c.page,
      watchProviderIds: providerIds.isEmpty ? null : providerIds,
      watchRegion: watchRegion,
      maxRuntimeMinutes: maxRuntime,
    );
    return [for (final m in movies) MediaItem.movie(m)];
  }

  /// Builds a temporary 15-card micro-deck seeded from a single movie or TV show.
  /// Leaves out [excludeKeys], the titles already swiped, saved or watched.
  /// Throws when TMDB cannot be reached.
  static Future<List<MediaItem>> buildMicroDeck(
    MediaItem seed, {
    Set<String> excludeKeys = const {},
  }) async {
    final results = await Future.wait([
      seed.isTv
          ? TmdbService.getTvRecommendations(seed.id)
              .then((list) => [for (final s in list) MediaItem.tv(s)])
          : TmdbService.getRecommendations(seed.id)
              .then((list) => [for (final m in list) MediaItem.movie(m)]),
      seed.isTv
          ? TmdbService.getTvSimilar(seed.id)
              .then((list) => [for (final s in list) MediaItem.tv(s)])
          : TmdbService.getSimilar(seed.id)
              .then((list) => [for (final m in list) MediaItem.movie(m)]),
    ]);
    final found = [...results[0], ...results[1]];
    // Both lists come back empty on a failed call too, so ask before saying so.
    if (found.isEmpty &&
        await TmdbService.getSeedDetails(seed.id, isTv: seed.isTv) == null) {
      throw StateError('TMDB could not be reached');
    }
    final seen = <String>{seed.mediaKey, ...excludeKeys};
    final out = <MediaItem>[];
    for (final item in found) {
      if (item.posterPath == null) continue;
      if (seen.add(item.mediaKey)) out.add(item);
      if (out.length >= 15) break;
    }
    return out;
  }

  // ─── Genre helpers ───────────────────────────────────────────

  /// Film genre ids chosen by the mood ids. A mood id is either a genre id or a
  /// name from [kMoods].
  static Set<int> _moodGenres(List<String> moodIds) {
    final out = <int>{};
    for (final id in moodIds) {
      final parsed = int.tryParse(id);
      if (parsed != null) {
        out.add(parsed);
      } else {
        out.addAll(kMoods.where((m) => m.id == id).expand((m) => m.genreIds));
      }
    }
    return out;
  }

  /// Genre ids in the type's own space. Series also get the film ids' TV
  /// equivalents, as before.
  static Set<int> _nativeGenres(Iterable<int> movieGenres, bool isTv) => isTv
      ? {...movieGenres, ...movieGenres.map(toTvGenre)}
      : movieGenres.toSet();
}
