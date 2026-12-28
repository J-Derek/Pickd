import 'dart:math' as math;

/// Learns taste from swipes with plain points. Pure Dart: no network, no storage,
/// no model or embeddings. Every weight the engine uses lives in [TasteWeights].
class TasteWeights {
  TasteWeights._();

  // Signals. A title's strongest signal counts once.
  static const favourite = 3.0;
  static const favFadeHalf = 6.0; // at 6 swiped likes, favourites drop to half weight
  static const heart = 3.0;
  static const save = 2.0;
  static const watchedUnrated = 0.5;
  static const skip = -0.5;

  // Rated titles (the app stores ratings on a 1 to 10 scale, see supabase_schema.sql).
  static const highRating = 8;
  static const lowRating = 4;
  static const ratedHigh = 3.0;
  static const ratedMid = 0.5;
  static const ratedLow = -2.0;

  // Newer swipes count more: up to +50% for today, none after 90 days.
  static const recentBoost = 0.5;
  static const recentDays = 90.0;

  // Genre and era averages are damped by this many pseudo-examples, so a few
  // swipes cannot push a genre far. [scale] maps a score into about -1 to 1.
  static const damping = 2.0;
  static const scale = 3.0;

  // Seeds.
  static const maxSeeds = 7;
  static const steadySeeds = 3; // the strongest few, asked again on every page
  static const seedFrom = 1.0; // a watched title without a rating is no seed

  // Ranking shares.
  static const agreementShare = 2.0;
  static const halfAgreement = 3.0; // about one liked seed gives half the points
  static const genreShare = 1.5;
  static const strangerShare = 0.4; // agreement kept by a title outside the liked genres
  static const eraShare = 0.5;
  static const qualityShare = 0.8;
  static const quietRating = 6.5; // quality is 0 here, +1 at 10, -1 at 3
  static const quietVotes = 150; // a rating from few people is pulled towards 6.0
  static const fewVotesRating = 6.0;
  static const quietSpan = 3.5;
  static const hubVotes = 8000; // above this, apply gentle familiarity dampening
  static const hubMaxPenalty = 0.40;

  // Diversity.
  static const surpriseEvery = 5;
  static const surpriseRating = 7.2;
  static const surpriseMinGenre = -0.15;
  static const maxRun = 3;
  // A genre may fill about its share of the liked titles plus this, and never
  // less than [minRoom], so one new interest does not push out the others.
  static const extraRoom = 0.05;
  static const minRoom = 0.4;
}

/// TV and film use different genre ids. These map between them, so film taste
/// also helps series.
int toTvGenre(int movieGenre) {
  if (movieGenre == 28 || movieGenre == 12) return 10759; // Action/Adventure
  if (movieGenre == 878 || movieGenre == 14) return 10765; // Sci-Fi/Fantasy
  if (movieGenre == 10752) return 10768; // War & Politics
  return movieGenre;
}

int toMovieGenre(int tvGenre) {
  if (tvGenre == 10759) return 28;
  if (tvGenre == 10765) return 878;
  if (tvGenre == 10768) return 10752;
  return tvGenre;
}

/// The parts of a TMDB details answer the engine uses, from one
/// `append_to_response=keywords,credits` call.
class SeedDetails {
  final List<int> genreIds; // the type's own genre ids
  final List<int> keywordIds;
  final List<int> directorIds;
  final List<int> personIds; // director first, then the lead actor

  const SeedDetails({
    required this.genreIds,
    required this.keywordIds,
    this.directorIds = const [],
    required this.personIds,
  });

  factory SeedDetails.fromJson(Map<String, dynamic> json, {required bool isTv}) {
    List<int> ids(Object? list) => [
          for (final e in (list as List?) ?? const [])
            if (e is Map && e['id'] is int) e['id'] as int,
        ];

    final genres = ids(json['genres']);
    final keywordsJson = json['keywords'];
    final keywords = keywordsJson is Map
        ? ids(keywordsJson[isTv ? 'results' : 'keywords'])
        : <int>[];

    final credits = json['credits'] is Map ? json['credits'] as Map : const {};
    final director = isTv
        ? ids(json['created_by']).take(1).toList()
        : [
            for (final c in (credits['crew'] as List?) ?? const [])
              if (c is Map && c['job'] == 'Director' && c['id'] is int) c['id'] as int,
          ].take(1).toList();
    final lead = ids(credits['cast']).take(1).toList();

    return SeedDetails(
      genreIds: genres,
      keywordIds: keywords,
      directorIds: director,
      personIds: [...director, ...lead],
    );
  }
}

