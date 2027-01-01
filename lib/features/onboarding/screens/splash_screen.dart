import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/invite_link.dart';
import '../../auth/services/migration_service.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _navigate();
  }

  Future<void> _navigate() async {
    final fade = Future<void>.delayed(const Duration(milliseconds: 520));
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      try {
        await Supabase.instance.client.auth
            .signInAnonymously()
            .timeout(const Duration(seconds: 4));
      } catch (_) {
        // Ignore, fallback to local storage
      }
    } else if (session.user.isAnonymous == false) {
      ref.read(migrationServiceProvider).flushPendingSync();
    }

    await fade;
    if (!mounted) return;
    final currentPath =
        GoRouter.of(context).routerDelegate.currentConfiguration.uri.path;
    if (currentPath == '/reset-password') return;
    final router = GoRouter.of(context);
    final invited = ref.read(inviteProvider) != null;
    router.go(HiveService.getProfile().onboardingComplete
        ? '/swipe'
        : '/onboarding/mood');
    // On top, once that has arrived, so Back leads there.
    if (invited) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => router.push('/together'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.1),
                radius: 0.9,
                colors: [
                  AppTheme.pickTint,
                  AppTheme.bgPrimary,
                ],
              ),
            ),
          ),
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: reduce ? 1.0 : 0.0, end: 1.0),
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              builder: (_, value, child) => Opacity(
                opacity: value,
                child: Transform.scale(
                  scale: 0.92 + 0.08 * value,
                  child: child,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusSheet),
                        border: Border.all(color: AppTheme.lineStrong),
                      ),
                      child: ClipRRect(
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusSheet),
                        child: Image.asset(
                          'assets/images/pickd_logo_enhanced.jpg',
                          width: 96,
                          height: 96,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Pickd', style: AppTheme.title(56)),
                  const SizedBox(height: 8),
                  Text(
                    'STOP SCROLLING · START WATCHING',
                    style: AppTheme.kicker(AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
