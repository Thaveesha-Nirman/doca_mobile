import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../core/services/api_service.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/presentation/screens/auth_welcome_screen.dart';
import '../features/auth/presentation/widgets/auth_assets.dart';
import '../features/navigation/presentation/screens/main_navigation_screen.dart';
/// Provides the core app setup, authentication routing, theming, and animated splash-screen dependencies.

class DocaApp extends StatelessWidget {
  const DocaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Doca',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        overscroll: false,
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.stylus,
          PointerDeviceKind.trackpad,
        },
      ),
      theme: AppTheme.light.copyWith(
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          },
        ),
      ),
      home: const _AuthGate(),
    );
  }
}
/// Configures and launches the Doca application with its theme, scrolling behavior, transitions, and authentication gate.
class _AuthGate extends StatefulWidget {
  const _AuthGate();
  /// Directs users to the appropriate screen based on their authentication state.

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> with TickerProviderStateMixin {
  late final AnimationController _spinController;
  late final AnimationController _pulseController;
  late final AnimationController _exitController;
  late final CurvedAnimation _exitCurve;

  bool _started = false;
  Widget? _targetScreen;
  bool _splashRemoved = false;

  @override
  void initState() {
    super.initState();

    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _exitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _exitCurve = CurvedAnimation(
      parent: _exitController,
      curve: Curves.easeOutCubic,
    );

    _exitController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        _spinController.stop();
        _pulseController.stop();
        setState(() => _splashRemoved = true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _bootAndResolve();
    }
  }

  Future<void> _bootAndResolve() async {
    // Run Firebase/profile check, resized GPU image pre-decoding, and
    // a short splash beat all in parallel so there is zero wasted wait time.
    final results = await Future.wait<Object?>([
      _resolveStartScreen(),
      AuthAssets.precacheAll(context),
      Future<void>.delayed(const Duration(milliseconds: 850)),
    ]);

    if (!mounted) return;
    final resolved = results[0]! as Widget;

    // Mount the resolved screen directly underneath (no Opacity wrapper on it
    // so Impeller Vulkan Liquid Glass stays at 120fps!)
    setState(() => _targetScreen = resolved);

    // Wait 1 frame so the destination paints cleanly, then dissolve the splash
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _exitController.forward();
    });
  }

  Future<Widget> _resolveStartScreen() async {
    // 1. Wait for Firebase to finish restoring any saved session from disk
    User? user;
    try {
      user = await FirebaseAuth.instance
          .authStateChanges()
          .first
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      user = FirebaseAuth.instance.currentUser;
    }

    if (user == null) {
      return const AuthWelcomeScreen();
    }

    // 2. Make sure the saved Firebase account wasn't revoked/deleted
    try {
      await user.getIdToken();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' ||
          e.code == 'user-disabled' ||
          e.code == 'invalid-user-token') {
        await FirebaseAuth.instance.signOut();
        return const AuthWelcomeScreen();
      }
    } catch (_) {
      // Network hiccup — keep the user signed in
    }

    // 3. Check if their Doca profile exists (only redirect to welcome if truly missing)
    try {
      final res = await ApiService.instance
          .getMyProfile()
          .timeout(const Duration(seconds: 5));
      if (res['user'] == null) {
        return const AuthWelcomeScreen();
      }
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('404') || msg.contains('profile not found')) {
        return const AuthWelcomeScreen();
      }
      // If the server is temporarily unreachable, still open the app so they aren't logged out
    }

    return const MainNavigationScreen();
  }

  @override
  void dispose() {
    _spinController.dispose();
    _pulseController.dispose();
    _exitCurve.dispose();
    _exitController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_splashRemoved && _targetScreen != null) {
      return _targetScreen!;
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        if (_targetScreen != null) _targetScreen!,

        AnimatedBuilder(
          animation: _exitCurve,
          builder: (_, child) {
            final exit = _exitCurve.value;
            return IgnorePointer(
              ignoring: _targetScreen != null,
              child: Opacity(
                opacity: (1.0 - exit).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 1.0 + exit * 0.06,
                  child: child,
                ),
              ),
            );
          },
          child: _DocaSplashView(
            spinAnimation: _spinController,
            pulseAnimation: _pulseController,
          ),
        ),
      ],
    );
  }
}
/// Displays the animated splash screen while the destination screen loads, then smoothly transitions to it.
class _DocaSplashView extends StatelessWidget {
  const _DocaSplashView({
    required this.spinAnimation,
    required this.pulseAnimation,
  });

  final Animation<double> spinAnimation;
  final Animation<double> pulseAnimation;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // Soft ambient top-right peach glow
          Positioned(
            top: -110,
            right: -90,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.peachGlow.withValues(alpha: 0.85),
                    AppColors.background.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),

          // Soft bottom-left lavender glow
          Positioned(
            bottom: -110,
            left: -90,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.pastelLavender.withValues(alpha: 0.45),
                    AppColors.background.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),

          // Centered breathing logo + smooth orange orbital ring
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 118,
                  height: 118,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: pulseAnimation,
                        builder: (_, _) {
                          final p = Curves.easeInOut
                              .transform(pulseAnimation.value);
                          return Transform.scale(
                            scale: 0.94 + p * 0.12,
                            child: Container(
                              width: 108,
                              height: 108,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.primarySoft.withValues(
                                  alpha: 0.45 + p * 0.25,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      AnimatedBuilder(
                        animation: spinAnimation,
                        builder: (_, _) => CustomPaint(
                          size: const Size(112, 112),
                          painter: _SplashArcPainter(
                            angle: spinAnimation.value * 2 * math.pi,
                          ),
                        ),
                      ),
                      AnimatedBuilder(
                        animation: pulseAnimation,
                        builder: (_, child) {
                          final p = Curves.easeInOut
                              .transform(pulseAnimation.value);
                          return Transform.scale(
                            scale: 0.97 + p * 0.04,
                            child: child,
                          );
                        },
                        child: Container(
                          width: 82,
                          height: 82,
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color:
                                    AppColors.primary.withValues(alpha: 0.14),
                                blurRadius: 22,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(16),
                          child: Image(
                            image: AuthAssets.docaLogo,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.healing_rounded,
                              color: AppColors.primary,
                              size: 36,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                const Text(
                  'Doca',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Everyday Private Health',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SplashArcPainter extends CustomPainter {
  const _SplashArcPainter({required this.angle});

  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    final insetRect = (Offset.zero & size).deflate(3);

    canvas.drawArc(
      insetRect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = AppColors.primary.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0,
    );

    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 1.15,
        colors: [
          AppColors.primary.withValues(alpha: 0.0),
          AppColors.primaryLight,
          AppColors.primary,
        ],
        transform: GradientRotation(angle),
      ).createShader(insetRect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(insetRect, angle, math.pi * 1.05, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _SplashArcPainter oldDelegate) =>
      oldDelegate.angle != angle;
dev
screen and transitions users to the appropriate screen based on their authentication state. main
