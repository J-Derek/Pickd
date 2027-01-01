import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// A made-up film catalog, so tests can run the deck builder without TMDB.
class FakeFilm {
  final int id;
  final List<int> genres;
  final int year;
  final double vote;
  final double popularity;
  final List<int> keywords;
  final int director;
  final int lead;

  const FakeFilm({
    required this.id,
    required this.genres,
    required this.year,
    required this.vote,
    required this.popularity,
    required this.keywords,
    required this.director,
    required this.lead,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': 'Film $id',
        'overview': '',
        'poster_path': '/p$id.jpg',
        'backdrop_path': null,
        'release_date': '$year-01-01',
        'vote_average': vote,
        'popularity': popularity,
        'genre_ids': genres,
      };

  Map<String, dynamic> details() => {
        ...toJson(),
        'genres': [for (final g in genres) {'id': g, 'name': 'g$g'}],
        'keywords': {
          'keywords': [for (final k in keywords) {'id': k, 'name': 'k$k'}],
        },
        'credits': {
          'cast': [{'id': lead}],
          'crew': [{'id': director, 'job': 'Director'}],
        },
      };
}

class FakeCatalog {
  final List<FakeFilm> films;

  FakeCatalog(this.films);

  static const genrePool = [
    18, 80, 35, 10751, 16, 878, 10749, 28, 27, 9648, 12, 14, 10752, 36, 99,
  ];

  /// Deterministic: the same seed gives the same films every run.
  factory FakeCatalog.generate({int count = 400, int seed = 11}) {
    final rnd = Random(seed);
    final films = <FakeFilm>[];
    for (var id = 1; id <= count; id++) {
      final primary = genrePool[rnd.nextInt(genrePool.length)];
      final genres = {
        primary,
        if (rnd.nextBool()) genrePool[rnd.nextInt(genrePool.length)],
      }.toList();
      final keywords = {
        for (var k = 0; k < 3; k++) primary * 10 + rnd.nextInt(6),
        1000 + rnd.nextInt(200), // noise
      }.toList();
      films.add(FakeFilm(
        id: id,
        genres: genres,
        year: 1985 + rnd.nextInt(40),
        vote: 4 + rnd.nextDouble() * 5,
        popularity: rnd.nextDouble() * 100,
        keywords: keywords,
        director: 300 + primary % 60,
        lead: 500 + rnd.nextInt(90),
      ));
    }
    return FakeCatalog(films);
  }

  FakeFilm? byId(int id) {
    for (final f in films) {
      if (f.id == id) return f;
    }
    return null;
  }
}

/// Answers the TMDB paths the deck builder uses. Shows (TV) are those in
/// [shows], none unless a test gives some.
class FakeTmdbAdapter implements HttpClientAdapter {
  final FakeCatalog catalog;
  final List<String> calls = [];

  /// What each discover call asked for.
  final List<Map<String, dynamic>> discovers = [];

  /// Discover calls that did not ask for a streaming service.
  int unfilteredDiscovers = 0;

  /// Films stand in for shows here: id, genres, year, vote and popularity.
  final List<FakeFilm> shows;

  /// The week's trending shows.
  final List<FakeFilm> trendingShows;

  FakeTmdbAdapter(this.catalog,
      {this.shows = const [], this.trendingShows = const []});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options.path);
    if (options.path.contains('/discover')) {
      discovers.add({...options.queryParameters}..remove('api_key'));
    }
    if (options.path.contains('/discover') &&
        options.queryParameters['with_watch_providers'] == null) {
      unfilteredDiscovers++;
    }
    final data = _route(options);
    if (data == null) {
      return ResponseBody.fromString(
        '{"status_message":"not found"}',
        404,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
      );
    }
    return ResponseBody.fromString(
      jsonEncode(data),
      200,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
  }

  @override
  void close({bool force = false}) {}

