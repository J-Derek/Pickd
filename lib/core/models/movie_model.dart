import 'package:hive/hive.dart';
import '../config/env.dart';
import 'age_rating.dart';

part 'movie_model.g.dart';

@HiveType(typeId: 0)
class MovieModel extends HiveObject {
  @HiveField(0)
  final int id;

  @HiveField(1)
  final String title;

  @HiveField(2)
  final String? posterPath;

  @HiveField(3)
  final String? backdropPath;

  @HiveField(4)
  final String overview;

  @HiveField(5)
  final String? releaseDate;

  @HiveField(6)
  final double voteAverage;

  @HiveField(7)
  final double popularity;

  @HiveField(8)
  final List<int> genreIds;

  @HiveField(9)
  final String? trailerKey; // 10 was used before, so a new field starts at 11

  final int? voteCount; // Not stored in Hive
  final int? runtime; // Minutes, only in the details. Not stored in Hive
  final String? certification; // US age rating, only in the details

  MovieModel({
    required this.id,
    required this.title,
    this.posterPath,
    this.backdropPath,
    required this.overview,
    this.releaseDate,
    required this.voteAverage,
    required this.popularity,
    required this.genreIds,
    this.trailerKey,
    this.voteCount,
    this.runtime,
    this.certification,
  });

  factory MovieModel.fromJson(Map<String, dynamic> json) {
    return MovieModel(
      id: json['id'] as int,
      title: (json['title'] ?? 'Unknown') as String,
      posterPath: json['poster_path'] as String?,
      backdropPath: json['backdrop_path'] as String?,
      overview: (json['overview'] ?? '') as String,
      releaseDate: json['release_date'] as String?,
      voteAverage: ((json['vote_average'] ?? 0) as num).toDouble(),
      popularity: ((json['popularity'] ?? 0) as num).toDouble(),
      genreIds: ((json['genre_ids'] ?? []) as List)
          .map((e) => e as int)
          .toList(),
      voteCount: (json['vote_count'] as num?)?.toInt(),
      runtime: (json['runtime'] as num?)?.toInt(),
      certification: _usCertification(json['release_dates']),
    );
  }

  /// A film has one entry per US release, often with no rating. The cinema one
  /// (type 3) counts first, then the limited one (type 2).
  static String? _usCertification(Object? dates) {
    for (final country in (dates as Map?)?['results'] as List? ?? const []) {
      if (country['iso_3166_1'] != 'US') continue;
      final releases = [...country['release_dates'] as List? ?? const []];
      for (final release in [
        ...releases.where((r) => r['type'] == 3),
        ...releases.where((r) => r['type'] == 2),
        ...releases,
      ]) {
        final rating = ageRating(release['certification']);
        if (rating != null) return rating;
      }
    }
    return null;
  }

  String get posterUrl =>
      posterPath != null
          ? '${Env.tmdbImageBaseW500}$posterPath'
          : '';

  String get backdropUrl =>
      backdropPath != null
          ? '${Env.tmdbImageBaseOriginal}$backdropPath'
          : '';

  int get releaseYear {
    if (releaseDate == null || releaseDate!.isEmpty) return 0;
    return int.tryParse(releaseDate!.split('-').first) ?? 0;
  }

  MovieModel copyWith({
    String? trailerKey,
    double? voteAverage,
  }) {
    return MovieModel(
      id: id,
      title: title,
      posterPath: posterPath,
      backdropPath: backdropPath,
      overview: overview,
      releaseDate: releaseDate,
      voteAverage: voteAverage ?? this.voteAverage,
      popularity: popularity,
      genreIds: genreIds,
      trailerKey: trailerKey ?? this.trailerKey,
      runtime: runtime,
      certification: certification,
    );
  }
}
