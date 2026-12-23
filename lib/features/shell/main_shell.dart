import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/config/app_theme.dart';
import '../../core/services/hive_service.dart';
import '../../core/services/update_service.dart';
import '../../core/widgets/update_dialog.dart';

/// Grounded, edge-to-edge bottom navigation around the five main screens.
/// Each tab keeps its own state, so switching tabs does not rebuild a screen.
class MainShell extends StatefulWidget {
  final StatefulNavigationShell navigationShell;

  const MainShell({super.key, required this.navigationShell});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const _tabs = [
    (LucideIcons.clapperboard, 'Discover'),
    (LucideIcons.search, 'Search'),
    (LucideIcons.bookmark, 'Watchlist'),
    (LucideIcons.gem, 'Gems'),
    (LucideIcons.user, 'Profile'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
  }

  Future<void> _checkUpdate() async {
    if (!HiveService.isPrefsOpen) return;
    final info = await UpdateService.checkForUpdate();
    if (info != null && mounted) {
      await showUpdateDialog(context, info);
    }
  }

  /// Leaving a tab closes its keyboard, since the tab stays alive behind it.
  void _goTab(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.navigationShell.goBranch(index);
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.navigationShell.currentIndex;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (index != 0) {
          _goTab(0);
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
        body: widget.navigationShell,
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppTheme.bgPrimary,
            border: Border(top: BorderSide(color: AppTheme.line, width: 0.75)),
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                for (final (i, tab) in _tabs.indexed)
                  Expanded(child: _item(context, tab, i, i == index)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, (IconData, String) tab, int i,
      bool selected) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          _goTab(i);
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
                tab.$1,
                size: 22,
                color: selected ? AppTheme.textPrimary : AppTheme.textMuted,
              ),
              const SizedBox(height: 4),
              Text(
                tab.$2,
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
