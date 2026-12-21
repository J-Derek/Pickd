import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/features/shell/main_shell.dart';

int _discoverBuilds = 0;

/// Stands in for Discover: it has a count the user changes, and it counts how
/// often it is created.
class _Discover extends StatefulWidget {
  const _Discover();

  @override
  State<_Discover> createState() => _DiscoverState();
}

class _DiscoverState extends State<_Discover> {
  int bumps = 0;

  @override
  void initState() {
    super.initState();
    _discoverBuilds++;
  }

  @override
  Widget build(BuildContext context) => Center(
        child: TextButton(
          onPressed: () => setState(() => bumps++),
          child: Text('bumps $bumps'),
        ),
      );
}

GoRouter _router() => GoRouter(
      initialLocation: '/swipe',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) =>
              MainShell(navigationShell: navigationShell),
          branches: [
            StatefulShellBranch(routes: [
              GoRoute(path: '/swipe', builder: (_, __) => const _Discover()),
            ]),
            for (final (path, label) in [
              ('/search', 'Search page'),
              ('/watchlist', 'Watchlist page'),
              ('/gems', 'Gems page'),
              ('/profile', 'Profile page'),
            ])
              StatefulShellBranch(routes: [
                GoRoute(
                  path: path,
                  builder: (_, __) => Center(child: Text(label)),
                ),
              ]),
          ],
        ),
      ],
    );

void main() {
  testWidgets('switching tabs keeps Discover and does not build it again',
      (tester) async {
    _discoverBuilds = 0;
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.theme,
      routerConfig: _router(),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('bumps 0'));
    await tester.pump();
    expect(find.text('bumps 1'), findsOneWidget);

    for (final tab in ['Search', 'Watchlist', 'Gems', 'Profile', 'Discover']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
    }

    expect(find.text('bumps 1'), findsOneWidget);
    expect(_discoverBuilds, 1);
  });
}
