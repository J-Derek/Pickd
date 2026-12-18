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
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/motion.dart';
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
          padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter, 12, AppTheme.gutter, 28),
          children: [
            Text('Profile', style: AppTheme.title(36)),
            const SizedBox(height: 16),
            if (isGuest)
              _guestCard()
            else
              CinemaSurface(
                aquaCornerWash: true,
                padding: const EdgeInsets.all(14),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppTheme.pick, width: 1.5),
                    ),
                    child: ProfileAvatar(url: details?.avatarUrl, radius: 24),
                  ),
                  title: Text(displayName.isNotEmpty
                      ? displayName
                      : email.isNotEmpty
                          ? email.split('@').first
                          : 'Your account'),
                  subtitle: email.isEmpty ? null : Text(email),
                  trailing: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.bgElevated,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.line),
                    ),
                    child: Text('Edit', style: AppTheme.text(13, weight: 600)),
                  ),
                  onTap: () => _showSheet(const EditProfileSheet()),
                ),
              ),
            const SizedBox(height: 14),
            _statsBar(profile),
            const SizedBox(height: 20),
            _favoritesShowcase(profile),
            const SizedBox(height: 20),
            CinemaSurface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _row(LucideIcons.history, 'Swipe history',
                      () => context.push('/swipe-history')),
                  const Divider(height: 1, color: AppTheme.line),
                  SwitchListTile(
                    secondary: const Icon(LucideIcons.calendar, size: 20),
                    title: const Text('Include films from 1990 and older'),
                    value: profile.allowOldMovies,
                    onChanged: (value) => _setAllowOld(profile, value),
                  ),
                  const Divider(height: 1, color: AppTheme.line),
                  _row(LucideIcons.rotateCcw, 'Reset recommendations',
                      _resetHistory),
                  if (!isGuest) ...[
                    const Divider(height: 1, color: AppTheme.line),
                    _row(LucideIcons.keyRound, 'Change password',
                        () => _showSheet(const ChangePasswordSheet())),
                    const Divider(height: 1, color: AppTheme.line),
                    _row(LucideIcons.logOut, 'Sign out', _signOut,
                        destructive: true),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(IconData icon, String title, VoidCallback onTap,
          {bool destructive = false}) =>
      ListTile(
        leading: Icon(icon,
            size: 20,
            color: destructive ? AppTheme.error : AppTheme.textSecondary),
        title: Text(title,
            style: AppTheme.text(15,
                weight: 600,
                color: destructive ? AppTheme.love : AppTheme.textPrimary)),
        trailing: Icon(Icons.chevron_right_rounded,
            size: 20,
            color: destructive ? AppTheme.error : AppTheme.textMuted),
        onTap: onTap,
      );

  Widget _guestCard() {
    return CinemaSurface(
      aquaCornerWash: true,
      topSheen: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('SYNC YOUR PICKS', style: AppTheme.kicker(AppTheme.pick)),
          const SizedBox(height: 6),
          Text('Keep your watchlist safe', style: AppTheme.title(28)),
          const SizedBox(height: 4),
          Text(
            "You're browsing as a guest. An account syncs your picks to any phone.",
            style: AppTheme.text(14, color: AppTheme.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 16),
          Semantics(
            button: true,
            label: 'Create free account',
            onTap: () => context.push('/auth'),
            excludeSemantics: true,
            child: BouncyTap(
              onTap: () => context.push('/auth'),
              haptic: TapHaptic.medium,
              child: Container(
                height: 48,
                alignment: Alignment.center,
                decoration: const ShapeDecoration(
                  color: AppTheme.textPrimary,
                  shape: StadiumBorder(),
                ),
                child: Text(
                  'Create free account',
                  style: AppTheme.text(15,
                      weight: 700, color: AppTheme.bgPrimary),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statsBar(UserProfileModel profile) {
    final watchlistCount = ref.watch(watchlistProvider).length;
    final watchedCount = ref.watch(watchedVaultProvider).length;

    Widget stat(String value, String label) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              children: [
                Text(value, style: AppTheme.title(30)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: AppTheme.kicker()),
                ),
              ],
            ),
          ),
        );

    return CinemaSurface(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          children: [
            stat('${profile.totalSwipeCount}', 'SWIPED'),
            const VerticalDivider(width: 1, color: AppTheme.line),
            stat('$watchlistCount', 'WATCHLIST'),
            const VerticalDivider(width: 1, color: AppTheme.line),
            stat('$watchedCount', 'WATCHED'),
          ],
        ),
      ),
    );
  }

  Widget _favoritesShowcase(UserProfileModel profile) {
    final count =
        profile.tasteSeedMovieIds.length + profile.tasteSeedTvIds.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                count == 0
                    ? 'YOUR TOP 3'
                    : 'YOUR TOP $count',
                style: AppTheme.kicker(),
              ),
            ),
            BouncyTap(
              onTap: () => context.push('/onboarding/mood'),
              haptic: TapHaptic.selection,
              child: Text('Edit',
                  style: AppTheme.text(13,
                      weight: 700, color: AppTheme.pick)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ExcludeSemantics(
          child: FutureBuilder<List<MediaItem>>(
            future: _favorites,
            builder: (_, snapshot) {
              final items = snapshot.data ?? const <MediaItem>[];
              if (items.isEmpty) {
                return CinemaSurface(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.film,
                          size: 18, color: AppTheme.textMuted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Pick your favorite films to tune recommendations.',
                          style: AppTheme.text(13,
                              color: AppTheme.textSecondary),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: i < items.length
                          ? Poster(items[i], radius: AppTheme.radiusSmall)
                          : const AspectRatio(
                              aspectRatio: 2 / 3,
                              child: SizedBox.shrink(),
                            ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
