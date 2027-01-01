import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/config/mood_config.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/motion.dart';
import '../providers/onboarding_provider.dart';

class MoodSelectionScreen extends ConsumerStatefulWidget {
  const MoodSelectionScreen({super.key});

  @override
  ConsumerState<MoodSelectionScreen> createState() =>
      _MoodSelectionScreenState();
}

class _MoodSelectionScreenState extends ConsumerState<MoodSelectionScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(onboardingProvider).selectedMoodIds.isNotEmpty) return;
      final saved = HiveService.getProfile().selectedMoodIds;
      for (final genre in kGenres) {
        if (saved.contains('${genre.id}')) {
          ref.read(onboardingProvider.notifier).toggleMood('${genre.id}');
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingProvider);
    final notifier = ref.read(onboardingProvider.notifier);
    final count = state.selectedMoodIds.length;

    return Scaffold(
      appBar: AppBar(
        leading: context.canPop()
            ? IconButton(
                tooltip: 'Back',
                icon: const Icon(LucideIcons.chevronLeft, size: 24),
                onPressed: () => context.pop(),
              )
            : null,
        automaticallyImplyLeading: false,
        title: Text('STEP 01 / 02', style: AppTheme.kicker()),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(2),
          child: Row(
            children: [
              Expanded(
                child: ColoredBox(
                  color: AppTheme.pick,
                  child: SizedBox(height: 2),
                ),
              ),
              Expanded(
                child: ColoredBox(
                  color: AppTheme.bgElevated,
                  child: SizedBox(height: 2),
                ),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                        AppTheme.gutter, 20, AppTheme.gutter, 16),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('What are you in the mood for?',
                              style: AppTheme.title(38)),
                          const SizedBox(height: 8),
                          Text('Pick one or more vibes for tonight.',
                              style: Theme.of(context).textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                        AppTheme.gutter, 0, AppTheme.gutter, 20),
                    sliver: SliverGrid.builder(
                      gridDelegate: MoodCard.grid(context),
                      itemCount: kGenres.length,
                      itemBuilder: (context, index) {
                        final genre = kGenres[index];
                        final selected =
                            state.selectedMoodIds.contains('${genre.id}');
                        return StaggeredReveal(
                          index: index,
                          child: MoodCard(
                            genre: genre,
                            selected: selected,
                            onTap: () => notifier.toggleMood('${genre.id}'),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            DecoratedBox(
              decoration: const BoxDecoration(
                color: AppTheme.bgPrimary,
                border: Border(top: BorderSide(color: AppTheme.line)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppTheme.gutter, 12, AppTheme.gutter, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        count == 0
                            ? 'Select at least 1'
                            : '$count ${count == 1 ? 'mood' : 'moods'} selected',
                        style: AppTheme.text(14,
                            weight: 600,
                            color: count > 0
                                ? AppTheme.textPrimary
                                : AppTheme.textMuted),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 152,
                      child: FilledButton(
                        onPressed: state.canProceedFromMood
                            ? () => context.push('/onboarding/taste')
                            : null,
                        child: Text(state.canProceedFromMood
                            ? 'Next'
                            : 'Pick 1+'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A genre to pick, used in onboarding and in the mood sheet on Discover.
class MoodCard extends StatelessWidget {
  static SliverGridDelegate grid(BuildContext context) =>
      SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 94 *
            MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.35).toDouble(),
      );

  final GenreItem genre;
  final bool selected;
  final VoidCallback onTap;

  const MoodCard({
    super.key,
    required this.genre,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: genre.label,
      onTap: onTap,
      excludeSemantics: true,
      child: BouncyTap(
        onTap: onTap,
        haptic: TapHaptic.selection,
        child: SpecularSheen(
          active: selected,
          radius: AppTheme.radiusCard,
          child: CinemaSurface(
            radius: AppTheme.radiusCard,
            color: selected ? AppTheme.pickTint : AppTheme.bgSurface,
            borderColor: selected ? AppTheme.pick : AppTheme.line,
            borderWidth: selected ? 1.5 : 1,
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      genre.icon,
                      size: 18,
                      color: selected ? AppTheme.pick : AppTheme.textSecondary,
                    ),
                    if (selected)
                      Container(
                        width: 20,
                        height: 20,
                        decoration: const BoxDecoration(
                          color: AppTheme.pick,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(LucideIcons.check,
                            size: 13, color: AppTheme.onPick),
                      ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // A long name shrinks a little instead of being cut.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(genre.label,
                          maxLines: 1, style: AppTheme.title(22)),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        genre.cue,
                        maxLines: 1,
                        style: AppTheme.text(12,
                            color: selected
                                ? AppTheme.textSecondary
                                : AppTheme.textMuted),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
