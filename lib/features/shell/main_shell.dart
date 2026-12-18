import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/config/app_theme.dart';

/// Bottom navigation around the five main screens.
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
        bottomNavigationBar: Material(
          color: AppTheme.bgPrimary,
          child: SafeArea(
            child: Row(
              children: [
                for (final (i, tab) in _tabs.indexed)
                  Expanded(child: _item(context, tab, i == index)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(
      BuildContext context, (String, IconData, String) tab, bool selected) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: () => context.go(tab.$1),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(tab.$2,
                  size: 24,
                  color: selected ? AppTheme.pick : AppTheme.textMuted),
              const SizedBox(height: 4),
              Text(
                tab.$3,
                maxLines: 1,
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.2),
                style: AppTheme.text(12,
                    weight: 600,
                    color:
                        selected ? AppTheme.textPrimary : AppTheme.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
