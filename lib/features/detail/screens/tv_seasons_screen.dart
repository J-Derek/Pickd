import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/tv_season_model.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/poster.dart';
import '../../../core/widgets/state_message.dart';

class TvSeasonsScreen extends StatefulWidget {
  final int seriesId;
  final String? seriesName;

  const TvSeasonsScreen({
    super.key,
    required this.seriesId,
    this.seriesName,
  });

  @override
  State<TvSeasonsScreen> createState() => _TvSeasonsScreenState();
}

class _TvSeasonsScreenState extends State<TvSeasonsScreen> {
  String? _name;
  int _seasonCount = 1;
  int _selected = 1;
  TvSeasonModel? _season;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _name = widget.seriesName;
    _loadSeries();
    _loadSeason(1);
  }

  Future<void> _loadSeries() async {
    final details = await TmdbService.getTvDetails(widget.seriesId);
    if (!mounted || details == null) return;
    setState(() {
      _name = details.name;
      final count = details.numberOfSeasons ?? 1;
      _seasonCount = count < 1 ? 1 : count;
    });
  }

  Future<void> _loadSeason(int number) async {
    setState(() {
      _selected = number;
      _loading = true;
    });
    final season =
        await TmdbService.getTvSeasonDetails(widget.seriesId, number);
    // Ignore an answer for a season that is no longer selected.
    if (!mounted || number != _selected) return;
    setState(() {
      _season = season;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final season = _season;
    return Scaffold(
      appBar: AppBar(title: Text(_name ?? 'Seasons')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
              itemCount: _seasonCount,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final number = i + 1;
                final active = number == _selected;
                return BouncyTap(
                  onTap: () {
                    if (!active) _loadSeason(number);
                  },
                  haptic: TapHaptic.selection,
                  selected: active,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.center,
                    decoration: ShapeDecoration(
                      color: active ? AppTheme.textPrimary : AppTheme.bgSurface,
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: active ? AppTheme.textPrimary : AppTheme.line,
                        ),
                      ),
                    ),
                    child: Text(
                      'Season $number',
                      style: AppTheme.text(
                        13,
                        weight: 700,
                        color:
                            active ? AppTheme.bgPrimary : AppTheme.textSecondary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child:
                        CircularProgressIndicator(semanticsLabel: 'Loading'))
                : season == null
                    ? StateMessage(
                        title: 'Episodes did not load',
                        message: 'Check your connection and try again.',
                        actionLabel: 'Try again',
                        onAction: () => _loadSeason(_selected),
                      )
                    : season.episodes.isEmpty
                        ? const StateMessage(
                            title: 'No episodes listed yet',
                            message: 'Try another season.',
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(
                                AppTheme.gutter, 12, AppTheme.gutter, 40),
                            children: [
                              Text(
                                [
                                  '${season.episodes.length} ${season.episodes.length == 1 ? 'episode' : 'episodes'}',
                                  if ((season.airDate ?? '').isNotEmpty)
                                    season.airDate!.split('-').first,
                                ].join(', '),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (season.overview.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(season.overview,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium),
                              ],
                              for (final episode in season.episodes)
                                _Episode(episode),
                            ],
                          ),
          ),
        ],
      ),
    );
  }
}

class _Episode extends StatelessWidget {
  final TvEpisodeModel episode;

  const _Episode(this.episode);

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    const blank = ColoredBox(
      color: AppTheme.bgElevated,
      child: Center(child: Icon(LucideIcons.tv, color: AppTheme.textMuted)),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: CinemaSurface(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 120,
                    height: 68,
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                      border: Border.all(color: AppTheme.line),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                      child: episode.stillUrl.isEmpty
                          ? blank
                          : CachedNetworkImage(
                              fadeInDuration: kPictureFade,
                              fadeOutDuration: kPictureFade,
                              fadeOutCurve: Curves.easeIn,
                              imageUrl: episode.stillUrl,
                              memCacheWidth: pixelsFor(context, 121),
                              fit: BoxFit.cover,
                              placeholder: (_, __) => const ColoredBox(
                                  color: AppTheme.bgElevated),
                              errorWidget: (_, __, ___) => blank,
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'EPISODE ${episode.episodeNumber.toString().padLeft(2, '0')}',
                        style: AppTheme.kicker(AppTheme.pick),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        episode.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.text(15, weight: 700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if ((episode.runtime ?? 0) > 0)
                            '${episode.runtime} min',
                          if (episode.voteAverage > 0)
                            '★ ${episode.voteAverage.toStringAsFixed(1)}',
                        ].join(' · '),
                        style: small,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (episode.overview.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(episode.overview,
                  maxLines: 3, overflow: TextOverflow.ellipsis, style: small),
            ],
          ],
        ),
      ),
    );
  }
}