/// One liked or disliked title, with its signal already worked out.
class TasteRow {
  final String key; // 'movie_12' or 'tv_34'
  final bool isTv;
  final int id;
  final double weight; // the signal alone
  final double value; // weight after the recency boost
  final bool favourite;
  final List<int> genres; // film genre ids, see [toMovieGenre]
  final int year;

  const TasteRow({
    required this.key,
    required this.isTv,
    required this.id,
    required this.weight,
    required this.value,
    required this.favourite,
    required this.genres,
    required this.year,
  });
}

class TasteProfile {
  final Map<String, TasteRow> _rows;
  final Map<int, double> _genre; // film genre id -> score
  final Map<int, double> _era; // decade -> score

  final Map<(int, int), double> _pairs; // two film genres together -> points
  final Map<int, double> _share; // film genre id -> part of the liked titles with it

  TasteProfile._(this._rows, this._genre, this._era, this._pairs, this._share);

  /// Builds the taste from history rows (as stored by HiveService), the favourite
  /// ids, and optional genres for seeds whose details are known. Malformed rows
  /// are skipped, never thrown.
  factory TasteProfile.from({
    required List<Map<String, dynamic>> history,
    List<int> favouriteMovieIds = const [],
    List<int> favouriteTvIds = const [],
    Map<String, List<int>> genresByKey = const {},
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final rows = <String, TasteRow>{};

    void put(TasteRow r) {
      final old = rows[r.key];
      // A title they later disliked stops counting as a favourite.
      final better = old == null || (old.value > 0 && r.value > old.value);
      if (better) rows[r.key] = r;
    }

    for (final row in history) {
      final r = _parse(row, clock, genresByKey);
      if (r != null) put(r);
    }
    final swipedLikes =
        rows.values.where((r) => r.weight >= TasteWeights.seedFrom).length;
    final favValue = TasteWeights.favourite /
        (1 + swipedLikes / TasteWeights.favFadeHalf);
    for (final id in favouriteMovieIds) {
      final key = 'movie_$id';
      put(_favourite(key, false, id, genresByKey[key], favValue));
    }
    for (final id in favouriteTvIds) {
      final key = 'tv_$id';
      put(_favourite(key, true, id, genresByKey[key], favValue));
    }

    final genreSum = <int, double>{};
    final genreCount = <int, int>{};
    final eraSum = <int, double>{};
    final eraCount = <int, int>{};
    final pairSum = <(int, int), double>{};
    for (final r in rows.values) {
      final sorted = r.genres.toSet().toList()..sort();
      for (var i = 0; i < sorted.length; i++) {
        for (var j = i + 1; j < sorted.length; j++) {
          final pair = (sorted[i], sorted[j]);
          pairSum[pair] = (pairSum[pair] ?? 0) + r.value;
        }
      }
      for (final g in r.genres.toSet()) {
        genreSum[g] = (genreSum[g] ?? 0) + r.value;
        genreCount[g] = (genreCount[g] ?? 0) + 1;
      }
      if (r.year > 1900) {
        final decade = r.year ~/ 10 * 10;
        eraSum[decade] = (eraSum[decade] ?? 0) + r.value;
        eraCount[decade] = (eraCount[decade] ?? 0) + 1;
      }
    }
    final liked = [
      for (final r in rows.values)
        if (r.value > 0 && r.genres.isNotEmpty) r,
    ];
    final likedPoints = liked.fold(0.0, (a, r) => a + r.value);
    double damped(double sum, int count) =>
        (sum / (count + TasteWeights.damping) / TasteWeights.scale).clamp(-1.0, 1.0).toDouble();

    return TasteProfile._(
      rows,
      {for (final g in genreSum.keys) g: damped(genreSum[g]!, genreCount[g]!)},
      {for (final d in eraSum.keys) d: damped(eraSum[d]!, eraCount[d]!)},
      pairSum,
      {
        for (final g in genreSum.keys)
          g: liked.where((r) => r.genres.contains(g)).fold(0.0, (a, r) => a + r.value) /
              math.max(1.0, likedPoints),
      },
    );
  }

  static TasteRow _favourite(
    String key,
    bool isTv,
    int id,
    List<int>? genres,
    double favValue,
  ) =>
      TasteRow(
        key: key,
        isTv: isTv,
        id: id,
        weight: favValue,
        value: favValue,
        favourite: true,
        genres: [for (final g in genres ?? const <int>[]) isTv ? toMovieGenre(g) : g],
        year: 0,
      );

  static TasteRow? _parse(
    Map<String, dynamic> row,
    DateTime now,
    Map<String, List<int>> genresByKey,
  ) {
    try {
      final type = row['mediaType'];
      if (type != 'movie' && type != 'tv') return null;
      final id = row['id'];
      if (id is! int) return null;
      final rating = row['rating'] is num ? (row['rating'] as num).toDouble() : null;
      final weight = switch (row['action']) {
        'skip' => TasteWeights.skip,
        'save' => TasteWeights.save,
        'heart' => TasteWeights.heart,
        'watched' => rating == null
            ? TasteWeights.watchedUnrated
            : rating >= TasteWeights.highRating
                ? TasteWeights.ratedHigh
                : rating <= TasteWeights.lowRating
                    ? TasteWeights.ratedLow
                    : TasteWeights.ratedMid,
        _ => null,
      };
      if (weight == null) return null;

      final key = '${type}_$id';
      final isTv = type == 'tv';
      var genres = [
        for (final g in (row['genreIds'] as List?) ?? const []) if (g is int) g,
      ];
      if (genres.isEmpty) genres = genresByKey[key] ?? const [];
      final year = row['year'] is int ? row['year'] as int : 0;

      final stamp = DateTime.tryParse('${row['timestamp'] ?? ''}');
      final ageDays = stamp == null ? 0.0 : now.difference(stamp).inHours / 24;
      final recency = 1 +
          TasteWeights.recentBoost *
              math.max(0.0, 1 - ageDays / TasteWeights.recentDays);

      return TasteRow(
        key: key,
        isTv: isTv,
        id: id,
        weight: weight,
        value: weight * recency,
        favourite: false,
        genres: [for (final g in genres) isTv ? toMovieGenre(g) : g],
        year: year,
      );
    } catch (_) {
      return null;
    }
  }

  /// Genre score in about -1 to 1, in film genre ids.
  double genreScore(int movieGenre) => _genre[movieGenre] ?? 0.0;

  /// The genre mixes the user likes most, such as romance with comedy.
  List<(int, int)> topPairs(int count) {
    final liked = _pairs.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in liked.take(count)) e.key];
  }

  /// Decade score in about -1 to 1.
  double eraScore(int year) =>
      year > 1900 ? (_era[year ~/ 10 * 10] ?? 0.0) : 0.0;

  /// The best few film genres the user likes, strongest first.
  List<int> topGenres(int count) {
    final liked = _genre.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in liked.take(count)) e.key];
  }

  /// Liked titles of one type to ask suggestions for, at most
  /// [TasteWeights.maxSeeds]. Favourites and swiped likes take turns, so many
  /// favourites never hide what was saved since. Later pages keep the first few
  /// and move on through the rest.
  List<int> seeds({required bool isTv, int page = 1}) {
    final liked = [
      for (final r in _rows.values)
        if (r.isTv == isTv && r.value >= TasteWeights.seedFrom) r,
    ];
    final favourites = [for (final r in liked) if (r.favourite) r];
    final swiped = [for (final r in liked) if (!r.favourite) r]
      ..sort((a, b) => b.value.compareTo(a.value));
    final List<int> turns;
    if (swiped.length >= 4) {
      final all = [...swiped, ...favourites]
        ..sort((a, b) {
          final cmp = b.value.compareTo(a.value);
          if (cmp != 0) return cmp;
          return (a.favourite ? 1 : 0).compareTo(b.favourite ? 1 : 0);
        });
      turns = [for (final r in all) r.id];
    } else {
      turns = <int>[
        for (var i = 0; i < math.max(favourites.length, swiped.length); i++) ...[
          if (i < swiped.length) swiped[i].id,
          if (i < favourites.length) favourites[i].id,
        ],
      ];
    }
    if (turns.length <= TasteWeights.maxSeeds) return turns;
    final steady = turns.take(TasteWeights.steadySeeds).toList();
    final rest = turns.skip(TasteWeights.steadySeeds).toList();
    const step = TasteWeights.maxSeeds - TasteWeights.steadySeeds;
    return {
      ...steady,
      for (var i = 0; i < step; i++) rest[((page - 1) * step + i) % rest.length],
    }.toList();
  }

  /// How strongly a liked seed counts when it suggests a title.
  double strengthOf({required bool isTv, required int id}) =>
      _rows["${isTv ? 'tv' : 'movie'}_$id"]?.value ?? 0.0;

  /// Ranks candidates by how well they fit the taste, with a surprise every few
  /// cards and no long run of one genre. Returns candidate keys in deck order.
  List<String> rank(List<Pick> picks) {
    if (picks.isEmpty) return const [];

    final likesGenres = _genre.values.any((v) => v > 0);

    double rated(Pick p) {
      final n = p.votes;
      if (n == null) return p.rating;
      const quiet = TasteWeights.quietVotes;
      return (n * p.rating + quiet * TasteWeights.fewVotesRating) / (n + quiet);
    }

    double score(Pick p) {
      // Each further seed adds a little less than the one before.
      var agree = p.agreement / (p.agreement + TasteWeights.halfAgreement);
      // Films everyone rates get suggested for everything, so taste has to match.
      if (likesGenres && !p.genres.any((g) => genreScore(g) > 0)) {
        agree *= TasteWeights.strangerShare;
      }
      final genre = p.genres.isEmpty
          ? 0.0
          : p.genres.map(genreScore).reduce((a, b) => a + b) / p.genres.length;
      final quality = ((rated(p) - TasteWeights.quietRating) / TasteWeights.quietSpan)
          .clamp(-1.0, 1.0).toDouble();
      var hubPenalty = 0.0;
      if (p.votes != null && p.votes! > TasteWeights.hubVotes) {
        final excess = math.log(p.votes! / TasteWeights.hubVotes) / math.ln10;
        hubPenalty =
            (excess * 0.55).clamp(0.0, TasteWeights.hubMaxPenalty).toDouble();
      }
      return TasteWeights.agreementShare * agree +
          TasteWeights.genreShare * genre +
          TasteWeights.eraShare * eraScore(p.year) +
          TasteWeights.qualityShare * quality -
          hubPenalty;
    }

    final left = [for (final p in picks) (p, score(p))]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final topList = topGenres(3);
    final top = topList.toSet();
    final familyCore = topList.take(2).isNotEmpty &&
        topList.take(2).every((g) => g == 16 || g == 10751) &&
        genreScore(27) <= 0 &&
        genreScore(80) <= 0 &&
        genreScore(53) <= 0;
    final out = <String>[];
    final primaries = <int>[];

    int primary(Pick p) => p.genres.isEmpty ? -1 : p.genres.first;

    final used = <int, int>{};

    bool full(int g) {
      final room = math.max(
        TasteWeights.minRoom,
        (_share[g] ?? 0) + TasteWeights.extraRoom,
      );
      return ((used[g] ?? 0) + 1) / (out.length + 1) > room;
    }

    bool blocked(Pick p) {
      final n = primaries.length;
      if (likesGenres && n >= TasteWeights.surpriseEvery && p.genres.any(full)) return true;
      if (n < TasteWeights.maxRun - 1) return false;
      final g = primary(p);
      if (g == -1) return false;
      for (var k = 1; k < TasteWeights.maxRun; k++) {
        if (primaries[n - k] != g) return false;
      }
      return true;
    }

    while (left.isNotEmpty) {
      var index = -1;
      if ((out.length + 1) % TasteWeights.surpriseEvery == 0) {
        index = left.indexWhere((e) {
          final g = e.$1.genres;
          if (rated(e.$1) < TasteWeights.surpriseRating || g.isEmpty) {
            return false;
          }
          if (!g.any((id) => !top.contains(id))) return false;
          if (g.any((id) => genreScore(id) < TasteWeights.surpriseMinGenre)) {
            return false;
          }
          if (familyCore &&
              !g.any((id) =>
                  id == 16 || id == 10751 || id == 12 || id == 14 || id == 35)) {
            return false;
          }
          return true;
        });
      }
      if (index < 0) {
        index = left.indexWhere((e) => !blocked(e.$1));
        if (index < 0) index = 0;
      }
      final taken = left.removeAt(index).$1;
      out.add(taken.key);
      primaries.add(primary(taken));
      for (final g in taken.genres.toSet()) {
        used[g] = (used[g] ?? 0) + 1;
      }
    }
    return out;
  }
}

/// A candidate for the deck, as the ranker sees it.
class Pick {
  final String key;
  final int year;
  final double rating;
  final List<int> genres; // film genre ids
  final double agreement; // how strongly the liked seeds suggest it
  final int? votes; // people who rated it, null when unknown

  const Pick({
    required this.key,
    required this.year,
    required this.rating,
    required this.genres,
    required this.agreement,
    this.votes,
  });
}
