import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/models/movie_model.dart';
import '../../../core/models/tv_model.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/media_row.dart';
import '../../../core/widgets/state_message.dart';
import '../../swipe/providers/swipe_provider.dart';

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

class SwipeHistoryScreen extends ConsumerStatefulWidget {
  const SwipeHistoryScreen({super.key});

  @override
  ConsumerState<SwipeHistoryScreen> createState() => _SwipeHistoryScreenState();
}

class _SwipeHistoryScreenState extends ConsumerState<SwipeHistoryScreen> {
  List<Map<String, dynamic>> _history = HiveService.getSwipeHistoryList();

  Future<void> _undo(MediaItem item, SwipeAction action) async {
    await ref.read(swipeDeckProvider.notifier).onUndo(item, action);
    if (!mounted) return;
    setState(() => _history = HiveService.getSwipeHistoryList());
    showCustomSnackBar(context,
        message: '${item.title} can come up again', isSuccess: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Swipe history')),
      body: _history.isEmpty
          ? StateMessage(
              title: 'No swipes yet',
              message: 'Titles you save, skip or mark as seen show up here.',
              actionLabel: 'Start swiping',
              onAction: () => context.go('/swipe'),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.gutter, 8, AppTheme.gutter, 24),
              itemCount: _history.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = mediaFromHistory(_history[index]);
                final action = SwipeAction.values
                        .asNameMap()[_history[index]['action']] ??
                    SwipeAction.skip;
                final (label, textColor, bgColor) = switch (action) {
                  SwipeAction.save => ('SAVED', AppTheme.pick, AppTheme.pickTint),
                  SwipeAction.heart =>
                    ('LOVED', AppTheme.love, AppTheme.errorTint),
                  SwipeAction.watched =>
                    ('SEEN', AppTheme.textPrimary, AppTheme.bgElevated),
                  SwipeAction.skip =>
                    ('SKIPPED', AppTheme.textMuted, AppTheme.bgElevated),
                };
                return CinemaSurface(
                  child: MediaRow(
                    item,
                    compact: true,
                    detail: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: bgColor,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppTheme.line),
                          ),
                          child: Text(label,
                              style: AppTheme.kicker(textColor)),
                        ),
                        const SizedBox(width: 8),
                        Text(item.isTv ? 'TV series' : 'Movie',
                            style: AppTheme.text(13,
                                color: AppTheme.textSecondary)),
                      ],
                    ),
                    onTap: () => context.push('/movie/${item.id}', extra: item),
                    trailing: TextButton(
                      onPressed: () => _undo(item, action),
                      child: const Text('Undo'),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
