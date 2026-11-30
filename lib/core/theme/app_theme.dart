import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Provides the shared Material 3 theme using Doca's colour tokens.
abstract final class AppTheme {
  /// Builds the dark theme
  static ThemeData get dark {
    // Starts with the primary brand color, then applies the app's color tokens
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Brightness.dark,
        ).copyWith(
          primary: AppColors.primary,
          secondary: AppColors.secondary,
          surface: AppColors.surface,
          error: AppColors.error,
        );
    // Combines the generated color scheme and shared tokens into the final dark theme.

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,
      dividerColor: AppColors.border,
      textTheme: ThemeData.dark().textTheme.apply(
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary,
      ),
    );
  }
}
// AppTheme centralizes the app's Material 3 theme configuration.