  Object? _route(RequestOptions o) {
    final parts = o.path.split('/').where((s) => s.isNotEmpty).toList();
    final q = o.queryParameters;
    if (parts.length == 3 && parts[0] == 'movie' && parts[2] == 'recommendations') {
      return _recs(int.parse(parts[1]), (q['page'] as int?) ?? 1);
    }
    if (parts.length == 2 && parts[0] == 'movie') {
      final f = catalog.byId(int.parse(parts[1]));
      return f?.details();
    }
    if (parts.length == 2 && parts[0] == 'discover' && parts[1] == 'movie') {
      return _discover(q);
    }
    if (parts.length == 3 && parts[0] == 'trending' && parts[1] == 'movie') {
      return _page(_byPopularity(), (q['page'] as int?) ?? 1);
    }
    if (parts.length == 2 && parts[0] == 'discover' && parts[1] == 'tv') {
      return _discoverShows(q);
    }
    if (parts.length == 3 && parts[0] == 'trending' && parts[1] == 'tv') {
      return {
        'page': 1,
        'results': [
          for (final f in trendingShows)
            {
              ...f.toJson(),
              'name': 'Film ${f.id}',
              'first_air_date': '${f.year}-01-01',
            },
        ],
      };
    }
    return null;
  }

  List<FakeFilm> _byPopularity() =>
      [...catalog.films]..sort((a, b) => b.popularity.compareTo(a.popularity));

  Map<String, dynamic> _page(List<FakeFilm> films, int page) {
    const size = 20;
    final start = (page - 1) * size;
    final slice = start >= films.length
        ? <FakeFilm>[]
        : films.sublist(start, min(films.length, start + size));
    return {
      'page': page,
      'results': [for (final f in slice) f.toJson()],
    };
  }

  Map<String, dynamic> _recs(int id, int page) {
    final seed = catalog.byId(id);
    if (seed == null) return {'page': page, 'results': <Object>[]};
    int overlap(FakeFilm f) =>
        f.genres.where(seed.genres.contains).length +
        f.keywords.where(seed.keywords.contains).length +
        (f.director == seed.director ? 1 : 0);
    final scored = [
      for (final f in catalog.films)
        if (f.id != id && overlap(f) > 0) f,
    ]..sort((a, b) {
        final c = overlap(b).compareTo(overlap(a));
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    return _page(scored, page);
  }

  Map<String, dynamic> _discoverShows(Map<String, dynamic> q) {
    final genres = {
      for (final s in ((q['with_genres'] as String?) ?? '').split(RegExp('[|,]')))
        if (s.isNotEmpty) int.parse(s),
    };
    final keywords = {
      for (final s in ((q['with_keywords'] as String?) ?? '').split('|'))
        if (s.isNotEmpty) int.parse(s),
    };
    final matches = [
      for (final f in shows)
        if ((genres.isEmpty || f.genres.any(genres.contains)) &&
            (keywords.isEmpty || f.keywords.any(keywords.contains)))
          f,
    ];
    final page = _page(matches, (q['page'] as int?) ?? 1);
    return {
      'page': page['page'],
      'results': [
        for (final m in page['results'] as List<Map<String, dynamic>>)
          {...m, 'name': m['title'], 'first_air_date': m['release_date']},
      ],
    };
  }

  Map<String, dynamic> _discover(Map<String, dynamic> q) {
    Set<int> ids(String key) => {
          for (final s in ((q[key] as String?) ?? '').split('|'))
            if (s.isNotEmpty) int.parse(s),
        };
    final genres = ids('with_genres');
    final keywords = ids('with_keywords');
    final people = ids('with_people');
    final gte = q['primary_release_date.gte'] as String?;
    final lte = q['primary_release_date.lte'] as String?;
    final minYear = gte == null ? null : int.parse(gte.substring(0, 4));
    final maxYear = lte == null ? null : int.parse(lte.substring(0, 4));

    final matches = [
      for (final f in catalog.films)
        if ((genres.isEmpty || f.genres.any(genres.contains)) &&
            (keywords.isEmpty || f.keywords.any(keywords.contains)) &&
            (people.isEmpty || people.contains(f.director) || people.contains(f.lead)) &&
            (minYear == null || f.year >= minYear) &&
            (maxYear == null || f.year <= maxYear))
          f,
    ];
    final byVote = q['sort_by'] == 'vote_average.desc';
    matches.sort((a, b) => byVote
        ? b.vote.compareTo(a.vote)
        : b.popularity.compareTo(a.popularity));
    return _page(matches, (q['page'] as int?) ?? 1);
  }
}
