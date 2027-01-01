import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/config/mood_config.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/widgets/clearable_text_field.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/poster.dart';
import '../../../core/widgets/shimmer_card.dart';
import '../../../core/widgets/state_message.dart';
import '../../swipe/providers/swipe_provider.dart';
import '../providers/onboarding_provider.dart';

class TasteProfileScreen extends ConsumerStatefulWidget {
  final bool isEditing;

  const TasteProfileScreen({super.key, this.isEditing = false});

  @override
  ConsumerState<TasteProfileScreen> createState() => _TasteProfileScreenState();
}

class _TasteProfileScreenState extends ConsumerState<TasteProfileScreen> {
  static const _maxPicks = 10;

  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  final List<MediaItem> _gridItems = [];
  final Set<int> _watchedIds = {};
  final bool _hasFavorites = HiveService.getProfile().onboardingComplete;
  Timer? _debounce;
  int _currentPage = 1;
  bool _isLoading = false;
  bool _isSearching = false;
  bool _isSaving = false;

  // Editing: the saved favourites not (yet) loaded. They are kept on saving.
  late final List<int> _unloadedMovies, _unloadedTv;
  late bool _loadingSaved = widget.isEditing;

  @override
  void initState() {
    super.initState();
    final profile = HiveService.getProfile();
    _unloadedMovies =
        widget.isEditing ? [...profile.tasteSeedMovieIds] : <int>[];
    _unloadedTv = widget.isEditing ? [...profile.tasteSeedTvIds] : <int>[];
    if (widget.isEditing) _loadSaved();
    _loadMore();
    _fetchWatchedIds();
    _scrollController.addListener(_onScroll);
  }

  /// Shows the saved favourites as already picked.
  Future<void> _loadSaved() async {
    // A provider cannot change while the first frame is being built.
    await null;
    if (!mounted) return;
    ref
        .read(onboardingProvider.notifier)
        .startEditing(HiveService.getProfile().selectedMoodIds);
    final found = await Future.wait<MediaItem?>([
      for (final id in _unloadedMovies)
        TmdbService.getMovieDetails(id)
            .then((m) => m == null ? null : MediaItem.movie(m)),
      for (final id in _unloadedTv)
        TmdbService.getTvDetails(id)
            .then((s) => s == null ? null : MediaItem.tv(s)),
    ]);
    if (!mounted) return;
    final saved = found.nonNulls.toList();
    for (final item in saved) {
      (item.isTv ? _unloadedTv : _unloadedMovies).remove(item.id);
    }
    ref.read(onboardingProvider.notifier).addSaved(saved);
    setState(() => _loadingSaved = false);
  }

