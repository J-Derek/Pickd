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
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/media_meta.dart';
import '../../../core/widgets/poster.dart';
import '../../../core/widgets/state_message.dart';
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
  bool _loadingTrailer = true;
  Map<String, List<String>> _watchProviders = {};
  List<MediaItem> _relatedItems = [];
  bool _showFloatingTrailer = false;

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
    final key = _isTv
        ? await TmdbService.getTvTrailerKey(widget.movieId)
        : await TmdbService.getTrailerKey(widget.movieId);
    if (!mounted) return;
    setState(() {
      _trailerKey = key;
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

  Future<void> _openTrailer() async {
    if (_trailerKey == null) return;
    HapticFeedback.mediumImpact();
    final result = await showDialog<String>(
      context: context,
      useSafeArea: false,
      builder: (context) => TrailerFullScreenDialog(videoId: _trailerKey!),
    );
    if (result == 'popout' && mounted) {
      setState(() => _showFloatingTrailer = true);
    }
  }

  Future<void> _toggleSaved(MediaItem item, bool isSaved) async {
    HapticFeedback.mediumImpact();
    final notifier = ref.read(watchlistProvider.notifier);
    if (isSaved) {
      await notifier.remove(item.mediaKey);
    } else {
      await notifier.addMedia(item);
    }
    if (!mounted) return;
    showCustomSnackBar(
      context,
      message: isSaved ? 'Removed from your watchlist' : 'Saved to watchlist',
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
                  },
                )
              else
                const Center(
                    child:
                        CircularProgressIndicator(semanticsLabel: 'Loading')),
              SafeArea(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: IconButton.filled(
                      tooltip: 'Back',
                      style: IconButton.styleFrom(
                        backgroundColor:
                            AppTheme.bgPrimary.withValues(alpha: .75),
                        foregroundColor: AppTheme.textPrimary,
                      ),
                      icon: const Icon(LucideIcons.chevronLeft, size: 26),
                      onPressed: _back,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_showFloatingTrailer && _trailerKey != null)
          FloatingTrailerPlayer(
            videoId: _trailerKey!,
            onClose: () => setState(() => _showFloatingTrailer = false),
            onExpandToFullscreen: () {
              setState(() => _showFloatingTrailer = false);
              _openTrailer();
            },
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
    final withGenres = item.genreIds.isEmpty && original is MediaItem
        ? original
        : item;

    return SingleChildScrollView(
      child: Stack(
        children: [
          _still(item, stillHeight),
          Padding(
            padding: EdgeInsets.only(top: stillHeight - 56, bottom: 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.title, style: AppTheme.title(50)),
                      const SizedBox(height: 10),
                      MediaMeta(item, extra: [
                        if (item.isTv) 'TV series',
                        if (seasons > 0)
                          '$seasons ${seasons == 1 ? 'season' : 'seasons'}',
                        MediaMeta.genres(withGenres),
                      ]),
                      const SizedBox(height: 20),
                      _actions(item, isSaved),
                      if (item.overview.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Text(
                          item.overview,
                          style: AppTheme.text(16,
                              color: AppTheme.textSecondary, height: 1.5),
                        ),
                      ],
                      if (item.isTv) ..._seriesInfo(item),
                      if (_watchProviders.isNotEmpty) ..._whereToWatch(item),
                    ],
                  ),
                ),
                if (_relatedItems.isNotEmpty) ..._related(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Wide still that fades into the page. Without one, the whole poster.
  Widget _still(MediaItem item, double height) {
    if (item.backdropPath == null) {
      return SafeArea(
        child: SizedBox(
          height: height - 110,
          width: double.infinity,
          child: Center(child: Poster(item)),
        ),
      );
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

  Widget _actions(MediaItem item, bool isSaved) {
    const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 12);
    return Row(
      children: [
        if (_loadingTrailer || _trailerKey != null) ...[
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(padding: padding),
              onPressed: _trailerKey == null ? null : _openTrailer,
              icon: const Icon(Icons.play_arrow_rounded, size: 24),
              label: const Text('Play trailer', textAlign: TextAlign.center),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Semantics(
            toggled: isSaved,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                padding: padding,
                backgroundColor: isSaved ? AppTheme.pick : AppTheme.bgElevated,
                foregroundColor:
                    isSaved ? AppTheme.onPick : AppTheme.textPrimary,
              ),
              onPressed: () => _toggleSaved(item, isSaved),
              icon: Icon(
                  isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  size: 22),
              label: Text(isSaved ? 'Saved' : 'Save'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 12),
        child: Semantics(
          header: true,
          child: Text(text, style: Theme.of(context).textTheme.titleLarge),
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
    final facts = {
      'Status': status,
      if (start > 0)
        'Aired': status.toLowerCase().contains('returning')
            ? '$start to now'
            : end > start
                ? '$start to $end'
                : '$start',
      'Created by': (item.createdBy ?? const []).join(', '),
      'Network': (item.networks ?? const []).join(', '),
    }..removeWhere((_, value) => value.isEmpty);

    return [
      const SizedBox(height: 20),
      Material(
        color: AppTheme.bgElevated.withValues(alpha: .8),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          title: const Text('Seasons and episodes'),
          subtitle: episodes == 0
              ? null
              : Text([
                  '$episodes ${episodes == 1 ? 'episode' : 'episodes'}',
                  if (runtime > 0) 'about $runtime min each',
                ].join(', ')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () =>
              context.push('/tv/${item.id}/seasons', extra: item.title),
        ),
      ),
      if (facts.isNotEmpty) const SizedBox(height: 16),
      for (final MapEntry(:key, :value) in facts.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: '$key  ',
                  style: AppTheme.text(16, color: AppTheme.textMuted)),
              TextSpan(text: value),
            ]),
            style: AppTheme.text(16),
          ),
        ),
    ];
  }

  List<Widget> _whereToWatch(MediaItem item) {
    const labels = {'flatrate': 'Stream', 'rent': 'Rent', 'buy': 'Buy'};
    final link = item.watchProviderLink;
    return [
      _heading('Where to watch'),
      for (final MapEntry(:key, :value) in labels.entries)
        if (_watchProviders[key] case final names?) ...[
          Text(value, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (final name in names)
                link == null
                    ? Chip(label: Text(name))
                    : ActionChip(
                        label: Text(name),
                        onPressed: () => _openProvider(link),
                      ),
            ],
          ),
          const SizedBox(height: 8),
        ],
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
              onTap: () =>
                  context.push('/movie/${related.id}', extra: related),
            );
          },
        ),
      ),
    ];
  }
}
