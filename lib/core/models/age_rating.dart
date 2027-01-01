/// A rating worth showing: TMDB also sends empty ones and "NR", not rated.
String? ageRating(Object? raw) {
  final rating = raw is String ? raw.trim() : '';
  return rating.isEmpty || rating == 'NR' ? null : rating;
}

/// What a US film or TV rating means, for a screen reader.
const Map<String, String> kAgeRatingMeanings = {
  'G': 'all ages',
  'PG': 'parental guidance suggested',
  'PG-13': 'may not suit children under 13',
  'R': 'under 17 needs an adult',
  'NC-17': 'adults only',
  'TV-Y': 'made for all children',
  'TV-Y7': 'for children 7 and up',
  'TV-G': 'all ages',
  'TV-PG': 'parental guidance suggested',
  'TV-14': 'may not suit children under 14',
  'TV-MA': 'for adults',
};
