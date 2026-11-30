import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../navigation/presentation/screens/main_navigation_screen.dart';
import '../widgets/auth_assets.dart';

enum OnboardingStep { alias, demographics }

enum _WheelColumn { month, day, year }
/// Guides the user through alias creation and demographic setup.
///
/// Provides animated transitions, birthday and gender selection, validation,
/// haptic feedback, and submission of the completed onboarding profile.

class AliasSetupScreen extends StatefulWidget {
  const AliasSetupScreen({
    super.key,
    this.initialStep = OnboardingStep.alias,
    this.initialAlias,
  });
/// Identifies the active stage of the onboarding flow.

  final OnboardingStep initialStep;
  final String? initialAlias;

  @override
  State<AliasSetupScreen> createState() => _AliasSetupScreenState();
}

class _AliasSetupScreenState extends State<AliasSetupScreen>
    with TickerProviderStateMixin {
  static const int _minYear = 1935;
  static const int _maxYear = 2013;
  static const int _defaultYear = 2003;
  static const int _defaultMonth = 6; // June
  static const int _defaultDay = 15;
  static const double _btnHeight = 58.0;
  static const double _systemEdgeGuard = 24.0;

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static const _adjectives = [
    'Calm',
    'Quiet',
    'Gentle',
    'Bright',
    'Kind',
    'Steady',
    'Warm',
    'Sunny',
  ];

  static const _nouns = [
    'Otter',
    'Moon',
    'River',
    'Cloud',
    'Fox',
    'Leaf',
    'Pebble',
    'Breeze',
  ];

  static const _aliasGreetings = [
    'Nice to meet you! Your real identity stays secret.',
    'Love that vibe! Nobody sees your real name.',
    'Awesome pick! Swipe left whenever you\'re ready.',
    'Cool alias! Welcome to your private Doca space.',
  ];

  static const List<String> _aliasAutoTips = [
    'Your real name and email are never shared with anyone in Doca.',
    'Speak freely — your alias keeps your health journey completely private.',
    'Not sure yet? You can change your alias anytime from your profile.',
    'Everyone here stays anonymous, so you can ask without hesitation.',
  ];

  static const _genderOptions = <({String value, String label, IconData icon})>[
    (value: 'Female', label: 'Female', icon: Icons.female_rounded),
    (value: 'Male', label: 'Male', icon: Icons.male_rounded),
    (value: 'Non-binary', label: 'Non-binary', icon: Icons.transgender_rounded),
    (
      value: 'Prefer not to say',
      label: 'Skip',
      icon: Icons.visibility_off_outlined,
    ),
  ];

  // Signature Premium Liquid Glass for the persistent bottom CTA pill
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

  // Crisp Liquid Glass theme specifically for the @ alias input selector
  static final LiquidGlassSettings _aliasInputGlass =
      LiquidGlassSettings.ios26Light.copyWith(
    glassColor: const Color(0x1CFFFFFF),
    blur: 1.2,
    blurWeight: 0.22,
    frost: 1.8,
    frostOpacity: 0.08,
    frostWeight: 0.18,
    saturation: 1.35,
    thickness: 26.0,
    specularSharpness: GlassSpecularSharpness.sharp,
  );

  // Crystal-clear high-refraction Liquid Glass Lens for the Birthday wheel bar
  static final LiquidGlassSettings _wheelLensGlass =
      LiquidGlassSettings.ios26Light.copyWith(
    glassColor: const Color(0x14FFFFFF),
    blur: 0.45,
    blurWeight: 0.15,
    frost: 0.8,
    frostOpacity: 0.04,
    frostWeight: 0.1,
    saturation: 1.35,
    thickness: 30.0,
    specularSharpness: GlassSpecularSharpness.sharp,
  );

  static const LiquidRoundedSuperellipse _inputGlassShape =
      LiquidRoundedSuperellipse(borderRadius: 20);
  static const LiquidRoundedSuperellipse _wheelLensShape =
      LiquidRoundedSuperellipse(borderRadius: 15);
  static const LiquidRoundedSuperellipse _pillShape =
      LiquidRoundedSuperellipse(borderRadius: 29);

  final TextEditingController _aliasController = TextEditingController();
  final FocusNode _aliasFocusNode = FocusNode();
  final ScrollController _aliasScrollController = ScrollController();

  late final FixedExtentScrollController _monthWheelController;
  late final FixedExtentScrollController _dayWheelController;
  late final FixedExtentScrollController _yearWheelController;

  late final AnimationController _entranceController;
  late final AnimationController _waveController;
  late final AnimationController _mascotController;
  // Continuous 2-step morph axis: 0.0 = Alias (Step 2), 1.0 = Birthday (Step 3)
  late final AnimationController _morphController;
  late final AnimationController _diceSpinController;
  late final AnimationController _arrowPopController;
  // Smooth spring-back animation for the floating Birthday wheel glass lens
  late final AnimationController _lensReturnController;

  // Initial page-load choreography
  late final Animation<double> _headerFade;
  late final Animation<Offset> _headerSlide;
  late final Animation<Offset> _waveSlide;
  late final Animation<double> _copyFade;
  late final Animation<Offset> _copySlide;
  late final Animation<Offset> _cardSlide;
  late final Animation<double> _mascotFade;
  late final Animation<double> _mascotScale;
  late final Animation<Offset> _bottomSlide;

  // Pure GPU compositor horizontal page slides
  late final Animation<Offset> _aliasPageSlide;
  late final Animation<Offset> _demoPageSlide;

  // Gated mascot breathing so offscreen mascot never ticks
  late final _GatedDoubleAnimation _aliasMascotAnim;
  late final _GatedDoubleAnimation _demoMascotAnim;

  late final Animation<double> _arrowScale;
  late final Animation<Offset> _arrowNudge;

  // Isolated ValueNotifiers (ZERO full-screen setState!)
  late final ValueNotifier<OnboardingStep> _activeStepNotifier;
  late final ValueNotifier<OnboardingStep> _settledStepNotifier;
  late final ValueNotifier<bool> _aliasVisible;
  late final ValueNotifier<bool> _demoVisible;
  final ValueNotifier<bool> _isMorphingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _aliasTipsActiveNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<int> _aliasGreetingIndexNotifier = ValueNotifier<int>(0);
  late final ValueNotifier<int> _selectedAgeNotifier;
  late final ValueNotifier<int> _monthIndexNotifier;
  late final ValueNotifier<int> _dayIndexNotifier;
  late final ValueNotifier<int> _yearIndexNotifier;
  final ValueNotifier<int> _daysInMonthNotifier = ValueNotifier<int>(30);
  final ValueNotifier<String> _selectedGenderNotifier =
      ValueNotifier<String>('Prefer not to say');
  final ValueNotifier<bool> _isSubmittingNotifier = ValueNotifier<bool>(false);

  // Floating glass lens offset (dy in px, angle in radians)
  final ValueNotifier<({double dy, double angle})> _lensTransformNotifier =
      ValueNotifier<({double dy, double angle})>((dy: 0.0, angle: 0.0));
  double _lensReturnStartDy = 0.0;
  double _lensReturnStartAngle = 0.0;
  Timer? _lensIdleTimer;

  final Set<_WheelColumn> _scrollingColumns = <_WheelColumn>{};

  int _selectedYear = _defaultYear;
  int _selectedMonth = _defaultMonth;
  int _selectedDay = _defaultDay;
  int _lastHapticMs = 0;

  bool _didPrecache = false;
  bool _ignoreCurrentDrag = false;
  bool _isDragging = false;
  double _dragStartValue = 0.0;
  bool _lastFrameworkHandlesBack = false;

  OnboardingStep get _activeStep => _activeStepNotifier.value;
  bool get _isWheelScrolling => _scrollingColumns.isNotEmpty;

  int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  int _calculateAge(int year, int month, int day) {
    final now = DateTime.now();
    int age = now.year - year;
    if (now.month < month || (now.month == month && now.day < day)) {
      age--;
    }
    return age.clamp(13, 100);
  }

  void _triggerWheelHaptic() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastHapticMs >= 35) {
      _lastHapticMs = now;
      HapticFeedback.selectionClick();
    }
  }

  void _updateBirthday({int? year, int? month, int? day}) {
    if (year != null) {
      _selectedYear = year;
      _yearIndexNotifier.value = year - _minYear;
    }
    if (month != null) {
      _selectedMonth = month;
      _monthIndexNotifier.value = month - 1;
    }
    if (day != null) {
      _selectedDay = day;
      _dayIndexNotifier.value = day - 1;
    }

    final maxDays = _daysInMonth(_selectedYear, _selectedMonth);
    if (_daysInMonthNotifier.value != maxDays) {
      _daysInMonthNotifier.value = maxDays;
    }

    if (_selectedDay > maxDays) {
      _selectedDay = maxDays;
      _dayIndexNotifier.value = maxDays - 1;
      if (_dayWheelController.hasClients) {
        _dayWheelController.jumpToItem(maxDays - 1);
      }
    }

    final newAge = _calculateAge(_selectedYear, _selectedMonth, _selectedDay);
    if (_selectedAgeNotifier.value != newAge) {
      _selectedAgeNotifier.value = newAge;
    }
  }

  @override
  void initState() {
    super.initState();

    final startStep = widget.initialStep;
    final initialMorph = startStep == OnboardingStep.demographics ? 1.0 : 0.0;

    if (widget.initialAlias != null && widget.initialAlias!.trim().isNotEmpty) {
      _aliasController.text = widget.initialAlias!.trim();
    } else {
      _generateRandomAlias(withFeedback: false);
    }

    _daysInMonthNotifier.value = _daysInMonth(_selectedYear, _selectedMonth);
    _selectedAgeNotifier = ValueNotifier<int>(
      _calculateAge(_selectedYear, _selectedMonth, _selectedDay),
    );
    _monthIndexNotifier = ValueNotifier<int>(_selectedMonth - 1);
    _dayIndexNotifier = ValueNotifier<int>(_selectedDay - 1);
    _yearIndexNotifier = ValueNotifier<int>(_selectedYear - _minYear);

    _monthWheelController =
        FixedExtentScrollController(initialItem: _selectedMonth - 1);
    _dayWheelController =
        FixedExtentScrollController(initialItem: _selectedDay - 1);
    _yearWheelController =
        FixedExtentScrollController(initialItem: _selectedYear - _minYear);

    _activeStepNotifier = ValueNotifier<OnboardingStep>(startStep);
    _settledStepNotifier = ValueNotifier<OnboardingStep>(startStep);
    _aliasVisible = ValueNotifier<bool>(initialMorph < 0.999);
    _demoVisible = ValueNotifier<bool>(initialMorph > 0.001);

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );

    _headerFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.40, curve: Curves.easeOut),
    );
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, -0.18),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.45, curve: Curves.easeOutCubic),
      ),
    );

    _waveSlide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOutCubic),
      ),
    );

    _copyFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.10, 0.58, curve: Curves.easeOut),
    );
    _copySlide = Tween<Offset>(
      begin: const Offset(0, 0.10),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.10, 0.62, curve: Curves.easeOutCubic),
      ),
    );

    _cardSlide = Tween<Offset>(
      begin: const Offset(0, 0.10),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.18, 0.80, curve: Curves.easeOutCubic),
      ),
    );

    _mascotFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.28, 0.85, curve: Curves.easeOut),
    );
    _mascotScale = Tween<double>(begin: 0.86, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.28, 0.92, curve: Curves.easeOutBack),
      ),
    );

    _bottomSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.32, 1.0, curve: Curves.easeOutCubic),
      ),
    );

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 9000),
    );

    _mascotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3800),
    );

    _aliasMascotAnim = _GatedDoubleAnimation(
      source: _mascotController,
      enabled: _aliasVisible,
    );
    _demoMascotAnim = _GatedDoubleAnimation(
      source: _mascotController,
      enabled: _demoVisible,
    );

    _morphController = AnimationController(
      vsync: this,
      lowerBound: 0.0,
      upperBound: 1.0,
      value: initialMorph,
    )..addListener(_onMorphTick);

    _aliasPageSlide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-1.0, 0),
    ).animate(_morphController);

    _demoPageSlide = Tween<Offset>(
      begin: const Offset(1.0, 0),
      end: Offset.zero,
    ).animate(_morphController);

    _diceSpinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );

    _arrowPopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    );

    _lensReturnController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    )..addListener(_onLensReturnTick);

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
          end: const Offset(3.0, 0),
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 28,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: const Offset(3.0, 0),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 32,
      ),
      TweenSequenceItem(
        tween: ConstantTween<Offset>(Offset.zero),
        weight: 40,
      ),
    ]).animate(_arrowPopController);

    if (startStep == OnboardingStep.demographics &&
        widget.initialStep == OnboardingStep.alias) {
      _syncAndroidBackHandler(true);
    }

    _aliasFocusNode.addListener(_onAliasFocusChanged);

    _entranceController.forward().whenComplete(_resumeIdleTickersIfReady);
  }

  void _onMorphTick() {
    final v = _morphController.value;

    final aliasVis = v < 0.999;
    if (_aliasVisible.value != aliasVis) {
      _aliasVisible.value = aliasVis;
    }

    final demoVis = v > 0.001;
    if (_demoVisible.value != demoVis) {
      _demoVisible.value = demoVis;
    }
  }

  void _onLensReturnTick() {
    final t = Curves.easeOutBack.transform(_lensReturnController.value);
    final inv = 1.0 - t;
    _lensTransformNotifier.value = (
      dy: _lensReturnStartDy * inv,
      angle: _lensReturnStartAngle * inv,
    );
  }

  void _springLensBack() {
    _lensIdleTimer?.cancel();
    final cur = _lensTransformNotifier.value;
    if (cur.dy.abs() < 0.05 && cur.angle.abs() < 0.0005) {
      _lensTransformNotifier.value = (dy: 0.0, angle: 0.0);
      return;
    }
    _lensReturnStartDy = cur.dy;
    _lensReturnStartAngle = cur.angle;
    _lensReturnController.forward(from: 0.0);
  }

  void _resetLensImmediately() {
    _lensIdleTimer?.cancel();
    _lensReturnController.stop();
    if (_lensTransformNotifier.value.dy != 0.0 ||
        _lensTransformNotifier.value.angle != 0.0) {
      _lensTransformNotifier.value = (dy: 0.0, angle: 0.0);
    }
  }

  /// Exact alive floating glass seesaw physics per column:
  /// - Month (left): left edge dips/lifts with finger direction
  /// - Day (middle): entire lens glides up/down cleanly
  /// - Year (right): right edge dips/lifts with finger direction
  bool _handleColumnScroll(
    _WheelColumn column,
    ScrollNotification notification,
  ) {
    if (notification is ScrollStartNotification) {
      final wasEmpty = _scrollingColumns.isEmpty;
      _scrollingColumns.add(column);
      if (wasEmpty) {
        _pauseIdleTickers();
      }
      _lensIdleTimer?.cancel();
      _lensReturnController.stop();
    } else if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0.0;
      if (delta != 0.0) {
        _lensReturnController.stop();
        final fingerDy = -delta;
        final impulse = (fingerDy / 10.0).clamp(-1.0, 1.0);

        final double targetDy;
        final double targetAngle;
        switch (column) {
          case _WheelColumn.month:
            targetDy = impulse * 3.0;
            targetAngle = -impulse * 0.036;
          case _WheelColumn.day:
            targetDy = impulse * 6.8;
            targetAngle = 0.0;
          case _WheelColumn.year:
            targetDy = impulse * 3.0;
            targetAngle = impulse * 0.036;
        }

        final cur = _lensTransformNotifier.value;
        const smoothing = 0.38;
        _lensTransformNotifier.value = (
          dy: cur.dy + (targetDy - cur.dy) * smoothing,
          angle: cur.angle + (targetAngle - cur.angle) * smoothing,
        );

        _lensIdleTimer?.cancel();
        _lensIdleTimer = Timer(const Duration(milliseconds: 90), () {
          if (mounted) _springLensBack();
        });
      }
    } else if (notification is ScrollEndNotification) {
      _scrollingColumns.remove(column);
      if (_scrollingColumns.isEmpty) {
        _springLensBack();
        _resumeIdleTickersIfReady();
      }
    }
    return true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didPrecache) {
      _didPrecache = true;
      precacheImage(AuthAssets.aliasAvatar, context, onError: (_, _) {});
      precacheImage(AuthAssets.demographicsAvatar, context, onError: (_, _) {});
    }
  }

  void _syncAndroidBackHandler(bool frameworkHandles) {
    if (_lastFrameworkHandlesBack == frameworkHandles) return;
    _lastFrameworkHandlesBack = frameworkHandles;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SystemNavigator.setFrameworkHandlesBack(frameworkHandles);
    });
  }

  void _onAliasFocusChanged() {
    if (!mounted) return;
    if (_aliasFocusNode.hasFocus) {
      _pauseIdleTickers();
    } else {
      if (_aliasScrollController.hasClients &&
          _aliasScrollController.offset > 0) {
        _aliasScrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
        );
      }
      _resumeIdleTickersIfReady();
    }
  }

  void _pauseIdleTickers() {
    _waveController.stop();
    _mascotController.stop();
    _arrowPopController.stop();
    if (_aliasTipsActiveNotifier.value) {
      _aliasTipsActiveNotifier.value = false;
    }
  }

  void _resumeIdleTickersIfReady() {
    if (!mounted ||
        _isDragging ||
        _isWheelScrolling ||
        _isSubmittingNotifier.value ||
        _aliasFocusNode.hasFocus ||
        _entranceController.isAnimating ||
        _morphController.isAnimating) {
      return;
    }
    if (!_waveController.isAnimating) _waveController.repeat();
    if (!_mascotController.isAnimating) _mascotController.repeat();
    if (!_arrowPopController.isAnimating) _arrowPopController.repeat();

    final shouldSlideTips = _activeStep == OnboardingStep.alias;
    if (_aliasTipsActiveNotifier.value != shouldSlideTips) {
      _aliasTipsActiveNotifier.value = shouldSlideTips;
    }
  }

  void _onMorphSettled() {
    if (!mounted) return;
    if (_isDragging || _morphController.isAnimating) return;

    if (_isMorphingNotifier.value) {
      _isMorphingNotifier.value = false;
    }
    if (_settledStepNotifier.value != _activeStep) {
      _settledStepNotifier.value = _activeStep;
    }

    _resumeIdleTickersIfReady();

    final isSteppedToDemo = _activeStep == OnboardingStep.demographics &&
        widget.initialStep == OnboardingStep.alias;
    _syncAndroidBackHandler(isSteppedToDemo);
  }

  bool _validateAliasWithFeedback() {
    final alias = _aliasController.text.trim();
    if (alias.length < 3) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.error,
          content: Text('Alias must be at least 3 characters long.'),
        ),
      );
      return false;
    }
    return true;
  }

  void _morphToStep(OnboardingStep targetStep, {bool haptic = true}) {
    if (_isSubmittingNotifier.value) return;

    if (targetStep == OnboardingStep.demographics) {
      FocusScope.of(context).unfocus();
      if (!_validateAliasWithFeedback()) {
        targetStep = OnboardingStep.alias;
        haptic = false;
      }
    }

    if (haptic && targetStep != _activeStep) {
      HapticFeedback.lightImpact();
    }

    final targetVal = targetStep == OnboardingStep.demographics ? 1.0 : 0.0;
    final distance = (targetVal - _morphController.value).abs();

    if (distance <= 0.001) {
      if (_activeStepNotifier.value != targetStep) {
        _activeStepNotifier.value = targetStep;
      }
      _onMorphSettled();
      return;
    }

    final durationMs = (distance * 280).round().clamp(150, 310);

    _pauseIdleTickers();
    _resetLensImmediately();
    if (!_isMorphingNotifier.value) {
      _isMorphingNotifier.value = true;
    }

    if (_activeStepNotifier.value != targetStep) {
      _activeStepNotifier.value = targetStep;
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
    if (_isSubmittingNotifier.value || _morphController.isAnimating) return;
    final isPushedDemoOnly = widget.initialStep == OnboardingStep.demographics &&
        Navigator.of(context).canPop();
    if (isPushedDemoOnly) {
      Navigator.of(context).pop();
    } else if (_activeStep == OnboardingStep.demographics) {
      _morphToStep(OnboardingStep.alias);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  // ---- Interactive 1:1 Horizontal Swipe (Alias ⇄ Birthday only) ----

  void _onBodyDragStart(DragStartDetails details, double screenWidth) {
    if (_isSubmittingNotifier.value ||
        _isWheelScrolling ||
        _entranceController.isAnimating) {
      _ignoreCurrentDrag = true;
      return;
    }

    final startX = details.globalPosition.dx;
    if (startX < _systemEdgeGuard || startX > screenWidth - _systemEdgeGuard) {
      _ignoreCurrentDrag = true;
      return;
    }

    FocusScope.of(context).unfocus();
    _ignoreCurrentDrag = false;
    _isDragging = true;
    _morphController.stop();
    _pauseIdleTickers();
    _resetLensImmediately();
    _dragStartValue = _activeStep == OnboardingStep.demographics ? 1.0 : 0.0;
  }

  void _onBodyDragUpdate(DragUpdateDetails details, double screenWidth) {
    if (_ignoreCurrentDrag) return;
    final dx = details.delta.dx;
    if (dx == 0) return;

    final dragSpan = screenWidth.clamp(280.0, 440.0);
    final next = (_morphController.value - (dx / dragSpan)).clamp(0.0, 1.0);

    // Only enter morph state when the page actually moves (dragging right on
    // Alias stays locked at 0.0 with zero glass flicker!)
    if (next == _morphController.value) return;
    if (!_isMorphingNotifier.value) {
      _isMorphingNotifier.value = true;
    }
    _morphController.value = next;
  }

  void _onBodyDragEnd(DragEndDetails details) {
    if (_ignoreCurrentDrag) {
      _ignoreCurrentDrag = false;
      return;
    }

    _isDragging = false;
    final velocity = details.primaryVelocity ?? 0.0;
    final delta = _morphController.value - _dragStartValue;

    OnboardingStep target = _activeStep;
    if (velocity < -260) {
      target = OnboardingStep.demographics;
    } else if (velocity > 260) {
      target = OnboardingStep.alias;
    } else if (delta >= 0.25) {
      target = OnboardingStep.demographics;
    } else if (delta <= -0.25) {
      target = OnboardingStep.alias;
    }

    _morphToStep(target);
  }

  void _onBodyDragCancel() {
    if (_ignoreCurrentDrag) {
      _ignoreCurrentDrag = false;
      return;
    }
    _isDragging = false;
    _morphToStep(_activeStep, haptic: false);
  }

  // ---- Alias & Onboarding Actions ----

  void _generateRandomAlias({bool withFeedback = true}) {
    final rng = math.Random();
    String candidate;
    do {
      final adj = _adjectives[rng.nextInt(_adjectives.length)];
      final noun = _nouns[rng.nextInt(_nouns.length)];
      final num = rng.nextInt(90) + 10;
      candidate = '$adj$noun$num';
    } while (candidate == _aliasController.text);

    _aliasController.value = TextEditingValue(
      text: candidate,
      selection: TextSelection.collapsed(offset: candidate.length),
    );

    if (withFeedback) {
      HapticFeedback.selectionClick();
      _diceSpinController.forward(from: 0.0);
      _aliasGreetingIndexNotifier.value =
          (_aliasGreetingIndexNotifier.value + 1) % _aliasGreetings.length;
    }
  }

  Future<void> _submitOnboarding() async {
    if (_isSubmittingNotifier.value) return;
    if (!_validateAliasWithFeedback()) {
      _morphToStep(OnboardingStep.alias, haptic: false);
      return;
    }

    HapticFeedback.mediumImpact();
    _isSubmittingNotifier.value = true;
    _pauseIdleTickers();

    try {
      await ApiService.instance.completeOnboarding(
        alias: _aliasController.text.trim(),
        gender: _selectedGenderNotifier.value,
        age: _selectedAgeNotifier.value,
      );

      if (!mounted) return;
      HapticFeedback.lightImpact();

      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 360),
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
      _isSubmittingNotifier.value = false;
      _resumeIdleTickersIfReady();
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.error,
          content: Text('Could not complete setup: $e'),
        ),
      );
    }
  }

  void _onPrimaryGlassTap() {
    if (_isSubmittingNotifier.value ||
        _morphController.isAnimating ||
        _isDragging) {
      return;
    }
    if (_activeStep == OnboardingStep.alias) {
      _morphToStep(OnboardingStep.demographics);
    } else {
      _submitOnboarding();
    }
  }

  @override
  void dispose() {
    _lensIdleTimer?.cancel();
    _aliasFocusNode.removeListener(_onAliasFocusChanged);
    _aliasController.dispose();
    _aliasFocusNode.dispose();
    _aliasScrollController.dispose();
    _monthWheelController.dispose();
    _dayWheelController.dispose();
    _yearWheelController.dispose();
    _activeStepNotifier.dispose();
    _settledStepNotifier.dispose();
    _aliasVisible.dispose();
    _demoVisible.dispose();
    _isMorphingNotifier.dispose();
    _aliasTipsActiveNotifier.dispose();
    _aliasGreetingIndexNotifier.dispose();
    _selectedAgeNotifier.dispose();
    _monthIndexNotifier.dispose();
    _dayIndexNotifier.dispose();
    _yearIndexNotifier.dispose();
    _daysInMonthNotifier.dispose();
    _selectedGenderNotifier.dispose();
    _isSubmittingNotifier.dispose();
    _lensTransformNotifier.dispose();
    _entranceController.dispose();
    _waveController.dispose();
    _mascotController.dispose();
    _morphController.removeListener(_onMorphTick);
    _morphController.dispose();
    _diceSpinController.dispose();
    _arrowPopController.dispose();
    _lensReturnController.removeListener(_onLensReturnTick);
    _lensReturnController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bottomSafeInset = MediaQuery.viewPaddingOf(context).bottom;
    final buttonWidth =
        (screenWidth - (AppSpacing.xxl * 2)).clamp(220.0, 560.0);
    final isPushedDemoOnly = widget.initialStep == OnboardingStep.demographics &&
        Navigator.of(context).canPop();

    final scaffold = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: AppColors.surface,
        resizeToAvoidBottomInset: false,
        body: Column(
          children: [
            // Persistent white header matching AuthWelcomeScreen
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
                          Material(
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
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image(
                                    image: AuthAssets.docaLogo,
                                    width: 30,
                                    height: 30,
                                    fit: BoxFit.contain,
                                    gaplessPlayback: true,
                                    errorBuilder: (_, _, _) =>
                                        const _FallbackLogoMark(),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                const Text(
                                  'Doca',
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ValueListenableBuilder<OnboardingStep>(
                            valueListenable: _settledStepNotifier,
                            builder: (_, step, _) {
                              final label = step == OnboardingStep.alias
                                  ? '2 / 3'
                                  : '3 / 3';
                              return Container(
                                height: 28,
                                width: 48,
                                decoration: BoxDecoration(
                                  color: AppColors.primarySoft,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.pill),
                                ),
                                alignment: Alignment.center,
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 180),
                                  child: Text(
                                    label,
                                    key: ValueKey(label),
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Smoothly waving liquid orange 2-step swipe body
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
                        // 1. Orange liquid wave backdrop — GPU-cached static during swipes
                        Positioned.fill(
                          child: _OnboardingLiquidWaveBackground(
                            waveAnimation: _waveController,
                          ),
                        ),

                        // 2. Transform-only animated 3-segment step bar
                        Positioned(
                          top: 48,
                          left: AppSpacing.xxl,
                          right: AppSpacing.xxl,
                          child: FadeTransition(
                            opacity: _copyFade,
                            child: _AnimatedStepProgressBar(
                              step3Progress: _morphController,
                            ),
                          ),
                        ),

                        // 3. Step 2: Alias foreground (0.0)
                        Positioned.fill(
                          child: ValueListenableBuilder<bool>(
                            valueListenable: _aliasVisible,
                            builder: (_, visible, child) => Visibility(
                              visible: visible,
                              maintainState: true,
                              maintainAnimation: true,
                              maintainSize: true,
                              child: child!,
                            ),
                            child: _buildAliasStepLayer(
                              bottomSafeInset: bottomSafeInset,
                            ),
                          ),
                        ),

                        // 4. Step 3: Birthday & Gender foreground (1.0)
                        Positioned.fill(
                          child: ValueListenableBuilder<bool>(
                            valueListenable: _demoVisible,
                            builder: (_, visible, child) => Visibility(
                              visible: visible,
                              maintainState: true,
                              maintainAnimation: true,
                              maintainSize: true,
                              child: child!,
                            ),
                            child: _buildDemographicsStepLayer(
                              bottomSafeInset: bottomSafeInset,
                            ),
                          ),
                        ),

                        // 5. Persistent stationary Premium Liquid Glass CTA pill
                        //    Tucks cleanly out of sight while keyboard is open
                        Positioned(
                          left: AppSpacing.xxl,
                          right: AppSpacing.xxl,
                          bottom: bottomSafeInset + AppSpacing.xl,
                          child: _HideWhenKeyboardOpen(
                            child: SlideTransition(
                              position: _bottomSlide,
                              child: _buildPersistentGlassButton(buttonWidth),
                            ),
                          ),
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

    return ValueListenableBuilder<OnboardingStep>(
      valueListenable: _activeStepNotifier,
      child: scaffold,
      builder: (_, activeStep, child) {
        final canPopRoute =
            activeStep == OnboardingStep.alias || isPushedDemoOnly;
        return PopScope(
          canPop: canPopRoute,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_activeStep == OnboardingStep.demographics &&
                !isPushedDemoOnly) {
              _morphToStep(OnboardingStep.alias);
            }
          },
          child: child!,
        );
      },
    );
  }

  // ==================== SPECULAR FROSTED CARD (120 FPS) ====================

  Widget _buildCard({required Widget child}) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned.fill(
          child: RepaintBoundary(child: _SpecularFrostedCardSurface()),
        ),
        child,
      ],
    );
  }

  // ==================== STEP 2: ALIAS LAYER ====================

  Widget _buildAliasStepLayer({required double bottomSafeInset}) {
    final bottomReserve = bottomSafeInset + AppSpacing.xl + _btnHeight + 14;

    return ValueListenableBuilder<OnboardingStep>(
      valueListenable: _activeStepNotifier,
      builder: (_, step, child) => IgnorePointer(
        ignoring: step != OnboardingStep.alias,
        child: child,
      ),
      child: SlideTransition(
        position: _aliasPageSlide,
        child: RepaintBoundary(
          child: _AliasKeyboardScrollArea(
            scrollController: _aliasScrollController,
            bottomReserve: bottomReserve,
            builder: (availableHeight, isKeyboardOpen) {
              final catSize = isKeyboardOpen
                  ? 90.0
                  : (availableHeight - 385).clamp(124.0, 160.0);

              return Column(
                mainAxisSize:
                    isKeyboardOpen ? MainAxisSize.min : MainAxisSize.max,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Heading & subtitle (compacts cleanly when keyboard opens)
                  FadeTransition(
                    opacity: _copyFade,
                    child: SlideTransition(
                      position: _copySlide,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isKeyboardOpen
                                ? 'Pick your public name'
                                : 'Pick your\npublic name',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: isKeyboardOpen ? 22 : 31,
                              fontWeight: FontWeight.w800,
                              height: 1.08,
                              letterSpacing: -0.7,
                            ),
                          ),
                          if (!isKeyboardOpen) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Only this anonymous alias appears in Doca. Keep our pick or type your own.',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontSize: 13.5,
                                height: 1.38,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  SizedBox(height: isKeyboardOpen ? 10 : AppSpacing.lg),

                  // Alias card (keeps exact tree index so TextField never drops focus)
                  SlideTransition(
                    position: _cardSlide,
                    child: _buildUnifiedAliasCard(),
                  ),

                  if (!isKeyboardOpen)
                    const Spacer(flex: 2)
                  else
                    const SizedBox(height: 10),

                  // Bigger cat on RIGHT + live typing greeting bubble on LEFT
                  FadeTransition(
                    opacity: _mascotFade,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: _AliasGreetingSpeechBubble(
                              aliasController: _aliasController,
                              greetingIndexListenable:
                                  _aliasGreetingIndexNotifier,
                              settledStepListenable: _settledStepNotifier,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        ScaleTransition(
                          scale: _mascotScale,
                          child: _FloatingCatMascot(
                            mascotAnimation: _aliasMascotAnim,
                            imageProvider: AuthAssets.aliasAvatar,
                            size: catSize,
                            fallbackIcon: Icons.masks_rounded,
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (!isKeyboardOpen) ...[
                    const Spacer(flex: 1),
                    FadeTransition(
                      opacity: _mascotFade,
                      child: _PlainAutoSlidingTips(
                        tips: _aliasAutoTips,
                        activeListenable: _aliasTipsActiveNotifier,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Outer card stays clean frosted specular glass; ONLY the @ alias input
  /// selector gets the crisp Premium Liquid Glass pill!
  Widget _buildUnifiedAliasCard() {
    return _buildCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _aliasController,
              builder: (_, value, _) {
                final trimmed = value.text.trim();
                final preview = trimmed.isEmpty ? 'YourAlias' : trimmed;
                final initial = preview[0].toUpperCase();
                final isValid = trimmed.length >= 3;

                return Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.95),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: Text(
                          initial,
                          key: ValueKey(initial),
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'APPEARS AS',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            '@$preview',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isValid
                            ? Colors.white.withValues(alpha: 0.24)
                            : AppColors.error.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isValid
                                ? Icons.check_circle_rounded
                                : Icons.error_outline_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isValid ? 'Ready' : 'Min 3',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Divider(
                height: 1,
                thickness: 1,
                color: Colors.white.withValues(alpha: 0.18),
              ),
            ),

            // Liquid Glass @ Alias Selector Pill (decoupled from TextField so
            // blinking cursor never re-runs the Vulkan glass shader!)
            SizedBox(
              height: 54,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _isMorphingNotifier,
                      builder: (_, isMorphing, _) {
                        if (isMorphing) {
                          return DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.44),
                                width: 1.1,
                              ),
                            ),
                          );
                        }
                        return GlassContainer(
                          useOwnLayer: true,
                          quality: GlassQuality.premium,
                          settings: _aliasInputGlass,
                          shape: _inputGlassShape,
                          child: const SizedBox.expand(),
                        );
                      },
                    ),
                  ),

                  // Crisp focus ring highlight when typing
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _aliasFocusNode,
                        builder: (_, _) => AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _aliasFocusNode.hasFocus
                                  ? Colors.white.withValues(alpha: 0.82)
                                  : Colors.transparent,
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Foreground TextField + dice roller in its own RepaintBoundary
                  RepaintBoundary(
                    child: TextField(
                      controller: _aliasController,
                      focusNode: _aliasFocusNode,
                      maxLength: 24,
                      cursorColor: Colors.white,
                      textAlignVertical: TextAlignVertical.center,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) =>
                          _morphToStep(OnboardingStep.demographics),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        letterSpacing: 0.1,
                        shadows: [
                          Shadow(
                            color: Color(0x2A000000),
                            blurRadius: 5,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        counterText: '',
                        hintText: 'Type an alias...',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontWeight: FontWeight.w600,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 15,
                        ),
                        prefixIcon: Padding(
                          padding: const EdgeInsets.only(left: 14, right: 8),
                          child: Icon(
                            Icons.alternate_email_rounded,
                            color: Colors.white.withValues(alpha: 0.95),
                            size: 20,
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                        suffixIcon: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Material(
                            color: Colors.white.withValues(alpha: 0.95),
                            shape: const CircleBorder(),
                            elevation: 1.5,
                            shadowColor: Colors.black.withValues(alpha: 0.18),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _generateRandomAlias,
                              child: SizedBox(
                                width: 38,
                                height: 38,
                                child: AnimatedBuilder(
                                  animation: _diceSpinController,
                                  builder: (_, child) => Transform.rotate(
                                    angle: Curves.easeOutBack.transform(
                                          _diceSpinController.value,
                                        ) *
                                        2 *
                                        math.pi,
                                    child: child,
                                  ),
                                  child: const Icon(
                                    Icons.casino_rounded,
                                    color: AppColors.primary,
                                    size: 19,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        suffixIconConstraints: const BoxConstraints(
                          minWidth: 46,
                          minHeight: 40,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 9),
            Text(
              'Tap the dice to shuffle a fresh suggestion anytime.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.76),
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== STEP 3: BIRTHDAY & GENDER LAYER ====================

  Widget _buildDemographicsStepLayer({required double bottomSafeInset}) {
    final bottomReserve = bottomSafeInset + AppSpacing.xl + _btnHeight + 10;

    return ValueListenableBuilder<OnboardingStep>(
      valueListenable: _activeStepNotifier,
      builder: (_, step, child) => IgnorePointer(
        ignoring: step != OnboardingStep.demographics,
        child: child,
      ),
      child: SlideTransition(
        position: _demoPageSlide,
        child: RepaintBoundary(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xxl,
              70,
              AppSpacing.xxl,
              bottomReserve,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Clean compact heading
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'When is your birthday?',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        height: 1.12,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Spin your birth date & pick your gender. Kept strictly private.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 13,
                        height: 1.36,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),

                // Birthday + Gender card with your exact Liquid Glass wheel lens
                _buildUnifiedDemographicsCard(),

                const SizedBox(height: AppSpacing.sm),

                // Lower area: animated cupcake cat on LEFT + typing speech bubble on RIGHT
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, constraints) {
                      final catSize =
                          (constraints.maxHeight * 0.94).clamp(118.0, 164.0);
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _FloatingCatMascot(
                            mascotAnimation: _demoMascotAnim,
                            imageProvider: AuthAssets.demographicsAvatar,
                            size: catSize,
                            fallbackIcon: Icons.cake_rounded,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _CatAgeSpeechBubble(
                                ageListenable: _selectedAgeNotifier,
                                settledStepListenable: _settledStepNotifier,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGenderChip(int index, String selectedGender) {
    final option = _genderOptions[index];
    return Expanded(
      child: _GenderChoiceChip(
        label: option.label,
        icon: option.icon,
        selected: selectedGender == option.value,
        onTap: () {
          if (_selectedGenderNotifier.value == option.value) return;
          HapticFeedback.lightImpact();
          _selectedGenderNotifier.value = option.value;
        },
      ),
    );
  }

  Widget _buildUnifiedDemographicsCard() {
    return _buildCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Column labels
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      'MONTH',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.74),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'DAY',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.74),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'YEAR',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.74),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 4),

            // 3-column Apple Alarm-style Birthday Wheel with 44px
            // GlassQuality.premium lens & exact seesaw physics
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) {},
              child: SizedBox(
                height: 132,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // 1. The 3 spinning wheel columns sit BELOW the Liquid Glass lens
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: NotificationListener<ScrollNotification>(
                            onNotification: (n) =>
                                _handleColumnScroll(_WheelColumn.month, n),
                            child: _BirthdayWheelColumn(
                              controller: _monthWheelController,
                              selectedIndexListenable: _monthIndexNotifier,
                              itemCount: _months.length,
                              labelBuilder: (i) => _months[i],
                              onChanged: (i) {
                                _triggerWheelHaptic();
                                _updateBirthday(month: i + 1);
                              },
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: NotificationListener<ScrollNotification>(
                            onNotification: (n) =>
                                _handleColumnScroll(_WheelColumn.day, n),
                            child: ValueListenableBuilder<int>(
                              valueListenable: _daysInMonthNotifier,
                              builder: (_, maxDays, _) {
                                return _BirthdayWheelColumn(
                                  controller: _dayWheelController,
                                  selectedIndexListenable: _dayIndexNotifier,
                                  itemCount: maxDays,
                                  labelBuilder: (i) =>
                                      (i + 1).toString().padLeft(2, '0'),
                                  onChanged: (i) {
                                    _triggerWheelHaptic();
                                    _updateBirthday(day: i + 1);
                                  },
                                );
                              },
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: NotificationListener<ScrollNotification>(
                            onNotification: (n) =>
                                _handleColumnScroll(_WheelColumn.year, n),
                            child: _BirthdayWheelColumn(
                              controller: _yearWheelController,
                              selectedIndexListenable: _yearIndexNotifier,
                              itemCount: _maxYear - _minYear + 1,
                              labelBuilder: (i) => '${_minYear + i}',
                              onChanged: (i) {
                                _triggerWheelHaptic();
                                _updateBirthday(year: _minYear + i);
                              },
                            ),
                          ),
                        ),
                      ],
                    ),

                    // 2. 44px GlassQuality.premium Liquid Glass Selector Lens
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ValueListenableBuilder<
                            ({double dy, double angle})>(
                          valueListenable: _lensTransformNotifier,
                          builder: (_, t, child) => Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                top: 44.0 + t.dy,
                                left: 2,
                                right: 2,
                                height: 44,
                                child: Transform.rotate(
                                  angle: t.angle,
                                  alignment: Alignment.center,
                                  child: child,
                                ),
                              ),
                            ],
                          ),
                          child: ValueListenableBuilder<bool>(
                            valueListenable: _isMorphingNotifier,
                            builder: (_, isMorphing, _) {
                              if (isMorphing) {
                                return DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(15),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.48),
                                      width: 1.1,
                                    ),
                                  ),
                                );
                              }
                              return GlassContainer(
                                useOwnLayer: true,
                                quality: GlassQuality.premium,
                                settings: _wheelLensGlass,
                                shape: _wheelLensShape,
                                child: const SizedBox.expand(),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Divider(
                height: 1,
                thickness: 1,
                color: Colors.white.withValues(alpha: 0.18),
              ),
            ),

            // Gender pills
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'GENDER',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                ),
              ),
            ),

            RepaintBoundary(
              child: ValueListenableBuilder<String>(
                valueListenable: _selectedGenderNotifier,
                builder: (_, selectedGender, _) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          _buildGenderChip(0, selectedGender),
                          const SizedBox(width: 8),
                          _buildGenderChip(1, selectedGender),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _buildGenderChip(2, selectedGender),
                          const SizedBox(width: 8),
                          _buildGenderChip(3, selectedGender),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== PERSISTENT PREMIUM LIQUID GLASS CTA PILL ====================

  Widget _buildPersistentGlassButton(double buttonWidth) {
    return Center(
      child: GlassButton.custom(
        onTap: _onPrimaryGlassTap,
        width: buttonWidth,
        height: _btnHeight,
        useOwnLayer: true,
        quality: GlassQuality.premium,
        settings: _waterBubbleGlass,
        shape: _pillShape,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 7, 6),
          child: ValueListenableBuilder<bool>(
            valueListenable: _isSubmittingNotifier,
            builder: (_, isSubmitting, _) {
              return ValueListenableBuilder<OnboardingStep>(
                valueListenable: _settledStepNotifier,
                builder: (_, step, _) {
                  final isFinalStep = step == OnboardingStep.demographics;
                  final label = isSubmitting
                      ? 'Setting up Doca...'
                      : (isFinalStep ? 'Finish Setup' : 'Continue');

                  return Row(
                    children: [
                      const SizedBox(width: 44),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: Text(
                            label,
                            key: ValueKey(label),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            softWrap: false,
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
                      ),
                      RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _arrowPopController,
                          builder: (_, _) {
                            return Transform.scale(
                              scale: isSubmitting ? 1.0 : _arrowScale.value,
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.94),
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.14),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: isSubmitting
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.3,
                                          color: AppColors.primary,
                                        ),
                                      )
                                    : Transform.translate(
                                        offset: isFinalStep
                                            ? Offset.zero
                                            : _arrowNudge.value,
                                        child: Icon(
                                          isFinalStep
                                              ? Icons.check_rounded
                                              : Icons.arrow_forward_rounded,
                                          color: AppColors.textPrimary,
                                          size: 22,
                                        ),
                                      ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Hides the bottom glass CTA pill cleanly via Visibility while keyboard is open.
class _HideWhenKeyboardOpen extends StatelessWidget {
  const _HideWhenKeyboardOpen({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Visibility(
      visible: !isKeyboardOpen,
      maintainState: true,
      maintainAnimation: true,
      maintainSize: true,
      child: child,
    );
  }
}

/// Isolated keyboard-aware scroll wrapper for Step 2 (Alias):
/// Keeps the wave & Step 3 un-rebuilt while shrinking Step 2's viewport cleanly
/// above the keyboard so the Alias card and cat greeting stay fully visible.
class _AliasKeyboardScrollArea extends StatefulWidget {
  const _AliasKeyboardScrollArea({
    required this.scrollController,
    required this.bottomReserve,
    required this.builder,
  });

  final ScrollController scrollController;
  final double bottomReserve;
  final Widget Function(double availableHeight, bool isKeyboardOpen) builder;

  @override
  State<_AliasKeyboardScrollArea> createState() =>
      _AliasKeyboardScrollAreaState();
}

class _AliasKeyboardScrollAreaState extends State<_AliasKeyboardScrollArea> {
  double _lastInset = 0.0;

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final isKeyboardOpen = keyboardInset > 0;

    if (_lastInset > 0 && keyboardInset == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            widget.scrollController.hasClients &&
            widget.scrollController.offset > 0) {
          widget.scrollController.animateTo(
            0.0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
    _lastInset = keyboardInset;

    return LayoutBuilder(
      builder: (_, fullConstraints) {
        final restingHeight = math.max(
          fullConstraints.maxHeight - 70.0 - widget.bottomReserve,
          480.0,
        );

        return Padding(
          padding: EdgeInsets.only(
            top: 62.0,
            bottom: isKeyboardOpen ? keyboardInset : 0.0,
          ),
          child: ClipRect(
            child: SingleChildScrollView(
              controller: widget.scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: isKeyboardOpen
                  ? const BouncingScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xxl,
                8.0,
                AppSpacing.xxl,
                isKeyboardOpen ? 16.0 : widget.bottomReserve,
              ),
              child: SizedBox(
                height: isKeyboardOpen ? null : restingHeight,
                child: widget.builder(restingHeight, isKeyboardOpen),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Glossy zero-shader specular glass card (120 FPS pure GPU translation)
class _SpecularFrostedCardSurface extends StatelessWidget {
  const _SpecularFrostedCardSurface();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.28),
            Colors.white.withValues(alpha: 0.14),
            Colors.white.withValues(alpha: 0.18),
          ],
          stops: const [0.0, 0.55, 1.0],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.44),
          width: 1.25,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: const SizedBox.expand(),
    );
  }
}

/// Plain, icon-free auto-sliding text tips with minimal indicator dots.
/// Automatically pauses when swiping, typing, or on Step 3.
class _PlainAutoSlidingTips extends StatefulWidget {
  const _PlainAutoSlidingTips({
    required this.tips,
    required this.activeListenable,
  });

  final List<String> tips;
  final ValueListenable<bool> activeListenable;

  @override
  State<_PlainAutoSlidingTips> createState() => _PlainAutoSlidingTipsState();
}

class _PlainAutoSlidingTipsState extends State<_PlainAutoSlidingTips> {
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.activeListenable.addListener(_syncTimer);
    _syncTimer();
  }

  void _syncTimer() {
    _timer?.cancel();
    if (!widget.activeListenable.value || widget.tips.length <= 1) return;
    _timer = Timer.periodic(const Duration(milliseconds: 3600), (_) {
      if (!mounted || !widget.activeListenable.value) return;
      setState(() {
        _index = (_index + 1) % widget.tips.length;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.activeListenable.removeListener(_syncTimer);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRect(
            child: SizedBox(
              height: 38,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  final isIncoming = child.key == ValueKey(_index);
                  final offsetTween = isIncoming
                      ? Tween<Offset>(
                          begin: const Offset(0.18, 0),
                          end: Offset.zero,
                        )
                      : Tween<Offset>(
                          begin: const Offset(-0.18, 0),
                          end: Offset.zero,
                        );
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: offsetTween.animate(animation),
                      child: child,
                    ),
                  );
                },
                child: Align(
                  key: ValueKey(_index),
                  alignment: Alignment.center,
                  child: Text(
                    widget.tips[_index],
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 12.5,
                      height: 1.38,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.tips.length, (i) {
              final active = i == _index;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                width: active ? 16 : 5,
                height: 5,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: active ? 0.94 : 0.36),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// Live typing greeting speech bubble pointing RIGHT toward the Alias cat
class _AliasGreetingSpeechBubble extends StatefulWidget {
  const _AliasGreetingSpeechBubble({
    required this.aliasController,
    required this.greetingIndexListenable,
    required this.settledStepListenable,
  });

  final TextEditingController aliasController;
  final ValueListenable<int> greetingIndexListenable;
  final ValueListenable<OnboardingStep> settledStepListenable;

  @override
  State<_AliasGreetingSpeechBubble> createState() =>
      _AliasGreetingSpeechBubbleState();
}

class _AliasGreetingSpeechBubbleState
    extends State<_AliasGreetingSpeechBubble> {
  String _displayedText = '';
  bool _isTyping = false;
  int _generation = 0;
  String _lastTrimmedAlias = '';
  Timer? _debounceTimer;

  String _headlineFor(String trimmed) =>
      trimmed.isEmpty ? 'Hello there! 👋' : 'Hello $trimmed! 👋';

  @override
  void initState() {
    super.initState();
    _lastTrimmedAlias = widget.aliasController.text.trim();
    widget.aliasController.addListener(_onAliasTextChanged);
    widget.greetingIndexListenable.addListener(_onDiceShuffled);

    if (widget.settledStepListenable.value == OnboardingStep.alias) {
      _debounceTimer = Timer(const Duration(milliseconds: 360), () {
        if (mounted) _startTyping(_headlineFor(_lastTrimmedAlias));
      });
    } else {
      _displayedText = _headlineFor(_lastTrimmedAlias);
    }
  }

  void _onAliasTextChanged() {
    final trimmed = widget.aliasController.text.trim();
    if (trimmed == _lastTrimmedAlias) return;
    _lastTrimmedAlias = trimmed;

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      _startTyping(_headlineFor(_lastTrimmedAlias));
    });
  }

  void _onDiceShuffled() {
    _lastTrimmedAlias = widget.aliasController.text.trim();
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 80), () {
      if (!mounted) return;
      _startTyping(_headlineFor(_lastTrimmedAlias));
    });
  }

  Future<void> _startTyping(String fullText) async {
    final currentGen = ++_generation;

    if (mounted) {
      setState(() {
        _displayedText = '';
        _isTyping = true;
      });
    }

    for (var i = 1; i <= fullText.length; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 24));
      if (!mounted || currentGen != _generation) return;
      setState(() => _displayedText = fullText.substring(0, i));
    }

    if (mounted && currentGen == _generation) {
      setState(() => _isTyping = false);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    widget.aliasController.removeListener(_onAliasTextChanged);
    widget.greetingIndexListenable.removeListener(_onDiceShuffled);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _displayedText.isEmpty
                        ? (_isTyping ? '|' : ' ')
                        : (_isTyping ? '$_displayedText|' : _displayedText),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  ValueListenableBuilder<int>(
                    valueListenable: widget.greetingIndexListenable,
                    builder: (_, idx, _) {
                      final subtitle = _lastTrimmedAlias.isEmpty
                          ? 'Pick a fun alias — your real name stays secret.'
                          : _AliasSetupScreenState._aliasGreetings[idx %
                              _AliasSetupScreenState._aliasGreetings.length];
                      return Text(
                        subtitle,
                        style: TextStyle(
                          color: AppColors.textSecondary
                              .withValues(alpha: 0.88),
                          fontSize: 11.2,
                          height: 1.32,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          CustomPaint(
            size: const Size(10, 16),
            painter: _SpeechTailPainter(
              color: Colors.white.withValues(alpha: 0.95),
              pointsRight: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// Playful speech/comment bubble pointing LEFT toward the Birthday cat
class _CatAgeSpeechBubble extends StatefulWidget {
  const _CatAgeSpeechBubble({
    required this.ageListenable,
    required this.settledStepListenable,
  });

  final ValueListenable<int> ageListenable;
  final ValueListenable<OnboardingStep> settledStepListenable;

  @override
  State<_CatAgeSpeechBubble> createState() => _CatAgeSpeechBubbleState();
}

class _CatAgeSpeechBubbleState extends State<_CatAgeSpeechBubble> {
  String _displayedText = '';
  bool _isTyping = false;
  int _generation = 0;
  bool _hasGreeted = false;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    widget.ageListenable.addListener(_onAgeChanged);
    widget.settledStepListenable.addListener(_onSettledStepChanged);

    if (widget.settledStepListenable.value == OnboardingStep.demographics) {
      _hasGreeted = true;
      _debounceTimer = Timer(const Duration(milliseconds: 350), () {
        if (mounted) _startTyping(widget.ageListenable.value);
      });
    } else {
      _displayedText = "Oh, you're ${widget.ageListenable.value} years old! ✨";
    }
  }

  void _onSettledStepChanged() {
    if (widget.settledStepListenable.value == OnboardingStep.demographics &&
        !_hasGreeted) {
      _hasGreeted = true;
      _debounceTimer?.cancel();
      _startTyping(widget.ageListenable.value);
    }
  }

  void _onAgeChanged() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      _startTyping(widget.ageListenable.value);
    });
  }

  Future<void> _startTyping(int age) async {
    final currentGen = ++_generation;
    final fullText = "Oh, you're $age years old! ✨";

    if (mounted) {
      setState(() {
        _displayedText = '';
        _isTyping = true;
      });
    }

    for (var i = 1; i <= fullText.length; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 24));
      if (!mounted || currentGen != _generation) return;
      setState(() => _displayedText = fullText.substring(0, i));
    }

    if (mounted && currentGen == _generation) {
      setState(() => _isTyping = false);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    widget.ageListenable.removeListener(_onAgeChanged);
    widget.settledStepListenable.removeListener(_onSettledStepChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CustomPaint(
            size: const Size(10, 16),
            painter: _SpeechTailPainter(
              color: Colors.white.withValues(alpha: 0.95),
              pointsRight: false,
            ),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _displayedText.isEmpty
                        ? (_isTyping ? '|' : ' ')
                        : (_isTyping ? '$_displayedText|' : _displayedText),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Your age stays private.',
                    style: TextStyle(
                      color: AppColors.textSecondary.withValues(alpha: 0.85),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeechTailPainter extends CustomPainter {
  const _SpeechTailPainter({
    required this.color,
    this.pointsRight = false,
  });

  final Color color;
  final bool pointsRight;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path();
    if (pointsRight) {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width, size.height * 0.5)
        ..lineTo(0, size.height)
        ..close();
    } else {
      path
        ..moveTo(size.width, 0)
        ..lineTo(0, size.height * 0.5)
        ..lineTo(size.width, size.height)
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SpeechTailPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.pointsRight != pointsRight;
}

/// Apple-style 3D wheel column wrapped in its own RepaintBoundary
class _BirthdayWheelColumn extends StatelessWidget {
  const _BirthdayWheelColumn({
    required this.controller,
    required this.selectedIndexListenable,
    required this.itemCount,
    required this.labelBuilder,
    required this.onChanged,
  });

  final FixedExtentScrollController controller;
  final ValueListenable<int> selectedIndexListenable;
  final int itemCount;
  final String Function(int index) labelBuilder;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ListWheelScrollView.useDelegate(
        controller: controller,
        physics: const FixedExtentScrollPhysics(),
        itemExtent: 42,
        diameterRatio: 1.45,
        perspective: 0.0035,
        squeeze: 1.05,
        useMagnifier: false,
        overAndUnderCenterOpacity: 1.0,
        renderChildrenOutsideViewport: false,
        onSelectedItemChanged: onChanged,
        childDelegate: ListWheelChildBuilderDelegate(
          childCount: itemCount,
          builder: (_, index) {
            final label = labelBuilder(index);
            return ValueListenableBuilder<int>(
              valueListenable: selectedIndexListenable,
              builder: (_, selectedIdx, _) {
                final isSelected = index == selectedIdx;
                return Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.48),
                      fontSize: isSelected ? 22 : 18,
                      fontWeight:
                          isSelected ? FontWeight.w800 : FontWeight.w600,
                      letterSpacing: -0.3,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Compact tactile gender pill inside the card
class _GenderChoiceChip extends StatelessWidget {
  const _GenderChoiceChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: 0.96)
              : Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? Colors.white
                : Colors.white.withValues(alpha: 0.26),
            width: 1.1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? AppColors.primary : Colors.white,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? AppColors.textPrimary : Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Smoothly waving orange liquid backdrop — frozen & GPU-cached during swipes
class _OnboardingLiquidWaveBackground extends StatefulWidget {
  const _OnboardingLiquidWaveBackground({required this.waveAnimation});

  final Animation<double> waveAnimation;

  @override
  State<_OnboardingLiquidWaveBackground> createState() =>
      _OnboardingLiquidWaveBackgroundState();
}

class _OnboardingLiquidWaveBackgroundState
    extends State<_OnboardingLiquidWaveBackground> {
  late _OnboardingLiquidWavePainter _painter;

  @override
  void initState() {
    super.initState();
    _painter = _OnboardingLiquidWavePainter(waveAnimation: widget.waveAnimation);
  }

  @override
  void didUpdateWidget(covariant _OnboardingLiquidWaveBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.waveAnimation != widget.waveAnimation) {
      _painter =
          _OnboardingLiquidWavePainter(waveAnimation: widget.waveAnimation);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        isComplex: true,
        willChange: true,
        painter: _painter,
      ),
    );
  }
}

class _OnboardingLiquidWavePainter extends CustomPainter {
  _OnboardingLiquidWavePainter({required this.waveAnimation})
      : super(repaint: waveAnimation);

  final Animation<double> waveAnimation;

  Size? _cachedSize;
  Paint? _cachedFillPaint;

  final Path _backCrestPath = Path();
  final Path _mainWavePath = Path();
  final Path _rimLinePath = Path();
  final Path _ribbonMid = Path();
  final Path _ribbonLow = Path();

  final Paint _backCrestPaint = Paint()
    ..color = AppColors.primary.withValues(alpha: 0.22)
    ..style = PaintingStyle.fill;

  final Paint _rimPaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.30)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;

  final Paint _ribbonWhitePaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.24)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2;

  final Paint _ribbonGoldPaint = Paint()
    ..color = const Color(0xFFFFD488).withValues(alpha: 0.30)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6;

  final Paint _orbGoldPaint = Paint()
    ..color = const Color(0xFFFFD180).withValues(alpha: 0.28)
    ..style = PaintingStyle.fill;

  final Paint _orbWhitePaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.16)
    ..style = PaintingStyle.fill;

  Paint _getFillPaint(Size size) {
    if (_cachedSize != size || _cachedFillPaint == null) {
      _cachedSize = size;
      _cachedFillPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary,
            Color(0xFFFF6A00),
            Color(0xFFE85200),
          ],
          stops: [0.0, 0.65, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
        ..style = PaintingStyle.fill;
    }
    return _cachedFillPaint!;
  }

  double _waveY(double xNorm, double phase, {bool secondary = false}) {
    if (secondary) {
      return 26.0 +
          math.sin(xNorm * 2.0 * math.pi - phase + 1.1) * 10.0 +
          math.cos(xNorm * 4.0 * math.pi + phase) * 3.5;
    }
    return 35.0 +
        math.sin(xNorm * 2.0 * math.pi + phase) * 12.0 +
        math.sin(xNorm * 4.0 * math.pi - phase) * 4.0;
  }

  void _buildSmoothWavePath(
    Path path,
    double w,
    double h,
    double phase, {
    required bool secondary,
    bool closeToBottom = true,
    double yOffset = 0.0,
  }) {
    const steps = 16;
    path.reset();

    double prevX = -8.0;
    double prevY = _waveY(0.0, phase, secondary: secondary) + yOffset;
    path.moveTo(prevX, prevY);

    for (var i = 1; i <= steps; i++) {
      final t = i / steps;
      final x = t * (w + 16.0) - 8.0;
      final y = _waveY(t, phase, secondary: secondary) + yOffset;
      final midX = (prevX + x) * 0.5;
      final midY = (prevY + y) * 0.5;
      path.quadraticBezierTo(prevX, prevY, midX, midY);
      prevX = x;
      prevY = y;
    }

    path.lineTo(w + 8.0, prevY);
    if (closeToBottom) {
      path
        ..lineTo(w + 8.0, h)
        ..lineTo(-8.0, h)
        ..close();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final phase = waveAnimation.value * 2 * math.pi;
    final sinP = math.sin(phase);
    final cosP = math.cos(phase);

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    _buildSmoothWavePath(_backCrestPath, w, h, phase, secondary: true);
    canvas.drawPath(_backCrestPath, _backCrestPaint);

    _buildSmoothWavePath(_mainWavePath, w, h, phase, secondary: false);
    canvas.drawPath(_mainWavePath, _getFillPaint(size));

    _buildSmoothWavePath(
      _rimLinePath,
      w,
      h,
      phase,
      secondary: false,
      closeToBottom: false,
      yOffset: 24.0,
    );
    canvas.drawPath(_rimLinePath, _rimPaint);

    final midRibbonY = h * 0.45;
    _ribbonMid
      ..reset()
      ..moveTo(-20, midRibbonY + sinP * 12)
      ..cubicTo(
        w * 0.32,
        midRibbonY - h * 0.08 - cosP * 14,
        w * 0.68,
        midRibbonY + h * 0.08 + sinP * 14,
        w + 20,
        midRibbonY - h * 0.01 - cosP * 10,
      );
    canvas.drawPath(_ribbonMid, _ribbonGoldPaint);

    _ribbonLow
      ..reset()
      ..moveTo(-20, h * 0.90 + sinP * 8)
      ..quadraticBezierTo(
        w * 0.46,
        h * 0.83 - cosP * 10,
        w + 20,
        h * 0.91 - sinP * 7,
      );
    canvas.drawPath(_ribbonLow, _ribbonWhitePaint);

    canvas.drawCircle(
      Offset(w * 0.26 + sinP * 30, h * 0.42 + cosP * 14),
      44 + sinP * 4,
      _orbGoldPaint,
    );
    canvas.drawCircle(
      Offset(w * 0.78 - cosP * 28, h * 0.52 + sinP * 16),
      50 + cosP * 4,
      _orbWhitePaint,
    );
    canvas.drawCircle(
      Offset(w * 0.18 + cosP * 18, h * 0.72 - sinP * 12),
      28 + sinP * 3,
      _orbWhitePaint,
    );
    canvas.drawCircle(
      Offset(w * 0.52 + sinP * 36, h * 0.90 + cosP * 8),
      42 + cosP * 4,
      _orbGoldPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OnboardingLiquidWavePainter oldDelegate) =>
      false;
}

/// Transform-only 3-segment step bar (zero relayout per swipe frame!)
class _AnimatedStepProgressBar extends StatelessWidget {
  const _AnimatedStepProgressBar({required this.step3Progress});

  final Animation<double> step3Progress;

  @override
  Widget build(BuildContext context) {
    final activeBar = SizedBox(
      width: double.infinity,
      height: 5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.95),
        ),
      ),
    );

    return RepaintBoundary(
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 5,
              margin: const EdgeInsets.only(right: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 5,
              margin: const EdgeInsets.only(right: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: Stack(
                children: [
                  Container(
                    height: 5,
                    color: Colors.white.withValues(alpha: 0.30),
                  ),
                  AnimatedBuilder(
                    animation: step3Progress,
                    child: activeBar,
                    builder: (_, child) => Transform.scale(
                      scaleX: step3Progress.value,
                      alignment: Alignment.centerLeft,
                      child: child,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating cat cached in its own RepaintBoundary
class _FloatingCatMascot extends StatelessWidget {
  const _FloatingCatMascot({
    required this.mascotAnimation,
    required this.imageProvider,
    required this.size,
    required this.fallbackIcon,
  });

  final Animation<double> mascotAnimation;
  final ImageProvider imageProvider;
  final double size;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final halo = Container(
      width: size * 0.88,
      height: size * 0.68,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(120),
      ),
    );

    final mascot = SizedBox(
      width: size,
      height: size,
      child: Image(
        image: imageProvider,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => Icon(
          fallbackIcon,
          size: 72,
          color: Colors.white,
        ),
      ),
    );

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: mascotAnimation,
        builder: (_, _) {
          final t = mascotAnimation.value * 2 * math.pi;
          final sinT = math.sin(t);
          final cosT = math.cos(t);

          return Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: 1.0 + sinT * 0.06,
                child: halo,
              ),
              Transform.translate(
                offset: Offset(cosT * 2.5, sinT * 5.5),
                child: Transform.rotate(
                  angle: cosT * 0.035,
                  child: mascot,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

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

class _FallbackLogoMark extends StatelessWidget {
  const _FallbackLogoMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.primary, width: 2),
      ),
      child: const Icon(
        Icons.healing_rounded,
        color: AppColors.primary,
        size: 17,
      ),
    );
  }
}
