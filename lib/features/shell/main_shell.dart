import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/config/app_theme.dart';

/// Grounded, edge-to-edge frosted bottom navigation around the five main screens.
class MainShell extends StatelessWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  static const _tabs = [
    ('/swipe', LucideIcons.clapperboard, 'Discover'),
    ('/search', LucideIcons.search, 'Search'),
    ('/watchlist', LucideIcons.bookmark, 'Watchlist'),
    ('/gems', LucideIcons.gem, 'Gems'),
    ('/profile', LucideIcons.user, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final index =
        _tabs.indexWhere((t) => t.$1 == location).clamp(0, _tabs.length - 1);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (index != 0) {
          context.go('/swipe');
          return;
        }
        final leave = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Leave Pickd?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Stay'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Leave'),
              ),
            ],
          ),
        );
        if (leave == true) SystemNavigator.pop();
      },
      child: Scaffold(
        body: child,
        bottomNavigationBar: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.bgPrimary.withValues(alpha: 0.88),
                border: const Border(
                  top: BorderSide(color: AppTheme.line, width: 0.75),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    for (final (i, tab) in _tabs.indexed)
                      Expanded(child: _item(context, tab, i == index)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(
      BuildContext context, (String, IconData, String) tab, bool selected) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          context.go(tab.$1);
        },
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                height: 2,
                width: selected ? 20 : 0,
                decoration: BoxDecoration(
                  color: AppTheme.pick,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
              const SizedBox(height: 8),
              Icon(
                tab.$2,
                size: 22,
                color: selected ? AppTheme.textPrimary : AppTheme.textMuted,
              ),
              const SizedBox(height: 4),
              Text(
                tab.$3,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.2),
                style: AppTheme.text(
                  10.5,
                  weight: selected ? 700 : 500,
                  color: selected ? AppTheme.textPrimary : AppTheme.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
