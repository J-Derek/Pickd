import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/tv_season_model.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/widgets/state_message.dart';
import '../../../core/widgets/underline_tabs.dart';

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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            child: UnderlineTabs<int>(
              options: {
                for (var i = 1; i <= _seasonCount; i++) i: 'Season $i',
              },
              selected: _selected,
              onChanged: (number) {
                if (number != _selected) _loadSeason(number);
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
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                  child: SizedBox(
                    width: 128,
                    height: 72,
                    child: episode.stillUrl.isEmpty
                        ? blank
                        : CachedNetworkImage(
                            imageUrl: episode.stillUrl,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => const ColoredBox(
                                color: AppTheme.bgSurface),
                            errorWidget: (_, __, ___) => blank,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${episode.episodeNumber}. ${episode.name}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if ((episode.runtime ?? 0) > 0)
                          '${episode.runtime} min',
                        if (episode.voteAverage > 0)
                          'rated ${episode.voteAverage.toStringAsFixed(1)}',
                      ].join(', '),
                      style: small,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (episode.overview.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(episode.overview, style: small),
          ],
        ],
      ),
    );
  }
}
