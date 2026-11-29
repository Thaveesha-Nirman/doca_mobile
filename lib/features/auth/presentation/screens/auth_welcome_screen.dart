import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/api_service.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../widgets/auth_assets.dart';
import '../widgets/auth_wave_background.dart';
import 'alias_setup_screen.dart';
import 'login_screen.dart';

enum _HorizontalDragIntent { none, morphScrub, swipeToLogin }

class AuthWelcomeScreen extends StatefulWidget {
  const AuthWelcomeScreen({
    super.key,
    this.initialShowSignUp = false,
  });

  final bool initialShowSignUp;

  @override
  State<AuthWelcomeScreen> createState() => _AuthWelcomeScreenState();
}

class _AuthWelcomeScreenState extends State<AuthWelcomeScreen>
    with TickerProviderStateMixin {
  static const double _welcomeBtnWidth = 190.0;
  static const double _welcomeBtnHeight = 58.0;
  static const double _signUpBtnHeight = 60.0;
  static const double _signUpFooterHeight = 86.0;
  static const double _systemEdgeGuard = 24.0;

  static const List<String> _headlines = [
    'Care For Your\nHealth, Smarter\nEvery Day',
    'Track Healing\nProgress, One\nStep Ahead',
    'Private Care,\nAnonymous\nSupport',
  ];

  static const List<String> _tips = [
    'Log symptoms daily and spot healing patterns over time.',
    'Ask anything freely — your identity always stays anonymous.',
    'Follow real recovery timelines and share what helps.',
    'Connect one-on-one through private, supportive health chats.',
  ];

  static final LiquidGlassSettings _waterBubbleGlass =
      LiquidGlassSettings.ios26Light.copyWith(
    glassColor: const Color(0x18FFFFFF),
    blur: 1.2,
    blurWeight: 0.25,
    frost: 2.0,
    frostOpacity: 0.08,
    frostWeight: 0.2,
    saturation: 1.3,
    thickness: 28.0,
    specularSharpness: GlassSpecularSharpness.sharp,
  );

  late final AnimationController _entranceController;
  late final AnimationController _breatheController;
  late final AnimationController _morphController;
  late final AnimationController _arrowPopController;
  late final AnimationController _cursorController;

  // Initial page-load choreography
  late final Animation<double> _headerFade;
  late final Animation<Offset> _headerSlide;
  late final Animation<Offset> _waveSlide;
  late final Animation<double> _heroFade;
  late final Animation<double> _heroScale;
  late final Animation<double> _badgeFade;
  late final Animation<Offset> _badgeSlide;
  late final Animation<double> _subtitleFade;
  late final Animation<Offset> _subtitleSlide;
  late final Animation<double> _bottomFade;
  late final Animation<Offset> _bottomSlide;

  // Pure GPU compositor morph curves
  late final CurvedAnimation _morphCurve;
  late final CurvedAnimation _backBtnCurve;
  late final CurvedAnimation _welcomeHeroFadeCurve;
  late final CurvedAnimation _welcomeTextCurve;
  late final CurvedAnimation _signUpHeroFadeCurve;
  late final CurvedAnimation _signUpTextCurve;

  late final Animation<double> _backBtnScale;
  late final Animation<Offset> _welcomeHeroSlide;
  late final Animation<double> _welcomeHeroScale;
  late final Animation<double> _welcomeHeroFade;
  late final Animation<Offset> _welcomeTextSlide;
  late final Animation<double> _welcomeTextFade;

  late final Animation<Offset> _signUpHeroSlide;
  late final Animation<double> _signUpHeroScale;
  late final Animation<Offset> _signUpTextSlide;

  // Popping arrow animation
  late final Animation<double> _arrowScale;
  late final Animation<Offset> _arrowNudge;

  // Isolated notifiers
  final ValueNotifier<String> _typedHeadline = ValueNotifier<String>('');
  final ValueNotifier<int> _tipIndex = ValueNotifier<int>(0);
  late final ValueNotifier<bool> _welcomeOffstage;
  late final ValueNotifier<bool> _signUpOffstage;

  int _headlineIndex = 0;
  Timer? _tipTimer;

  // Interactive horizontal swipe tracking
  _HorizontalDragIntent _dragIntent = _HorizontalDragIntent.none;
  bool _ignoreCurrentDrag = false;
  bool _dragStartedInSignUp = false;
  double _loginSwipeDistance = 0.0;

  late bool _isSignUpMode;
  bool _isGoogleLoading = false;
  bool _didPrecache = false;
  bool _isCovered = false;
  bool _isDisposed = false;

  @override
  void initState() {
    super.initState();

    _isSignUpMode = widget.initialShowSignUp;
    _welcomeOffstage = ValueNotifier<bool>(_isSignUpMode);
    _signUpOffstage = ValueNotifier<bool>(!_isSignUpMode);

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _headerFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.35, curve: Curves.easeOut),
    );
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, -0.22),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOutCubic),
      ),
    );

    _waveSlide = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.05, 0.55, curve: Curves.easeOutCubic),
      ),
    );

    _heroFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.2, 0.65, curve: Curves.easeOut),
    );
    _heroScale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.2, 0.72, curve: Curves.easeOutBack),
      ),
    );

    _badgeFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.38, 0.68, curve: Curves.easeOut),
    );
    _badgeSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.38, 0.72, curve: Curves.easeOutCubic),
      ),
    );

    _subtitleFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.55, 0.9, curve: Curves.easeOut),
    );
    _subtitleSlide = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.55, 0.9, curve: Curves.easeOutCubic),
      ),
    );

    _bottomFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.68, 1.0, curve: Curves.easeOut),
    );
    _bottomSlide = Tween<Offset>(
      begin: const Offset(0, 0.35),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.68, 1.0, curve: Curves.easeOutCubic),
      ),
    );

    _breatheController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    )..repeat();

    // Snappy single-timeline morph: 0.0 = Welcome, 1.0 = Sign Up
    _morphController = AnimationController(
      vsync: this,
      value: _isSignUpMode ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 480),
      reverseDuration: const Duration(milliseconds: 440),
    )..addListener(_onMorphTick);

    _morphCurve = CurvedAnimation(
      parent: _morphController,
      curve: Curves.easeInOutCubic,
      reverseCurve: Curves.easeInOutCubic,
    );

    _backBtnCurve = CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.15, 0.75, curve: Curves.easeOutCubic),
      reverseCurve: const Interval(0.15, 0.75, curve: Curves.easeInCubic),
    );
    _backBtnScale =
        Tween<double>(begin: 0.72, end: 1.0).animate(_backBtnCurve);

    // Welcome exit curves
    _welcomeHeroFadeCurve = CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.0, 0.65, curve: Curves.easeInCubic),
      reverseCurve: const Interval(0.0, 0.65, curve: Curves.easeOutCubic),
    );
    _welcomeHeroSlide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.92, 0),
    ).animate(_morphCurve);
    _welcomeHeroScale =
        Tween<double>(begin: 1.0, end: 0.90).animate(_morphCurve);
    _welcomeHeroFade =
        Tween<double>(begin: 1.0, end: 0.0).animate(_welcomeHeroFadeCurve);

    _welcomeTextCurve = CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.0, 0.42, curve: Curves.easeInCubic),
      reverseCurve: const Interval(0.0, 0.42, curve: Curves.easeOutCubic),
    );
    _welcomeTextSlide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.12, 0),
    ).animate(_welcomeTextCurve);
    _welcomeTextFade =
        Tween<double>(begin: 1.0, end: 0.0).animate(_welcomeTextCurve);

    // Sign-Up enter curves
    _signUpHeroFadeCurve = CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.18, 0.85, curve: Curves.easeOutCubic),
      reverseCurve: const Interval(0.18, 0.85, curve: Curves.easeInCubic),
    );
    _signUpHeroSlide = Tween<Offset>(
      begin: const Offset(0.92, 0),
      end: Offset.zero,
    ).animate(_morphCurve);
    _signUpHeroScale =
        Tween<double>(begin: 0.90, end: 1.0).animate(_morphCurve);

    _signUpTextCurve = CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.32, 0.88, curve: Curves.easeOutCubic),
      reverseCurve: const Interval(0.32, 0.88, curve: Curves.easeInCubic),
    );
    _signUpTextSlide = Tween<Offset>(
      begin: const Offset(0.12, 0),
      end: Offset.zero,
    ).animate(_signUpTextCurve);

    _cursorController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );

    _arrowPopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    );

    if (!_isSignUpMode) {
      _cursorController.repeat(reverse: true);
      _arrowPopController.repeat();
    }

    _arrowScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 1.12)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 28,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.12, end: 0.96)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 22,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 0.96, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 18,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1.0),
        weight: 32,
      ),
    ]).animate(_arrowPopController);

    _arrowNudge = TweenSequence<Offset>([
      TweenSequenceItem(
        tween: Tween(
          begin: Offset.zero,
          end: const Offset(2.6, -2.6),
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 28,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: const Offset(2.6, -2.6),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 32,
      ),
      TweenSequenceItem(
        tween: ConstantTween<Offset>(Offset.zero),
        weight: 40,
      ),
    ]).animate(_arrowPopController);

    _entranceController.forward();
    _startTypewriterLoop();
    _tipTimer = Timer.periodic(const Duration(milliseconds: 4200), (_) {
      if (!mounted || _isSignUpMode || _isCovered) return;
      _tipIndex.value = (_tipIndex.value + 1) % _tips.length;
    });
  }

  void _onMorphTick() {
    final v = _morphController.value;

    final welcomeOff = v >= 0.999;
    if (_welcomeOffstage.value != welcomeOff) {
      _welcomeOffstage.value = welcomeOff;
    }

    final signUpOff = v <= 0.001;
    if (_signUpOffstage.value != signUpOff) {
      _signUpOffstage.value = signUpOff;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didPrecache) {
      _didPrecache = true;
      AuthAssets.precacheAll(context);
    }
  }

  Future<void> _startTypewriterLoop() async {
    await Future<void>.delayed(const Duration(milliseconds: 350));

    while (!_isDisposed && mounted) {
      final target = _headlines[_headlineIndex];

      for (var i = 1; i <= target.length; i++) {
        while ((_isSignUpMode || _isCovered) && !_isDisposed) {
          await Future<void>.delayed(const Duration(milliseconds: 140));
        }
        if (_isDisposed || !mounted) return;
        _typedHeadline.value = target.substring(0, i);
        final isNewLine = target[i - 1] == '\n';
        await Future<void>.delayed(
          Duration(milliseconds: isNewLine ? 130 : 48),
        );
      }

      await Future<void>.delayed(const Duration(milliseconds: 3200));
      while ((_isSignUpMode || _isCovered) && !_isDisposed) {
        await Future<void>.delayed(const Duration(milliseconds: 140));
      }
      if (_isDisposed || !mounted) return;

      for (var i = target.length - 1; i >= 0; i--) {
        while ((_isSignUpMode || _isCovered) && !_isDisposed) {
          await Future<void>.delayed(const Duration(milliseconds: 140));
        }
        if (_isDisposed || !mounted) return;
        _typedHeadline.value = target.substring(0, i);
        await Future<void>.delayed(const Duration(milliseconds: 24));
      }

      await Future<void>.delayed(const Duration(milliseconds: 280));
      if (_isDisposed || !mounted) return;

      _headlineIndex = (_headlineIndex + 1) % _headlines.length;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _tipTimer?.cancel();
    _typedHeadline.dispose();
    _tipIndex.dispose();
    _welcomeOffstage.dispose();
    _signUpOffstage.dispose();
    _entranceController.dispose();
    _breatheController.dispose();
    _morphController.removeListener(_onMorphTick);
    _morphCurve.dispose();
    _backBtnCurve.dispose();
    _welcomeHeroFadeCurve.dispose();
    _welcomeTextCurve.dispose();
    _signUpHeroFadeCurve.dispose();
    _signUpTextCurve.dispose();
    _morphController.dispose();
    _arrowPopController.dispose();
    _cursorController.dispose();
    super.dispose();
  }

  void _syncAndroidBackHandler(bool frameworkHandles) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SystemNavigator.setFrameworkHandlesBack(frameworkHandles);
    });
  }

  void _settleMorph({required bool toSignUp}) {
    if (toSignUp) {
      if (!_isSignUpMode) {
        setState(() => _isSignUpMode = true);
      }
      _arrowPopController.stop();
      _cursorController.stop();
      _morphController.forward();
      _syncAndroidBackHandler(true);
    } else {
      if (_isSignUpMode) {
        setState(() => _isSignUpMode = false);
      }
      _morphController.reverse();
      _arrowPopController.repeat();
      _cursorController.repeat(reverse: true);
      if (!Navigator.of(context).canPop()) {
        _syncAndroidBackHandler(false);
      }
    }
  }

  void _morphToSignUp() {
    if (_isSignUpMode) return;
    _settleMorph(toSignUp: true);
  }

  void _morphToWelcome() {
    if (!_isSignUpMode || _isGoogleLoading) return;
    _settleMorph(toSignUp: false);
  }

  void _handleBackTap() {
    if (_isGoogleLoading) return;
    final isPushedSignUp =
        widget.initialShowSignUp && Navigator.of(context).canPop();
    if (isPushedSignUp) {
      Navigator.of(context).pop();
    } else if (_isSignUpMode) {
      _morphToWelcome();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  // ---- Interactive Horizontal Body Swipe Handlers ----

  void _onBodyDragStart(DragStartDetails details, double screenWidth) {
    if (_isGoogleLoading || _isCovered) {
      _ignoreCurrentDrag = true;
      return;
    }

    // Leave outer 24px edges free for Android's native edge-back gesture
    final startX = details.globalPosition.dx;
    if (startX < _systemEdgeGuard || startX > screenWidth - _systemEdgeGuard) {
      _ignoreCurrentDrag = true;
      return;
    }

    _ignoreCurrentDrag = false;
    _dragIntent = _HorizontalDragIntent.none;
    _dragStartedInSignUp = _isSignUpMode;
    _loginSwipeDistance = 0.0;
  }

  void _onBodyDragUpdate(DragUpdateDetails details, double screenWidth) {
    if (_ignoreCurrentDrag) return;
    final dx = details.delta.dx;
    if (dx == 0) return;

    // Lock intent on first horizontal movement
    if (_dragIntent == _HorizontalDragIntent.none) {
      if (_dragStartedInSignUp) {
        if (dx > 0) {
          _dragIntent = _HorizontalDragIntent.morphScrub;
          _morphController.stop();
        } else {
          // Swiping left while already on Sign Up does nothing
          return;
        }
      } else {
        if (dx < 0) {
          // Swiping left on Welcome -> live morph into Sign Up
          _dragIntent = _HorizontalDragIntent.morphScrub;
          _morphController.stop();
          _arrowPopController.stop();
          _cursorController.stop();
        } else {
          // Swiping right on Welcome -> open Log In
          _dragIntent = _HorizontalDragIntent.swipeToLogin;
        }
      }
    }

    if (_dragIntent == _HorizontalDragIntent.morphScrub) {
      final dragSpan = (screenWidth * 0.78).clamp(240.0, 420.0);
      final next = (_morphController.value - (dx / dragSpan)).clamp(0.0, 1.0);
      _morphController.value = next;
    } else if (_dragIntent == _HorizontalDragIntent.swipeToLogin) {
      _loginSwipeDistance = (_loginSwipeDistance + dx).clamp(0.0, screenWidth);
    }
  }

  void _onBodyDragEnd(DragEndDetails details) {
    if (_ignoreCurrentDrag) {
      _ignoreCurrentDrag = false;
      return;
    }

    final velocity = details.primaryVelocity ?? 0.0;
    final intent = _dragIntent;
    _dragIntent = _HorizontalDragIntent.none;

    if (intent == _HorizontalDragIntent.morphScrub) {
      final bool goToSignUp;
      if (velocity < -320) {
        goToSignUp = true;
      } else if (velocity > 320) {
        goToSignUp = false;
      } else {
        final threshold = _dragStartedInSignUp ? 0.65 : 0.32;
        goToSignUp = _morphController.value >= threshold;
      }
      _settleMorph(toSignUp: goToSignUp);
    } else if (intent == _HorizontalDragIntent.swipeToLogin) {
      if (_loginSwipeDistance > 55.0 || velocity > 360) {
        _navigateToLogin(fromLeftSwipe: true);
      }
    }

    _loginSwipeDistance = 0.0;
  }

  void _onBodyDragCancel() {
    if (_ignoreCurrentDrag) {
      _ignoreCurrentDrag = false;
      return;
    }
    if (_dragIntent == _HorizontalDragIntent.morphScrub) {
      _settleMorph(toSignUp: _dragStartedInSignUp);
    }
    _dragIntent = _HorizontalDragIntent.none;
    _loginSwipeDistance = 0.0;
  }

  Future<void> _navigateToLogin({
    bool replace = false,
    bool fromLeftSwipe = false,
  }) async {
    _isCovered = true;
    _breatheController.stop();
    _arrowPopController.stop();
    _cursorController.stop();

    final route = PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (_, _, _) => const LoginScreen(),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        final beginOffset = fromLeftSwipe
            ? const Offset(-1.0, 0.0)
            : const Offset(0.0, 0.06);
        return SlideTransition(
          position: Tween<Offset>(
            begin: beginOffset,
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );

    if (replace) {
      await Navigator.of(context).pushReplacement(route);
    } else {
      await Navigator.of(context).push(route);
    }

    if (!mounted) return;
    _isCovered = false;
    _breatheController.repeat();
    if (!_isSignUpMode) {
      _arrowPopController.repeat();
      _cursorController.repeat(reverse: true);
    } else {
      _syncAndroidBackHandler(true);
    }
  }

  Future<void> _onGoogleSignUpTap() async {
    if (_isGoogleLoading) return;
    setState(() => _isGoogleLoading = true);
    try {
      await AuthService.instance.signInWithGoogle();
      final result = await ApiService.instance.syncUser();
      final isNewUser = result['isNewUser'] == true;

      if (!mounted) return;

      if (!isNewUser) {
        await AuthService.instance.signOut();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.error,
            content: Text(
              'This email already has an account. Please use Log In instead.',
            ),
          ),
        );
        return;
      }

      _isCovered = true;
      _breatheController.stop();
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 320),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          pageBuilder: (_, _, _) => const AliasSetupScreen(),
          transitionsBuilder: (_, animation, _, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.06, 0),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            );
          },
        ),
      );

      if (mounted) {
        _isCovered = false;
        _breatheController.repeat();
        if (_isSignUpMode) _syncAndroidBackHandler(true);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sign-up error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final fullButtonWidth =
        (screenWidth - (AppSpacing.xxl * 2)).clamp(220.0, 560.0);

    final isPushedSignUp =
        widget.initialShowSignUp && Navigator.of(context).canPop();
    final canPopRoute = !_isSignUpMode || isPushedSignUp;

    return PopScope(
      canPop: canPopRoute,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isSignUpMode && !isPushedSignUp) {
          _morphToWelcome();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: Column(
          children: [
            // Persistent top white header — Doca logo stays rock-steady
            SafeArea(
              bottom: false,
              child: FadeTransition(
                opacity: _headerFade,
                child: SlideTransition(
                  position: _headerSlide,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.sm,
                    ),
                    child: SizedBox(
                      height: 40,
                      child: Row(
                        children: [
                          IgnorePointer(
                            ignoring: !_isSignUpMode,
                            child: FadeTransition(
                              opacity: _backBtnCurve,
                              child: ScaleTransition(
                                scale: _backBtnScale,
                                child: Material(
                                  color: AppColors.surfaceElevated,
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: _handleBackTap,
                                    child: const SizedBox(
                                      width: 40,
                                      height: 40,
                                      child: Icon(
                                        Icons.arrow_back_rounded,
                                        color: AppColors.textPrimary,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image(
                                    image: AuthAssets.docaLogo,
                                    width: 32,
                                    height: 32,
                                    fit: BoxFit.contain,
                                    gaplessPlayback: true,
                                    errorBuilder: (_, _, _) =>
                                        const _FallbackLogoMark(),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Text(
                                  'Doca',
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 40),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Single continuous morphing orange wave body with live horizontal swipe
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (d) => _onBodyDragStart(d, screenWidth),
                onHorizontalDragUpdate: (d) =>
                    _onBodyDragUpdate(d, screenWidth),
                onHorizontalDragEnd: _onBodyDragEnd,
                onHorizontalDragCancel: _onBodyDragCancel,
                child: SlideTransition(
                  position: _waveSlide,
                  child: ClipRect(
                    child: Stack(
                      children: [
                        // 1. One persistent 120fps wave painter
                        Positioned.fill(
                          child: AuthWaveBackground(
                            breatheAnimation: _breatheController,
                            morphAnimation: _morphCurve,
                          ),
                        ),

                        // 2. Welcome foreground
                        Positioned.fill(
                          child: _buildWelcomeLayer(),
                        ),

                        // 3. Sign-Up foreground
                        Positioned.fill(
                          child: _buildSignUpLayer(),
                        ),

                        // 4. Single persistent morphing Liquid Glass pill
                        _buildMorphingGlassButton(
                          fullWidth: fullButtonWidth,
                          bottomInset: bottomInset,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMorphingGlassButton({
    required double fullWidth,
    required double bottomInset,
  }) {
    final welcomeBottom = bottomInset + AppSpacing.xl;
    final signUpBottom =
        bottomInset + AppSpacing.lg + _signUpFooterHeight + AppSpacing.md;

    final welcomeFace = Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 7, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Get Started',
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
              shadows: [
                Shadow(
                  color: Color(0x38000000),
                  blurRadius: 6,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
          AnimatedBuilder(
            animation: _arrowPopController,
            builder: (_, _) {
              return Transform.scale(
                scale: _arrowScale.value,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.14),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Transform.translate(
                    offset: _arrowNudge.value,
                    child: const Icon(
                      Icons.north_east_rounded,
                      color: AppColors.textPrimary,
                      size: 22,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );

    final signUpFace = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.95),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: _isGoogleLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.3,
                      color: AppColors.primary,
                    ),
                  )
                : Image(
                    image: AuthAssets.googleIcon,
                    width: 22,
                    height: 22,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.g_mobiledata_rounded,
                      color: AppColors.primary,
                      size: 30,
                    ),
                  ),
          ),
          Expanded(
            child: Text(
              _isGoogleLoading ? 'Checking account...' : 'Continue with Google',
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                shadows: [
                  Shadow(
                    color: Color(0x38000000),
                    blurRadius: 6,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 44),
        ],
      ),
    );

    return AnimatedBuilder(
      animation: _morphCurve,
      builder: (_, _) {
        final m = _morphCurve.value;
        final width = lerpDouble(_welcomeBtnWidth, fullWidth, m)!;
        final height = lerpDouble(_welcomeBtnHeight, _signUpBtnHeight, m)!;
        final bottom = lerpDouble(welcomeBottom, signUpBottom, m)!;

        final welcomeAlpha = (1.0 - (m / 0.40)).clamp(0.0, 1.0);
        final signUpAlpha = ((m - 0.45) / 0.45).clamp(0.0, 1.0);

        return Positioned(
          right: AppSpacing.xxl,
          bottom: bottom,
          child: SlideTransition(
            position: _bottomSlide,
            child: RepaintBoundary(
              child: GlassButton.custom(
                onTap: _isSignUpMode ? _onGoogleSignUpTap : _morphToSignUp,
                width: width,
                height: height,
                useOwnLayer: true,
                quality: GlassQuality.premium,
                settings: _waterBubbleGlass,
                shape: LiquidRoundedSuperellipse(borderRadius: height / 2),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(height / 2),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (welcomeAlpha > 0.001)
                        Opacity(
                          opacity: welcomeAlpha,
                          child: OverflowBox(
                            minWidth: _welcomeBtnWidth,
                            maxWidth: _welcomeBtnWidth,
                            alignment: Alignment.centerRight,
                            child: welcomeFace,
                          ),
                        ),
                      if (signUpAlpha > 0.001)
                        Opacity(
                          opacity: signUpAlpha,
                          child: OverflowBox(
                            minWidth: fullWidth,
                            maxWidth: fullWidth,
                            alignment: Alignment.center,
                            child: signUpFace,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWelcomeLayer() {
    return ValueListenableBuilder<bool>(
      valueListenable: _welcomeOffstage,
      builder: (_, offstage, child) => Offstage(
        offstage: offstage,
        child: child,
      ),
      child: IgnorePointer(
        ignoring: _isSignUpMode,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xxl,
              32,
              AppSpacing.xxl,
              AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Welcome hero glides smoothly to the left
                Expanded(
                  child: RepaintBoundary(
                    child: SlideTransition(
                      position: _welcomeHeroSlide,
                      child: ScaleTransition(
                        scale: _welcomeHeroScale,
                        child: FadeTransition(
                          opacity: _welcomeHeroFade,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final heroHeight = (constraints.maxHeight * 0.94)
                                  .clamp(200.0, 310.0);
                              final heroWidth = (constraints.maxWidth * 0.98)
                                  .clamp(240.0, 360.0);

                              return Center(
                                child: FadeTransition(
                                  opacity: _heroFade,
                                  child: ScaleTransition(
                                    scale: _heroScale,
                                    child: _FloatingHeroAsset(
                                      breatheAnimation: _breatheController,
                                      imageProvider: AuthAssets.welcomeHero,
                                      heroWidth: heroWidth,
                                      heroHeight: heroHeight,
                                      ovalWidthFactor: 0.94,
                                      fallbackIcon: Icons.favorite_rounded,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.sm),

                // Copy exits crisply
                RepaintBoundary(
                  child: SlideTransition(
                    position: _welcomeTextSlide,
                    child: FadeTransition(
                      opacity: _welcomeTextFade,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FadeTransition(
                            opacity: _badgeFade,
                            child: SlideTransition(
                              position: _badgeSlide,
                              child: AnimatedBuilder(
                                animation: _breatheController,
                                builder: (_, child) {
                                  final t =
                                      _breatheController.value * 2 * math.pi;
                                  return Transform.scale(
                                    scale: 1.0 + math.sin(t + 0.6) * 0.02,
                                    alignment: Alignment.centerLeft,
                                    child: child,
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.22),
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.pill),
                                  ),
                                  child: const Text(
                                    'EVERYDAY PRIVATE HEALTH WITH DOCA',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: AppSpacing.md),

                          // Isolated typewriter headline
                          Stack(
                            children: [
                              Opacity(
                                opacity: 0,
                                child: Text(
                                  _headlines[0],
                                  style: const TextStyle(
                                    fontSize: 33,
                                    fontWeight: FontWeight.w800,
                                    height: 1.12,
                                    letterSpacing: -0.6,
                                  ),
                                ),
                              ),
                              ValueListenableBuilder<String>(
                                valueListenable: _typedHeadline,
                                builder: (_, typed, _) {
                                  return AnimatedBuilder(
                                    animation: _cursorController,
                                    builder: (_, _) {
                                      return RichText(
                                        text: TextSpan(
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 33,
                                            fontWeight: FontWeight.w800,
                                            height: 1.12,
                                            letterSpacing: -0.6,
                                          ),
                                          children: [
                                            TextSpan(text: typed),
                                            TextSpan(
                                              text: '|',
                                              style: TextStyle(
                                                color: Colors.white.withValues(
                                                  alpha: 0.25 +
                                                      _cursorController.value *
                                                          0.75,
                                                ),
                                                fontWeight: FontWeight.w300,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                            ],
                          ),

                          const SizedBox(height: AppSpacing.md),

                          // Isolated sliding tips carousel + indicator dots
                          FadeTransition(
                            opacity: _subtitleFade,
                            child: SlideTransition(
                              position: _subtitleSlide,
                              child: ValueListenableBuilder<int>(
                                valueListenable: _tipIndex,
                                builder: (_, tipIdx, _) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        height: 44,
                                        child: ClipRect(
                                          child: AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 520,
                                            ),
                                            switchInCurve: Curves.easeOutCubic,
                                            switchOutCurve: Curves.easeInCubic,
                                            layoutBuilder: (current, prev) =>
                                                Stack(
                                              alignment: Alignment.centerLeft,
                                              children: [
                                                ...prev,
                                                if (current != null) current,
                                              ],
                                            ),
                                            transitionBuilder:
                                                (child, animation) {
                                              final isIncoming = child.key ==
                                                  ValueKey(tipIdx);
                                              final slide = Tween<Offset>(
                                                begin: isIncoming
                                                    ? const Offset(0.28, 0)
                                                    : const Offset(-0.28, 0),
                                                end: Offset.zero,
                                              ).animate(animation);

                                              return FadeTransition(
                                                opacity: animation,
                                                child: SlideTransition(
                                                  position: slide,
                                                  child: child,
                                                ),
                                              );
                                            },
                                            child: Text(
                                              _tips[tipIdx],
                                              key: ValueKey(tipIdx),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: Colors.white
                                                    .withValues(alpha: 0.92),
                                                fontSize: 14,
                                                height: 1.42,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children:
                                            List.generate(_tips.length, (i) {
                                          final active = i == tipIdx;
                                          return AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 300,
                                            ),
                                            curve: Curves.easeOutCubic,
                                            margin:
                                                const EdgeInsets.only(right: 6),
                                            height: 5,
                                            width: active ? 20 : 6,
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(
                                                alpha: active ? 0.95 : 0.35,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                AppRadius.pill,
                                              ),
                                            ),
                                          );
                                        }),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),

                // Bottom row: Log In on left + exact slot reserved for morphing glass pill
                SlideTransition(
                  position: _bottomSlide,
                  child: SizedBox(
                    height: _welcomeBtnHeight,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SlideTransition(
                          position: _welcomeTextSlide,
                          child: FadeTransition(
                            opacity: _welcomeTextFade,
                            child: FadeTransition(
                              opacity: _bottomFade,
                              child: TextButton(
                                onPressed: () => _navigateToLogin(),
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 12,
                                  ),
                                ),
                                child: Text(
                                  'Log In',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.95),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(
                          width: _welcomeBtnWidth,
                          height: _welcomeBtnHeight,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSignUpLayer() {
    return ValueListenableBuilder<bool>(
      valueListenable: _signUpOffstage,
      builder: (_, offstage, child) => Offstage(
        offstage: offstage,
        child: child,
      ),
      child: IgnorePointer(
        ignoring: !_isSignUpMode,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xxl,
              34,
              AppSpacing.xxl,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Sign-Up hero glides smoothly in from the right
                Expanded(
                  child: RepaintBoundary(
                    child: SlideTransition(
                      position: _signUpHeroSlide,
                      child: ScaleTransition(
                        scale: _signUpHeroScale,
                        child: FadeTransition(
                          opacity: _signUpHeroFadeCurve,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final heroHeight = (constraints.maxHeight * 0.92)
                                  .clamp(190.0, 310.0);
                              final heroWidth = (constraints.maxWidth * 0.96)
                                  .clamp(230.0, 350.0);

                              return Center(
                                child: _FloatingHeroAsset(
                                  breatheAnimation: _breatheController,
                                  imageProvider: AuthAssets.signupHero,
                                  heroWidth: heroWidth,
                                  heroHeight: heroHeight,
                                  ovalWidthFactor: 0.88,
                                  fallbackIcon: Icons.shield_rounded,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // Minimal heading glides in crisply
                RepaintBoundary(
                  child: SlideTransition(
                    position: _signUpTextSlide,
                    child: FadeTransition(
                      opacity: _signUpTextCurve,
                      child: const Text(
                        'Continue Sign Up\nto Doca',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),

                // Exact vertical slot reserved for the single morphing Liquid Glass pill
                const SizedBox(height: _signUpBtnHeight),

                const SizedBox(height: AppSpacing.md),

                // Fixed-height legal terms + Log In link
                SizedBox(
                  height: _signUpFooterHeight,
                  child: RepaintBoundary(
                    child: SlideTransition(
                      position: _signUpTextSlide,
                      child: FadeTransition(
                        opacity: _signUpTextCurve,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                              ),
                              child: RichText(
                                textAlign: TextAlign.center,
                                text: TextSpan(
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.82),
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                  children: const [
                                    TextSpan(
                                      text: 'By continuing, you agree to our ',
                                    ),
                                    TextSpan(
                                      text: 'User Agreement',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        decoration: TextDecoration.underline,
                                        decorationColor: Colors.white,
                                      ),
                                    ),
                                    TextSpan(text: ' and understand our '),
                                    TextSpan(
                                      text: 'Privacy Policy',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        decoration: TextDecoration.underline,
                                        decorationColor: Colors.white,
                                      ),
                                    ),
                                    TextSpan(text: '.'),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Already have an account?',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.88),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _isGoogleLoading
                                      ? null
                                      : () => _navigateToLogin(
                                            replace: widget.initialShowSignUp,
                                          ),
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 32),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                  ),
                                  child: const Text(
                                    'Log In',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      decoration: TextDecoration.underline,
                                      decorationColor: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Reusable floating hero illustration + breathing glow oval
class _FloatingHeroAsset extends StatelessWidget {
  const _FloatingHeroAsset({
    required this.breatheAnimation,
    required this.imageProvider,
    required this.heroWidth,
    required this.heroHeight,
    required this.ovalWidthFactor,
    required this.fallbackIcon,
  });

  final Animation<double> breatheAnimation;
  final ImageProvider imageProvider;
  final double heroWidth;
  final double heroHeight;
  final double ovalWidthFactor;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: breatheAnimation,
        builder: (_, child) {
          final t = breatheAnimation.value * 2 * math.pi;
          final sinT = math.sin(t);
          final ovalScale = 1.0 + sinT * 0.055;
          final floatY = sinT * 5.0;

          return Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: ovalScale,
                child: Container(
                  width: heroWidth * ovalWidthFactor,
                  height: heroHeight * 0.62,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(
                      alpha: 0.14 + (sinT + 1) * 0.025,
                    ),
                    borderRadius: BorderRadius.circular(180),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, floatY),
                child: child,
              ),
            ],
          );
        },
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: heroHeight,
            maxWidth: heroWidth,
          ),
          child: Image(
            image: imageProvider,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => Icon(
              fallbackIcon,
              size: 110,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _FallbackLogoMark extends StatelessWidget {
  const _FallbackLogoMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primary, width: 2),
      ),
      child: const Icon(
        Icons.healing_rounded,
        color: AppColors.primary,
        size: 18,
      ),
    );
  }
}