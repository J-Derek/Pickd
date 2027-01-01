import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_theme.dart';
import 'core/models/media_item.dart';
import 'core/services/invite_link.dart';
import 'core/services/supabase_auth_service.dart';
import 'features/swipe/providers/swipe_provider.dart';
import 'features/onboarding/screens/splash_screen.dart';
import 'features/onboarding/screens/mood_selection_screen.dart';
import 'features/onboarding/screens/taste_profile_screen.dart';
import 'features/swipe/screens/swipe_screen.dart';
import 'features/detail/screens/micro_deck_screen.dart';
import 'features/detail/screens/movie_detail_screen.dart';
import 'features/watchlist/screens/watchlist_screen.dart';
import 'features/profile/screens/profile_screen.dart';
import 'features/profile/screens/swipe_history_screen.dart';
import 'features/shell/main_shell.dart';
import 'features/auth/screens/auth_screen.dart';
import 'features/auth/screens/reset_password_screen.dart';
import 'features/search/screens/search_screen.dart';
import 'features/detail/screens/tv_seasons_screen.dart';
import 'features/together/screens/together_screen.dart';

GoRouter _newRouter() => GoRouter(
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
            path: '/profile',
            builder: (context, state) =>
                const _AccountScoped(child: ProfileScreen()),
          ),
        ]),
      ],
    ),
    // Hidden gems is a filter on Discover now.
    GoRoute(path: '/gems', redirect: (_, __) => '/swipe'),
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
    // An invite link that opened Pickd: the start screen goes on to the room.
    GoRoute(path: '/join', redirect: (_, __) => '/'),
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

class _PickdAppState extends ConsumerState<PickdApp>
    with WidgetsBindingObserver {
  late final _router = _newRouter();
  StreamSubscription<AuthState>? _authSub;
  bool _heard = false;
  bool _seenUser = false;
  String? _owner;

  @override
  void initState() {
    super.initState();
    // Before the router listens, so invite links stop here.
    WidgetsBinding.instance.addObserver(this);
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
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    super.dispose();
  }

  /// A link while Pickd is running. Left to the router, it would replace the
  /// screens, and an open room with them.
  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    if (!isInviteLink(routeInformation.uri)) return false;
    final code = inviteCode(routeInformation.uri);
    if (code == null) return true;
    ref.read(inviteProvider.notifier).state = code;
    final open = _router.routerDelegate.currentConfiguration.matches;
    // The start screen goes there itself; an open room listens for the code.
    if (open.last.matchedLocation != '/' &&
        !open.any((m) => m.matchedLocation == '/together')) {
      _router.push('/together');
    }
    return true;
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
