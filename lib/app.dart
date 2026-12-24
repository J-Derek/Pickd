import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_theme.dart';
import 'core/models/media_item.dart';
import 'core/services/supabase_auth_service.dart';
import 'features/swipe/providers/swipe_provider.dart';
import 'features/onboarding/screens/splash_screen.dart';
import 'features/onboarding/screens/mood_selection_screen.dart';
import 'features/onboarding/screens/taste_profile_screen.dart';
import 'features/swipe/screens/swipe_screen.dart';
import 'features/detail/screens/micro_deck_screen.dart';
import 'features/detail/screens/movie_detail_screen.dart';
import 'features/watchlist/screens/watchlist_screen.dart';
import 'features/gems/screens/gems_screen.dart';
import 'features/profile/screens/profile_screen.dart';
import 'features/profile/screens/swipe_history_screen.dart';
import 'features/shell/main_shell.dart';
import 'features/auth/screens/auth_screen.dart';
import 'features/auth/screens/reset_password_screen.dart';
import 'features/search/screens/search_screen.dart';
import 'features/detail/screens/tv_seasons_screen.dart';
import 'features/together/screens/together_screen.dart';

final _router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/onboarding/mood',
      builder: (context, state) => const MoodSelectionScreen(),
    ),
    GoRoute(
      path: '/onboarding/taste',
      builder: (context, state) {
        final isEditing = state.extra == true;
        return TasteProfileScreen(isEditing: isEditing);
      },
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          MainShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/swipe',
            builder: (context, state) =>
                const _AccountScoped(child: SwipeScreen()),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/search',
            builder: (context, state) =>
                const _AccountScoped(child: SearchScreen()),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/watchlist',
            builder: (context, state) =>
                const _AccountScoped(child: WatchlistScreen()),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/gems',
            builder: (context, state) =>
                const _AccountScoped(child: GemsScreen()),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/profile',
            builder: (context, state) =>
                const _AccountScoped(child: ProfileScreen()),
          ),
        ]),
      ],
    ),
    GoRoute(
      path: '/swipe-history',
      builder: (context, state) => const SwipeHistoryScreen(),
    ),
    GoRoute(
      path: '/auth',
      builder: (context, state) => const AuthScreen(),
    ),
    GoRoute(
      path: '/reset-password',
      builder: (context, state) => const ResetPasswordScreen(),
    ),
    GoRoute(
      path: '/movie/:id',
      builder: (context, state) {
        final id = int.parse(state.pathParameters['id']!);
        final movie = state.extra;
        return MovieDetailScreen(movieId: id, movieExtra: movie);
      },
    ),
    GoRoute(
      path: '/tv/:id/seasons',
      builder: (context, state) {
        final id = int.parse(state.pathParameters['id']!);
        final title = state.extra as String?;
        return TvSeasonsScreen(seriesId: id, seriesName: title);
      },
    ),
    GoRoute(
      path: '/micro-deck',
      builder: (context, state) =>
          MicroDeckScreen(seed: state.extra as MediaItem),
    ),
    GoRoute(
      path: '/together',
      builder: (context, state) => const TogetherScreen(),
    ),
  ],
);

/// Bumped when the account changes, so every tab starts fresh for the new user.
final accountEpochProvider = StateProvider<int>((ref) => 0);

/// Tabs keep their state while you move between them; a new account rebuilds it.
class _AccountScoped extends ConsumerWidget {
  final Widget child;

  const _AccountScoped({required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) => KeyedSubtree(
        key: ValueKey(ref.watch(accountEpochProvider)),
        child: child,
      );
}

class PickdApp extends ConsumerStatefulWidget {
  const PickdApp({super.key});

  @override
  ConsumerState<PickdApp> createState() => _PickdAppState();
}

/// Whether the swipe deck belonged to someone else and must reset.
/// The first auth event is the start-up session and never resets. Before any
/// real account was seen, only a real sign-in resets: a late guest session
/// keeps the deck it was started with.
bool accountChanged({
  required bool firstEvent,
  required bool seenUser,
  required String? before,
  required String? after,
  required bool afterAnonymous,
}) {
  if (firstEvent || before == after) return false;
  if (!seenUser && afterAnonymous) return false;
  return true;
}

class _PickdAppState extends ConsumerState<PickdApp> {
  StreamSubscription<AuthState>? _authSub;
  bool _heard = false;
  bool _seenUser = false;
  String? _owner;

  @override
  void initState() {
    super.initState();
    try {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (data.event == AuthChangeEvent.passwordRecovery) {
          _router.go('/reset-password');
        }
        // An offline token refresh arrives here; unhandled it would be
        // reported as a crash.
      }, onError: (_) {});
    } catch (_) {
      // Supabase uninitialized in test environment — safe to ignore
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Same id after a guest signs up, so only a different account resets.
    ref.listen<User?>(currentUserProvider, (_, user) {
      final id = user?.id;
      final changed = accountChanged(
        // Starting offline sends no change here, so a sign-in can come first.
        firstEvent: !_heard &&
            ref.read(authStateProvider).valueOrNull?.event !=
                AuthChangeEvent.signedIn,
        seenUser: _seenUser,
        before: _owner,
        after: id,
        afterAnonymous: user?.isAnonymous ?? false,
      );
      _heard = true;
      _seenUser = _seenUser || id != null;
      _owner = id;
      if (!changed) return;
      ref.read(swipeDeckProvider.notifier).resetForAccount();
      ref.read(accountEpochProvider.notifier).state++;
    });
    return MaterialApp.router(
      title: 'Pickd',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      routerConfig: _router,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          PointerDeviceKind.mouse,
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.trackpad,
        },
      ),
    );
  }
}
