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
import '../../watchlist/providers/watched_vault_provider.dart';
import '../../watchlist/providers/watchlist_provider.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  static const _quickMoods = [
    (28, 'Action'),
    (53, 'Thriller'),
    (878, 'Sci-Fi'),
    (35, 'Comedy'),
    (27, 'Horror'),
    (18, 'Drama'),
  ];

  final _searchController = TextEditingController();
  final _focusNode = FocusNode();
  List<String> _recent = HiveService.getRecentSearches();
  List<MediaItem> _trending = [];
  List<MediaItem> _results = [];
  String _query = '';
  int? _selectedGenreId;
  bool _loadingTrending = true;
  bool _loadingSearch = false;
  // A request that failed, as opposed to a search that found nothing.
  bool _failed = false;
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
      _failed = false;
      if (query.isNotEmpty) _selectedGenreId = null;
      _loadingSearch = query.isNotEmpty;
      if (query.isEmpty && _selectedGenreId == null) _results = [];
    });
    if (query.isEmpty) return;
    _debounce =
        Timer(const Duration(milliseconds: 500), () => _fetchTyped(query));
  }

  Future<void> _fetchTyped(String query) async {
    try {
      final results = await TmdbService.searchMulti(query, failOnError: true);
      if (!mounted || query != _query) return;
      setState(() {
        _results = results;
        _loadingSearch = false;
      });
    } catch (_) {
      if (!mounted || query != _query) return;
      setState(() {
        _results = [];
        _failed = true;
        _loadingSearch = false;
      });
    }
  }

  /// Repeats the search that failed: the same genre, or the same text.
  void _retry() {
    setState(() {
      _failed = false;
      _loadingSearch = true;
    });
    final genreId = _selectedGenreId;
    if (genreId != null) {
      _fetchGenre(genreId);
    } else {
      _fetchTyped(_query);
    }
  }

  Future<void> _selectGenre(int genreId) async {
    _debounce?.cancel();
    _focusNode.unfocus();
    if (_selectedGenreId == genreId) {
      setState(() {
        _selectedGenreId = null;
        _loadingSearch = false;
        _results = [];
      });
      return;
    }
    _searchController.clear();
    setState(() {
      _query = '';
      _selectedGenreId = genreId;
      _loadingSearch = true;
      _failed = false;
      _results = [];
    });
    await _fetchGenre(genreId);
  }

  Future<void> _fetchGenre(int genreId) async {
    try {
      final (movies, tv) = await (
        TmdbService.discoverMovies(genreIds: [genreId], failOnError: true),
        TmdbService.discoverTv(genreIds: [genreId], failOnError: true),
      ).wait;
      if (!mounted || _selectedGenreId != genreId) return;
      final combined = <MediaItem>[
        for (var i = 0; i < movies.length || i < tv.length; i++) ...[
          if (i < movies.length) MediaItem.movie(movies[i]),
          if (i < tv.length) MediaItem.tv(tv[i]),
        ],
      ];
      setState(() {
        _results = combined;
        _loadingSearch = false;
      });
    } catch (_) {
      if (!mounted || _selectedGenreId != genreId) return;
      setState(() {
        _results = [];
        _failed = true;
        _loadingSearch = false;
      });
    }
  }

  Future<void> _remember(String query) async {
    if (query.trim().isEmpty) return;
    await HiveService.addRecentSearch(query.trim());
    if (mounted) setState(() => _recent = HiveService.getRecentSearches());
  }

  void _open(MediaItem item) {
    if (_query.isNotEmpty) _remember(item.title);
    context.push('/movie/${item.id}', extra: item);
  }

  Future<void> _toggleSave(MediaItem item, bool saved) async {
    HapticFeedback.mediumImpact();
    final notifier = ref.read(watchlistProvider.notifier);
    if (saved) {
      await notifier.remove(item.mediaKey);
    } else {
      final isWatched = ref
          .read(watchedVaultProvider)
          .any((w) => w.mediaKey == item.mediaKey);
      if (isWatched) {
        await ref.read(watchedVaultProvider.notifier).remove(item.mediaKey);
      }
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
    final showingResults = _query.isNotEmpty || _selectedGenreId != null;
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
                  if (_query.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _quickMoodStrip(),
                      ),
                    ),
                  if (showingResults)
                    ..._resultSlivers()
                  else if (_recent.isNotEmpty)
                    SliverToBoxAdapter(child: _recentSearches()),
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
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
        itemCount: _quickMoods.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (genreId, label) = _quickMoods[i];
          final active = _selectedGenreId == genreId;
          return BouncyTap(
            onTap: () => _selectGenre(genreId),
            haptic: TapHaptic.selection,
            selected: active,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.symmetric(vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: active ? AppTheme.pickTint : AppTheme.bgSurface,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: active ? AppTheme.pick : AppTheme.line,
                  ),
                ),
              ),
              child: Text(
                label,
                style: AppTheme.text(
                  12.5,
                  weight: 600,
                  color: active ? AppTheme.pick : AppTheme.textSecondary,
                ),
              ),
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
    if (_failed) {
      return [
        SliverPadding(
          padding: const EdgeInsets.all(AppTheme.gutter),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Could not search. Check your connection.',
                    style: AppTheme.title(30)),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _retry,
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.pick,
                    padding: EdgeInsets.zero,
                  ),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    if (_results.isEmpty) {
      final genreLabel = _selectedGenreId == null
          ? null
          : _quickMoods
              .where((g) => g.$1 == _selectedGenreId)
              .map((g) => g.$2)
              .firstOrNull;
      return [
        SliverPadding(
          padding: const EdgeInsets.all(AppTheme.gutter),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  genreLabel != null
                      ? 'Nothing loaded for $genreLabel'
                      : 'No matches for "$_query"',
                  style: AppTheme.title(30),
                ),
                const SizedBox(height: 8),
                Text(
                    genreLabel != null
                        ? 'Check your connection and try again.'
                        : 'Check the spelling and your connection.',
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
