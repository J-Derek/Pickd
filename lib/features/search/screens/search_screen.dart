import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/clearable_text_field.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/media_meta.dart';
import '../../../core/widgets/media_row.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/poster.dart';
import '../../../core/widgets/shimmer_card.dart';
import '../../watchlist/providers/watchlist_provider.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  static const _quickMoods = [
    'Action',
    'Thriller',
    'Sci-Fi',
    'Comedy',
    'Horror',
    'Drama',
  ];

  final _searchController = TextEditingController();
  final _focusNode = FocusNode();
  List<String> _recent = HiveService.getRecentSearches();
  List<MediaItem> _trending = [];
  List<MediaItem> _results = [];
  String _query = '';
  bool _loadingTrending = true;
  bool _loadingSearch = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadTrending();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadTrending() async {
    setState(() => _loadingTrending = true);
    final items = await TmdbService.getTrendingMulti();
    if (!mounted) return;
    setState(() {
      _trending = items.take(9).toList();
      _loadingTrending = false;
    });
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim();
    if (query == _query) return;
    _debounce?.cancel();
    setState(() {
      _query = query;
      _loadingSearch = query.isNotEmpty;
      if (query.isEmpty) _results = [];
    });
    if (query.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      final results = await TmdbService.searchMulti(query);
      if (!mounted || query != _query) return;
      setState(() {
        _results = results;
        _loadingSearch = false;
      });
    });
  }

  Future<void> _remember(String query) async {
    if (query.trim().isEmpty) return;
    await HiveService.addRecentSearch(query.trim());
    if (mounted) setState(() => _recent = HiveService.getRecentSearches());
  }

  void _open(MediaItem item) {
    _remember(item.title);
    context.push('/movie/${item.id}', extra: item);
  }

  Future<void> _toggleSave(MediaItem item, bool saved) async {
    HapticFeedback.mediumImpact();
    final notifier = ref.read(watchlistProvider.notifier);
    if (saved) {
      await notifier.remove(item.mediaKey);
    } else {
      await notifier.addMedia(item);
    }
    if (!mounted) return;
    showCustomSnackBar(
      context,
      message: saved ? 'Removed from watchlist' : 'Saved to watchlist',
      isSuccess: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.gutter, 12, AppTheme.gutter, 8),
              child: ClearableTextField(
                controller: _searchController,
                focusNode: _focusNode,
                hintText: 'Search movies and TV',
                onSubmitted: _remember,
              ),
            ),
            Expanded(
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  if (_query.isNotEmpty)
                    ..._resultSlivers()
                  else ...[
                    SliverToBoxAdapter(child: _quickMoodStrip()),
                    if (_recent.isNotEmpty)
                      SliverToBoxAdapter(child: _recentSearches()),
                  ],
                  _heading('Trending this week'),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                        AppTheme.gutter, 0, AppTheme.gutter, 20),
                    sliver: _trending.isEmpty && !_loadingTrending
                        ? SliverToBoxAdapter(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Trending did not load. Check your connection.',
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _loadTrending,
                                  child: const Text('Try again'),
                                ),
                              ],
                            ),
                          )
                        : SliverGrid.builder(
                            gridDelegate: posterGrid(context),
                            itemCount: _loadingTrending ? 9 : _trending.length,
                            itemBuilder: (_, index) {
                              if (_loadingTrending) return const ShimmerCard();
                              final item = _trending[index];
                              return StaggeredReveal(
                                index: index,
                                child: Stack(
                                  children: [
                                    PosterButton(
                                      item,
                                      onTap: () => _open(item),
                                    ),
                                    if (index < 3)
                                      Positioned(
                                        top: 6,
                                        left: 6,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: AppTheme.bgPrimary
                                                .withValues(alpha: 0.86),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                                color: index == 0
                                                    ? AppTheme.pick
                                                    : AppTheme.lineStrong),
                                          ),
                                          child: Text(
                                            '0${index + 1}',
                                            style: AppTheme.title(15,
                                                color: index == 0
                                                    ? AppTheme.pick
                                                    : AppTheme.textPrimary),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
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

  Widget _quickMoodStrip() {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
        itemCount: _quickMoods.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final mood = _quickMoods[i];
          return BouncyTap(
            onTap: () {
              _searchController.text = mood;
              _focusNode.unfocus();
            },
            haptic: TapHaptic.selection,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: const ShapeDecoration(
                color: AppTheme.bgSurface,
                shape: StadiumBorder(side: BorderSide(color: AppTheme.line)),
              ),
              child: Text(mood,
                  style: AppTheme.text(12.5,
                      weight: 600, color: AppTheme.textSecondary)),
            ),
          );
        },
      ),
    );
  }

  Widget _heading(String text) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(
            AppTheme.gutter, 16, AppTheme.gutter, 12),
        sliver: SliverToBoxAdapter(
          child: Semantics(
            header: true,
            child: Text(text, style: Theme.of(context).textTheme.titleLarge),
          ),
        ),
      );

  List<Widget> _resultSlivers() {
    if (_loadingSearch) {
      return [
        SliverList.builder(
          itemCount: 3,
          itemBuilder: (_, __) => const Padding(
            padding: EdgeInsets.symmetric(
                horizontal: AppTheme.gutter, vertical: 8),
            child: SizedBox(height: 108, child: ShimmerCard()),
          ),
        ),
      ];
    }
    if (_results.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.all(AppTheme.gutter),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No matches for "$_query"', style: AppTheme.title(30)),
                const SizedBox(height: 8),
                Text('Check the spelling and your connection.',
                    style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
        sliver: SliverList.separated(
          itemCount: _results.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, index) {
            final item = _results[index];
            final saved = ref.watch(isInWatchlistProvider(item.mediaKey));
            return CinemaSurface(
              child: MediaRow(
                item,
                compact: true,
                detail:
                    MediaMeta(item, extra: [item.isTv ? 'TV series' : 'Movie']),
                onTap: () => _open(item),
                trailing: IconButton(
                  tooltip: saved ? 'Remove from watchlist' : 'Save to watchlist',
                  onPressed: () => _toggleSave(item, saved),
                  icon: Icon(
                    saved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 20,
                    color: saved ? AppTheme.pick : AppTheme.textSecondary,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ];
  }

  Widget _recentSearches() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppTheme.gutter, 8, 8, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('RECENT', style: AppTheme.kicker()),
              ),
              TextButton(
                onPressed: () async {
                  await HiveService.clearRecentSearches();
                  if (mounted) setState(() => _recent = []);
                },
                child: const Text('Clear'),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final query in _recent)
                ActionChip(
                  avatar: const Icon(LucideIcons.history),
                  label: Text(query),
                  onPressed: () {
                    _searchController.text = query;
                    _focusNode.unfocus();
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
