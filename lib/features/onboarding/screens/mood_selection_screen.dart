import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/config/mood_config.dart';
import '../../../core/services/hive_service.dart';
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
      // Returning users start from the mood they already have.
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

    return Scaffold(
      appBar: AppBar(
        leading: context.canPop()
            ? IconButton(
                tooltip: 'Back',
                icon: const Icon(LucideIcons.chevronLeft, size: 26),
                onPressed: () => context.pop(),
              )
            : null,
        automaticallyImplyLeading: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppTheme.gutter),
            child: Text('Step 1 of 2',
                style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.gutter, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('What are you in the mood for?',
                        style: AppTheme.title(42)),
                    const SizedBox(height: 8),
                    Text('Pick as many as you like.',
                        style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final genre in kGenres)
                          _MoodChip(
                            label: genre.label,
                            selected:
                                state.selectedMoodIds.contains('${genre.id}'),
                            onTap: () => notifier.toggleMood('${genre.id}'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.gutter, 8, AppTheme.gutter, 16),
              child: FilledButton(
                onPressed: state.canProceedFromMood
                    ? () => context.push('/onboarding/taste')
                    : null,
                child: Text(state.canProceedFromMood
                    ? 'Next'
                    : 'Pick at least one'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoodChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _MoodChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppTheme.onPick : AppTheme.textPrimary;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppTheme.pick : AppTheme.bgElevated,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 150),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(LucideIcons.check, size: 20, color: color),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(label,
                        style: AppTheme.title(27).copyWith(color: color)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
