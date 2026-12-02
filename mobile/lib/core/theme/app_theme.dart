import 'package:flutter/material.dart';

abstract final class AppPalette {
  static const emerald = Color(0xFF006D49);
  static const ink = Color(0xFF142E24);
  static const muted = Color(0xFF466256);
  static const canvas = Color(0xFFF1F6F2);
  static const mint = Color(0xFFE2F2E8);
  static const surface = Color(0xFFFCFEFC);
  static const softMint = Color(0xFFF7FAF7);
  static const divider = Color(0xFFD5E3DA);
  static const outline = Color(0xFF718779);
  static const mintOutline = Color(0xFF9CC5AE);
  static const progressComplete = Color(0xFF8ABCA5);
  static const error = Color(0xFF9E3035);
  static const errorSoft = Color(0xFFFBE9E7);
}

abstract final class AppSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const page = 20.0;
  static const xl = 24.0;
  static const section = 32.0;
  static const contentWidth = 560.0;
}

abstract final class AppRadius {
  static const field = 14.0;
  static const action = 16.0;
  static const card = 20.0;
  static const sheet = 28.0;
}

enum AppStatusTone {
  neutral(AppPalette.canvas, AppPalette.muted),
  positive(AppPalette.mint, AppPalette.emerald),
  warning(Color(0xFFFFF0D5), Color(0xFF704600)),
  critical(AppPalette.errorSoft, AppPalette.error),
  info(Color(0xFFE7EDF5), Color(0xFF315578));

  const AppStatusTone(this.background, this.foreground);

  final Color background;
  final Color foreground;
}

abstract final class AppTheme {
  static final lightTheme = _build();
  static const actionSize = Size(0, 52);
  static const actionShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.action)),
  );
  static const cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
    side: BorderSide(color: AppPalette.divider),
  );

  static ThemeData _build() {
    final colors = ColorScheme.fromSeed(seedColor: AppPalette.emerald).copyWith(
      primary: AppPalette.emerald,
      onPrimary: Colors.white,
      primaryContainer: AppPalette.mint,
      onPrimaryContainer: AppPalette.ink,
      secondary: AppPalette.muted,
      onSecondary: Colors.white,
      secondaryContainer: AppPalette.mint,
      onSecondaryContainer: AppPalette.ink,
      surface: AppPalette.surface,
      surfaceContainerLowest: AppPalette.surface,
      surfaceContainerLow: AppPalette.softMint,
      surfaceContainer: AppPalette.canvas,
      onSurface: AppPalette.ink,
      onSurfaceVariant: AppPalette.muted,
      outline: AppPalette.outline,
      outlineVariant: AppPalette.divider,
      error: AppPalette.error,
      onError: Colors.white,
      errorContainer: AppPalette.errorSoft,
      onErrorContainer: AppPalette.error,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    final type = base.textTheme.apply(
      bodyColor: colors.onSurface,
      displayColor: colors.onSurface,
    );
    final typography = type.copyWith(
      headlineLarge: type.headlineLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
        height: 1.12,
      ),
      headlineMedium: type.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
        height: 1.15,
      ),
      headlineSmall: type.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        height: 1.12,
      ),
      titleLarge: type.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: type.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: type.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      bodyMedium: type.bodyMedium?.copyWith(height: 1.43),
      labelLarge: type.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    );

    OutlineInputBorder fieldBorder(Color color, {double width = 1}) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      textTheme: typography,
      scaffoldBackgroundColor: AppPalette.canvas,
      dividerTheme: const DividerThemeData(
        color: AppPalette.divider,
        thickness: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: actionSize,
          shape: actionShape,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.md,
          ),
          textStyle: typography.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: actionSize,
          shape: actionShape,
          side: BorderSide(color: colors.outline),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.md,
          ),
          textStyle: typography.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: actionShape,
          textStyle: typography.labelLarge,
        ),
      ),
      cardTheme: const CardThemeData(
        color: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: cardShape,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: AppPalette.canvas,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        border: fieldBorder(colors.outline),
        enabledBorder: fieldBorder(colors.outline),
        focusedBorder: fieldBorder(colors.primary, width: 2),
        errorBorder: fieldBorder(colors.error),
        focusedErrorBorder: fieldBorder(colors.error, width: 2),
        helperStyle: typography.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
        hintStyle: typography.bodyMedium?.copyWith(
          color: colors.onSurfaceVariant,
        ),
        prefixIconColor: colors.onSurfaceVariant,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.sheet)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppPalette.surface,
        modalBackgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: AppPalette.outline,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppPalette.canvas,
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: typography.titleLarge,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: AppPalette.mint,
        indicatorShape: const StadiumBorder(),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return typography.labelMedium?.copyWith(
            color: selected ? colors.primary : colors.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 23,
            color: states.contains(WidgetState.selected)
                ? colors.primary
                : colors.onSurfaceVariant,
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: const StadiumBorder(),
        side: BorderSide.none,
        backgroundColor: AppPalette.mint,
        labelStyle: typography.labelMedium?.copyWith(
          color: colors.onPrimaryContainer,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          shape: const WidgetStatePropertyAll(actionShape),
          side: WidgetStatePropertyAll(
            BorderSide(color: colors.outlineVariant),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.primaryContainer
                : colors.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.primary
                : colors.onSurfaceVariant,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.onSurface,
        contentTextStyle: typography.bodyMedium?.copyWith(color: Colors.white),
        shape: actionShape,
      ),
    );
  }
}
