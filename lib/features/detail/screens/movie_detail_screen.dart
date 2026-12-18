import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/widgets/ambient_backdrop.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/media_meta.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/poster.dart';
import '../../../core/widgets/state_message.dart';
import '../../watchlist/providers/watched_vault_provider.dart';
import '../../watchlist/providers/watchlist_provider.dart';
import '../widgets/floating_trailer_player.dart';
import '../widgets/trailer_fullscreen_dialog.dart';

/// Detail screen for any MediaItem — works for both movies and TV series.
class MovieDetailScreen extends ConsumerStatefulWidget {
  final int movieId;
  final Object? movieExtra;

  const MovieDetailScreen({
    super.key,
    required this.movieId,
    this.movieExtra,
  });

  @override
  ConsumerState<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends ConsumerState<MovieDetailScreen> {
  MediaItem? _item;
  bool _failed = false;
  String? _trailerKey;
  List<MediaVideo> _videos = const [];
  double _trailerStartSeconds = 0;
  bool _loadingTrailer = true;
  Map<String, List<String>> _watchProviders = {};
  List<MediaItem> _relatedItems = [];
  MediaCredits _credits = const MediaCredits();
  bool _showFloatingTrailer = false;
  bool _expandedOverview = false;

  bool get _isTv => _item?.isTv ?? false;

  @override
  void initState() {
    super.initState();
    if (widget.movieExtra is MediaItem) {
      _item = widget.movieExtra as MediaItem;
    }
    _fetchDetails();
    _fetchTrailer();
    _fetchWatchProviders();
    _fetchRelated();
    _fetchCredits();
  }

  Future<void> _fetchDetails() async {
    MediaItem? details;
    if (_isTv) {
      final show = await TmdbService.getTvDetails(widget.movieId);
      if (show != null) details = MediaItem.tv(show);
    } else {
      final movie = await TmdbService.getMovieDetails(widget.movieId);
      if (movie != null) details = MediaItem.movie(movie);
    }
    if (!mounted) return;
    setState(() {
      _item = details ?? _item;
      _failed = _item == null;
    });
  }

  Future<void> _fetchTrailer() async {
    final videos = await TmdbService.getVideos(widget.movieId, isTv: _isTv);
    if (!mounted) return;
    setState(() {
      _videos = videos;
      _trailerKey = videos.firstOrNull?.key;
      _loadingTrailer = false;
    });
  }

  Future<void> _fetchWatchProviders() async {
    final providers = _isTv
        ? await TmdbService.getTvWatchProviders(widget.movieId)
        : await TmdbService.getMovieWatchProviders(widget.movieId);
    if (mounted) setState(() => _watchProviders = providers);
  }

  Future<void> _fetchRelated() async {
    final related = _isTv
        ? (await TmdbService.getTvRecommendations(widget.movieId))
            .map(MediaItem.tv)
        : (await TmdbService.getRecommendations(widget.movieId))
            .map(MediaItem.movie);
    if (!mounted) return;
    setState(() {
      _relatedItems = related
          .where((i) => i.posterPath != null && i.id != widget.movieId)
          .toList();
    });
  }

  Future<void> _fetchCredits() async {
    final credits = await TmdbService.getCredits(widget.movieId, isTv: _isTv);
    if (mounted) setState(() => _credits = credits);
  }

  Future<void> _openTrailer({String? videoId, double startSeconds = 0}) async {
    final key = videoId ?? _trailerKey;
    if (key == null) return;
    if (_showFloatingTrailer) {
      setState(() => _showFloatingTrailer = false);
    }
    HapticFeedback.mediumImpact();
    final result = await showDialog<(String, double)>(
      context: context,
      useSafeArea: false,
      builder: (context) => TrailerFullScreenDialog(
        videoId: key,
        title: _item?.title,
        startSeconds: startSeconds,
      ),
    );
    if (!mounted) return;
    if (result != null && result.$1 == 'popout') {
      setState(() {
        _trailerKey = key;
        _trailerStartSeconds = result.$2;
        _showFloatingTrailer = true;
      });
    }
  }

  Future<void> _toggleSaved(MediaItem item, bool isSaved) async {
    HapticFeedback.mediumImpact();
    final notifier = ref.read(watchlistProvider.notifier);
    if (isSaved) {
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
      message: isSaved ? 'Removed from your watchlist' : 'Saved to watchlist',
      isSuccess: true,
    );
  }

  Future<void> _toggleWatched(
      MediaItem item, bool isWatched, bool isSaved) async {
    HapticFeedback.mediumImpact();
    final vault = ref.read(watchedVaultProvider.notifier);
    if (isWatched) {
      await vault.remove(item.mediaKey);
    } else {
      if (isSaved) {
        await ref.read(watchlistProvider.notifier).remove(item.mediaKey);
      }
      await vault.addMedia(item);
    }
    if (!mounted) return;
    showCustomSnackBar(
      context,
      message: isWatched ? 'Removed from Watched' : 'Marked as watched',
      isSuccess: true,
    );
  }

  Future<void> _openProvider(String link) async {
    final uri = Uri.parse(link);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      showCustomSnackBar(context,
          message: 'Could not open that link', isError: true);
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go('/swipe');

  @override
  Widget build(BuildContext context) {
    final item = _item;
    return Stack(
      children: [
        Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (item != null) ...[
                AmbientBackdrop(
                    imageUrl: item.posterPath == null ? null : item.posterUrl),
                _content(item),
              ] else if (_failed)
                StateMessage(
                  title: 'This title did not load',
                  message: 'Check your connection and try again.',
                  actionLabel: 'Try again',
                  onAction: () {
                    setState(() => _failed = false);
                    _fetchDetails();
                    _fetchTrailer();
                    _fetchWatchProviders();
                    _fetchRelated();
                    _fetchCredits();
                  },
                )
              else
                const Center(
                    child:
                        CircularProgressIndicator(semanticsLabel: 'Loading')),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        button: true,
                        label: 'Back',
                        onTap: _back,
                        excludeSemantics: true,
                        child: Tooltip(
                          message: 'Back',
                          child: BouncyTap(
                            onTap: _back,
                            haptic: TapHaptic.selection,
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color:
                                    AppTheme.bgPrimary.withValues(alpha: 0.72),
                                borderRadius:
                                    BorderRadius.circular(AppTheme.radius),
                                border: Border.all(color: AppTheme.lineStrong),
                              ),
                              child: const Icon(LucideIcons.chevronLeft,
                                  size: 22, color: AppTheme.textPrimary),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_showFloatingTrailer && _trailerKey != null)
          FloatingTrailerPlayer(
            videoId: _trailerKey!,
            startSeconds: _trailerStartSeconds,
            onClose: () => setState(() {
              _showFloatingTrailer = false;
              _trailerStartSeconds = 0;
            }),
            onExpandToFullscreen: (pos) =>
                _openTrailer(videoId: _trailerKey, startSeconds: pos),
          ),
      ],
    );
  }

  Widget _content(MediaItem item) {
    final size = MediaQuery.sizeOf(context);
    final stillHeight =
        (size.width * .8).clamp(0.0, size.height * .5).toDouble();
    final isSaved = ref.watch(isInWatchlistProvider(item.mediaKey));
    final seasons = item.numberOfSeasons ?? 0;
    final original = widget.movieExtra;
    // The detail response has no genre ids, the deck's copy does.
    final withGenres =
        item.genreIds.isEmpty && original is MediaItem ? original : item;

    return SingleChildScrollView(
      child: Stack(
        children: [
          _still(item, stillHeight),
          Padding(
            padding: EdgeInsets.only(
              top: item.backdropPath == null
                  ? MediaQuery.paddingOf(context).top + 68
                  : stillHeight - 76,
              bottom: 40,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          SizedBox(
                            width: 92,
                            child: Poster(
                              item,
                              radius: AppTheme.radiusSmall,
                              elevated: true,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.title, style: AppTheme.title(34)),
                                const SizedBox(height: 8),
                                MediaMeta(item, extra: [
                                  if (item.isTv) 'TV series',
                                  if (seasons > 0)
                                    '$seasons ${seasons == 1 ? 'season' : 'seasons'}',
                                ]),
                                if (MediaMeta.genres(withGenres)
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final g
                                          in MediaMeta.genres(withGenres)
                                              .split(', '))
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: AppTheme.bgElevated,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            border: Border.all(
                                                color: AppTheme.line),
                                          ),
                                          child: Text(g,
                                              style: AppTheme.text(12,
                                                  weight: 600,
                                                  color:
                                                      AppTheme.textSecondary)),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _actions(item, isSaved),
                      if (item.overview.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Text(
                          item.overview,
                          maxLines: _expandedOverview ? null : 4,
                          overflow: _expandedOverview
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                          style: AppTheme.text(15,
                              color: AppTheme.textSecondary, height: 1.5),
                        ),
                        if (item.overview.length > 180)
                          TextButton(
                            onPressed: () => setState(
                                () => _expandedOverview = !_expandedOverview),
                            style: TextButton.styleFrom(
                              foregroundColor: AppTheme.pick,
                              padding: EdgeInsets.zero,
                              alignment: Alignment.centerLeft,
                            ),
                            child: Text(
                                _expandedOverview ? 'Show less' : 'Read more'),
                          ),
                      ],
                      if (item.isTv)
                        ..._seriesInfo(item)
                      else if (_credits.director case final director?) ...[
                        const SizedBox(height: 20),
                        _factsCard([('DIRECTOR', director)]),
                      ],
                      if (_watchProviders.isNotEmpty) ..._whereToWatch(item),
                    ],
                  ),
                ),
                if (_credits.cast.isNotEmpty) ..._castStrip(),
                if (_videos.length > 1) ..._trailersStrip(),
                if (_relatedItems.isNotEmpty) ..._related(),
              ],
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 12,
            right: 12,
            child: _seenButton(item),
          ),
        ],
      ),
    );
  }

  /// Wide still that fades into the page. When missing, leaves room for the
  /// corner controls so the hero lockup poster is not duplicated.
  Widget _still(MediaItem item, double height) {
    if (item.backdropPath == null) {
      return SizedBox(height: MediaQuery.paddingOf(context).top + 72);
    }
    return ExcludeSemantics(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [.45, .95],
          colors: [Colors.white, Colors.transparent],
        ).createShader(rect),
        child: CachedNetworkImage(
          imageUrl: item.backdropUrl,
          height: height,
          width: double.infinity,
          fit: BoxFit.cover,
          errorWidget: (_, __, ___) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _seenButton(MediaItem item) {
    final isWatched =
        ref.watch(watchedVaultProvider).any((w) => w.mediaKey == item.mediaKey);
    final isSaved = ref.watch(isInWatchlistProvider(item.mediaKey));
    final label = isWatched ? 'Marked as watched' : 'Seen it';
    return Semantics(
      button: true,
      toggled: isWatched,
      label: label,
      onTap: () => _toggleWatched(item, isWatched, isSaved),
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: BouncyTap(
          onTap: () => _toggleWatched(item, isWatched, isSaved),
          haptic: TapHaptic.medium,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: isWatched
                  ? Color.alphaBlend(AppTheme.pickTint, AppTheme.bgPrimary)
                  : AppTheme.bgPrimary.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(AppTheme.radius),
              border: Border.all(
                color: isWatched ? AppTheme.pick : AppTheme.lineStrong,
                width: isWatched ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isWatched ? LucideIcons.check : LucideIcons.eye,
                  size: 20,
                  color: isWatched ? AppTheme.pick : AppTheme.textPrimary,
                ),
                const SizedBox(width: 8),
                Text(
                  isWatched ? 'Watched' : 'Seen it',
                  style: AppTheme.text(
                    14,
                    weight: 700,
                    color: isWatched ? AppTheme.pick : AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _actions(MediaItem item, bool isSaved) {
    return Row(
      children: [
        if (_loadingTrailer || _trailerKey != null) ...[
          Expanded(
            flex: 3,
            child: Semantics(
              button: true,
              enabled: _trailerKey != null,
              label: 'Play trailer',
              onTap: _trailerKey == null ? null : _openTrailer,
              excludeSemantics: true,
              child: BouncyTap(
                onTap: _trailerKey == null ? null : _openTrailer,
                haptic: TapHaptic.medium,
                child: Container(
                  height: 50,
                  decoration: ShapeDecoration(
                    color: _trailerKey == null
                        ? AppTheme.bgElevated
                        : AppTheme.textPrimary,
                    shape: const StadiumBorder(),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.play_arrow_rounded,
                        size: 22,
                        color: _trailerKey == null
                            ? AppTheme.textMuted
                            : AppTheme.bgPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Play trailer',
                        style: AppTheme.text(
                          15,
                          weight: 700,
                          color: _trailerKey == null
                              ? AppTheme.textMuted
                              : AppTheme.bgPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          flex: 2,
          child: Semantics(
            toggled: isSaved,
            button: true,
            label: isSaved ? 'Saved' : 'Save',
            onTap: () => _toggleSaved(item, isSaved),
            excludeSemantics: true,
            child: BouncyTap(
              onTap: () => _toggleSaved(item, isSaved),
              haptic: TapHaptic.medium,
              child: SpecularSheen(
                active: isSaved,
                radius: 25,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 50,
                  decoration: ShapeDecoration(
                    color: isSaved ? AppTheme.pickTint : AppTheme.bgElevated,
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: isSaved ? AppTheme.pick : AppTheme.lineStrong,
                        width: isSaved ? 1.5 : 1,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isSaved
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        size: 20,
                        color: isSaved ? AppTheme.pick : AppTheme.textPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isSaved ? 'Saved' : 'Save',
                        style: AppTheme.text(
                          15,
                          weight: 700,
                          color: isSaved ? AppTheme.pick : AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 10),
        child: Semantics(
          header: true,
          child: Text(text.toUpperCase(), style: AppTheme.kicker()),
        ),
      );

  List<Widget> _seriesInfo(MediaItem item) {
    final status = item.status ?? '';
    final start = item.year;
    final end = int.tryParse((item.lastAirDate ?? '').split('-').first) ?? 0;
    final runtimes = item.episodeRunTime ?? const <int>[];
    final runtime = runtimes.isEmpty
        ? 0
        : (runtimes.reduce((a, b) => a + b) / runtimes.length).round();
    final episodes = item.numberOfEpisodes ?? 0;
    final facts = [
      if (status.isNotEmpty) ('STATUS', status),
      if (start > 0)
        (
          'AIRED',
          status.toLowerCase().contains('returning')
              ? '$start to now'
              : end > start
                  ? '$start to $end'
                  : '$start'
        ),
      if ((item.createdBy ?? const []).isNotEmpty)
        ('CREATED BY', item.createdBy!.join(', ')),
      if ((item.networks ?? const []).isNotEmpty)
        ('NETWORK', item.networks!.join(', ')),
    ];

    return [
      const SizedBox(height: 20),
      BouncyTap(
        onTap: () => context.push('/tv/${item.id}/seasons', extra: item.title),
        haptic: TapHaptic.selection,
        child: CinemaSurface(
          topSheen: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Seasons and episodes',
                        style: AppTheme.text(16, weight: 700)),
                    if (episodes > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        [
                          '$episodes ${episodes == 1 ? 'episode' : 'episodes'}',
                          if (runtime > 0) 'about $runtime min each',
                        ].join(' · '),
                        style: AppTheme.text(13, color: AppTheme.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(LucideIcons.chevronRight,
                  size: 18, color: AppTheme.textSecondary),
            ],
          ),
        ),
      ),
      if (facts.isNotEmpty) ...[
        const SizedBox(height: 12),
        _factsCard(facts),
      ],
    ];
  }

  Widget _factsCard(List<(String, String)> facts) => SizedBox(
        width: double.infinity,
        child: CinemaSurface(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 24,
            runSpacing: 14,
            children: [
              for (final (label, value) in facts)
                SizedBox(
                  width: facts.length == 1 ? double.infinity : 132,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: AppTheme.kicker()),
                      const SizedBox(height: 4),
                      Text(value, style: AppTheme.text(14, weight: 600)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );

  List<Widget> _castStrip() {
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
        child: _heading('Cast'),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final person in _credits.cast)
              MergeSemantics(
                child: SizedBox(
                  width: 92,
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        foregroundDecoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppTheme.line),
                        ),
                        child: ClipOval(child: _portrait(person)),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        person.name,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.text(12.5, weight: 600),
                      ),
                      if (person.character.isNotEmpty)
                        Text(
                          person.character,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style:
                              AppTheme.text(12, color: AppTheme.textSecondary),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _portrait(CastMember person) {
    const fallback = ColoredBox(
      color: AppTheme.bgElevated,
      child: Center(
        child: Icon(LucideIcons.user, size: 22, color: AppTheme.textMuted),
      ),
    );
    if (person.photoUrl == null) return fallback;
    return CachedNetworkImage(
      imageUrl: person.photoUrl!,
      fit: BoxFit.cover,
      placeholder: (_, __) => fallback,
      errorWidget: (_, __, ___) => fallback,
    );
  }

  List<Widget> _whereToWatch(MediaItem item) {
    const labels = {'flatrate': 'Stream', 'rent': 'Rent', 'buy': 'Buy'};
    final link = item.watchProviderLink;
    final groups = [
      for (final MapEntry(:key, :value) in labels.entries)
        if (_watchProviders[key] case final names?) (value, names),
    ];
    return [
      _heading('Where to watch'),
      SizedBox(
        width: double.infinity,
        child: CinemaSurface(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < groups.length; i++) ...[
                if (i > 0) const SizedBox(height: 14),
                Text(groups[i].$1.toUpperCase(), style: AppTheme.kicker()),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final name in groups[i].$2)
                      link == null
                          ? Chip(label: Text(name))
                          : ActionChip(
                              label: Text(name),
                              onPressed: () => _openProvider(link),
                            ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _trailersStrip() {
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
        child: _heading('Trailers & clips'),
      ),
      SizedBox(
        height: 152,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
          itemCount: _videos.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final v = _videos[index];
            return SizedBox(
              width: 196,
              child: BouncyTap(
                onTap: () => _openTrailer(videoId: v.key),
                haptic: TapHaptic.light,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 110,
                      foregroundDecoration: BoxDecoration(
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusSmall),
                        border: Border.all(color: AppTheme.line),
                      ),
                      child: ClipRRect(
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusSmall),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CachedNetworkImage(
                              imageUrl: v.thumbnailUrl,
                              fit: BoxFit.cover,
                              placeholder: (_, __) =>
                                  const ColoredBox(color: AppTheme.bgSurface),
                              errorWidget: (_, __, ___) =>
                                  const ColoredBox(color: AppTheme.bgElevated),
                            ),
                            Center(
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: AppTheme.bgPrimary
                                      .withValues(alpha: 0.78),
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: AppTheme.lineStrong),
                                ),
                                child: const Icon(Icons.play_arrow_rounded,
                                    size: 22, color: AppTheme.textPrimary),
                              ),
                            ),
                            Positioned(
                              top: 6,
                              left: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.bgPrimary
                                      .withValues(alpha: 0.84),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppTheme.line),
                                ),
                                child: Text(v.type.toUpperCase(),
                                    style: AppTheme.kicker(index == 0
                                        ? AppTheme.pick
                                        : AppTheme.textSecondary)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      v.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.text(12.5, weight: 600),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _related() {
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
        child: _heading('More like this'),
      ),
      SizedBox(
        height: 180,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
          itemCount: _relatedItems.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final related = _relatedItems[index];
            return PosterButton(
              related,
              onTap: () => context.push('/movie/${related.id}', extra: related),
            );
          },
        ),
      ),
    ];
  }
}
