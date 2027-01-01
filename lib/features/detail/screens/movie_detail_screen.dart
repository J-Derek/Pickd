import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/omdb_service.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/utils/tv_commitment.dart';
import '../../../core/widgets/ambient_backdrop.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/media_meta.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/poster.dart';
import '../../../core/widgets/state_message.dart';
import '../../swipe/providers/swipe_provider.dart';
import '../../watchlist/providers/watched_vault_provider.dart';
import '../../watchlist/providers/watchlist_provider.dart';
import '../widgets/floating_trailer_player.dart';
import '../widgets/trailer_fullscreen_dialog.dart';

/// Groups for "Where to watch": Stream, then Rent and Buy. Rent and Buy often
/// list the same shops, so when they match they become one "Rent or buy" group.
List<(String, List<String>)> watchGroups(Map<String, List<String>> providers) {
  final rent = providers['rent'];
  final buy = providers['buy'];
  final sameShops =
      rent != null && buy != null && setEquals(rent.toSet(), buy.toSet());
  return [
    if (providers['flatrate'] case final names?) ('Stream', names),
    if (rent != null && sameShops) ('Rent or buy', rent),
    if (rent != null && !sameShops) ('Rent', rent),
    if (buy != null && !sameShops) ('Buy', buy),
  ];
}

/// A provider name. Drawn 40 high inside a 48 high tap area, so rows sit 8 apart
/// like the chips do.
class _ProviderChip extends StatelessWidget {
  final String name;
  final bool stream;
  final VoidCallback? onTap;

  const _ProviderChip({required this.name, required this.stream, this.onTap});

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: stream ? AppTheme.pickTint : AppTheme.bgElevated,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: stream ? AppTheme.pickMuted : AppTheme.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Flexible so a long shop name at large text ellipsises instead of overflowing.
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.text(13,
                    weight: 600,
                    color: stream ? AppTheme.pick : AppTheme.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return body;
    return Semantics(
      button: true,
      label: name,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: body,
      ),
    );
  }
}

/// Scores from other sites, side by side.
class OutsideRatings extends StatelessWidget {
  final List<OutsideRating> ratings;

  const OutsideRatings(this.ratings, {super.key});

