import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/mood_config.dart';
import '../models/media_item.dart';

/// Rating, year and a few extra facts on one wrapping line.
class MediaMeta extends StatelessWidget {
  final MediaItem item;
  final List<String> extra;
  final WrapAlignment alignment;

  const MediaMeta(
    this.item, {
    super.key,
    this.extra = const [],
    this.alignment = WrapAlignment.start,
  });

  static String genres(MediaItem item) => item.genreIds
      .map((id) => kGenreLabels[id])
      .whereType<String>()
      .take(2)
      .join(', ');

  @override
  Widget build(BuildContext context) {
    final style = AppTheme.text(16, color: AppTheme.textSecondary);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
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
                    size: 18, color: AppTheme.textPrimary),
              ),
              TextSpan(
                text: ' ${item.voteAverage.toStringAsFixed(1)}',
                style: AppTheme.text(16, weight: 700),
              ),
            ])),
          ),
        if (item.year > 0) Text('${item.year}', style: style),
        for (final fact in extra)
          if (fact.isNotEmpty) Text(fact, style: style),
      ],
    );
  }
}
