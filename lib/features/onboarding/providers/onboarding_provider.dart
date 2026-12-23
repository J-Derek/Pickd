import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/media_item.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';

/// State for the onboarding flow
class OnboardingState {
  final List<String> selectedMoodIds;
  final List<MediaItem> tasteMedia;
  final int step; // 0 = mood, 1 = taste

  const OnboardingState({
    this.selectedMoodIds = const [],
    this.tasteMedia = const [],
    this.step = 0,
  });

  OnboardingState copyWith({
    List<String>? selectedMoodIds,
    List<MediaItem>? tasteMedia,
    int? step,
  }) {
    return OnboardingState(
      selectedMoodIds: selectedMoodIds ?? this.selectedMoodIds,
      tasteMedia: tasteMedia ?? this.tasteMedia,
      step: step ?? this.step,
    );
  }

  bool get canProceedFromMood => selectedMoodIds.isNotEmpty;
  bool get canProceedFromTaste => tasteMedia.length >= 3;
}

class OnboardingNotifier extends StateNotifier<OnboardingState> {
  final Ref ref;

  OnboardingNotifier(this.ref) : super(const OnboardingState());

  /// Starts editing saved favourites: the picks of an earlier visit are gone,
  /// and the mood stays what it is.
  void startEditing(List<String> moodIds) =>
      state = OnboardingState(selectedMoodIds: moodIds);

  /// Puts the saved favourites ahead of anything picked while they loaded.
  void addSaved(List<MediaItem> saved) {
    final ids = {for (final m in saved) m.id};
    state = state.copyWith(tasteMedia: [
      ...saved,
      ...state.tasteMedia.where((m) => !ids.contains(m.id)),
    ]);
  }

  void toggleMood(String moodId) {
    final current = List<String>.from(state.selectedMoodIds);
    if (current.contains(moodId)) {
      current.remove(moodId);
    } else {
      current.add(moodId);
    }
    state = state.copyWith(selectedMoodIds: current);
  }

  void addTasteMedia(MediaItem media) {
    if (state.tasteMedia.any((m) => m.id == media.id)) return;
    if (state.tasteMedia.length >= 10) return;
    state = state.copyWith(
      tasteMedia: [...state.tasteMedia, media],
    );
  }

  void removeTasteMedia(int mediaId) {
    state = state.copyWith(
      tasteMedia: state.tasteMedia.where((m) => m.id != mediaId).toList(),
    );
  }

  /// Persist onboarding selections to Hive and mark complete
  /// [keepMovieIds] and [keepTvIds] are saved favourites whose details could
  /// not be loaded: they are not in the picks but must not be lost.
  Future<void> completeOnboarding({
    List<int> keepMovieIds = const [],
    List<int> keepTvIds = const [],
  }) async {
    final profile = HiveService.getProfile();

    final movieIds = <int>{
      ...keepMovieIds,
      ...state.tasteMedia.where((m) => m.isMovie).map((m) => m.id),
    }.toList();

    final tvIds = <int>{
      ...keepTvIds,
      ...state.tasteMedia.where((m) => m.isTv).map((m) => m.id),
    }.toList();

    profile.tasteSeedMovieIds = movieIds;
    profile.tasteSeedTvIds = tvIds;
    profile.selectedMoodIds = state.selectedMoodIds;
    profile.onboardingComplete = true;
    await HiveService.saveProfile(profile);

    final user = ref.read(currentUserProvider);
    if (user != null) {
      await ref
          .read(supabaseDbServiceProvider)
          .syncTasteSeeds(user.id, movieIds, tvIds);
    }
  }
}

final onboardingProvider =
    StateNotifierProvider<OnboardingNotifier, OnboardingState>(
  (ref) => OnboardingNotifier(ref),
);
