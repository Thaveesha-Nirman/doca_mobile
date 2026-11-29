import 'dart:ui';

abstract final class AppColors {
  static const background = Color(0xFF080B14);
  static const surface = Color(0xFF111625);
  static const surfaceElevated = Color(0xFF171D2E);

  static const primary = Color(0xFF7C5CFC);
  static const secondary = Color(0xFF20C7B7);

  static const textPrimary = Color(0xFFF7F8FC);
  static const textSecondary = Color(0xFF9AA4B5);

  static const border = Color(0xFF252C3D);
  static const error = Color(0xFFFF5D73);
  static const warning = Color(0xFFF6C453);
}// Keep the app's shared colours in one place so screens use a consistent palette.
// Define colours for backgrounds, surfaces, text, accents, borders, and status messages.