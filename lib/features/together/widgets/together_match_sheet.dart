import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/together_room_service.dart';
import '../../../core/widgets/media_meta.dart';
import '../../../core/widgets/media_row.dart';
import '../../../core/widgets/poster.dart';
import '../../swipe/providers/swipe_provider.dart';
import '../../watchlist/providers/watched_vault_provider.dart';
import '../../watchlist/providers/watchlist_provider.dart';

/// One title the room picked. Closes with true for "View details".
class TogetherMatchSheet extends ConsumerWidget {
  final MediaItem item;

  final String kicker;

  /// In a group, how many want it.
  final String? wanted;

  const TogetherMatchSheet(
      {super.key, required this.item, required this.kicker, this.wanted});

  /// The only thing in a room that touches the phone's own lists.
  Future<void> _save(WidgetRef ref) async {
    HapticFeedback.mediumImpact();
    // Read before awaiting: the sheet may close meanwhile.
    final watched =
        ref.read(watchedVaultProvider).any((w) => w.mediaKey == item.mediaKey);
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
        padding:
            const EdgeInsets.fromLTRB(AppTheme.gutter, 0, AppTheme.gutter, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(kicker,
                textAlign: TextAlign.center,
                style: AppTheme.kicker(AppTheme.pick)),
            if (wanted != null)
              Text(wanted!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium),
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

/// Several matches came at once. Closes with true for "See matches".
class TogetherNewMatchesSheet extends StatelessWidget {
  final int count;

  const TogetherNewMatchesSheet({super.key, required this.count});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding:
            const EdgeInsets.fromLTRB(AppTheme.gutter, 0, AppTheme.gutter, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('$count new matches',
                  textAlign: TextAlign.center, style: AppTheme.title(32)),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('See matches'),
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

/// Every match so far and, in a group, the closest picks, which change while
/// this is open. Closes with the title that was tapped.
class TogetherMatchesSheet extends StatelessWidget {
  final TogetherRoomSession room;

  const TogetherMatchesSheet({super.key, required this.room});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ListenableBuilder(listenable: room, builder: _content),
    );
  }

  Widget _content(BuildContext context, Widget? _) {
    final matches = room.matches;
    final closest = room.closest;
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
          child: Text(text, style: AppTheme.title(30)),
        );
    Widget row(MediaItem item, String? wanted) => MediaRow(
          item,
          detail: wanted == null
              ? MediaMeta(item)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(wanted,
                        style: AppTheme.text(13,
                            weight: 700, color: AppTheme.pick)),
                    MediaMeta(item),
                  ],
                ),
          onTap: () => Navigator.of(context).pop(item),
        );
    Widget line(String text) => Padding(
          padding:
              const EdgeInsets.fromLTRB(AppTheme.gutter, 8, AppTheme.gutter, 0),
          child: Text(text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium),
        );
    // "Pick for us", or why not. An ended room has neither.
    List<Widget> decide() {
      if (matches.length < 2 || room.ended || room.codeTaken) return const [];
      if (!room.connected) return [line('Reconnecting…')];
      if (!room.isHost && !room.partnerHere) {
        return [
          line('The creator is out of the room. Pick for us needs their phone.')
        ];
      }
      if (!room.canDecide) {
        return [
          line('Someone in the room needs the latest Pickd to pick for everyone.')
        ];
      }
      return [
        Padding(
          padding:
              const EdgeInsets.fromLTRB(AppTheme.gutter, 8, AppTheme.gutter, 0),
          child: FilledButton(
            onPressed: room.pickForUs,
            child: const Text('Pick for us'),
          ),
        ),
        if (room.asking)
          Semantics(
              liveRegion: true, child: line("Asking the creator's phone…")),
      ];
    }

    return ListView(
      shrinkWrap: true,
      children: [
        heading('Matches'),
        // Above the matches: below a long list nobody would find it.
        ...decide(),
        const SizedBox(height: 8),
        if (matches.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.gutter, 0, AppTheme.gutter, 24),
            child: Text(
                room.isGroup
                    ? 'Nothing yet. A match is a title everyone likes.'
                    : 'Nothing yet. A match is a title you both like.',
                style: Theme.of(context).textTheme.bodyMedium),
          ),
        for (final item in matches)
          row(
              item,
              room.isGroup
                  ? '${room.matchedBy(item.mediaKey)} of '
                      '${room.matchedBy(item.mediaKey)} here'
                  : null),
        if (closest.isNotEmpty) ...[
          const SizedBox(height: 8),
          heading('Closest picks'),
          const SizedBox(height: 8),
          for (final (item, count) in closest)
            row(item, '$count of ${room.counted} want this'),
        ],
        const SizedBox(height: 12),
      ],
    );
  }
}
