import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/models/stored_media.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/media_row.dart';
import '../../../core/widgets/state_message.dart';
import '../../swipe/providers/swipe_provider.dart';

class SwipeHistoryScreen extends ConsumerStatefulWidget {
  const SwipeHistoryScreen({super.key});

  @override
  ConsumerState<SwipeHistoryScreen> createState() => _SwipeHistoryScreenState();
}

class _SwipeHistoryScreenState extends ConsumerState<SwipeHistoryScreen> {
  List<Map<String, dynamic>> _history = HiveService.getSwipeHistoryList();

  Future<void> _undo(MediaItem item, SwipeAction action) async {
    await ref.read(swipeDeckProvider.notifier).forget(item, action);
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
              message: 'Titles you save, skip or tap Seen it on show up here.',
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
                  // Heart is a swipe down from an older version: it saved too.
                  SwipeAction.save ||
                  SwipeAction.heart =>
                    ('SAVED', AppTheme.pick, AppTheme.pickTint),
                  SwipeAction.watched =>
                    ('SEEN', AppTheme.textPrimary, AppTheme.bgElevated),
                  SwipeAction.skip =>
                    ('SKIPPED', AppTheme.textMuted, AppTheme.bgElevated),
                };
                return CinemaSurface(
                  child: MediaRow(
                    item,
                    compact: true,
                    detail: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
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
                        Text(item.isTv ? 'TV series' : 'Movie',
                            style: AppTheme.text(13,
                                color: AppTheme.textSecondary)),
                      ],
                    ),
                    onTap: () => context.push('/movie/${item.id}', extra: item),
                    trailing: TextButton(
                      // Room for the title beside it.
                      style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: const Size(48, 48)),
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
