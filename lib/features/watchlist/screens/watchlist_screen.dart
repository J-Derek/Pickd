import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/widgets/clearable_text_field.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/media_meta.dart';
import '../../../core/widgets/media_row.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/poster.dart';
import '../../../core/widgets/shimmer_card.dart';
import '../../../core/widgets/state_message.dart';
import '../providers/watched_vault_provider.dart';
import '../providers/watchlist_provider.dart';
import '../widgets/roulette_sheet.dart';

enum _SortOrder { newest, oldest, az }

enum _TypeFilter { all, movies, tv }

List<MediaItem> _applyFilters(
  List<MediaItem> list, {
  required String searchQuery,
  required _TypeFilter typeFilter,
  required _SortOrder sortOrder,
}) {
  final result = list.where((item) {
    final matchesSearch =
        item.title.toLowerCase().contains(searchQuery.toLowerCase());
    final matchesType = switch (typeFilter) {
      _TypeFilter.all => true,
      _TypeFilter.movies => item.isMovie,
      _TypeFilter.tv => item.isTv,
    };
    return matchesSearch && matchesType;
  }).toList();
  switch (sortOrder) {
    case _SortOrder.oldest:
      return result.reversed.toList();
    case _SortOrder.az:
      result.sort((a, b) => a.title.compareTo(b.title));
      return result;
    case _SortOrder.newest:
      return result;
  }
}

