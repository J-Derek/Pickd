import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/widgets/media_meta.dart';
import '../../../core/widgets/media_row.dart';
import '../../../core/widgets/poster.dart';
import '../../swipe/providers/swipe_provider.dart';
import '../../watchlist/providers/watched_vault_provider.dart';
import '../../watchlist/providers/watchlist_provider.dart';

/// One title both people liked. Closes with true for "View details".
class TogetherMatchSheet extends ConsumerWidget {
  final MediaItem item;

  const TogetherMatchSheet({super.key, required this.item});

  /// The only thing in a room that touches the phone's own lists.
  Future<void> _save(WidgetRef ref) async {
    HapticFeedback.mediumImpact();
    // Read before awaiting: the sheet may close meanwhile.
    final watched = ref
        .read(watchedVaultProvider)
        .any((w) => w.mediaKey == item.mediaKey);
    final vault = ref.read(watchedVaultProvider.notifier);
    final watchlist = ref.read(watchlistProvider.notifier);
    final deck = ref.read(swipeDeckProvider.notifier);
    // The same order as the details page: out of Watched first, then saved.
    if (watched) await vault.remove(item.mediaKey);
    await watchlist.addMedia(item);
    deck.removeMedia(item.mediaKey);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(isInWatchlistProvider(item.mediaKey));
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            AppTheme.gutter, 0, AppTheme.gutter, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text("TONIGHT'S PICK",
                textAlign: TextAlign.center,
                style: AppTheme.kicker(AppTheme.pick)),
            const SizedBox(height: 12),
            Center(
              child: ExcludeSemantics(
                child: SizedBox(
                  width: 160,
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: Poster(item, radius: AppTheme.radius),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Semantics(
              header: true,
              child: Text(
                item.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.title(32),
              ),
            ),
            const SizedBox(height: 6),
            MediaMeta(item,
                alignment: WrapAlignment.center,
                extra: [if (item.isTv) 'TV series']),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('View details'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.textPrimary,
                minimumSize: const Size(64, 48),
                side: const BorderSide(color: AppTheme.lineStrong),
              ),
              onPressed: saved ? null : () => _save(ref),
              child: Text(saved ? 'In your Watchlist' : 'Save to Watchlist'),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep swiping'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every match so far. Closes with the title that was tapped.
class TogetherMatchesSheet extends StatelessWidget {
  final List<MediaItem> matches;

  const TogetherMatchesSheet({super.key, required this.matches});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
            child: Text('Matches', style: AppTheme.title(30)),
          ),
          const SizedBox(height: 8),
          if (matches.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.gutter, 0, AppTheme.gutter, 24),
              child: Text('Nothing yet. A match is a title you both like.',
                  style: Theme.of(context).textTheme.bodyMedium),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final item in matches)
                    MediaRow(
                      item,
                      detail: MediaMeta(item),
                      onTap: () => Navigator.of(context).pop(item),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
