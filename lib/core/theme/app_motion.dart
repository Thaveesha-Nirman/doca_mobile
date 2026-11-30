import 'package:flutter/animation.dart';
/// Centralized animation durations and curves used throughout the app.
///
/// This class cannot be instantiated or extended

abstract final class AppMotion {
  /// Duration for quick, subtle animations.
  static const Duration fast = Duration(milliseconds: 180);
  /// Default duration for most animations.
  static const Duration normal = Duration(milliseconds: 280);
    /// Duration for slower, more noticeable animations.

  static const Duration slow = Duration(milliseconds: 420);
    /// Standard easing curve used across app animations.


  static const Curve standardCurve = Curves.easeOutCubic;
}
/// Defines the shared animation durations and easing curve used throughout the app.
