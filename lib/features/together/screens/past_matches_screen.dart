import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/media_meta.dart';
import '../../../core/widgets/media_row.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/state_message.dart';
import '../../swipe/providers/swipe_provider.dart';
import '../../watchlist/providers/watched_vault_provider.dart';
import '../../watchlist/providers/watchlist_provider.dart';

String _about(BuildContext context, PastRoom room) {
  final count = room.matches.length;
  return '${MaterialLocalizations.of(context).formatMediumDate(room.at)} · '
      '${room.people} people · $count ${count == 1 ? 'match' : 'matches'}';
}

Widget _titleRow(BuildContext context, String title) => Padding(
      padding:
          const EdgeInsets.fromLTRB(AppTheme.gutter, 8, AppTheme.gutter, 6),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(LucideIcons.chevronLeft, size: 20),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: AppTheme.title(30)),
            ),
          ),
        ],
      ),
    );

/// One entry per room this phone has matched in.
class PastMatchesScreen extends StatefulWidget {
  const PastMatchesScreen({super.key});

  @override
  State<PastMatchesScreen> createState() => _PastMatchesScreenState();
}

class _PastMatchesScreenState extends State<PastMatchesScreen> {
  Future<void> _open(PastRoom room) async {
    await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => _PastRoomScreen(room: room)));
    // It may have been pinned or removed.
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final rooms = HiveService.getPastMatches();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _titleRow(context, 'Past matches'),
            Expanded(
              child: rooms.isEmpty
                  ? const StateMessage(
                      title: 'Nothing here',
                      message: 'Matches from your rooms are kept for 30 days.',
                    )
                  : ListView(
                      padding: const EdgeInsets.all(AppTheme.gutter),
                      children: [
                        for (final room in rooms)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _entry(room),
                          ),
                        Text(
                          'A room is kept for 30 days after its last match. '
                          'Pin it to keep it longer.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entry(PastRoom room) {
    final titles = [for (final (item, _) in room.matches) item.title];
    return Semantics(
      button: true,
      onTap: () => _open(room),
      child: BouncyTap(
        onTap: () => _open(room),
        child: CinemaSurface(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titles.join(', '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.text(15, weight: 700)),
                    const SizedBox(height: 4),
                    Text(_about(context, room),
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              if (room.pinned) ...[
                const SizedBox(width: 12),
                const Icon(LucideIcons.pin,
                    size: 18, color: AppTheme.pick, semanticLabel: 'Pinned'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PastRoomScreen extends ConsumerStatefulWidget {
  final PastRoom room;

  const _PastRoomScreen({required this.room});

  @override
  ConsumerState<_PastRoomScreen> createState() => _PastRoomScreenState();
}

class _PastRoomScreenState extends ConsumerState<_PastRoomScreen> {
  late bool _pinned = widget.room.pinned;
  bool _saving = false;

  /// Skips what is in the Watchlist already, and what has been watched.
  Future<void> _saveAll() async {
    setState(() => _saving = true);
    // All read before the first save, which waits for the server: leaving the
    // page must not stop the rest.
    final watchlist = ref.read(watchlistProvider.notifier);
    final deck = ref.read(swipeDeckProvider.notifier);
    final seen = {
      for (final w in ref.read(watchedVaultProvider)) w.mediaKey,
    };
    final wanted = [
      for (final (item, _) in widget.room.matches)
        if (!seen.contains(item.mediaKey) &&
            !HiveService.isWatchedInHistory(item.mediaKey) &&
            !ref.read(isInWatchlistProvider(item.mediaKey)))
          item
    ];
    for (final item in wanted) {
      await watchlist.addMedia(item);
      deck.removeMedia(item.mediaKey);
    }
    if (!mounted) return;
    setState(() => _saving = false);
    showCustomSnackBar(context,
        message: wanted.isEmpty
            ? 'Nothing new to save'
            : 'Saved ${wanted.length} to your Watchlist',
        isSuccess: wanted.isNotEmpty);
  }

  Future<void> _pin() async {
    final pinned = !_pinned;
    await HiveService.setPastMatchesPinned(
        widget.room.code, widget.room.host, pinned);
    if (mounted) setState(() => _pinned = pinned);
  }

  Future<void> _remove() async {
    final remove = await confirm(
      context,
      title: 'Remove these matches?',
      message: 'They are deleted from this phone. Your Watchlist stays.',
      action: 'Remove',
    );
    if (!remove) return;
    await HiveService.removePastMatches(widget.room.code, widget.room.host);
    if (mounted) Navigator.of(context).pop();
  }

  void _details(MediaItem item) =>
      context.push('/movie/${item.id}', extra: item);

  @override
  Widget build(BuildContext context) {
    // A list still loading would let a title in twice. Watching the lists also
    // starts them loading, when nothing has yet.
    ref.watch(watchlistProvider.select((_) => null));
    final loading = ref.watch(isWatchedLoadingProvider) ||
        ref.watch(isWatchlistLoadingProvider);
    ref.watch(watchedVaultProvider.select((_) => null));
    final outlined = OutlinedButton.styleFrom(
      foregroundColor: AppTheme.textPrimary,
      minimumSize: const Size(64, 48),
      side: const BorderSide(color: AppTheme.lineStrong),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _titleRow(context, 'Matches'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.gutter),
                    child: Text(_about(context, widget.room),
                        style: Theme.of(context).textTheme.bodyMedium),
                  ),
                  const SizedBox(height: 8),
                  for (final (item, count) in widget.room.matches)
                    MediaRow(
                      item,
                      detail: count == null
                          ? MediaMeta(item)
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$count wanted this',
                                    style: AppTheme.text(13,
                                        weight: 700, color: AppTheme.pick)),
                                MediaMeta(item),
                              ],
                            ),
                      onTap: () => _details(item),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                        AppTheme.gutter, 8, AppTheme.gutter, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
                          onPressed: loading || _saving ? null : _saveAll,
                          child: const Text('Save all to Watchlist'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          style: outlined,
                          onPressed: _pin,
                          icon: Icon(
                              _pinned ? LucideIcons.pinOff : LucideIcons.pin,
                              size: 16),
                          label: Text(_pinned ? 'Unpin' : 'Pin to keep'),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: _remove,
                          child: const Text('Remove'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
