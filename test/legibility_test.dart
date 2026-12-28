import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/tv_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/widgets/ambient_backdrop.dart';
import 'package:pickd/features/profile/screens/swipe_history_screen.dart';

import 'support/real_fonts.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

/// No text under 12, and every text colour at 4.5 to 1 where it is used.
void main() {
  final sources = [
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart')) (f.path, f.readAsStringSync())
  ];

  test('no text is smaller than 12', () {
    final size = RegExp(
        r'(?:AppTheme\.)?\b(?:text|title)\(\s*(\d+(?:\.\d+)?)\s*[,)]|fontSize:\s*(\d+(?:\.\d+)?)');
    expect([
      for (final (path, code) in sources)
        for (final m in size.allMatches(code))
          if (double.parse(m[1] ?? m[2]!) < 12) '$path: ${m[0]}'
    ], isEmpty);
    expect(AppTheme.kicker().fontSize, greaterThanOrEqualTo(12));
  });

  test('text colours read on every solid surface', () {
    const surfaces = [
      AppTheme.bgPrimary,
      AppTheme.bgSurface,
      AppTheme.bgElevated,
    ];
    for (final surface in surfaces) {
      for (final color in [
        AppTheme.textPrimary,
        AppTheme.textSecondary,
        AppTheme.textMuted,
        AppTheme.pick,
        AppTheme.love,
      ]) {
        expect(_contrast(color, surface), greaterThanOrEqualTo(4.5),
            reason: '$color on $surface');
      }
    }
    // The base red is 4.41 on a raised surface: for icons and borders only.
    final red = RegExp(r'AppTheme\.text\([^()]*color: AppTheme\.error\b');
    expect([
      for (final (path, code) in sources)
        if (red.hasMatch(code)) path
    ], isEmpty);
  });

  test('secondary text reads over a white poster glow', () {
    for (final alpha in [
      AmbientBackdrop.scrimTop,
      AmbientBackdrop.scrimMiddle
    ]) {
      final behind = Color.alphaBlend(
          AppTheme.bgPrimary.withValues(alpha: alpha), Colors.white);
      for (final color in [AppTheme.textSecondary, AppTheme.love]) {
        expect(_contrast(color, behind), greaterThanOrEqualTo(4.5),
            reason: '$color under a $alpha scrim');
      }
    }
  });

  testWidgets('swipe history fits a 320 phone with large text', (tester) async {
    await loadRealFonts();
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
    addTearDown(Hive.close);
    var id = 0;
    for (final action in ['save', 'skip', 'watched']) {
      for (final tv in [false, true]) {
        final film = MovieModel(
            id: ++id,
            title: 'A title long enough to fill the row',
            overview: '',
            voteAverage: 7,
            popularity: 1,
            genreIds: const [18]);
        await HiveService.addToSwipeHistory(
            tv
                ? MediaItem.tv(TvModel(
                    id: id,
                    name: film.title,
                    overview: '',
                    voteAverage: 7,
                    popularity: 1,
                    genreIds: const [18]))
                : MediaItem.movie(film),
            action);
      }
    }
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserProvider.overrideWithValue(null)],
      child:
          MaterialApp(theme: AppTheme.theme, home: const SwipeHistoryScreen()),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
