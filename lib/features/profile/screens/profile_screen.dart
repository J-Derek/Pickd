import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/models/user_profile_model.dart';
import '../../../core/providers/user_profile_details_provider.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/services/update_service.dart';
import '../../../core/widgets/cinema_surface.dart';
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
  Future<List<MediaItem>>? _favorites;
  String? _favoritesKey;

  /// Looks the picks up again only when they change.
  Future<List<MediaItem>> _favoritesFor(UserProfileModel profile) {
    final key = '${profile.tasteSeedMovieIds.take(3)}${profile.tasteSeedTvIds.take(3)}';
    if (_favorites == null || key != _favoritesKey) {
      _favoritesKey = key;
      _favorites = _loadFavorites();
    }
    return _favorites!;
  }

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
    if (user != null) {
      // The account remembers swipes too, guests included, and would keep
      // hiding the titles.
      try {
        final db = ref.read(supabaseDbServiceProvider);
        await db.clearSwipeHistory(user.id);
        if (isGuest) await db.clearLists(user.id);
      } catch (e) {
        debugPrint('Supabase reset error: $e');
        if (mounted) {
          showCustomSnackBar(context,
              message: 'Could not reset. Check your connection and try again.',
              isError: true);
        }
        return;
      }
    }
    await HiveService.clearSwipeHistory();
    final profile = HiveService.getProfile();
    profile.totalSwipeCount = 0;
    profile.suppressAuthGate = false;
    await HiveService.saveProfile(profile);
    if (!mounted) return;
    ref.read(swipeDeckProvider.notifier)
      ..resetSwipeGate()
      ..forgetAccountTaste()
      ..loadDeck();
    ref.read(gemsRefreshProvider.notifier).state++;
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
    ref.read(gemsRefreshProvider.notifier).state++;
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

  Future<void> _checkForUpdates() async {
    final info = await UpdateService.checkForUpdate(force: true);
    if (!mounted) return;
    if (info == null) {
      showCustomSnackBar(context,
          message: 'Pickd is up to date', isSuccess: true);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.bgSurface,
        title: Text('Update available (${info.version})'),
        content: Text(
          info.notes.isEmpty
              ? 'A newer version of Pickd is available on GitHub.'
              : info.notes,
        ),
        actions: [
          TextButton(
            onPressed: () {
              HiveService.setDismissedUpdateVersion(info.version);
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              launchUrl(
                Uri.parse(info.downloadUrl),
                mode: LaunchMode.externalApplication,
              );
            },
            child: const Text('Download update'),
          ),
        ],
      ),
    );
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
            const SizedBox(height: 8),
            _favoritesShowcase(),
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
                  _row(LucideIcons.info, 'How Pickd works',
                      () => _showSheet(const HowToUseSheet())),
                  const Divider(height: 1, color: AppTheme.line),
                  _row(LucideIcons.download, 'Check for updates',
                      _checkForUpdates),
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
            const SizedBox(height: 16),
            // Both credits are required by the TMDB terms.
            Text(
              'This product uses the TMDB API but is not endorsed or certified '
              'by TMDB. Streaming information is from JustWatch.',
              textAlign: TextAlign.center,
              style: AppTheme.text(12, color: AppTheme.textSecondary),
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
          FilledButton(
            onPressed: () => context.push('/auth'),
            child: const Text('Create free account'),
          ),
        ],
      ),
    );
  }

  Widget _statsBar(UserProfileModel profile) {
    // Swipes change the count in Hive; the deck state changes with each swipe.
    ref.watch(swipeDeckProvider);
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

  Widget _favoritesShowcase() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('YOUR TOP 3', style: AppTheme.kicker()),
            ),
            TextButton(
              onPressed: () => context.push('/onboarding/mood'),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.pick,
                padding: EdgeInsets.zero,
                alignment: Alignment.centerRight,
              ),
              child: const Text('Edit'),
            ),
          ],
        ),
        ExcludeSemantics(
          child: FutureBuilder<List<MediaItem>>(
            future: _favoritesFor(HiveService.getProfile()),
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
