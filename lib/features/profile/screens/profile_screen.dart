import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/models/user_profile_model.dart';
import '../../../core/providers/user_profile_details_provider.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/poster.dart';
import '../../swipe/providers/swipe_provider.dart';
import '../../watchlist/providers/watched_vault_provider.dart';
import '../../watchlist/providers/watchlist_provider.dart';
import 'profile_sheets.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final Future<List<MediaItem>> _favorites = _loadFavorites();

  /// Only the ids are stored, so the posters are looked up.
  Future<List<MediaItem>> _loadFavorites() async {
    final profile = HiveService.getProfile();
    final found = await Future.wait<MediaItem?>([
      for (final id in profile.tasteSeedMovieIds.take(3))
        TmdbService.getMovieDetails(id)
            .then((m) => m == null ? null : MediaItem.movie(m)),
      for (final id in profile.tasteSeedTvIds.take(3))
        TmdbService.getTvDetails(id)
            .then((s) => s == null ? null : MediaItem.tv(s)),
    ]);
    return found.nonNulls.take(3).toList();
  }

  void _showSheet(Widget sheet) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => sheet,
      );

  Future<void> _resetHistory() async {
    final user = ref.read(currentUserProvider);
    final isGuest = user == null || user.isAnonymous;
    final sure = await confirm(
      context,
      title: 'Reset recommendations?',
      // A guest's lists are read from the swipe history.
      message: isGuest
          ? 'This clears your swipe history, watchlist and watched titles on this phone. You cannot undo it.'
          : 'This clears your swipe history, so titles you already swiped can come up again. You cannot undo it.',
      action: 'Reset',
    );
    if (!sure) return;
    await HiveService.clearSwipeHistory();
    final profile = HiveService.getProfile();
    profile.totalSwipeCount = 0;
    profile.suppressAuthGate = false;
    await HiveService.saveProfile(profile);
    if (!mounted) return;
    ref.read(swipeDeckProvider.notifier)
      ..resetSwipeGate()
      ..loadDeck();
    if (isGuest) {
      ref.invalidate(watchlistProvider);
      ref.invalidate(watchedVaultProvider);
    }
    setState(() {});
    showCustomSnackBar(context,
        message: 'Recommendations reset', isSuccess: true);
  }

  Future<void> _setAllowOld(UserProfileModel profile, bool value) async {
    setState(() => profile.allowOldMovies = value);
    await HiveService.saveProfile(profile);
    if (!mounted) return;
    ref.read(swipeDeckProvider.notifier).loadDeck();
    final user = ref.read(currentUserProvider);
    if (user == null || user.isAnonymous) return;
    try {
      await ref
          .read(supabaseDbServiceProvider)
          .updateAllowOldMovies(user.id, value);
    } catch (e) {
      debugPrint('Preference sync failed: $e');
    }
  }

  Future<void> _signOut() async {
    final sure = await confirm(
      context,
      title: 'Sign out?',
      message: 'Your watchlist stays in your account.',
      action: 'Sign out',
    );
    if (sure) ref.read(authServiceProvider).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final details = ref.watch(userProfileDetailsProvider).valueOrNull;
    final profile = HiveService.getProfile();
    final isGuest = user == null || user.isAnonymous;
    final email = user?.email ?? '';
    final displayName = details?.displayName ?? '';

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
              child: Text('Profile', style: AppTheme.title(42)),
            ),
            const SizedBox(height: 16),
            if (isGuest)
              _guestCard()
            else
              ListTile(
                leading: ProfileAvatar(url: details?.avatarUrl, radius: 28),
                title: Text(displayName.isNotEmpty
                    ? displayName
                    : email.isNotEmpty
                        ? email.split('@').first
                        : 'Your account'),
                subtitle: email.isEmpty ? null : Text(email),
                trailing: const Icon(LucideIcons.pencil, size: 20),
                onTap: () => _showSheet(const EditProfileSheet()),
              ),
            const SizedBox(height: 20),
            _stats(profile),
            const Divider(
              height: 40,
              color: AppTheme.line,
              indent: AppTheme.gutter,
              endIndent: AppTheme.gutter,
            ),
            _row(LucideIcons.history, 'Swipe history',
                () => context.push('/swipe-history')),
            SwitchListTile(
              secondary: const Icon(LucideIcons.calendar, size: 22),
              title: const Text('Include films from 1990 and older'),
              value: profile.allowOldMovies,
              onChanged: (value) => _setAllowOld(profile, value),
            ),
            _row(LucideIcons.rotateCcw, 'Reset recommendations', _resetHistory),
            if (!isGuest) ...[
              _row(LucideIcons.keyRound, 'Change password',
                  () => _showSheet(const ChangePasswordSheet())),
              _row(LucideIcons.logOut, 'Sign out', _signOut),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(IconData icon, String title, VoidCallback onTap) => ListTile(
        leading: Icon(icon, size: 22),
        title: Text(title),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      );

  Widget _guestCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.pick,
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Keep your watchlist safe',
              style: AppTheme.title(30).copyWith(color: AppTheme.onPick)),
          const SizedBox(height: 4),
          Text(
            "You're browsing as a guest. An account syncs your picks to any phone.",
            style: AppTheme.text(16, color: AppTheme.onPick, height: 1.4),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.onPick,
              foregroundColor: AppTheme.textPrimary,
            ),
            onPressed: () => context.push('/auth'),
            child: const Text('Create free account'),
          ),
        ],
      ),
    );
  }

  Widget _stats(UserProfileModel profile) {
    final count =
        profile.tasteSeedMovieIds.length + profile.tasteSeedTvIds.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${profile.totalSwipeCount}', style: AppTheme.title(50)),
                  const SizedBox(height: 4),
                  Text('titles swiped',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
            onTap: () => context.push('/onboarding/mood'),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: FutureBuilder<List<MediaItem>>(
                    future: _favorites,
                    builder: (_, snapshot) => Row(
                      children: [
                        for (final item in snapshot.data ?? const <MediaItem>[])
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: SizedBox(
                                width: 40, child: Poster(item, radius: 6)),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        count == 1 ? '1 favorite' : '$count favorites',
                        style: AppTheme.text(16, weight: 700)),
                    Text('Edit',
                        style: AppTheme.text(16,
                            weight: 600, color: AppTheme.pick)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