  @override
  Widget build(BuildContext context) => CinemaSurface(
        padding: const EdgeInsets.all(16),
        child: Row(
          // The scores stay on one line, however many lines a name takes.
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final r in ratings)
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    children: [
                      Text(r.score, maxLines: 1, style: AppTheme.title(22)),
                      const SizedBox(height: 4),
                      Text(
                        r.source,
                        textAlign: TextAlign.center,
                        style:
                            AppTheme.text(12, color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
}

/// Seen it, or Watched once marked. Watches the vault itself, so the page does
/// not rebuild when it changes.
class _SeenItButton extends ConsumerWidget {
  final MediaItem item;
  final void Function(bool isWatched, bool isSaved) onToggle;

  const _SeenItButton({required this.item, required this.onToggle});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isWatched =
        ref.watch(watchedVaultProvider).any((w) => w.mediaKey == item.mediaKey);
    final isSaved = ref.watch(isInWatchlistProvider(item.mediaKey));
    final label = isWatched ? 'Watched' : 'Seen it';
    void tap() => onToggle(isWatched, isSaved);
    return Semantics(
      button: true,
      toggled: isWatched,
      label: label,
      onTap: tap,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: BouncyTap(
          onTap: tap,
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
              mainAxisSize: MainAxisSize.min,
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
}

/// Detail screen for any MediaItem — works for both movies and TV series.
/// Calls [onDone] once the page has finished sliding in. A widget of its own, so
/// the page itself does not listen to its route and rebuild when it is covered.
class _SlideEnd extends StatefulWidget {
  final VoidCallback onDone;

  const _SlideEnd(this.onDone);

  @override
  State<_SlideEnd> createState() => _SlideEndState();
}

class _SlideEndState extends State<_SlideEnd> {
  bool _watching = false;
  Animation<double>? _slide;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_watching) return;
    _watching = true;
    final route = ModalRoute.of(context);
    // After the frame: on the first one a route with a Hero reads as finished.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final slide = route?.animation;
      if (slide == null || slide.isCompleted) return widget.onDone();
      _slide = slide..addStatusListener(_onStatus);
    });
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) widget.onDone();
  }

  @override
  void dispose() {
    _slide?.removeStatusListener(_onStatus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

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
  List<OutsideRating> _ratings = const [];
  bool _showFloatingTrailer = false;
  bool _expandedOverview = false;

  bool get _isTv => _item?.isTv ?? false;

  /// The detail response has no genre ids, the deck's copy does.
  String _genresOf(MediaItem item) {
    final original = widget.movieExtra;
    return MediaMeta.genres(
        item.genreIds.isEmpty && original is MediaItem ? original : item);
  }

  // Drives the top bar only, so the page does not rebuild on every scroll tick.
  final _scroll = ScrollController();
  final _scrolled = ValueNotifier<bool>(false);

  // The page is not built and drawn while it slides in: what the requests
  // return, the wide still and the glow all wait until the slide has ended.
  bool _arrived = false;
  bool _preloaded = false;
  final _held = <VoidCallback>[];

  void _show(VoidCallback change) {
    if (!mounted) return;
    if (_arrived) return setState(change);
    _held.add(change);
  }

  void _arrive() {
    if (!mounted || _arrived) return;
    setState(() {
      _arrived = true;
      for (final change in _held) {
        change();
      }
      _held.clear();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_preloaded) return;
    _preloaded = true;
    _preloadStill();
  }

  /// Starts the still downloading during the slide, as showing it used to.
  void _preloadStill() {
    final item = _item;
    if (item?.backdropPath == null) return;
    final pixels = _stillPixels(_stillHeight());
    precacheImage(
      ResizeImage(
          CachedNetworkImageProvider(sizedBackdrop(item!.backdropUrl, pixels)),
          width: pixels),
      context,
      // The still shows nothing when its picture fails.
      onError: (_, __) {},
    );
  }

  double _stillHeight() {
    final size = MediaQuery.sizeOf(context);
    return (size.width * .8).clamp(0.0, size.height * .5).toDouble();
  }

  // The 16:9 picture is cropped at the sides when the box is taller.
  int _stillPixels(double height) => pixelsFor(
      context, math.max(MediaQuery.sizeOf(context).width, height * 16 / 9));

  @override
  void initState() {
    super.initState();
    if (widget.movieExtra is MediaItem) {
      _item = widget.movieExtra as MediaItem;
    }
    _scroll.addListener(_onScroll);
    _fetchDetails();
    _fetchTrailer();
    _fetchWatchProviders();
    _fetchRelated();
    _fetchCredits();
    _fetchRatings();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _scrolled.dispose();
    super.dispose();
  }

  void _onScroll() {
    final scrolled = _scroll.offset > 40;
    if (scrolled != _scrolled.value) _scrolled.value = scrolled;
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
    _show(() {
      _item = details ?? _item;
      _failed = _item == null;
    });
  }

  Future<void> _fetchTrailer() async {
    final videos = await TmdbService.getVideos(widget.movieId, isTv: _isTv);
    _show(() {
      _videos = videos;
      _trailerKey = videos.firstOrNull?.key;
      _loadingTrailer = false;
    });
  }

  Future<void> _fetchWatchProviders() async {
    final region = HiveService.getWatchRegion();
    final providers = _isTv
        ? await TmdbService.getTvWatchProviders(widget.movieId, region: region)
        : await TmdbService.getMovieWatchProviders(widget.movieId,
            region: region);
    _show(() => _watchProviders = providers);
  }

  Future<void> _fetchRelated() async {
    final related = _isTv
        ? (await TmdbService.getTvRecommendations(widget.movieId))
            .map(MediaItem.tv)
        : (await TmdbService.getRecommendations(widget.movieId))
            .map(MediaItem.movie);
    _show(() {
      _relatedItems = related
          .where((i) => i.posterPath != null && i.id != widget.movieId)
          .toList();
    });
  }

  Future<void> _fetchCredits() async {
    final credits = await TmdbService.getCredits(widget.movieId, isTv: _isTv);
    _show(() => _credits = credits);
  }

  Future<void> _fetchRatings() async {
    final ratings = await OmdbService.ratings(widget.movieId, isTv: _isTv);
    _show(() => _ratings = ratings);
  }

  Future<void> _openTrailer({String? videoId, double startSeconds = 0}) async {
    final key = videoId ?? _trailerKey;
    final item = _item;
    if (key == null || item == null) return;
    if (_showFloatingTrailer) {
      setState(() => _showFloatingTrailer = false);
    }
    HapticFeedback.mediumImpact();
    final result = await showDialog<(String, double)>(
      context: context,
      useSafeArea: false,
      builder: (context) => TrailerFullScreenDialog(
        videoId: key,
        item: item,
        genres: _genresOf(item),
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
      ref.read(swipeDeckProvider.notifier).removeMedia(item.mediaKey);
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
      ref.read(swipeDeckProvider.notifier).removeMedia(item.mediaKey);
    }
    if (!mounted) return;
    showCustomSnackBar(
      context,
      message: isWatched ? 'Removed from Watched' : 'Added to Watched',
      isSuccess: true,
    );
  }

  Uri _personUrl(String name, {int? id}) => id != null
      ? Uri.parse('https://www.themoviedb.org/person/$id')
      : Uri.https('www.themoviedb.org', '/search/person', {'query': name});

  Uri _tmdbMediaUrl(MediaItem item) => Uri.parse(
      'https://www.themoviedb.org/${item.isTv ? 'tv' : 'movie'}/${item.id}');

  Uri _tmdbWatchUrl(MediaItem item) => Uri.parse(
      'https://www.themoviedb.org/${item.isTv ? 'tv' : 'movie'}/${item.id}/watch?locale=${HiveService.getWatchRegion()}');

  Uri _networkUrl(String name) =>
      Uri.https('www.themoviedb.org', '/search/network', {'query': name});

  Future<void> _openExternalUrl(Uri uri) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        showCustomSnackBar(context,
            message: 'Could not open that link', isError: true);
      }
    } catch (_) {
      if (mounted) {
        showCustomSnackBar(context,
            message: 'Could not open that link', isError: true);
      }
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go('/swipe');

  /// Back on the left, Seen it on the right. Transparent over the picture with
  /// a scrim behind the status bar; solid with the title once the page scrolls.
  Widget _topBar(MediaItem? item) {
    return ValueListenableBuilder<bool>(
      valueListenable: _scrolled,
      builder: (context, scrolled, _) => DecoratedBox(
        decoration: BoxDecoration(
          color: scrolled ? AppTheme.bgPrimary : null,
          gradient: scrolled
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppTheme.bgPrimary.withValues(alpha: 0.85),
                    AppTheme.bgPrimary.withValues(alpha: 0),
                  ],
                ),
          border: scrolled
              ? const Border(bottom: BorderSide(color: AppTheme.line))
              : null,
        ),
        child: Padding(
          padding:
              EdgeInsets.fromLTRB(12, MediaQuery.paddingOf(context).top + 4, 12, 8),
          child: Row(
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
                        color: AppTheme.bgPrimary.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(AppTheme.radius),
                        border: Border.all(color: AppTheme.lineStrong),
                      ),
                      child: const Icon(LucideIcons.chevronLeft,
                          size: 22, color: AppTheme.textPrimary),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: scrolled && item != null
                    ? Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.text(16, weight: 700),
                      )
                    : const SizedBox.shrink(),
              ),
              if (item != null) ...[
                const SizedBox(width: 12),
                _SeenItButton(
                  item: item,
                  onToggle: (isWatched, isSaved) =>
                      _toggleWatched(item, isWatched, isSaved),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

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
                    imageUrl: !_arrived || item.posterPath == null
                        ? null
                        : item.posterUrl),
                RepaintBoundary(child: _content(item)),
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
                    _fetchRatings();
                  },
                )
              else
                const Center(
                    child:
                        CircularProgressIndicator(semanticsLabel: 'Loading')),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _topBar(item),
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
        if (!_arrived) _SlideEnd(_arrive),
      ],
    );
  }

