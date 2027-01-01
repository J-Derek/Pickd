import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/mood_config.dart';
import '../models/age_rating.dart';
import '../models/media_item.dart';

/// Rating, year and a few extra facts on one wrapping line.
class MediaMeta extends StatelessWidget {
  final MediaItem item;
  final List<String> extra;
  final WrapAlignment alignment;

  /// TMDB's age rating. Only the details page passes it.
  final String? ageRating;

  const MediaMeta(
    this.item, {
    super.key,
    this.extra = const [],
    this.alignment = WrapAlignment.start,
    this.ageRating,
  });

  static String genres(MediaItem item) => item.genreIds
      .map((id) => kGenreLabels[id])
      .whereType<String>()
      .take(2)
      .join(', ');

  @override
  Widget build(BuildContext context) {
    final style = AppTheme.text(14, color: AppTheme.textSecondary);
    final dotStyle = AppTheme.text(14, color: AppTheme.textMuted);
    final parts = <String>[
      if (item.year > 0) '${item.year}',
      for (final fact in extra)
        if (fact.isNotEmpty) fact,
    ];

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: alignment,
      children: [
        if (item.voteAverage > 0)
          Semantics(
            label: 'Rated ${item.voteAverage.toStringAsFixed(1)} out of 10',
            excludeSemantics: true,
            child: Text.rich(TextSpan(children: [
              const WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Icon(Icons.star_rounded,
                    size: 16, color: AppTheme.pick),
              ),
              TextSpan(
                text: ' ${item.voteAverage.toStringAsFixed(1)}',
                style: AppTheme.text(14, weight: 700),
              ),
            ])),
          ),
        for (var i = 0; i < parts.length; i++) ...[
          if (item.voteAverage > 0 || i > 0) Text('·', style: dotStyle),
          Text(parts[i], style: style),
        ],
        if (ageRating case final rating?)
          Semantics(
            container: true,
            label: [
              'Age rating $rating',
              if (kAgeRatingMeanings[rating] case final meaning?) meaning,
            ].join(', '),
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppTheme.lineStrong),
              ),
              child: Text(rating,
                  style: AppTheme.text(12,
                      weight: 700, color: AppTheme.textSecondary)),
            ),
          ),
      ],
    );
  }
}
