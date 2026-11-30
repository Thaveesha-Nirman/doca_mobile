import 'dart:ui';

abstract final class AppColors {
  // Warm light mode canvas & surfaces
  static const background = Color(0xFFFFFBF7);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceElevated = Color(0xFFFFF4E8);

  // Brand accents (Smart Health warm orange + violet)
  static const primary = Color(0xFFFF7A00);
  static const primaryLight = Color(0xFFFF9B3D);
  static const primarySoft = Color(0xFFFFE8D1);
  static const secondary = Color(0xFF7E57FF);

  // Background ambient glow
  static const peachGlow = Color(0xFFFFE5C8);

  // Pastel card & badge tints
  static const pastelMint = Color(0xFFCBE8E0);
  static const pastelBlue = Color(0xFFC9D4FA);
  static const pastelYellow = Color(0xFFEFE08B);
  static const pastelLavender = Color(0xFFDCD3F9);
  static const pastelPink = Color(0xFFFBE1DF);

  // Typography
  static const textPrimary = Color(0xFF1A1C1E);
  static const textSecondary = Color(0xFF6E717A);
  static const textOnPrimary = Color(0xFFFFFFFF);

  // Borders & semantic status
  static const border = Color(0xFFEDE5DC);
  static const success = Color(0xFF16A34A);
  static const error = Color(0xFFE5484D);
  static const warning = Color(0xFFF59E0B);
}
/// Defines the shared brand, surface, typography, and semantic colors used
/// throughout the app.
