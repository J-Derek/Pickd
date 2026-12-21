import 'package:flutter/material.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/config/mood_config.dart';
import '../../../core/services/hive_service.dart';
import '../../onboarding/screens/mood_selection_screen.dart';

/// Changes the mood without going through onboarding again. Saves it and
/// closes with true; the favorites are left alone.
class MoodSheet extends StatefulWidget {
  const MoodSheet({super.key});

  @override
  State<MoodSheet> createState() => _MoodSheetState();
}

class _MoodSheetState extends State<MoodSheet> {
  late final Set<String> _picked = {
    for (final genre in kGenres)
      if (HiveService.getProfile().selectedMoodIds.contains('${genre.id}'))
        '${genre.id}',
  };
  late final Set<int> _providers =
      HiveService.getStreamingProviderIds().toSet();
  late bool _shortOnly = HiveService.getShortRuntimeOnly();

  Future<void> _apply() async {
    final profile = HiveService.getProfile();
    profile.selectedMoodIds = _picked.toList();
    await HiveService.saveProfile(profile);
    await HiveService.setStreamingProviderIds(_providers.toList());
    await HiveService.setShortRuntimeOnly(_shortOnly);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
            child: Text('Change the mood', style: AppTheme.title(30)),
          ),
          const SizedBox(height: 14),
          Flexible(
            child: GridView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.gutter, 0, AppTheme.gutter, 12),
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
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.gutter, 4, AppTheme.gutter, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('WATCHABLE TONIGHT (US)', style: AppTheme.kicker()),
                const SizedBox(height: 8),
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
                    for (final (id, name) in kStreamingProviders)
                      FilterChip(
                        label: Text(name),
                        selected: _providers.contains(id),
                        onSelected: (v) => setState(() =>
                            v ? _providers.add(id) : _providers.remove(id)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.gutter, 8, AppTheme.gutter, 16),
            child: FilledButton(
              onPressed: _picked.isEmpty ? null : _apply,
              child: Text(_picked.isEmpty ? 'Pick at least 1' : 'Apply'),
            ),
          ),
        ],
      ),
    );
  }
}
