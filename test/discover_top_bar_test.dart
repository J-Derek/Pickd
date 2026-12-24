import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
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
  _EmptyDeck(super.ref);

  @override
  Future<void> loadDeck({bool gemsMode = false, MediaFilter? filter}) async {}
}

/// Every label the mood pill can show: none, tonight, and each mood alone and
/// with more picked.
final _moods = <String, (List<String>, bool)>{
  'Mood': (const [], false),
  'Tonight': (const [], true),
  for (final (i, g) in kGenres.indexed)
    for (var more = 0; more <= 2; more++)
      '${g.label}${more == 0 ? '' : ' +$more'}': (
        [
          for (var k = 0; k <= more; k++)
            '${kGenres[(i + k) % kGenres.length].id}'
        ],
        false,
      ),
};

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

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        currentUserProvider.overrideWithValue(null),
        swipeDeckProvider.overrideWith((ref) => _EmptyDeck(ref)),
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

  RenderParagraph paragraph(WidgetTester tester, String text) =>
      tester.renderObject<RenderParagraph>(find.text(text));

  for (final width in [360.0, 381.0, 412.0, 430.0, 460.0, 600.0]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('$width wide at ${scale}x: nothing newly cut', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // The room the text had before the button: the screen less the gutters,
        // a 204 pill, a gap, and the old pill's border, padding and icon.
        final before = width - 298;

        final cut = <String>[];
        for (final MapEntry(key: label, value: (ids, tonight))
            in _moods.entries) {
          final profile = HiveService.getProfile()..selectedMoodIds = ids;
          await HiveService.saveProfile(profile);
          await HiveService.setShortRuntimeOnly(tonight);
          await pump(tester);

          final mood = paragraph(tester, label);
          final wants = mood.getMaxIntrinsicWidth(double.infinity);
          if (wants <= before && mood.didExceedMaxLines) cut.add(label);
          // Never less than before, so what was already cut is not worse.
          if (mood.didExceedMaxLines) {
            expect(mood.size.width, greaterThanOrEqualTo(before), reason: label);
          }
          expect(paragraph(tester, 'Movies').didExceedMaxLines, isFalse);
          expect(tester.takeException(), isNull);
        }
        expect(cut, isEmpty);
      });
    }
  }

  testWidgets('both buttons are named, and Pick together opens the room',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = HiveService.getProfile()..selectedMoodIds = ['80', '35'];
    await HiveService.saveProfile(profile);
    await pump(tester);
    expect(find.bySemanticsLabel('Change mood, Crime +1'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Pick together'));
    await tester.pumpAndSettle();
    expect(find.text('The room'), findsOneWidget);
  });
}
