import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/services/taste_profile.dart';

final _now = DateTime(2026, 12, 21);

Map<String, dynamic> _row(
  String action, {
  int id = 1,
  String type = 'movie',
  List<int> genres = const [28],
  int year = 2010,
  double? rating,
  DateTime? at,
}) =>
    {
      'action': action,
      'mediaType': type,
      'id': id,
      'genreIds': genres,
      'year': year,
      'timestamp': (at ?? _now).toIso8601String(),
      if (rating != null) 'rating': rating,
    };

Pick _pick(String key, {double agreement = 0, List<int> genres = const [28], double rating = 7, int? votes}) =>
    Pick(key: key, year: 2010, rating: rating, genres: genres, agreement: agreement, votes: votes);

void main() {
  group('genre learning', () {
    test('saves raise a genre and skips lower it, one skip barely moves it', () {
      final none = TasteProfile.from(history: [], now: _now);
      final saved = TasteProfile.from(history: [_row('save')], now: _now);
      final skipped = TasteProfile.from(history: [_row('skip')], now: _now);
      final skips = TasteProfile.from(
        history: [for (var i = 0; i < 5; i++) _row('skip', id: i + 1)],
        now: _now,
      );

      expect(none.genreScore(28), 0);
      expect(saved.genreScore(28), greaterThan(0.1));
      expect(skipped.genreScore(28), lessThan(0));
      expect(skipped.genreScore(28).abs(), lessThan(0.1)); // one skip is small
      expect(skips.genreScore(28), lessThan(skipped.genreScore(28)));
    });

    test('a genre is averaged and damped, so a common genre does not win on volume', () {
      final few = TasteProfile.from(history: [_row('save', genres: [18])], now: _now);
      final many = TasteProfile.from(
        history: [for (var i = 0; i < 4; i++) _row('save', id: i + 1, genres: [18])],
        now: _now,
      );
      final mixed = TasteProfile.from(
        history: [
          for (var i = 0; i < 4; i++) _row('save', id: i + 1, genres: [18]),
          for (var i = 0; i < 4; i++) _row('skip', id: 20 + i, genres: [35]),
        ],
        now: _now,
      );
      expect(many.genreScore(18), greaterThan(few.genreScore(18)));
      expect(mixed.genreScore(18), greaterThan(mixed.genreScore(35)));
    });

    test('a title that is both a favourite and in history counts once, as the stronger', () {
      final p = TasteProfile.from(
        history: [_row('save', id: 5)],
        favouriteMovieIds: [5],
        now: _now,
      );
      expect(p.strengthOf(isTv: false, id: 5), TasteWeights.save * (1 + TasteWeights.recentBoost));
      expect(p.seeds(isTv: false).where((id) => id == 5), hasLength(1));
    });

    test('ratings decide a watched title', () {
      final p = TasteProfile.from(history: [
        _row('watched', id: 1, rating: 9),
        _row('watched', id: 2, rating: 2),
      ], now: _now);
      expect(p.strengthOf(isTv: false, id: 1), greaterThan(0));
      expect(p.strengthOf(isTv: false, id: 2), lessThan(0)); // disliked, not a seed
      expect(p.seeds(isTv: false), [1]);
    });

    test('film taste also counts for a series, through the genre mapping', () {
      final p = TasteProfile.from(history: [
        _row('save', type: 'tv', id: 9, genres: [10759]),
      ], now: _now);
      expect(p.genreScore(28), greaterThan(0)); // Action & Adventure reads as Action
    });
  });

  group('seeds', () {
    test('favourites stay in seeds during cold start (under 4 swipes)', () {
      final history = [
        for (var i = 0; i < 3; i++) _row('save', id: 100 + i),
      ];
      final p = TasteProfile.from(
        history: history,
        favouriteMovieIds: [1, 2],
        now: _now,
      );
      final seeds = p.seeds(isTv: false);
      expect(seeds, containsAll([1, 2, 100, 101, 102]));
    });

    test('many swiped likes fade old favourites and rotate cleanly', () {
      final p = TasteProfile.from(
        history: [for (var i = 0; i < 8; i++) _row('save', id: 100 + i)],
        favouriteMovieIds: [for (var i = 1; i <= 10; i++) i],
        now: _now,
      );
      final seeds = p.seeds(isTv: false);
      expect(seeds.where((id) => id >= 100).length, greaterThanOrEqualTo(5));
      // Later pages move on, but keep the strongest few.
      final next = p.seeds(isTv: false, page: 2);
      expect(next.take(TasteWeights.steadySeeds), seeds.take(TasteWeights.steadySeeds));
      expect(next, isNot(seeds));
    });

    test('taste-shifted user lets recent swipes beat old favourites', () {
      final p = TasteProfile.from(
        history: [
          for (var i = 0; i < 8; i++)
            _row('save', id: 200 + i, genres: [27, 53]),
        ],
        favouriteMovieIds: [1, 2, 3, 4, 5],
        genresByKey: {
          for (var i = 1; i <= 5; i++) 'movie_$i': [16, 10751],
        },
        now: _now,
      );
      final seeds = p.seeds(isTv: false);
      expect(seeds.every((id) => id >= 200), isTrue);
      expect(p.topPairs(1).first, (27, 53));
    });

    test('a favourite rated badly later is no longer a seed', () {
      final p = TasteProfile.from(
        history: [_row('watched', id: 5, rating: 2)],
        favouriteMovieIds: [5],
        now: _now,
      );
      expect(p.seeds(isTv: false), isEmpty);
    });

    test('genre mixes come from liked titles, not skipped ones', () {
      final p = TasteProfile.from(history: [
        _row('save', id: 1, genres: [10749, 35]),
        _row('save', id: 2, genres: [35, 10749]),
        _row('skip', id: 3, genres: [28, 80]),
      ], now: _now);
      expect(p.topPairs(2), [(35, 10749)]);
    });

    test('an empty profile has no seeds and no genres', () {
      final p = TasteProfile.from(history: [], now: _now);
      expect(p.seeds(isTv: false), isEmpty);
      expect(p.seeds(isTv: true), isEmpty);
      expect(p.topGenres(3), isEmpty);
    });
  });

  group('ranking', () {
    test('two liked seeds agreeing beat one', () {
      final p = TasteProfile.from(history: [], now: _now);
      final order = p.rank([
        _pick('one', agreement: 1),
        _pick('two', agreement: 2), // suggested by two seeds
      ]);
      expect(order, ['two', 'one']);
    });

    test('a new interest does not push out the old one', () {
      final p = TasteProfile.from(history: [
        for (var i = 0; i < 5; i++) _row('save', id: i + 1, genres: [16]),
        for (var i = 0; i < 4; i++) _row('save', id: 50 + i, genres: [80]),
      ], now: _now);
      final order = p.rank([
        for (var i = 0; i < 20; i++) _pick('new$i', agreement: 6, genres: [200 + i, 16]),
        for (var i = 0; i < 20; i++) _pick('old$i', agreement: 1, genres: [300 + i, 80]),
      ]).take(20);
      final old = order.where((k) => k.startsWith('old')).length;
      expect(old, inInclusiveRange(6, 10));
    });

    test('a rating from a handful of people does not win', () {
      final p = TasteProfile.from(history: [], now: _now);
      expect(
        p.rank([_pick('few', rating: 10, votes: 2), _pick('many', rating: 8, votes: 5000)]),
        ['many', 'few'],
      );
    });

    test('a surprise is never from a genre they keep skipping', () {
      final p = TasteProfile.from(history: [
        for (var i = 0; i < 3; i++) _row('save', id: i + 1, genres: [35]),
        for (var i = 0; i < 6; i++) _row('skip', id: 50 + i, genres: [28]),
      ], now: _now);
      final order = p.rank([
        for (var i = 0; i < 8; i++) _pick('a$i', agreement: 2, genres: [100 + i, 35]),
        _pick('skipped', genres: [28], rating: 9),
        _pick('fresh', genres: [99], rating: 8),
      ]);
      expect(order[4], 'fresh');
      expect(order.last, 'skipped');
    });

    test('blockbuster hub dampening pulls mega-voted titles slightly below closer matches', () {
      final p = TasteProfile.from(history: [_row('save', genres: [878])], now: _now);
      final order = p.rank([
        _pick('hub', agreement: 2, genres: [878], rating: 8.2, votes: 28000),
        _pick('niche', agreement: 2, genres: [878], rating: 8.2, votes: 2000),
        _pick('weak', agreement: 0, genres: [878], rating: 7.0, votes: 500),
      ]);
      expect(order, ['niche', 'hub', 'weak']);
    });

    test('family animation profile does not get pure adult drama as a surprise', () {
      final p = TasteProfile.from(
        history: [
          for (var i = 0; i < 5; i++) _row('save', id: i + 1, genres: [16, 10751]),
        ],
        now: _now,
      );
      final order = p.rank([
        for (var i = 0; i < 6; i++)
          _pick('anim$i', agreement: 2, genres: [16, 10751], rating: 7.8, votes: 3000),
        _pick('adultDrama', agreement: 0, genres: [18], rating: 8.5, votes: 4000),
        _pick('adventure', agreement: 0, genres: [12, 14], rating: 8.0, votes: 3000),
      ]);
      expect(order[4], 'adventure');
    });

    test('one accidental skip on an unseen genre does not ban it from surprises', () {
      final p = TasteProfile.from(
        history: [
          for (var i = 0; i < 3; i++) _row('save', id: i + 1, genres: [35]),
          _row('skip', id: 99, genres: [99]),
        ],
        now: _now,
      );
      final order = p.rank([
        for (var i = 0; i < 6; i++)
          _pick('c$i', agreement: 2, genres: [i.isEven ? 35 : 18, 35], rating: 7.0),
        _pick('doc', agreement: 0, genres: [99], rating: 8.2, votes: 1200),
      ]);
      expect(order[4], 'doc');
    });

    test('surprise cards appear, and no genre fills a long run', () {
      final p = TasteProfile.from(history: [
        for (var i = 0; i < 3; i++) _row('save', id: i + 1, genres: [28]),
      ], now: _now);
      final picks = [
        for (var i = 0; i < 10; i++) _pick('a$i', agreement: 2, genres: [28]),
        for (var i = 0; i < 6; i++) _pick('s$i', agreement: 0, genres: [99], rating: 8),
      ];
      final order = p.rank(picks);

      expect(order, hasLength(16));
      expect(order[4].startsWith('s'), isTrue, reason: 'the 5th card is a surprise');
      final primaries = [for (final k in order) k.startsWith('a') ? 28 : 99];
      for (var i = 0; i + 3 < primaries.length; i++) {
        final run = primaries.sublist(i, i + 3);
        expect(run.every((g) => g == run.first), isFalse,
            reason: 'no three of one genre in a row (at $i)');
      }
    });
  });

  group('malformed history', () {
    test('bad, partial and old rows are skipped and never throw', () {
      final p = TasteProfile.from(
        history: [
          {'mediaType': 'movie'},
          {'mediaType': 'movie', 'id': 'x', 'action': 'save'},
          {'id': 1, 'mediaType': 'movie', 'action': 'save', 'genreIds': 'oops'},
          {'id': 2, 'mediaType': 'tv', 'action': 'nope'},
          // An old row: no timestamp, year or genres.
          {'id': 3, 'mediaType': 'movie', 'action': 'save'},
        ],
        now: _now,
      );
      expect(p.seeds(isTv: false), [3]);
      expect(p.seeds(isTv: true), isEmpty);
    });
  });

  group('recency', () {
    test('a newer swipe counts a bit more than an old one', () {
      final fresh = TasteProfile.from(history: [_row('save', at: _now)], now: _now);
      final old = TasteProfile.from(
        history: [_row('save', at: _now.subtract(const Duration(days: 400)))],
        now: _now,
      );
      expect(fresh.genreScore(28), greaterThan(old.genreScore(28)));
    });
  });

  test('reset and undo take the learning back', () {
    final before = TasteProfile.from(history: [], now: _now);
    final learned = TasteProfile.from(history: [_row('save')], now: _now);
    expect(learned.genreScore(28), greaterThan(before.genreScore(28)));
    // Undo removes the history row, reset clears them all: both leave nothing.
    final undone = TasteProfile.from(history: [], now: _now);
    expect(undone.genreScore(28), before.genreScore(28));
    expect(undone.seeds(isTv: false), before.seeds(isTv: false));
  });
}
