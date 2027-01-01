import 'movie_model.dart';
import 'tv_model.dart';

/// A sealed class representing any swipeable media item — either a Movie or a TV Series.
///
/// This is the unified runtime type used throughout the UI and business logic.
/// Hive persistence always serializes back to [MovieModel] or [TvModel] which
/// have their own registered TypeAdapters.
///
/// Usage:
/// ```dart
/// final item = MediaItem.movie(someMovieModel);
/// final title = item.title;           // works for both variants
/// final year  = item.year;            // works for both variants
///
/// switch (item) {
///   case MovieItem(:final movie) => // handle movie
///   case TvItem(:final show)    => // handle TV show
/// }
/// ```
sealed class MediaItem {
  const MediaItem();

  // ─── Factories ───────────────────────────────────────────────
  const factory MediaItem.movie(MovieModel movie) = MovieItem;
  const factory MediaItem.tv(TvModel show) = TvItem;

  // ─── Shared accessors (work for both variants) ───────────────

  int get id => switch (this) {
        MovieItem(:final movie) => movie.id,
        TvItem(:final show) => show.id,
      };

  /// Unique key combining media type and id (e.g., 'movie_123', 'tv_456')
  String get mediaKey => switch (this) {
        MovieItem(:final movie) => 'movie_${movie.id}',
        TvItem(:final show) => 'tv_${show.id}',
      };

  String get title => switch (this) {
        MovieItem(:final movie) => movie.title,
        TvItem(:final show) => show.name,
      };

  String get overview => switch (this) {
        MovieItem(:final movie) => movie.overview,
        TvItem(:final show) => show.overview,
      };

  String? get posterPath => switch (this) {
        MovieItem(:final movie) => movie.posterPath,
        TvItem(:final show) => show.posterPath,
      };

  String? get backdropPath => switch (this) {
        MovieItem(:final movie) => movie.backdropPath,
        TvItem(:final show) => show.backdropPath,
      };

  String get posterUrl => switch (this) {
        MovieItem(:final movie) => movie.posterUrl,
        TvItem(:final show) => show.posterUrl,
      };

  String get backdropUrl => switch (this) {
        MovieItem(:final movie) => movie.backdropUrl,
        TvItem(:final show) => show.backdropUrl,
      };

  double get voteAverage => switch (this) {
        MovieItem(:final movie) => movie.voteAverage,
        TvItem(:final show) => show.voteAverage,
      };

  /// How many people rated it on TMDB, null when unknown.
  int? get voteCount => switch (this) {
        MovieItem(:final movie) => movie.voteCount,
        TvItem(:final show) => show.voteCount,
      };

  double get popularity => switch (this) {
        MovieItem(:final movie) => movie.popularity,
        TvItem(:final show) => show.popularity,
      };

  List<int> get genreIds => switch (this) {
        MovieItem(:final movie) => movie.genreIds,
        TvItem(:final show) => show.genreIds,
      };

  String? get trailerKey => switch (this) {
        MovieItem(:final movie) => movie.trailerKey,
        TvItem(:final show) => show.trailerKey,
      };

  /// The display year — release year for movies, air year for TV shows.
  int get year => switch (this) {
        MovieItem(:final movie) => movie.releaseYear,
        TvItem(:final show) => show.airYear,
      };

  /// The full date as TMDB gives it, `2026-07-31`: a film's release or a show's
  /// first air date. Room cards carry only the year.
  String? get releaseDate => switch (this) {
        MovieItem(:final movie) => movie.releaseDate,
        TvItem(:final show) => show.firstAirDate,
      };

  /// TMDB's US age rating, such as PG-13 or TV-MA. Only the details have it.
  String? get certification => switch (this) {
        MovieItem(:final movie) => movie.certification,
        TvItem(:final show) => show.certification,
      };

  /// True if this item is a TV series.
  bool get isTv => this is TvItem;

  /// True if this item is a movie.
  bool get isMovie => this is MovieItem;

  // TV-specific detail getters (null for movies)
  int? get numberOfSeasons => switch (this) {
        MovieItem() => null,
        TvItem(:final show) => show.numberOfSeasons,
      };

  /// How long it is: a film's minutes or a show's seasons, empty when unknown.
  String get lengthLabel {
    final count = switch (this) {
      MovieItem(:final movie) => movie.runtime ?? 0,
      TvItem(:final show) => show.numberOfSeasons ?? 0,
    };
    if (count <= 0) return '';
    if (isMovie) return '$count min';
    return '$count ${count == 1 ? 'season' : 'seasons'}';
  }

  int? get numberOfEpisodes => switch (this) {
        MovieItem() => null,
        TvItem(:final show) => show.numberOfEpisodes,
      };

  String? get status => switch (this) {
        MovieItem() => null,
        TvItem(:final show) => show.status,
      };

  String? get lastAirDate => switch (this) {
        MovieItem() => null,
        TvItem(:final show) => show.lastAirDate,
      };

  List<String>? get createdBy => switch (this) {
        MovieItem() => null,
        TvItem(:final show) => show.createdBy,
      };

  List<int>? get episodeRunTime => switch (this) {
        MovieItem() => null,
        TvItem(:final show) => show.episodeRunTime,
      };

  List<String>? get networks => switch (this) {
        MovieItem() => null,
        TvItem(:final show) => show.networks,
      };

  /// Returns a new instance with the trailer key applied.
  MediaItem withTrailerKey(String key) => switch (this) {
        MovieItem(:final movie) => MediaItem.movie(movie.copyWith(trailerKey: key)),
        TvItem(:final show) => MediaItem.tv(show.copyWith(trailerKey: key)),
      };
}

/// The movie variant of [MediaItem].
final class MovieItem extends MediaItem {
  final MovieModel movie;
  const MovieItem(this.movie);
}

/// The TV series variant of [MediaItem].
final class TvItem extends MediaItem {
  final TvModel show;
  const TvItem(this.show);
}
