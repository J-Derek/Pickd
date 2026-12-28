import 'media_item.dart';
import 'movie_model.dart';
import 'tv_model.dart';

/// Rebuilds a title from the entry [HiveService.addToSwipeHistory] stored.
MediaItem mediaFromHistory(Map<String, dynamic> data) {
  final id = data['id'] as int;
  final title = data['title'] as String? ?? 'Unknown';
  final overview = data['overview'] as String? ?? '';
  final posterPath = data['posterPath'] as String?;
  final backdropPath = data['backdropPath'] as String?;
  final genreIds = (data['genreIds'] as List?)?.cast<int>() ?? const <int>[];
  final date = data['year']?.toString() ?? '';
  final vote = (data['voteAverage'] as num?)?.toDouble() ?? 0;
  final popularity = (data['popularity'] as num?)?.toDouble() ?? 0;
  return data['mediaType'] == 'tv'
      ? MediaItem.tv(TvModel(
          id: id,
          name: title,
          overview: overview,
          posterPath: posterPath,
          backdropPath: backdropPath,
          genreIds: genreIds,
          firstAirDate: date,
          popularity: popularity,
          voteAverage: vote,
        ))
      : MediaItem.movie(MovieModel(
          id: id,
          title: title,
          overview: overview,
          posterPath: posterPath,
          backdropPath: backdropPath,
          genreIds: genreIds,
          releaseDate: date,
          popularity: popularity,
          voteAverage: vote,
        ));
}

/// Builds list entries from account rows. An account keeps no rating or year,
/// so they come from this phone's swipe history when it has the title.
List<MediaItem> mediaFromAccount(
  Iterable<Map<String, dynamic>> rows,
  List<Map<String, dynamic>> history,
) {
  final local = {for (final h in history) '${h['mediaType']}_${h['id']}': h};
  return [
    for (final row in rows)
      mediaFromHistory({
        ...?local['${row['media_type']}_${row['media_id']}'],
        'id': row['media_id'],
        'mediaType': row['media_type'],
        'title': row['title'],
        'posterPath': row['poster_path'],
      }),
  ];
}
