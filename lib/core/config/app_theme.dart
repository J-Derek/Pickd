import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Design tokens and theme. See docs/DESIGN.md.
class AppTheme {
  static const bgPrimary = Color(0xFF0B0C0E);
  static const bgSurface = Color(0xFF15171A);
  static const bgElevated = Color(0xFF1F2226);
  static const line = Color(0xFF2B2F34);

  static const textPrimary = Color(0xFFF5F3EE);
  static const textSecondary = Color(0xFFB3B6BA);
  static const textMuted = Color(0xFF8D9197);

  /// The only accent. Means "picked": saved, selected or active.
  static const pick = Color(0xFF6BE3EA);
  static const onPick = Color(0xFF07262A);
  static const error = Color(0xFFFF8A7A);

  static const gutter = 20.0;
  static const radiusSmall = 10.0;
  static const radius = 14.0;
  static const radiusSheet = 22.0;

  /// Film-credit lettering for titles and headings.
  static TextStyle title(double size) => TextStyle(
        fontFamily: 'SofiaSansExtraCondensed',
        fontSize: size,
        fontWeight: FontWeight.w800,
        fontVariations: const [FontVariation('wght', 800)],
        height: 1,
        color: textPrimary,
      );

  static TextStyle text(
    double size, {
    int weight = 500,
    Color color = textPrimary,
    double? height,
  }) =>
      TextStyle(
        fontFamily: 'SofiaSans',
        fontSize: size,
        fontWeight: FontWeight.values[weight ~/ 100 - 1],
        fontVariations: [FontVariation('wght', weight.toDouble())],
        height: height,
        color: color,
      );

  static ThemeData get theme {
    final button = text(17, weight: 700);
    OutlineInputBorder field(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(27),
          borderSide: BorderSide(color: color, width: 2),
        );
    return ThemeData(
      brightness: Brightness.dark,
      fontFamily: 'SofiaSans',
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
        headlineLarge: title(42),
        headlineMedium: title(30),
        titleLarge: text(18, weight: 700),
        titleMedium: text(16, weight: 700),
        bodyLarge: text(16, height: 1.5),
        bodyMedium: text(16, color: textSecondary, height: 1.4),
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
          disabledForegroundColor: textSecondary,
          minimumSize: const Size(64, 54),
          shape: const StadiumBorder(),
          textStyle: button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size(48, 48),
          textStyle: text(16, weight: 600),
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
        hintStyle: text(16, color: textSecondary),
        labelStyle: text(16, color: textSecondary),
        floatingLabelStyle: text(14, color: textSecondary),
        errorStyle: text(14, color: error),
        prefixIconColor: textSecondary,
        suffixIconColor: textSecondary,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        border: field(Colors.transparent),
        enabledBorder: field(Colors.transparent),
        focusedBorder: field(pick),
        errorBorder: field(error),
        focusedErrorBorder: field(error),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? onPick : textSecondary),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? pick : bgElevated),
        trackOutlineColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? pick : textMuted),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: textSecondary,
        titleTextStyle: text(17, weight: 600),
        subtitleTextStyle: text(14, color: textSecondary),
        contentPadding: const EdgeInsets.symmetric(horizontal: gutter),
        minTileHeight: 56,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: bgElevated,
        contentTextStyle: text(16, weight: 600),
        actionTextColor: pick,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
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
            borderRadius: BorderRadius.circular(radiusSheet)),
        titleTextStyle: title(30),
        contentTextStyle: text(16, color: textSecondary, height: 1.4),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: bgElevated,
        disabledColor: bgElevated,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: text(16, weight: 600),
        iconTheme: const IconThemeData(color: textSecondary, size: 18),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: bgElevated,
        surfaceTintColor: Colors.transparent,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
        labelTextStyle: WidgetStatePropertyAll(text(16, weight: 600)),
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
