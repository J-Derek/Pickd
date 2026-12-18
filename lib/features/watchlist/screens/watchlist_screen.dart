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
import '../../../core/widgets/poster.dart';
import '../../../core/widgets/shimmer_card.dart';
import '../../../core/widgets/state_message.dart';
import '../../../core/widgets/underline_tabs.dart';
import '../providers/watched_vault_provider.dart';
import '../providers/watchlist_provider.dart';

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

class WatchlistScreen extends StatelessWidget {
  const WatchlistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppTheme.gutter, 12, AppTheme.gutter, 12),
                child: Text('Watchlist', style: AppTheme.title(42)),
              ),
              Container(
                height: 56,
                margin:
                    const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
                padding: const EdgeInsets.all(4),
                decoration: const ShapeDecoration(
                    color: AppTheme.bgElevated, shape: StadiumBorder()),
                child: TabBar(
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: const ShapeDecoration(
                      color: AppTheme.textPrimary, shape: StadiumBorder()),
                  splashBorderRadius: BorderRadius.circular(28),
                  dividerColor: Colors.transparent,
                  labelColor: AppTheme.bgPrimary,
                  unselectedLabelColor: AppTheme.textSecondary,
                  labelStyle: AppTheme.text(16, weight: 700),
                  unselectedLabelStyle: AppTheme.text(16, weight: 600),
                  tabs: const [Tab(text: 'To watch'), Tab(text: 'Watched')],
                ),
              ),
              const SizedBox(height: 4),
              const Expanded(
                child: TabBarView(
                  children: [
                    _Collection(watched: false),
                    _Collection(watched: true),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Collection extends ConsumerStatefulWidget {
  final bool watched;

  const _Collection({required this.watched});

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
          padding: const EdgeInsets.only(left: 11, right: 8),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: UnderlineTabs<_TypeFilter>(
                    options: {
                      _TypeFilter.all: 'All ${items.length}',
                      _TypeFilter.movies: 'Movies',
                      _TypeFilter.tv: 'TV',
                    },
                    selected: _typeFilter,
                    onChanged: (v) => setState(() => _typeFilter = v),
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
                      gridDelegate: posterGrid(context, caption: 48),
                      itemCount: filtered.length,
                      itemBuilder: (_, index) {
                        final item = filtered[index];
                        return Column(
                          children: [
                            PosterButton(item, onTap: () => _open(item)),
                            Expanded(child: _menu(item, withTitle: true)),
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

  /// In the grid the whole caption opens the menu, so it is easy to hit.
  Widget _menu(MediaItem item, {bool withTitle = false}) {
    const dots =
        Icon(LucideIcons.ellipsis, size: 20, color: AppTheme.textSecondary);
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Options for ${item.title}',
      onSelected: (run) => run(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => _move(item),
          child: Text(
              widget.watched ? 'Move back to watchlist' : 'Mark as watched'),
        ),
        PopupMenuItem(
          value: () => _remove(item),
          child: const Text('Remove'),
        ),
      ],
      icon: withTitle ? null : dots,
      child: !withTitle
          ? null
          : Row(
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.text(14, weight: 600),
                  ),
                ),
                const SizedBox(width: 4),
                dots,
              ],
            ),
    );
  }
}
