import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Design tokens and theme ("Cinema Darkroom"). See docs/DESIGN.md.
class AppTheme {
  // Color 1 — Obsidian & Film-Stock (Neutrals)
  static const bgPrimary = Color(0xFF09090B);
  static const bgSurface = Color(0xFF121317);
  static const bgElevated = Color(0xFF1B1D22);
  static const line = Color(0x14FFFFFF);
  static const lineStrong = Color(0x26FFFFFF);

  static const textPrimary = Color(0xFFF4F1EA);
  static const textSecondary = Color(0xFFA6AAB2);
  static const textMuted = Color(0xFF858A93);

  // Color 2 — Pickd Aqua (Deep, Tint, Muted, Base, Bright)
  static const onPick = Color(0xFF062024);
  static const pickTint = Color(0x1C5CE1E6);
  static const pickMuted = Color(0xFF2B8A91);
  static const pick = Color(0xFF5CE1E6);
  static const pickBright = Color(0xFF9AF3F7);

  // Color 3 — Cinema Crimson (Tint, Base, Soft)
  static const errorTint = Color(0x22E05252);
  static const error = Color(0xFFE05252);
  static const love = Color(0xFFFF8A80);

  static const gutter = 20.0;
  static const radiusSmall = 10.0;
  static const radius = 14.0;
  static const radiusCard = 16.0;
  static const radiusPosterHero = 18.0;
  static const radiusSheet = 24.0;

  /// Film-credit lettering for titles and headings.
  static TextStyle title(double size, {Color color = textPrimary}) {
    // Screens ask for sizes made for a condensed face; this one is much wider.
    final drawn = math.max(12.0, size * .7);
    return TextStyle(
      fontFamily: 'BricolageGrotesque',
      fontSize: drawn,
      fontWeight: FontWeight.w800,
      fontVariations: [
        const FontVariation('wght', 800),
        FontVariation('opsz', drawn.clamp(12.0, 96.0)),
      ],
      height: 1.08,
      letterSpacing: -.02 * drawn,
      color: color,
    );
  }

  /// Tracked uppercase editorial kicker for section labels and step counters.
  static TextStyle kicker([Color color = textMuted]) => TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 12,
        fontWeight: FontWeight.w700,
        fontVariations: const [FontVariation('wght', 700)],
        letterSpacing: 1.4,
        color: color,
      );

  static TextStyle text(
    double size, {
    int weight = 500,
    Color color = textPrimary,
    double? height,
  }) =>
      TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: size,
        fontWeight: FontWeight.values[weight ~/ 100 - 1],
        fontVariations: [FontVariation('wght', weight.toDouble())],
        height: height,
        color: color,
      );

  static ThemeData get theme {
    final button = text(16, weight: 700);
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: color, width: width),
        );
    return ThemeData(
      brightness: Brightness.dark,
      fontFamily: 'PlusJakartaSans',
      scaffoldBackgroundColor: bgPrimary,
      colorScheme: const ColorScheme.dark(
        primary: pick,
        onPrimary: onPick,
        secondary: pick,
        onSecondary: onPick,
        surface: bgSurface,
        onSurface: textPrimary,
        onSurfaceVariant: textSecondary,
        error: error,
        onError: bgPrimary,
        outline: line,
      ),
      textTheme: TextTheme(
        displayLarge: title(50),
        headlineLarge: title(40),
        headlineMedium: title(30),
        titleLarge: text(18, weight: 700),
        titleMedium: text(16, weight: 700),
        bodyLarge: text(16, height: 1.5),
        bodyMedium: text(15, color: textSecondary, height: 1.45),
        bodySmall: text(14, color: textSecondary, height: 1.4),
        labelLarge: button,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bgPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: title(30),
        iconTheme: const IconThemeData(color: textPrimary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: textPrimary,
          foregroundColor: bgPrimary,
          disabledBackgroundColor: bgElevated,
          disabledForegroundColor: textMuted,
          minimumSize: const Size(64, 52),
          shape: const StadiumBorder(),
          textStyle: button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size(48, 48),
          textStyle: text(15, weight: 600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size(48, 48),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: bgElevated,
        hintStyle: text(15, color: textMuted),
        labelStyle: text(15, color: textSecondary),
        // A floating label is drawn at three quarters: 12.
        floatingLabelStyle: text(16, color: textSecondary),
        errorStyle: text(13, color: love),
        prefixIconColor: textSecondary,
        suffixIconColor: textSecondary,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: field(line),
        enabledBorder: field(line),
        focusedBorder: field(pick, 1.5),
        errorBorder: field(error, 1.5),
        focusedErrorBorder: field(error, 1.5),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? onPick : textSecondary),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? pick : bgElevated),
        trackOutlineColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? pick : lineStrong),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: textSecondary,
        titleTextStyle: text(16, weight: 600),
        subtitleTextStyle: text(14, color: textSecondary),
        contentPadding: const EdgeInsets.symmetric(horizontal: gutter),
        minTileHeight: 54,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: bgElevated,
        contentTextStyle: text(15, weight: 600),
        actionTextColor: pick,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: const BorderSide(color: lineStrong),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: bgSurface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: textMuted,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusSheet)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: bgSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSheet),
          side: const BorderSide(color: line),
        ),
        titleTextStyle: title(30),
        contentTextStyle: text(15, color: textSecondary, height: 1.45),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: bgElevated,
        disabledColor: bgElevated,
        selectedColor: pickTint,
        checkmarkColor: pick,
        side: const BorderSide(color: line),
        shape: const StadiumBorder(),
        labelStyle: text(14, weight: 600),
        iconTheme: const IconThemeData(color: textSecondary, size: 16),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: bgElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: const BorderSide(color: lineStrong),
        ),
        labelTextStyle: WidgetStatePropertyAll(text(15, weight: 600)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: pick),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
