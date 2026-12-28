import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/config/mood_config.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';
import 'package:pickd/features/swipe/screens/swipe_screen.dart';

import 'support/real_fonts.dart';

class _EmptyDeck extends SwipeDeckNotifier {
  _EmptyDeck(super.ref, {required MediaFilter show, required bool gems}) {
    state = SwipeDeckState(filter: show, gems: gems);
  }

  @override
  Future<void> loadDeck({bool? gems, MediaFilter? filter}) async {}
}

/// Each thing the button can name first, and the choices behind it.
typedef _Choices = ({List<String> moods, bool tonight, bool old});

/// Each word the button can start with.
const _kinds = <(MediaFilter, bool, String?)>[
  (MediaFilter.both, false, null),
  (MediaFilter.moviesOnly, false, 'Movies'),
  (MediaFilter.tvOnly, false, 'TV'),
  (MediaFilter.both, true, 'Gems'),
  (MediaFilter.moviesOnly, true, 'Movie gems'),
  (MediaFilter.tvOnly, true, 'TV gems'),
];

/// Nothing, only the other choices, each mood alone, and each mood first with
/// every other one on, which gives the longest "+N".
final _choices = <_Choices>[
  (moods: const [], tonight: false, old: false),
  (moods: const [], tonight: true, old: false),
  (moods: const [], tonight: false, old: true),
  (moods: const [], tonight: true, old: true),
  for (final g in kGenres) ...[
    (moods: ['${g.id}'], tonight: false, old: false),
    (
      moods: ['${g.id}', for (final o in kGenres) if (o.id != g.id) '${o.id}'],
      tonight: true,
      old: true,
    ),
  ],
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await loadRealFonts();
    Hive.registerAdapter(UserProfileModelAdapter());
  });
  setUp(() async {
    // In memory, as file writes never finish inside a widget test.
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
  });
  tearDown(Hive.close);

  Future<void> pump(WidgetTester tester,
      {MediaFilter show = MediaFilter.both, bool gems = false}) async {
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        currentUserProvider.overrideWithValue(null),
        swipeDeckProvider.overrideWith(
            (ref) => _EmptyDeck(ref, show: show, gems: gems)),
      ],
      child: MaterialApp.router(
        theme: AppTheme.theme,
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => const SwipeScreen()),
          GoRoute(
              path: '/together',
              builder: (_, __) => const Scaffold(body: Text('The room'))),
        ]),
      ),
    ));
    await tester.pump();
  }

  Future<void> choose(_Choices c) async {
    final profile = HiveService.getProfile()
      ..selectedMoodIds = c.moods
      ..allowOldMovies = c.old;
    await HiveService.saveProfile(profile);
    await HiveService.setShortRuntimeOnly(c.tonight);
  }

  RenderParagraph paragraph(WidgetTester tester, String text) =>
      tester.renderObject<RenderParagraph>(find.text(text));

  void expectWhole(WidgetTester tester, String text) {
    final p = paragraph(tester, text);
    expect(p.didExceedMaxLines, isFalse, reason: text);
    expect(p.size.width,
        greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - .01),
        reason: text);
  }

  for (final width in [320.0, 360.0, 381.0, 412.0, 430.0, 460.0, 600.0]) {
    // 2.0x checks the row's own 1.3x limit.
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('$width wide at ${scale}x: only the first choice is cut',
          (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        for (final (show, gems, what) in _kinds) {
          for (final c in _choices) {
            await choose(c);
            await pump(tester, show: show, gems: gems);
            expect(tester.takeException(), isNull);

            final names = [
              for (final id in c.moods)
                kGenreLabels[int.parse(id)]!,
              if (c.tonight) 'Tonight',
              if (c.old) 'Older films',
            ];
            if (names.isEmpty) {
              expectWhole(tester, what ?? 'Filters');
              continue;
            }
            if (what != null) expectWhole(tester, '$what · ');
            if (names.length > 1) {
              expectWhole(tester, ' +${names.length - 1}');
            }
            final first = paragraph(tester, names.first);
            // Shortened or not, some of it still shows.
            if (first.didExceedMaxLines) {
              expect(first.size.width, greaterThan(40), reason: names.first);
            }
          }
        }
      });
    }
  }

  for (final (show, gems, moods, tonight, old, texts, spoken) in [
    (MediaFilter.both, false, <String>[], false, false, ['Filters'], 'Filters'),
    (MediaFilter.tvOnly, false, <String>[], false, false, ['TV'], 'Filters, TV'),
    (MediaFilter.tvOnly, false, <String>[], true, false, ['TV · ', 'Tonight'],
        'Filters, TV, About 90 minutes or less'),
    (MediaFilter.both, false, <String>[], true, true, ['Tonight', ' +1'],
        'Filters, About 90 minutes or less, Films from 1990 and older'),
    (MediaFilter.both, false, <String>[], false, true, ['Older films'],
        'Filters, Films from 1990 and older'),
    (MediaFilter.moviesOnly, true, ['35', '18'], false, false,
        ['Movie gems · ', 'Comedy', ' +1'],
        'Filters, Movies, Hidden gems, Comedy, Drama'),
    (MediaFilter.both, true, ['18'], false, false, ['Gems · ', 'Drama'],
        'Filters, Hidden gems, Drama'),
  ]) {
    testWidgets('the button says ${texts.join()} and reads it all out',
        (tester) async {
      await choose((moods: moods, tonight: tonight, old: old));
      await pump(tester, show: show, gems: gems);
      for (final text in texts) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.bySemanticsLabel(spoken), findsOneWidget);
      expect(find.byIcon(LucideIcons.slidersHorizontal), findsOneWidget);
    });
  }

  testWidgets('Pick together opens the room', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester);
    await tester.tap(find.bySemanticsLabel('Pick together'));
    await tester.pumpAndSettle();
    expect(find.text('The room'), findsOneWidget);
  });
}