class WatchlistScreen extends StatefulWidget {
  const WatchlistScreen({super.key});

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen> {
  bool _watched = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.gutter, 12, AppTheme.gutter, 12),
              child: Text('Watchlist', style: AppTheme.title(36)),
            ),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
              child: SlidingSegmentedPill<bool>(
                warmThumb: true,
                items: const [
                  (false, 'To watch'),
                  (true, 'Watched'),
                ],
                selected: _watched,
                onSelected: (v) => setState(() => _watched = v),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _Collection(
                key: ValueKey(_watched),
                watched: _watched,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Collection extends ConsumerStatefulWidget {
  final bool watched;

  const _Collection({super.key, required this.watched});

  @override
  ConsumerState<_Collection> createState() => _CollectionState();
}

class _CollectionState extends ConsumerState<_Collection> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  bool _searching = false;
  bool _isGrid = true;
  _TypeFilter _typeFilter = _TypeFilter.all;
  _SortOrder _sortOrder = _SortOrder.newest;

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _move(MediaItem item) async {
    final watchlist = ref.read(watchlistProvider.notifier);
    final vault = ref.read(watchedVaultProvider.notifier);
    showCustomSnackBar(
      context,
      message: widget.watched ? 'Back on your watchlist' : 'Moved to Watched',
      isSuccess: true,
    );
    // Both lists share one stored record per title, so removing it last would
    // delete what was just added.
    if (widget.watched) {
      await vault.remove(item.mediaKey);
      await watchlist.addMedia(item);
    } else {
      await watchlist.remove(item.mediaKey);
      await vault.addMedia(item);
    }
  }

  Future<void> _remove(MediaItem item) async {
    showCustomSnackBar(context,
        message: 'Removed ${item.title}', isSuccess: true);
    if (widget.watched) {
      await ref.read(watchedVaultProvider.notifier).remove(item.mediaKey);
    } else {
      await ref.read(watchlistProvider.notifier).remove(item.mediaKey);
    }
  }

  Future<void> _clear(int count) async {
    final sure = await confirm(
      context,
      title: widget.watched ? 'Clear Watched?' : 'Clear your watchlist?',
      message:
          'This removes ${count == 1 ? 'the 1 title' : 'all $count titles'} here. You cannot undo it.',
      action: 'Clear all',
    );
    if (!sure || !mounted) return;
    if (widget.watched) {
      ref.read(watchedVaultProvider.notifier).clear();
    } else {
      ref.read(watchlistProvider.notifier).clear();
    }
  }

  void _open(MediaItem item) => context.push('/movie/${item.id}', extra: item);

  @override
  Widget build(BuildContext context) {
    final items =
        ref.watch(widget.watched ? watchedVaultProvider : watchlistProvider);
    final isLoading = ref.watch(widget.watched
        ? isWatchedLoadingProvider
        : isWatchlistLoadingProvider);

    if (isLoading) {
      return GridView.builder(
        padding: const EdgeInsets.all(AppTheme.gutter),
        gridDelegate: posterGrid(context),
        itemCount: 9,
        itemBuilder: (_, __) => const ShimmerCard(),
      );
    }
    if (items.isEmpty) {
      return StateMessage(
        title: widget.watched ? 'Nothing watched yet' : 'Nothing saved yet',
        message: widget.watched
            ? 'Swipe up on a title you have seen and it lands here.'
            : 'Swipe right on a title you want to watch and it lands here.',
        actionLabel: 'Find something',
        onAction: () => context.go('/swipe'),
      );
    }

    final query = _searching ? _searchController.text.trim() : '';
    final filtered = _applyFilters(items,
        searchQuery: query, typeFilter: _typeFilter, sortOrder: _sortOrder);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter, 2, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (type, label) in [
                        (_TypeFilter.all, 'All ${items.length}'),
                        (_TypeFilter.movies, 'Movies'),
                        (_TypeFilter.tv, 'TV'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: BouncyTap(
                            onTap: () => setState(() => _typeFilter = type),
                            haptic: TapHaptic.selection,
                            selected: _typeFilter == type,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              height: 32,
                              margin: const EdgeInsets.symmetric(vertical: 8),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              alignment: Alignment.center,
                              decoration: ShapeDecoration(
                                color: _typeFilter == type
                                    ? AppTheme.pickTint
                                    : AppTheme.bgSurface,
                                shape: StadiumBorder(
                                  side: BorderSide(
                                    color: _typeFilter == type
                                        ? AppTheme.pick
                                        : AppTheme.line,
                                  ),
                                ),
                              ),
                              child: Text(
                                label,
                                style: AppTheme.text(
                                  12.5,
                                  weight: 600,
                                  color: _typeFilter == type
                                      ? AppTheme.pick
                                      : AppTheme.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (!widget.watched && items.length >= 2)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: BouncyTap(
                            onTap: () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              builder: (_) => RouletteSheet(
                                items: filtered.length >= 2 ? filtered : items,
                              ),
                            ),
                            haptic: TapHaptic.selection,
                            child: Container(
                              height: 32,
                              margin: const EdgeInsets.symmetric(vertical: 8),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              alignment: Alignment.center,
                              decoration: const ShapeDecoration(
                                color: AppTheme.pickTint,
                                shape: StadiumBorder(
                                  side: BorderSide(color: AppTheme.pick),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.shuffle,
                                      size: 13, color: AppTheme.pick),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Pick for me',
                                    style: AppTheme.text(
                                      12.5,
                                      weight: 600,
                                      color: AppTheme.pick,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: _searching ? 'Close search' : 'Search this list',
                isSelected: _searching,
                icon: const Icon(LucideIcons.search, size: 22),
                selectedIcon: const Icon(LucideIcons.search,
                    size: 22, color: AppTheme.pick),
                onPressed: () {
                  setState(() {
                    _searching = !_searching;
                    _searchController.clear();
                  });
                  if (_searching) _searchFocus.requestFocus();
                },
              ),
              PopupMenuButton<_SortOrder>(
                tooltip: 'Sort',
                icon: const Icon(LucideIcons.arrowDownUp, size: 22),
                initialValue: _sortOrder,
                onSelected: (v) => setState(() => _sortOrder = v),
                itemBuilder: (_) => [
                  for (final (order, label) in const [
                    (_SortOrder.newest, 'Newest first'),
                    (_SortOrder.oldest, 'Oldest first'),
                    (_SortOrder.az, 'A to Z'),
                  ])
                    CheckedPopupMenuItem(
                      value: order,
                      checked: order == _sortOrder,
                      child: Text(label),
                    ),
                ],
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: 'More',
                icon: const Icon(LucideIcons.ellipsis, size: 22),
                onSelected: (run) => run(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () => setState(() => _isGrid = !_isGrid),
                    child: Text(_isGrid ? 'Show as list' : 'Show as posters'),
                  ),
                  PopupMenuItem(
                    value: () => _clear(items.length),
                    child: Text('Clear all',
                        style: AppTheme.text(16,
                            weight: 600, color: AppTheme.error)),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_searching)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.gutter, 4, AppTheme.gutter, 8),
            child: ClearableTextField(
              controller: _searchController,
              hintText: 'Search this list',
              focusNode: _searchFocus,
              onChanged: (_) => setState(() {}),
            ),
          ),
        Expanded(
          child: filtered.isEmpty
              ? StateMessage(
                  title: 'No matches',
                  message: query.isEmpty
                      ? 'Nothing of this kind here yet.'
                      : 'Nothing here matches "$query".',
                )
              : _isGrid
                  ? GridView.builder(
                      padding: const EdgeInsets.fromLTRB(
                          AppTheme.gutter, 8, AppTheme.gutter, 20),
                      gridDelegate: posterGrid(context,
                          caption: MediaQuery.textScalerOf(context).scale(46)),
                      itemCount: filtered.length,
                      itemBuilder: (_, index) {
                        final item = filtered[index];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Stack(
                              children: [
                                PosterButton(
                                  item,
                                  onTap: () => _open(item),
                                  onLongPress: () => _showOptionsSheet(item),
                                ),
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  child: _cornerMenu(item),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.text(13, weight: 600),
                            ),
                            if (item.voteAverage > 0)
                              Text(
                                '★ ${item.voteAverage.toStringAsFixed(1)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.text(11.5,
                                    weight: 600, color: AppTheme.pick),
                              ),
                          ],
                        );
                      },
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 20),
                      itemCount: filtered.length,
                      itemBuilder: (_, index) {
                        final item = filtered[index];
                        return MediaRow(
                          item,
                          detail: MediaMeta(item,
                              extra: [item.isTv ? 'TV series' : 'Movie']),
                          onTap: () => _open(item),
                          trailing: _menu(item),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  void _showOptionsSheet(MediaItem item) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  widget.watched
                      ? Icons.bookmark_border_rounded
                      : LucideIcons.eye,
                  color: AppTheme.textPrimary,
                ),
                title: Text(widget.watched
                    ? 'Move back to watchlist'
                    : 'Mark as watched'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _move(item);
                },
              ),
              ListTile(
                leading:
                    const Icon(LucideIcons.trash2, color: AppTheme.error),
                title: Text('Remove',
                    style: AppTheme.text(16,
                        weight: 600, color: AppTheme.love)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _remove(item);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cornerMenu(MediaItem item) {
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Options for ${item.title}',
      onSelected: (run) => run(),
      itemBuilder: (_) => _menuItems(item),
      child: SizedBox(
        width: 48,
        height: 48,
        child: Align(
          alignment: Alignment.topRight,
          child: Container(
            width: 30,
            height: 30,
            margin: const EdgeInsets.only(top: 6, right: 6),
            decoration: BoxDecoration(
              color: AppTheme.bgPrimary.withValues(alpha: 0.80),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.lineStrong),
            ),
            child: const Icon(LucideIcons.ellipsis,
                size: 16, color: AppTheme.textPrimary),
          ),
        ),
      ),
    );
  }

  List<PopupMenuEntry<VoidCallback>> _menuItems(MediaItem item) => [
        PopupMenuItem(
          value: () => _move(item),
          child: Text(
              widget.watched ? 'Move back to watchlist' : 'Mark as watched'),
        ),
        PopupMenuItem(
          value: () => _remove(item),
          child: Text('Remove',
              style: AppTheme.text(15, weight: 600, color: AppTheme.error)),
        ),
      ];

  Widget _menu(MediaItem item) {
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Options for ${item.title}',
      onSelected: (run) => run(),
      itemBuilder: (_) => _menuItems(item),
      icon: const Icon(LucideIcons.ellipsis,
          size: 20, color: AppTheme.textSecondary),
    );
  }
}
