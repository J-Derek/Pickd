import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/config/mood_config.dart';
import '../../../core/services/discovery_service.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/widgets/motion.dart';
import '../../onboarding/screens/mood_selection_screen.dart';
import 'country_sheet.dart';

/// The two choices the Discover deck holds. The rest is saved on the phone.
typedef FilterChoice = ({MediaFilter show, bool gems});

/// Every Discover filter in one panel. Nothing changes until Apply, which saves
/// and closes with the choice, or with null when nothing changed. The favorites
/// are left alone.
class FiltersSheet extends StatefulWidget {
  final MediaFilter show;
  final bool gems;

  const FiltersSheet({
    super.key,
    this.show = MediaFilter.both,
    this.gems = false,
  });

  @override
  State<FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<FiltersSheet> {
  late MediaFilter _show = widget.show;
  late bool _gems = widget.gems;
  late bool _allowOld = HiveService.getProfile().allowOldMovies;
  late final Set<String> _savedMoods = {
    for (final genre in kGenres)
      if (HiveService.getProfile().selectedMoodIds.contains('${genre.id}'))
        '${genre.id}',
  };
  late final Set<String> _picked = {..._savedMoods};
  late final Set<int> _providers =
      HiveService.getStreamingProviderIds().toSet();
  late bool _shortOnly = HiveService.getShortRuntimeOnly();
  late String _region = HiveService.getWatchRegion();
  String? _regionName;

  static const _topServices = 8;
  // The services offered for [_region], null while they load.
  List<(int, String)>? _services;

  @override
  void initState() {
    super.initState();
    _loadServices();
    _loadRegionName();
  }

  Future<void> _loadRegionName() async {
    final regions = await TmdbService.getWatchRegions();
    if (!mounted || regions == null || _regionName != null) return;
    for (final (code, name) in regions) {
      if (code == _region) setState(() => _regionName = name);
    }
  }

  Future<void> _loadServices() async {
    final region = _region;
    final all = (await TmdbService.getRegionServices(region))
        ?.where((service) => !kShopProviders.contains(service.$1))
        .toList();
    if (!mounted || region != _region) return;
    setState(() {
      if (all == null) {
        // Without a connection nothing chosen is dropped, as it may well exist.
        _services = kStreamingProviders;
        return;
      }
      _providers.retainAll({for (final (id, _) in all) id});
      final keep = {
        for (final (id, _) in [
          ...all.take(_topServices),
          ...kStreamingProviders
        ])
          id,
        ..._providers,
      };
      _services = [
        for (final service in all)
          if (keep.contains(service.$1)) service,
      ];
    });
  }

  Future<void> _pickCountry() async {
    final picked = await showModalBottomSheet<(String, String)>(
      context: context,
      builder: (_) => CountrySheet(selected: _region),
    );
    if (picked == null || !mounted || picked.$1 == _region) return;
    setState(() {
      _region = picked.$1;
      _regionName = picked.$2;
      _services = null;
    });
    _loadServices();
  }

  Future<void> _apply() async {
    final profile = HiveService.getProfile();
    // Order does not count: the same moods in another order change nothing.
    final moods = !setEquals(_picked, _savedMoods);
    final services = !setEquals(
        _providers, HiveService.getStreamingProviderIds().toSet());
    final region = _region != HiveService.getWatchRegion();
    final short = _shortOnly != HiveService.getShortRuntimeOnly();
    final old = _allowOld != profile.allowOldMovies;
    final changed = moods ||
        services ||
        region ||
        short ||
        old ||
        _show != widget.show ||
        _gems != widget.gems;
    if (moods) profile.selectedMoodIds = _picked.toList();
    if (old) profile.allowOldMovies = _allowOld;
    if (moods || old) await HiveService.saveProfile(profile);
    if (region) await HiveService.setWatchRegion(_region);
    if (services) {
      await HiveService.setStreamingProviderIds(_providers.toList());
    }
    if (short) await HiveService.setShortRuntimeOnly(_shortOnly);
    if (mounted) {
      Navigator.of(context)
          .pop<FilterChoice>(changed ? (show: _show, gems: _gems) : null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    // A new country's services must be known first, to drop those it lacks.
    final checking =
        services == null && _region != HiveService.getWatchRegion();
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
            child: Text('Filters', style: AppTheme.title(30)),
          ),
          const SizedBox(height: 14),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.gutter, 0, AppTheme.gutter, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SlidingSegmentedPill<MediaFilter>(
                    items: const [
                      (MediaFilter.both, 'All'),
                      (MediaFilter.moviesOnly, 'Movies'),
                      (MediaFilter.tvOnly, 'TV'),
                    ],
                    selected: _show,
                    onSelected: (v) => setState(() => _show = v),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Hidden gems'),
                    value: _gems,
                    onChanged: (v) => setState(() => _gems = v),
                  ),
                  const SizedBox(height: 8),
                  Text('MOOD', style: AppTheme.kicker()),
                  const SizedBox(height: 10),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    gridDelegate: MoodCard.grid(context),
                    itemCount: kGenres.length,
                    itemBuilder: (_, index) {
                      final id = '${kGenres[index].id}';
                      return MoodCard(
                        genre: kGenres[index],
                        selected: _picked.contains(id),
                        onTap: () => setState(() => _picked.contains(id)
                            ? _picked.remove(id)
                            : _picked.add(id)),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  _countryRow(),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      FilterChip(
                        // TMDB counts other cuts too, so a few run up to 99 minutes.
                        label: const Text('~90 min or less'),
                        selected: _shortOnly,
                        onSelected: (v) => setState(() => _shortOnly = v),
                      ),
                      for (final (id, name)
                          in services ?? const <(int, String)>[])
                        FilterChip(
                          label: Text(name),
                          selected: _providers.contains(id),
                          onSelected: (v) => setState(() => v
                              ? _providers.add(id)
                              : _providers.remove(id)),
                        ),
                    ],
                  ),
                  if (services == null || services.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        services == null
                            ? 'Loading streaming services…'
                            : 'No streaming services are listed for ${_regionName ?? _region} yet.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Include films from 1990 and older'),
                    value: _allowOld,
                    onChanged: (v) => setState(() => _allowOld = v),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Your favorites'),
                    trailing: const Icon(Icons.chevron_right_rounded,
                        size: 20, color: AppTheme.textMuted),
                    // Saved on its own: the choices here stay as they are.
                    onTap: () =>
                        context.push('/onboarding/taste', extra: true),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.gutter, 8, AppTheme.gutter, 16),
            child: FilledButton(
              onPressed: _picked.isEmpty || checking ? null : _apply,
              child: Text(_picked.isEmpty ? 'Pick at least 1 mood' : 'Apply'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _countryRow() {
    // The country drops to its own line when large text leaves no room.
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text('WATCHABLE TONIGHT', style: AppTheme.kicker()),
          Tooltip(
            message: 'Change country',
            child: BouncyTap(
              onTap: _pickCountry,
              haptic: TapHaptic.selection,
              child: SizedBox(
                height: 48,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        _regionName ?? _region,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.text(14,
                            weight: 600, color: AppTheme.pick),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(LucideIcons.chevronDown,
                        size: 16, color: AppTheme.pick),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
