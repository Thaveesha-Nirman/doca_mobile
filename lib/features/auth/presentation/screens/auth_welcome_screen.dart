import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/api_service.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../navigation/presentation/screens/main_navigation_screen.dart';
import '../widgets/auth_assets.dart';
import '../widgets/auth_wave_background.dart';
import 'alias_setup_screen.dart';

enum AuthFlowPage { login, welcome, signUp }

class AuthWelcomeScreen extends StatefulWidget {
  const AuthWelcomeScreen({
    super.key,
    this.initialPage = AuthFlowPage.welcome,
  });

  final AuthFlowPage initialPage;

  @override
  State<AuthWelcomeScreen> createState() => _AuthWelcomeScreenState();
}

class _AuthWelcomeScreenState extends State<AuthWelcomeScreen>
    with TickerProviderStateMixin {
  static const double _welcomeBtnWidth = 190.0;
  static const double _btnHeight = 58.0;
  static const double _authFooterHeight = 86.0;
  static const double _systemEdgeGuard = 24.0;
  static const LiquidRoundedSuperellipse _pillShape =
      LiquidRoundedSuperellipse(borderRadius: 29);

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
  // Single continuous morph axis: -1.0 = Log In, 0.0 = Welcome, +1.0 = Sign Up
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

  // Pure GPU compositor derived animations (zero widget rebuilds per frame)
  late final Animation<double> _signUpBackOpacity;
  late final Animation<double> _signUpBackScale;
  late final Animation<double> _loginBackOpacity;
  late final Animation<double> _loginBackScale;

  late final Animation<Offset> _welcomeHeroSlide;
  late final Animation<double> _welcomeHeroScale;
  late final Animation<double> _welcomeHeroFade;
  late final Animation<Offset> _welcomeTextSlide;
  late final Animation<double> _welcomeTextFade;

  late final Animation<Offset> _signUpHeroSlide;
  late final Animation<double> _signUpHeroScale;
  late final Animation<double> _signUpHeroFade;
  late final Animation<Offset> _signUpTextSlide;
  late final Animation<double> _signUpTextFade;

  late final Animation<Offset> _loginHeroSlide;
  late final Animation<double> _loginHeroScale;
  late final Animation<double> _loginHeroFade;
  late final Animation<Offset> _loginTextSlide;
  late final Animation<double> _loginTextFade;

  // Gated breathing animations -> hidden heroes NEVER tick, NEVER remount!
  late final _GatedDoubleAnimation _welcomeBreathe;
  late final _GatedDoubleAnimation _signUpBreathe;
  late final _GatedDoubleAnimation _loginBreathe;

  // Popping arrow animation
  late final Animation<double> _arrowScale;
  late final Animation<Offset> _arrowNudge;

  // Isolated ValueNotifiers (zero full-screen setState during swipes/morphs)
  final ValueNotifier<String> _typedHeadline = ValueNotifier<String>('');
  final ValueNotifier<int> _tipIndex = ValueNotifier<int>(0);
  late final ValueNotifier<AuthFlowPage> _activePageNotifier;
  late final ValueNotifier<bool> _welcomeVisible;
  late final ValueNotifier<bool> _signUpVisible;
  late final ValueNotifier<bool> _loginVisible;

  int _headlineIndex = 0;
  Timer? _tipTimer;

  // Interactive horizontal scrubbing state
  bool _ignoreCurrentDrag = false;
  bool _isDragging = false;
  bool _didTickDragThreshold = false;
  double _dragStartValue = 0.0;
  double _dragMinBound = -1.0;
  double _dragMaxBound = 1.0;

  bool _isGoogleLoading = false;
  bool _didPrecache = false;
  bool _isCovered = false;
  bool _isDisposed = false;
  bool _lastFrameworkHandlesBack = false;

  AuthFlowPage get _activePage => _activePageNotifier.value;

  double _pageToValue(AuthFlowPage page) {
    switch (page) {
      case AuthFlowPage.login:
        return -1.0;
      case AuthFlowPage.welcome:
        return 0.0;
      case AuthFlowPage.signUp:
        return 1.0;
    }
  }

  @override
  void initState() {
    super.initState();

    final initialPage = widget.initialPage;
    final initialValue = _pageToValue(initialPage);

    _activePageNotifier = ValueNotifier<AuthFlowPage>(initialPage);
    _welcomeVisible = ValueNotifier<bool>(initialValue.abs() < 0.999);
    _signUpVisible = ValueNotifier<bool>(initialValue > 0.001);
    _loginVisible = ValueNotifier<bool>(initialValue < -0.001);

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

    _welcomeBreathe = _GatedDoubleAnimation(
      source: _breatheController,
      enabled: _welcomeVisible,
    );
    _signUpBreathe = _GatedDoubleAnimation(
      source: _breatheController,
      enabled: _signUpVisible,
    );
    _loginBreathe = _GatedDoubleAnimation(
      source: _breatheController,
      enabled: _loginVisible,
    );

    _morphController = AnimationController(
      vsync: this,
      lowerBound: -1.0,
      upperBound: 1.0,
      value: initialValue,
    )..addListener(_onMorphTick);

    // Top-left back arrow (only visible on Sign Up: v > 0)
    _signUpBackOpacity = _MappedDoubleAnimation(
      _morphController,
      (v) => ((v - 0.12) / 0.55).clamp(0.0, 1.0),
    );
    _signUpBackScale = _MappedDoubleAnimation(
      _morphController,
      (v) => 0.72 + 0.28 * ((v - 0.12) / 0.55).clamp(0.0, 1.0),
    );

    // Top-right arrow (only visible on Log In: v < 0)
    _loginBackOpacity = _MappedDoubleAnimation(
      _morphController,
      (v) => ((-v - 0.12) / 0.55).clamp(0.0, 1.0),
    );
    _loginBackScale = _MappedDoubleAnimation(
      _morphController,
      (v) => 0.72 + 0.28 * ((-v - 0.12) / 0.55).clamp(0.0, 1.0),
    );

    // Welcome layer transforms
    _welcomeHeroSlide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.92, 0),
    ).animate(_morphController);
    _welcomeHeroScale = _MappedDoubleAnimation(
      _morphController,
      (v) => 1.0 - 0.10 * v.abs().clamp(0.0, 1.0),
    );
    _welcomeHeroFade = _MappedDoubleAnimation(
      _morphController,
      (v) => (1.0 - (v.abs() / 0.72)).clamp(0.0, 1.0),
    );
    _welcomeTextSlide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.14, 0),
    ).animate(_morphController);
    _welcomeTextFade = _MappedDoubleAnimation(
      _morphController,
      (v) => (1.0 - (v.abs() / 0.45)).clamp(0.0, 1.0),
    );

    // Sign-Up layer transforms (v: 0.0 -> +1.0, responds immediately on drag!)
    final signUpProgress = _MappedDoubleAnimation(
      _morphController,
      (v) => v.clamp(0.0, 1.0),
    );
    _signUpHeroSlide = Tween<Offset>(
      begin: const Offset(0.92, 0),
      end: Offset.zero,
    ).animate(signUpProgress);
    _signUpHeroScale = _MappedDoubleAnimation(
      _morphController,
      (v) => 0.90 + 0.10 * v.clamp(0.0, 1.0),
    );
    _signUpHeroFade = _MappedDoubleAnimation(
      _morphController,
      (v) => ((v - 0.02) / 0.78).clamp(0.0, 1.0),
    );
    _signUpTextFade = _MappedDoubleAnimation(
      _morphController,
      (v) => ((v - 0.22) / 0.62).clamp(0.0, 1.0),
    );
    _signUpTextSlide = Tween<Offset>(
      begin: const Offset(0.12, 0),
      end: Offset.zero,
    ).animate(_signUpTextFade);

    // Log-In layer transforms (v: 0.0 -> -1.0, responds immediately on drag!)
    final loginProgress = _MappedDoubleAnimation(
      _morphController,
      (v) => (-v).clamp(0.0, 1.0),
    );
    _loginHeroSlide = Tween<Offset>(
      begin: const Offset(-0.92, 0),
      end: Offset.zero,
    ).animate(loginProgress);
    _loginHeroScale = _MappedDoubleAnimation(
      _morphController,
      (v) => 0.90 + 0.10 * (-v).clamp(0.0, 1.0),
    );
    _loginHeroFade = _MappedDoubleAnimation(
      _morphController,
      (v) => ((-v - 0.02) / 0.78).clamp(0.0, 1.0),
    );
    _loginTextFade = _MappedDoubleAnimation(
      _morphController,
      (v) => ((-v - 0.22) / 0.62).clamp(0.0, 1.0),
    );
    _loginTextSlide = Tween<Offset>(
      begin: const Offset(-0.12, 0),
      end: Offset.zero,
    ).animate(_loginTextFade);

    _cursorController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );

    _arrowPopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    );

    if (initialPage == AuthFlowPage.welcome) {
      _cursorController.repeat(reverse: true);
      _arrowPopController.repeat();
    } else {
      _syncAndroidBackHandler(true);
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
      if (!mounted ||
          _activePage != AuthFlowPage.welcome ||
          _isCovered ||
          _isDragging) {
        return;
      }
      _tipIndex.value = (_tipIndex.value + 1) % _tips.length;
    });
  }

  void _onMorphTick() {
    final v = _morphController.value;

    final welcomeVis = v.abs() < 0.999;
    if (_welcomeVisible.value != welcomeVis) {
      _welcomeVisible.value = welcomeVis;
    }

    final signUpVis = v > 0.001;
    if (_signUpVisible.value != signUpVis) {
      _signUpVisible.value = signUpVis;
    }

    final loginVis = v < -0.001;
    if (_loginVisible.value != loginVis) {
      _loginVisible.value = loginVis;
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
        while ((_activePage != AuthFlowPage.welcome ||
                _isCovered ||
                _isDragging) &&
            !_isDisposed) {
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
      while ((_activePage != AuthFlowPage.welcome ||
              _isCovered ||
              _isDragging) &&
          !_isDisposed) {
        await Future<void>.delayed(const Duration(milliseconds: 140));
      }
      if (_isDisposed || !mounted) return;

      for (var i = target.length - 1; i >= 0; i--) {
        while ((_activePage != AuthFlowPage.welcome ||
                _isCovered ||
                _isDragging) &&
            !_isDisposed) {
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
    _activePageNotifier.dispose();
    _welcomeVisible.dispose();
    _signUpVisible.dispose();
    _loginVisible.dispose();
    _entranceController.dispose();
    _breatheController.dispose();
    _morphController.removeListener(_onMorphTick);
    _morphController.dispose();
    _arrowPopController.dispose();
    _cursorController.dispose();
    super.dispose();
  }

  void _syncAndroidBackHandler(bool frameworkHandles) {
    if (_lastFrameworkHandlesBack == frameworkHandles) return;
    _lastFrameworkHandlesBack = frameworkHandles;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SystemNavigator.setFrameworkHandlesBack(frameworkHandles);
    });
  }

  void _onMorphSettled() {
    if (_isDisposed ||
        !mounted ||
        _isCovered ||
        _isDragging ||
        _morphController.isAnimating) {
      return;
    }

    if (!_breatheController.isAnimating) {
      _breatheController.repeat();
    }

    if (_activePage == AuthFlowPage.welcome) {
      if (!_arrowPopController.isAnimating) _arrowPopController.repeat();
      if (!_cursorController.isAnimating) {
        _cursorController.repeat(reverse: true);
      }
      if (!Navigator.of(context).canPop()) {
        _syncAndroidBackHandler(false);
      }
    } else {
      _syncAndroidBackHandler(true);
    }
  }

  void _morphToPage(AuthFlowPage targetPage, {bool haptic = true}) {
    if (_isGoogleLoading) return;

    if (haptic && targetPage != _activePage) {
      HapticFeedback.lightImpact();
    }

    final targetVal = _pageToValue(targetPage);
    final distance = (targetVal - _morphController.value).abs();
    final durationMs = (distance * 380).round().clamp(180, 500);

    // Pause idle tickers while morphing so GPU focuses 100% on the 120fps slide
    _breatheController.stop();
    _arrowPopController.stop();
    _cursorController.stop();

    if (_activePageNotifier.value != targetPage) {
      _activePageNotifier.value = targetPage;
    }

    _morphController
        .animateTo(
          targetVal,
          duration: Duration(milliseconds: durationMs),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(_onMorphSettled);
  }

  void _handleBackTap() {
    if (_isGoogleLoading) return;
    final isPushedSubPage =
        widget.initialPage != AuthFlowPage.welcome &&
            Navigator.of(context).canPop();
    if (isPushedSubPage) {
      HapticFeedback.lightImpact();
      Navigator.of(context).pop();
    } else if (_activePage != AuthFlowPage.welcome) {
      _morphToPage(AuthFlowPage.welcome);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  // ---- Interactive 1:1 Horizontal Body Scrubbing ----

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
    _isDragging = true;
    _didTickDragThreshold = false;
    _morphController.stop();
    _breatheController.stop();
    _arrowPopController.stop();
    _cursorController.stop();

    _dragStartValue = _pageToValue(_activePage);

    switch (_activePage) {
      case AuthFlowPage.login:
        _dragMinBound = -1.0;
        _dragMaxBound = 0.0;
      case AuthFlowPage.welcome:
        _dragMinBound = -1.0;
        _dragMaxBound = 1.0;
      case AuthFlowPage.signUp:
        _dragMinBound = 0.0;
        _dragMaxBound = 1.0;
    }
  }

  void _onBodyDragUpdate(DragUpdateDetails details, double screenWidth) {
    if (_ignoreCurrentDrag) return;
    final dx = details.delta.dx;
    if (dx == 0) return;

    final dragSpan = (screenWidth * 0.72).clamp(220.0, 380.0);
    final next = (_morphController.value - (dx / dragSpan))
        .clamp(_dragMinBound, _dragMaxBound);
    _morphController.value = next;

    // Subtle detent tick right as the thumb crosses the page-switch threshold
    final crossed = (next - _dragStartValue).abs() >= 0.28;
    if (crossed != _didTickDragThreshold) {
      _didTickDragThreshold = crossed;
      HapticFeedback.selectionClick();
    }
  }

  void _onBodyDragEnd(DragEndDetails details) {
    if (_ignoreCurrentDrag) {
      _ignoreCurrentDrag = false;
      return;
    }

    _isDragging = false;
    final velocity = details.primaryVelocity ?? 0.0;
    final current = _morphController.value;
    final delta = current - _dragStartValue;

    AuthFlowPage target = _activePage;

    if (velocity < -260) {
      if (_activePage == AuthFlowPage.login) {
        target = AuthFlowPage.welcome;
      } else if (_activePage == AuthFlowPage.welcome) {
        target = AuthFlowPage.signUp;
      }
    } else if (velocity > 260) {
      if (_activePage == AuthFlowPage.signUp) {
        target = AuthFlowPage.welcome;
      } else if (_activePage == AuthFlowPage.welcome) {
        target = AuthFlowPage.login;
      }
    } else {
      if (delta >= 0.28) {
        if (_activePage == AuthFlowPage.login) {
          target = AuthFlowPage.welcome;
        } else if (_activePage == AuthFlowPage.welcome) {
          target = AuthFlowPage.signUp;
        }
      } else if (delta <= -0.28) {
        if (_activePage == AuthFlowPage.signUp) {
          target = AuthFlowPage.welcome;
        } else if (_activePage == AuthFlowPage.welcome) {
          target = AuthFlowPage.login;
        }
      }
    }

    // Avoid double-buzz when slow drag already ticked past the 28% detent
    final alreadyTicked = _didTickDragThreshold && target != _activePage;
    _didTickDragThreshold = false;
    _morphToPage(target, haptic: !alreadyTicked);
  }

  void _onBodyDragCancel() {
    if (_ignoreCurrentDrag) {
      _ignoreCurrentDrag = false;
      return;
    }
    _isDragging = false;
    _didTickDragThreshold = false;
    _morphToPage(_activePage, haptic: false);
  }

  // ---- Auth Actions ----

  Future<void> _onGoogleSignUpTap() async {
    if (_isGoogleLoading) return;
    HapticFeedback.mediumImpact();
    setState(() => _isGoogleLoading = true);
    try {
      await AuthService.instance.signInWithGoogle();
      final result = await ApiService.instance.syncUser();
      final isNewUser = result['isNewUser'] == true;

      if (!mounted) return;

      if (!isNewUser) {
        await AuthService.instance.signOut();
        if (!mounted) return;
        HapticFeedback.heavyImpact();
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

      HapticFeedback.lightImpact();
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
        _onMorphSettled();
      }
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sign-up error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  Future<void> _onGoogleLoginTap() async {
    if (_isGoogleLoading) return;
    HapticFeedback.mediumImpact();
    setState(() => _isGoogleLoading = true);
    try {
      await AuthService.instance.signInWithGoogle();
      final result = await ApiService.instance.syncUser();
      final isNewUser = result['isNewUser'] == true;

      if (!mounted) return;

      if (isNewUser) {
        await AuthService.instance.signOut();
        if (!mounted) return;
        HapticFeedback.heavyImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.error,
            content: Text(
              'No account found for this email. Please Sign Up instead.',
            ),
          ),
        );
        return;
      }

      final userMap = result['user'];
      final needsOnboarding = result['needsOnboarding'] == true ||
          (userMap is Map && userMap['onboardingCompleted'] == false);

      HapticFeedback.lightImpact();

      if (needsOnboarding) {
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
          _onMorphSettled();
        }
        return;
      }

      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 400),
          pageBuilder: (_, _, _) => const MainNavigationScreen(),
          transitionsBuilder: (_, animation, _, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              ),
              child: child,
            );
          },
        ),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Log-in error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  void _onPrimaryGlassTap() {
    switch (_activePage) {
      case AuthFlowPage.welcome:
        _morphToPage(AuthFlowPage.signUp);
      case AuthFlowPage.signUp:
        _onGoogleSignUpTap();
      case AuthFlowPage.login:
        _onGoogleLoginTap();
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final fullButtonWidth =
        (screenWidth - (AppSpacing.xxl * 2)).clamp(220.0, 560.0);
    final isPushedSubPage =
        widget.initialPage != AuthFlowPage.welcome &&
            Navigator.of(context).canPop();

    final scaffold = Scaffold(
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
                        // Top-left arrow (Sign Up -> back to Welcome)
                        ValueListenableBuilder<AuthFlowPage>(
                          valueListenable: _activePageNotifier,
                          builder: (_, page, child) => IgnorePointer(
                            ignoring: page != AuthFlowPage.signUp,
                            child: child,
                          ),
                          child: FadeTransition(
                            opacity: _signUpBackOpacity,
                            child: ScaleTransition(
                              scale: _signUpBackScale,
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
                        // Top-right arrow (Log In -> back to Welcome)
                        ValueListenableBuilder<AuthFlowPage>(
                          valueListenable: _activePageNotifier,
                          builder: (_, page, child) => IgnorePointer(
                            ignoring: page != AuthFlowPage.login,
                            child: child,
                          ),
                          child: FadeTransition(
                            opacity: _loginBackOpacity,
                            child: ScaleTransition(
                              scale: _loginBackScale,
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
                                      Icons.arrow_forward_rounded,
                                      color: AppColors.textPrimary,
                                      size: 20,
                                    ),
                                  ),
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
            ),
          ),

          // Single continuous 3-way morphing body with immediate DragStartBehavior.down
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragStart: (d) => _onBodyDragStart(d, screenWidth),
              onHorizontalDragUpdate: (d) => _onBodyDragUpdate(d, screenWidth),
              onHorizontalDragEnd: _onBodyDragEnd,
              onHorizontalDragCancel: _onBodyDragCancel,
              child: SlideTransition(
                position: _waveSlide,
                child: ClipRect(
                  child: Stack(
                    children: [
                      // 1. Persistent 120fps 3-shape wave painter
                      Positioned.fill(
                        child: AuthWaveBackground(
                          breatheAnimation: _breatheController,
                          morphAnimation: _morphController,
                        ),
                      ),

                      // 2. Log-In foreground (-1.0) — pre-laid-out, zero Offstage stall
                      Positioned.fill(
                        child: _buildLoginLayer(),
                      ),

                      // 3. Welcome foreground (0.0) — pre-laid-out, zero Offstage stall
                      Positioned.fill(
                        child: _buildWelcomeLayer(),
                      ),

                      // 4. Sign-Up foreground (+1.0) — pre-laid-out, zero Offstage stall
                      Positioned.fill(
                        child: _buildSignUpLayer(),
                      ),

                      // 5. Single persistent Liquid Glass pill (no resizing RepaintBoundary!)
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
    );

    return ValueListenableBuilder<AuthFlowPage>(
      valueListenable: _activePageNotifier,
      child: scaffold,
      builder: (_, activePage, child) {
        final canPopRoute =
            activePage == AuthFlowPage.welcome || isPushedSubPage;
        return PopScope(
          canPop: canPopRoute,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_activePage != AuthFlowPage.welcome && !isPushedSubPage) {
              _morphToPage(AuthFlowPage.welcome);
            }
          },
          child: child!,
        );
      },
    );
  }

  Widget _buildMorphingGlassButton({
    required double fullWidth,
    required double bottomInset,
  }) {
    final welcomeBottom = bottomInset + AppSpacing.xl;
    final authBottom =
        bottomInset + AppSpacing.lg + _authFooterHeight + AppSpacing.md;
    final verticalTravel = authBottom - welcomeBottom;

    // Pre-built static button faces (reused every frame, never recreated during drag)
    final welcomeFace = OverflowBox(
      minWidth: _welcomeBtnWidth,
      maxWidth: _welcomeBtnWidth,
      alignment: Alignment.centerRight,
      child: Padding(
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
      ),
    );

    Widget buildGoogleFace({required String busyLabel}) {
      return OverflowBox(
        minWidth: fullWidth,
        maxWidth: fullWidth,
        alignment: Alignment.center,
        child: Padding(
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
                  _isGoogleLoading ? busyLabel : 'Continue with Google',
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
        ),
      );
    }

    final signUpFace = buildGoogleFace(busyLabel: 'Checking account...');
    final loginFace = buildGoogleFace(busyLabel: 'Signing you in...');

    // Fixed Positioned + Transform.translate -> zero Stack relayouts!
    // No RepaintBoundary wrapping width-changing GlassButton -> zero per-frame FBO realloc!
    return Positioned(
      right: AppSpacing.xxl,
      bottom: welcomeBottom,
      child: SlideTransition(
        position: _bottomSlide,
        child: AnimatedBuilder(
          animation: _morphController,
          builder: (_, _) {
            final v = _morphController.value;
            final p = v.abs().clamp(0.0, 1.0);
            final width = lerpDouble(_welcomeBtnWidth, fullWidth, p)!;
            final dy = -verticalTravel * p;

            final welcomeAlpha = (1.0 - (p / 0.42)).clamp(0.0, 1.0);
            final signUpAlpha = ((v - 0.42) / 0.45).clamp(0.0, 1.0);
            final loginAlpha = ((-v - 0.42) / 0.45).clamp(0.0, 1.0);

            Widget activeContent;
            if (welcomeAlpha >= 0.999) {
              activeContent = welcomeFace;
            } else if (signUpAlpha >= 0.999) {
              activeContent = signUpFace;
            } else if (loginAlpha >= 0.999) {
              activeContent = loginFace;
            } else {
              activeContent = Stack(
                alignment: Alignment.center,
                children: [
                  if (welcomeAlpha > 0.001)
                    Opacity(opacity: welcomeAlpha, child: welcomeFace),
                  if (signUpAlpha > 0.001)
                    Opacity(opacity: signUpAlpha, child: signUpFace),
                  if (loginAlpha > 0.001)
                    Opacity(opacity: loginAlpha, child: loginFace),
                ],
              );
            }

            return Transform.translate(
              offset: Offset(0, dy),
              child: GlassButton.custom(
                onTap: _onPrimaryGlassTap,
                width: width,
                height: _btnHeight,
                useOwnLayer: true,
                quality: GlassQuality.premium,
                settings: _waterBubbleGlass,
                shape: _pillShape,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(_btnHeight / 2),
                  child: activeContent,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildWelcomeLayer() {
    return ValueListenableBuilder<AuthFlowPage>(
      valueListenable: _activePageNotifier,
      builder: (_, page, child) => IgnorePointer(
        ignoring: page != AuthFlowPage.welcome,
        child: child,
      ),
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
              // Welcome couple hero (ZERO saveLayer, ZERO remount)
              Expanded(
                child: SlideTransition(
                  position: _welcomeHeroSlide,
                  child: ScaleTransition(
                    scale: _welcomeHeroScale,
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
                                breatheAnimation: _welcomeBreathe,
                                opacityAnimation: _welcomeHeroFade,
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

              const SizedBox(height: AppSpacing.sm),

              // Copy block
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
                              animation: _welcomeBreathe,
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
                              builder: (_, child) {
                                final t = _welcomeBreathe.value * 2 * math.pi;
                                return Transform.scale(
                                  scale: 1.0 + math.sin(t + 0.6) * 0.02,
                                  alignment: Alignment.centerLeft,
                                  child: child,
                                );
                              },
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
                                            final isIncoming =
                                                child.key == ValueKey(tipIdx);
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
                                            borderRadius: BorderRadius.circular(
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

              // Bottom row: Log In button + slot for persistent glass pill
              SlideTransition(
                position: _bottomSlide,
                child: SizedBox(
                  height: _btnHeight,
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
                              onPressed: () =>
                                  _morphToPage(AuthFlowPage.login),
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
                        height: _btnHeight,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSignUpLayer() {
    return _buildAuthActionLayer(
      page: AuthFlowPage.signUp,
      breatheAnimation: _signUpBreathe,
      heroSlide: _signUpHeroSlide,
      heroScale: _signUpHeroScale,
      heroFade: _signUpHeroFade,
      textSlide: _signUpTextSlide,
      textFade: _signUpTextFade,
      imageProvider: AuthAssets.signupHero,
      fallbackIcon: Icons.shield_rounded,
      heading: 'Continue Sign Up\nto Doca',
      switchPrompt: 'Already have an account?',
      switchActionLabel: 'Log In',
      onSwitchTap: () => _morphToPage(AuthFlowPage.login),
    );
  }

  Widget _buildLoginLayer() {
    return _buildAuthActionLayer(
      page: AuthFlowPage.login,
      breatheAnimation: _loginBreathe,
      heroSlide: _loginHeroSlide,
      heroScale: _loginHeroScale,
      heroFade: _loginHeroFade,
      textSlide: _loginTextSlide,
      textFade: _loginTextFade,
      imageProvider: AuthAssets.loginHero,
      fallbackIcon: Icons.verified_user_rounded,
      heading: 'Welcome Back\nto Doca',
      switchPrompt: "Don't have an account?",
      switchActionLabel: 'Sign Up',
      onSwitchTap: () => _morphToPage(AuthFlowPage.signUp),
    );
  }

  /// Shared clean minimal layout for both Sign Up and Log In
  Widget _buildAuthActionLayer({
    required AuthFlowPage page,
    required Animation<double> breatheAnimation,
    required Animation<Offset> heroSlide,
    required Animation<double> heroScale,
    required Animation<double> heroFade,
    required Animation<Offset> textSlide,
    required Animation<double> textFade,
    required ImageProvider imageProvider,
    required IconData fallbackIcon,
    required String heading,
    required String switchPrompt,
    required String switchActionLabel,
    required VoidCallback onSwitchTap,
  }) {
    return ValueListenableBuilder<AuthFlowPage>(
      valueListenable: _activePageNotifier,
      builder: (_, activePage, child) => IgnorePointer(
        ignoring: activePage != page,
        child: child,
      ),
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
              // Floating avatar hero (pre-laid-out, zero saveLayer, zero remount)
              Expanded(
                child: SlideTransition(
                  position: heroSlide,
                  child: ScaleTransition(
                    scale: heroScale,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final heroHeight = (constraints.maxHeight * 0.92)
                            .clamp(190.0, 310.0);
                        final heroWidth = (constraints.maxWidth * 0.96)
                            .clamp(230.0, 350.0);

                        return Center(
                          child: _FloatingHeroAsset(
                            breatheAnimation: breatheAnimation,
                            opacityAnimation: heroFade,
                            imageProvider: imageProvider,
                            heroWidth: heroWidth,
                            heroHeight: heroHeight,
                            ovalWidthFactor: 0.88,
                            fallbackIcon: fallbackIcon,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.md),

              // Minimal heading
              RepaintBoundary(
                child: SlideTransition(
                  position: textSlide,
                  child: FadeTransition(
                    opacity: textFade,
                    child: Text(
                      heading,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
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
              const SizedBox(height: _btnHeight),

              const SizedBox(height: AppSpacing.md),

              // Fixed-height legal terms + page switcher link
              SizedBox(
                height: _authFooterHeight,
                child: RepaintBoundary(
                  child: SlideTransition(
                    position: textSlide,
                    child: FadeTransition(
                      opacity: textFade,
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
                                switchPrompt,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              TextButton(
                                onPressed:
                                    _isGoogleLoading ? null : onSwitchTap,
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
                                child: Text(
                                  switchActionLabel,
                                  style: const TextStyle(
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
    );
  }
}

/// Lightweight derived Animation<double> mapping a [-1.0, 1.0] controller
/// directly for GPU compositor transitions with zero extra widget rebuilds.
class _MappedDoubleAnimation extends Animation<double>
    with AnimationWithParentMixin<double> {
  _MappedDoubleAnimation(this.parent, this._mapper);

  @override
  final Animation<double> parent;
  final double Function(double) _mapper;

  @override
  double get value => _mapper(parent.value);
}

/// Forwards ticks from [source] only while [enabled] is true so hidden
/// layers never rebuild — without ever unmounting or remounting their widgets.
class _GatedDoubleAnimation extends Animation<double>
    with
        AnimationLazyListenerMixin,
        AnimationLocalListenersMixin,
        AnimationLocalStatusListenersMixin {
  _GatedDoubleAnimation({
    required this.source,
    required this.enabled,
  });

  final Animation<double> source;
  final ValueListenable<bool> enabled;

  double _lastValue = 0.0;

  @override
  double get value => enabled.value ? source.value : _lastValue;

  @override
  AnimationStatus get status => source.status;

  void _onSourceTick() {
    if (enabled.value) {
      _lastValue = source.value;
      notifyListeners();
    }
  }

  void _onEnabledChanged() {
    if (enabled.value) {
      _lastValue = source.value;
      notifyListeners();
    }
  }

  @override
  void didStartListening() {
    _lastValue = source.value;
    source.addListener(_onSourceTick);
    enabled.addListener(_onEnabledChanged);
  }

  @override
  void didStopListening() {
    source.removeListener(_onSourceTick);
    enabled.removeListener(_onEnabledChanged);
  }
}

/// Zero-saveLayer, constant-tree floating hero illustration + breathing oval
class _FloatingHeroAsset extends StatelessWidget {
  const _FloatingHeroAsset({
    required this.breatheAnimation,
    required this.opacityAnimation,
    required this.imageProvider,
    required this.heroWidth,
    required this.heroHeight,
    required this.ovalWidthFactor,
    required this.fallbackIcon,
  });

  final Animation<double> breatheAnimation;
  final Animation<double> opacityAnimation;
  final ImageProvider imageProvider;
  final double heroWidth;
  final double heroHeight;
  final double ovalWidthFactor;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final oval = FadeTransition(
      opacity: opacityAnimation,
      child: Container(
        width: heroWidth * ovalWidthFactor,
        height: heroHeight * 0.62,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(180),
        ),
      ),
    );

    final heroImage = ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: heroHeight,
        maxWidth: heroWidth,
      ),
      child: Image(
        image: imageProvider,
        opacity: opacityAnimation,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => Icon(
          fallbackIcon,
          size: 110,
          color: Colors.white,
        ),
      ),
    );

    return AnimatedBuilder(
      animation: breatheAnimation,
      builder: (_, _) {
        final sinT = math.sin(breatheAnimation.value * 2 * math.pi);
        return Stack(
          alignment: Alignment.center,
          children: [
            Transform.scale(
              scale: 1.0 + sinT * 0.055,
              child: oval,
            ),
            Transform.translate(
              offset: Offset(0, sinT * 5.0),
              child: heroImage,
            ),
          ],
        );
      },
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
}/// Displays an interactive authentication experience with animated transitions between welcome, login, and sign-up pages.
