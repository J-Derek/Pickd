import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mood entity — maps user emotion to TMDB genre IDs and search keywords.
/// Config lives here as per CONTEXT.md (mood_config.dart).
class Mood {
  final String id;
  final String label;
  final IconData icon;
  final String hint;
  final List<int> genreIds;
  final List<String> keywords;
  final Color accentColor;

  const Mood({
    required this.id,
    required this.label,
    required this.icon,
    required this.hint,
    required this.genreIds,
    this.keywords = const [],
    required this.accentColor,
  });
}

class GenreItem {
  final int id;
  final String label;

  const GenreItem({
    required this.id,
    required this.label,
  });
}

const List<GenreItem> kGenres = [
  GenreItem(id: 28, label: 'Action'),
  GenreItem(id: 12, label: 'Adventure'),
  GenreItem(id: 16, label: 'Animation'),
  GenreItem(id: 35, label: 'Comedy'),
  GenreItem(id: 80, label: 'Crime'),
  GenreItem(id: 99, label: 'Documentary'),
  GenreItem(id: 18, label: 'Drama'),
  GenreItem(id: 10751, label: 'Family'),
  GenreItem(id: 14, label: 'Fantasy'),
  GenreItem(id: 27, label: 'Horror'),
  GenreItem(id: 9648, label: 'Mystery'),
  GenreItem(id: 10749, label: 'Romance'),
  GenreItem(id: 878, label: 'Sci-Fi'),
  GenreItem(id: 53, label: 'Thriller'),
];

/// All moods available in MVP, from CONTEXT.md mood table.
const List<Mood> kMoods = [
  Mood(
    id: 'fun',
    label: 'Fun & Silly',
    icon: LucideIcons.smile,
    hint: 'Comedy · Light · No-brainer',
    genreIds: [35],
    keywords: ['comedy', 'funny', 'feel good'],
    accentColor: Color(0xFFFFC947),
  ),
  Mood(
    id: 'edge',
    label: 'On the Edge',
    icon: LucideIcons.flame,
    hint: 'Thriller · Horror · Tense',
    genreIds: [53, 27],
    keywords: ['suspense', 'psychological', 'dark'],
    accentColor: Color(0xFFFF6B6B),
  ),
  Mood(
    id: 'emotional',
    label: 'Emotional',
    icon: LucideIcons.heart,
    hint: 'Drama · Romance · Feel-something',
    genreIds: [18, 10749],
    keywords: ['emotional', 'heartfelt', 'romance'],
    accentColor: Color(0xFFE87EAD),
  ),
  Mood(
    id: 'mindbend',
    label: 'Mind-Bending',
    icon: LucideIcons.brain,
    hint: 'Sci-Fi · Mystery · Think hard',
    genreIds: [878, 9648],
    keywords: ['mind bending', 'cerebral', 'twist'],
    accentColor: Color(0xFF7B8FFF),
  ),
  Mood(
    id: 'epic',
    label: 'Epic & Action',
    icon: LucideIcons.swords,
    hint: 'Action · Adventure · Hype',
    genreIds: [28, 12],
    keywords: ['action', 'epic', 'adventure'],
    accentColor: Color(0xFFFF9544),
  ),
  Mood(
    id: 'different',
    label: 'Something Different',
    icon: LucideIcons.globe,
    hint: 'Documentary · Foreign · Expand horizons',
    genreIds: [99, 10769],
    keywords: ['documentary', 'foreign', 'world cinema'],
    accentColor: Color(0xFF4CAF88),
  ),
];

/// Genre ID → label lookup for display in chips
const Map<int, String> kGenreLabels = {
  28: 'Action',
  12: 'Adventure',
  16: 'Animation',
  35: 'Comedy',
  80: 'Crime',
  99: 'Documentary',
  18: 'Drama',
  10751: 'Family',
  14: 'Fantasy',
  36: 'History',
  27: 'Horror',
  10402: 'Music',
  9648: 'Mystery',
  10749: 'Romance',
  878: 'Sci-Fi',
  10770: 'TV Movie',
  53: 'Thriller',
  10752: 'War',
  37: 'Western',
  10769: 'Foreign',
  // TV shows use their own genre numbers
  10759: 'Action & Adventure',
  10762: 'Kids',
  10763: 'News',
  10764: 'Reality',
  10765: 'Sci-Fi & Fantasy',
  10766: 'Soap',
  10767: 'Talk',
  10768: 'War & Politics',
};