  Future<void> _fetchWatchedIds() async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    try {
      final db = ref.read(supabaseDbServiceProvider);
      final list = await db.getWatchlist(user.id);
      final watched = list
          .where((e) => e['is_watched'] == true)
          .map((e) => e['media_id'] as int)
          .toSet();
      if (mounted) setState(() => _watchedIds.addAll(watched));
    } catch (_) {}
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      if (query.trim().isEmpty) {
        setState(() {
          _isSearching = false;
          _gridItems.clear();
          _currentPage = 1;
        });
        _loadMore();
      } else {
        _performSearch(query);
      }
    });
  }

  Future<void> _performSearch(String query) async {
    setState(() {
      _isLoading = true;
      _isSearching = true;
      _gridItems.clear();
    });
    final results = await TmdbService.searchMulti(query);
    // Ignore an answer for text that has changed since.
    if (!mounted || _searchController.text != query) return;
    setState(() {
      _gridItems.addAll(results);
      _isLoading = false;
    });
  }

  void _onScroll() {
    if (_isSearching || _isLoading) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) _loadMore();
  }

  Future<void> _loadMore() async {
    setState(() => _isLoading = true);

    final moodIds = widget.isEditing
        ? HiveService.getProfile().selectedMoodIds
        : ref.read(onboardingProvider).selectedMoodIds;
    List<MediaItem> newItems = [];

    final genreIds = <int>{};
    for (final id in moodIds) {
      final parsed = int.tryParse(id);
      if (parsed != null) {
        genreIds.add(parsed);
      } else {
        final selectedMoods = kMoods.where((m) => m.id == id);
        genreIds.addAll(selectedMoods.expand((m) => m.genreIds));
      }
    }

    if (genreIds.isNotEmpty) {
      final movies = await TmdbService.discoverMovies(
          genreIds: genreIds.toList(), page: _currentPage);
      final tv = await TmdbService.discoverTv(
          genreIds: genreIds.toList(), page: _currentPage);
      newItems
        ..addAll(movies.map(MediaItem.movie))
        ..addAll(tv.map(MediaItem.tv))
        ..shuffle();
    }

    // Fallback if empty
    if (newItems.isEmpty) {
      final results =
          await TmdbService.getPopularMoviesForOnboarding(_currentPage);
      newItems = results.map(MediaItem.movie).toList();
    }

    // A search that started meanwhile owns the grid now.
    if (!mounted || _isSearching) return;

    final shown = _gridItems.map((m) => m.mediaKey).toSet();
    setState(() {
      _gridItems.addAll(newItems.where((m) => shown.add(m.mediaKey)));
      _currentPage++;
      _isLoading = false;
    });
  }

  void _toggle(MediaItem item, List<MediaItem> picks) {
    final notifier = ref.read(onboardingProvider.notifier);
    if (picks.any((m) => m.id == item.id)) {
      notifier.removeTasteMedia(item.id);
    } else if (picks.length >= _maxPicks) {
      showCustomSnackBar(context,
          message: 'You can pick up to $_maxPicks. Remove one first.');
    } else {
      notifier.addTasteMedia(item);
    }
  }

  Future<void> _finish() async {
    setState(() => _isSaving = true);
    final onboarding = ref.read(onboardingProvider);
    try {
      if (onboarding.tasteMedia.isEmpty && _hasFavorites) {
        // Changing only the mood must not wipe the favorites already saved.
        final profile = HiveService.getProfile();
        profile.selectedMoodIds = onboarding.selectedMoodIds;
        await HiveService.saveProfile(profile);
      } else {
        await ref.read(onboardingProvider.notifier).completeOnboarding(
            keepMovieIds: _unloadedMovies, keepTvIds: _unloadedTv);
      }
    } catch (e) {
      // Saved on the phone first, so a failed sync must not block the user.
      debugPrint('Taste sync failed: $e');
    }
    if (!mounted) return;
    ref.read(swipeDeckProvider.notifier).loadDeck();
    widget.isEditing ? context.pop() : context.go('/swipe');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingProvider);
    final picks = state.tasteMedia;
    final kept = _unloadedMovies.length + _unloadedTv.length;
    final remaining = 3 - picks.length - kept;
    final canSave = !_loadingSaved && remaining <= 0;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(LucideIcons.chevronLeft, size: 24),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/onboarding/mood'),
        ),
        // Two lines beside a long action, rather than cut off.
        titleSpacing: 0,
        title: Text(widget.isEditing ? 'YOUR FAVORITES' : 'STEP 02\u00a0/\u00a002',
            maxLines: 2, style: AppTheme.kicker()),
        actions: [
          if (!canSave && !_loadingSaved)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: _isSaving ? null : _finish,
                child: Text(_hasFavorites && picks.isEmpty
                    ? 'Keep my favorites'
                    : widget.isEditing
                        ? 'Save'
                        : 'Skip'),
              ),
            ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(2),
          child: ColoredBox(
            color: AppTheme.pick,
            child: SizedBox(height: 2, width: double.infinity),
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: CustomScrollView(
              controller: _scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                      AppTheme.gutter, 8, AppTheme.gutter, 20),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Pick 3 you already love',
                            style: AppTheme.title(42)),
                        const SizedBox(height: 8),
                        Text('They shape what we show you. Add up to 10.',
                            style: Theme.of(context).textTheme.bodyMedium),
                        const SizedBox(height: 20),
                        ClearableTextField(
                          controller: _searchController,
                          hintText: 'Search movies and TV',
                          onChanged: _onSearchChanged,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_gridItems.isEmpty && !_isLoading)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: StateMessage(
                      title: _isSearching ? 'No matches' : 'Nothing loaded',
                      message: _isSearching
                          ? 'Check the spelling and your connection.'
                          : 'Check your connection and try again.',
                      actionLabel: _isSearching ? null : 'Try again',
                      onAction: _loadMore,
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                        AppTheme.gutter, 0, AppTheme.gutter, 20),
                    sliver: SliverGrid.builder(
                      gridDelegate: posterGrid(context),
                      itemCount: _gridItems.length +
                          (_isLoading ? (_gridItems.isEmpty ? 9 : 3) : 0),
                      itemBuilder: (context, index) {
                        if (index >= _gridItems.length) {
                          return const ShimmerCard();
                        }
                        final item = _gridItems[index];
                        return _PickTile(
                          item: item,
                          selected: picks.any((m) => m.id == item.id),
                          watched: _watchedIds.contains(item.id),
                          onTap: () => _toggle(item, picks),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppTheme.bgSurface,
              border: Border(top: BorderSide(color: AppTheme.line)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppTheme.gutter, 12, AppTheme.gutter, 12),
                child: Row(
                  children: [
                    Expanded(child: _tray(picks)),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 152,
                      child: BusyButton(
                        label: remaining > 0
                            ? 'Pick $remaining more'
                            : widget.isEditing
                                ? 'Save'
                                : 'Start',
                        busy: _isSaving,
                        onPressed: canSave ? _finish : null,
                        // "Pick 3 more" on one line with large text.
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The picks so far, newest first, with empty slots up to three.
  Widget _tray(List<MediaItem> picks) {
    final notifier = ref.read(onboardingProvider.notifier);
    final ordered = picks.length > 3 ? picks.reversed.toList() : picks;
    // Smaller slots on a narrow phone, so all three show.
    final height = MediaQuery.sizeOf(context).width < 360 ? 54.0 : 66.0;
    return SizedBox(
      height: height,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final item in ordered)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Semantics(
                button: true,
                label: 'Remove ${item.title}',
                onTap: () => notifier.removeTasteMedia(item.id),
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => notifier.removeTasteMedia(item.id),
                  child: Poster(item, radius: 6),
                ),
              ),
            ),
          for (var i = picks.length; i < 3; i++)
            Container(
              width: height * 2 / 3,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppTheme.textMuted),
              ),
              child: const Icon(LucideIcons.plus,
                  size: 18, color: AppTheme.textMuted),
            ),
        ],
      ),
    );
  }
}

class _PickTile extends StatelessWidget {
  final MediaItem item;
  final bool selected;
  final bool watched;
  final VoidCallback onTap;

  const _PickTile({
    required this.item,
    required this.selected,
    required this.watched,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      enabled: !watched,
      label: watched ? '${item.title}, already watched' : item.title,
      onTap: watched ? null : onTap,
      excludeSemantics: true,
      child: BouncyTap(
        onTap: watched ? null : onTap,
        haptic: TapHaptic.selection,
        child: SpecularSheen(
          active: selected,
          radius: AppTheme.radiusSmall,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                  opacity: watched ? .35 : 1,
                  child: Poster(item, compact: true)),
              if (watched)
                Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.bgPrimary.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.lineStrong),
                    ),
                    child:
                        Text('Watched', style: AppTheme.text(13, weight: 700)),
                  ),
                ),
              if (selected) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                    border: Border.all(color: AppTheme.pick, width: 2.5),
                  ),
                ),
                const Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: EdgeInsets.all(6),
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: AppTheme.pick,
                      child: Icon(LucideIcons.check,
                          size: 16, color: AppTheme.onPick),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