  Widget _content(MediaItem item) {
    final stillHeight = _stillHeight();
    final isSaved = ref.watch(isInWatchlistProvider(item.mediaKey));
    final genres = _genresOf(item);

    return SingleChildScrollView(
      controller: _scroll,
      // Scrolling then only moves what is already drawn.
      child: RepaintBoundary(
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
                              child: Semantics(
                                button: true,
                                label: 'Open ${item.title} on TMDB',
                                onTap: () => _openExternalUrl(_tmdbMediaUrl(item)),
                                excludeSemantics: true,
                                child: BouncyTap(
                                  onTap: () =>
                                      _openExternalUrl(_tmdbMediaUrl(item)),
                                  haptic: TapHaptic.selection,
                                  child: Poster(
                                    item,
                                    radius: AppTheme.radiusSmall,
                                    elevated: true,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.title, style: AppTheme.title(34)),
                                  const SizedBox(height: 8),
                                  MediaMeta(item,
                                      // Also not before the slide ends when
                                      // the item came with one.
                                      ageRating:
                                          _arrived ? item.certification : null,
                                      extra: [
                                    if (item.isTv) ...[
                                      'TV series',
                                      item.lengthLabel,
                                    ],
                                  ]),
                                  if (genres.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        for (final g in genres.split(', '))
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
                          _overview(item.overview),
                        ],
                        if (_ratings.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          OutsideRatings(_ratings),
                        ],
                        if (item.isTv)
                          ..._seriesInfo(item)
                        else if (_credits.director case final director?) ...[
                          const SizedBox(height: 20),
                          _factsCard([
                            (
                              'DIRECTOR',
                              director,
                              _credits.directors.isEmpty
                                  ? () => _openExternalUrl(_personUrl(director))
                                  : () => _openExternalUrl(_personUrl(
                                        _credits.directors.first.name,
                                        id: _credits.directors.first.id,
                                      )),
                            ),
                          ]),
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
          ],
        ),
      ),
    );
  }

  /// Wide still that fades into the page. When missing, leaves room for the
  /// corner controls so the hero lockup poster is not duplicated.
  Widget _still(MediaItem item, double height) {
    if (item.backdropPath == null) {
      return SizedBox(height: MediaQuery.paddingOf(context).top + 72);
    }
    final pixels = _stillPixels(height);
    final still = ExcludeSemantics(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [.45, .95],
          colors: [Colors.white, Colors.transparent],
        ).createShader(rect),
        child: CachedNetworkImage(
          fadeInDuration: kPictureFade,
          fadeOutDuration: kPictureFade,
          fadeOutCurve: Curves.easeIn,
          imageUrl: sizedBackdrop(item.backdropUrl, pixels),
          memCacheWidth: pixels,
          height: height,
          width: double.infinity,
          fit: BoxFit.cover,
          errorWidget: (_, __, ___) => const SizedBox.shrink(),
        ),
      ),
    );
    // Fades in even when the picture is in memory and would just appear.
    return AnimatedSwitcher(
      duration: kPictureFade,
      child:
          _arrived ? still : SizedBox(width: double.infinity, height: height),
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
          child: Text(text.toUpperCase(),
              style: AppTheme.kicker(AppTheme.textSecondary)),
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
    final facts = <(String, String, VoidCallback?)>[
      if (status.isNotEmpty) ('STATUS', status, null),
      if (start > 0)
        (
          'AIRED',
          status.toLowerCase().contains('returning')
              ? '$start to now'
              : end > start
                  ? '$start to $end'
                  : '$start',
          null,
        ),
      if ((item.createdBy ?? const []).isNotEmpty)
        (
          'CREATED BY',
          item.createdBy!.join(', '),
          () => _openExternalUrl(_personUrl(item.createdBy!.first)),
        ),
      if ((item.networks ?? const []).isNotEmpty)
        (
          'NETWORK',
          item.networks!.join(', '),
          () => _openExternalUrl(_networkUrl(item.networks!.first)),
        ),
    ];

    final commitment = tvCommitmentFor(item);
    return [
      const SizedBox(height: 20),
      if (commitment != null) ...[
        CinemaSurface(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(
                commitment.isWarning
                    ? LucideIcons.triangleAlert
                    : LucideIcons.clock,
                size: 16,
                color: commitment.isWarning ? AppTheme.love : AppTheme.pick,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      commitment.label,
                      style: AppTheme.text(13,
                          weight: 700,
                          color: commitment.isWarning
                              ? AppTheme.love
                              : AppTheme.textPrimary),
                    ),
                    Text(
                      commitment.detail,
                      style: AppTheme.text(12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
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

  Widget _factsCard(List<(String, String, VoidCallback?)> facts) => SizedBox(
        width: double.infinity,
        child: CinemaSurface(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 24,
            runSpacing: 14,
            children: [
              for (final (label, value, onTap) in facts)
                SizedBox(
                  width: facts.length == 1 ? double.infinity : 132,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: AppTheme.kicker(AppTheme.textSecondary)),
                      const SizedBox(height: 4),
                      if (onTap != null)
                        BouncyTap(
                          onTap: onTap,
                          haptic: TapHaptic.selection,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(value,
                                    style: AppTheme.text(14, weight: 600)),
                              ),
                              const SizedBox(width: 4),
                              const Icon(LucideIcons.arrowUpRight,
                                  size: 14, color: AppTheme.pick),
                            ],
                          ),
                        )
                      else
                        Text(value, style: AppTheme.text(14, weight: 600)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );

  /// Four lines, and "Read more" when the text really is longer than that.
  Widget _overview(String text) => LayoutBuilder(builder: (context, box) {
        final style = DefaultTextStyle.of(context).style.merge(AppTheme.text(15,
            color: AppTheme.textSecondary, height: 1.5));
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          maxLines: 4,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: box.maxWidth);
        final long = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              maxLines: _expandedOverview ? null : 4,
              overflow: _expandedOverview
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
              style: style,
            ),
            if (long)
              TextButton(
                onPressed: () =>
                    setState(() => _expandedOverview = !_expandedOverview),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.pick,
                  padding: EdgeInsets.zero,
                  alignment: Alignment.centerLeft,
                ),
                child: Text(_expandedOverview ? 'Show less' : 'Read more'),
              ),
          ],
        );
      });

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
              Semantics(
                button: true,
                label: '${person.name}, view on TMDB',
                onTap: () => _openExternalUrl(
                    _personUrl(person.name, id: person.id)),
                excludeSemantics: true,
                child: BouncyTap(
                  onTap: () => _openExternalUrl(
                      _personUrl(person.name, id: person.id)),
                  haptic: TapHaptic.selection,
                  child: SizedBox(
                    // Wider with large text, so a surname stays in one piece.
                    width: MediaQuery.textScalerOf(context).scale(92),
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
                        // Two lines tall for every name, so roles line up.
                        SizedBox(
                          height: MediaQuery.textScalerOf(context).scale(35),
                          child: Text(
                            person.name,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.text(12.5,
                                weight: 600, height: 1.4),
                          ),
                        ),
                        if (person.character.isNotEmpty)
                          Text(
                            person.character,
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.text(12,
                                color: AppTheme.textSecondary),
                          ),
                      ],
                    ),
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
      fadeInDuration: kPictureFade,
      fadeOutDuration: kPictureFade,
      fadeOutCurve: Curves.easeIn,
      imageUrl: person.photoUrl!,
      fit: BoxFit.cover,
      placeholder: (_, __) => fallback,
      errorWidget: (_, __, ___) => fallback,
    );
  }

  List<Widget> _whereToWatch(MediaItem item) {
    final groups = watchGroups(_watchProviders);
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
                Text(groups[i].$1.toUpperCase(),
                    style: AppTheme.kicker(AppTheme.textSecondary)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final name in groups[i].$2)
                      _ProviderChip(
                        name: name,
                        stream: groups[i].$1 == 'Stream',
                        onTap: () => _openExternalUrl(_tmdbWatchUrl(item)),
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
                              fadeInDuration: kPictureFade,
                              fadeOutDuration: kPictureFade,
                              fadeOutCurve: Curves.easeIn,
                              imageUrl: v.thumbnailUrl,
                              memCacheWidth: pixelsFor(context, 196),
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
    final seed = _item;
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
        child: Row(
          children: [
            Expanded(child: _heading('More like this')),
            if (seed != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: BouncyTap(
                  onTap: () => context.push('/micro-deck', extra: seed),
                  haptic: TapHaptic.selection,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.bgElevated,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.layers,
                            size: 13, color: AppTheme.pick),
                        const SizedBox(width: 6),
                        Text(
                          'Swipe these',
                          style: AppTheme.text(12,
                              weight: 600, color: AppTheme.pick),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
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
