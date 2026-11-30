import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/feed_search_bridge.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/screens/profile_screen.dart';
import '../../../home/presentation/screens/home_screen.dart';
import '../../../inbox/presentation/screens/inbox_screen.dart';
import '../../../scan/presentation/screens/scan_screen.dart';

/// Immutable physics frame for grounded tilt/lean transforms without ever
/// changing the widget tree shape around GlassTabBar.bottom.
class _DockTiltFrame {
  const _DockTiltFrame({
    required this.offset,
    required this.anchorX,
    required this.tiltRad,
    required this.skewX,
  });

  static const _DockTiltFrame rest = _DockTiltFrame(
    offset: Offset.zero,
    anchorX: 0.0,
    tiltRad: 0.0,
    skewX: 0.0,
  );

  final Offset offset;
  final double anchorX;
  final double tiltRad;
  final double skewX;
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({
    super.key,
    this.initialIndex = 0,
  });

  final int initialIndex;

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with TickerProviderStateMixin {
  // Exact water-bubble Liquid Glass theme from AuthWelcomeScreen (outer dock & mini button)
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

  // Matching crystal-clear water-bubble lens for the lifted/gliding selector pill
  static final LiquidGlassSettings _waterBubbleSelectorGlass =
      _waterBubbleGlass.copyWith(
    glassColor: const Color(0x26FFFFFF),
    blur: 0.8,
    frost: 1.4,
    frostOpacity: 0.06,
    saturation: 1.35,
    thickness: 32.0,
    specularSharpness: GlassSpecularSharpness.sharp,
  );

  // Visible frosted liquid tint for the settled/selected pill (never disappears on drop)
  static final Color _settledIndicatorColor =
      AppColors.primary.withValues(alpha: 0.14);

  static const LiquidRoundedSuperellipse _miniButtonShape =
      LiquidRoundedSuperellipse(borderRadius: 28);

  // Tight, grounded container limits (barely moves, NEVER scales bigger)
  static const double _dockHorizontalInsetPx = 20.0;
  static const double _dragEngageSlopPx = 6.0;
  static const double _verticalDeadzonePx = 8.0;
  static const double _strainStartPx = 5.0;
  static const double _strainMaxPx = 124.0;
  static const double _maxLiftUpPx = 3.5;
  static const double _maxDipDownPx = 10.0;
  static const double _maxSidePullPx = 4.5;
  static const double _maxTiltRad = 0.042;
  static const double _maxSkewX = 0.045;

  // Forceful drag-down-to-collapse thresholds (safe against accidental tap jitter)
  static const double _collapseStartDyPx = 16.0;
  static const double _collapsePullDistancePx = 48.0;
  static const double _collapseFlickVelocityPxPerSec = 440.0;
  static const double _collapseFlickMinDyPx = 22.0;
  static const double _handoffProgress = 0.48;
  static const double _miniButtonSize = 56.0;
  static const double _miniButtonEdgeMargin = 18.0;

  // Slider momentum & haptic pacing (keeps Pixel haptic motor crisp on fast flicks)
  static const Duration _sliderTickCooldown = Duration(milliseconds: 24);
  static const double _flickVelocityThresholdTabsPerSec = 3.2;

  // Snappy elastic spring-back for grounded dock tilt
  static const SpringDescription _returnSpring = SpringDescription(
    mass: 1.0,
    stiffness: 460.0,
    damping: 18.0,
  );

  // Liquid coasting spring mirroring GlassTabBar.bottom's indicator fling physics
  static const SpringDescription _sliderCoastSpring = SpringDescription(
    mass: 1.0,
    stiffness: 275.0,
    damping: 23.5,
  );

  // Smooth, flicker-free springs for dock <-> corner mini-button morph
  static const SpringDescription _collapseSpring = SpringDescription(
    mass: 1.0,
    stiffness: 350.0,
    damping: 28.0,
  );

  static const SpringDescription _expandSpring = SpringDescription(
    mass: 1.0,
    stiffness: 320.0,
    damping: 25.0,
  );

  static const Tolerance _pxTolerance = Tolerance(
    distance: 0.08,
    velocity: 0.3,
  );

  static const Tolerance _sliderTolerance = Tolerance(
    distance: 0.004,
    velocity: 0.02,
  );

  static const Tolerance _collapseTolerance = Tolerance(
    distance: 0.002,
    velocity: 0.01,
  );

  static const List<GlassTab> _tabs = [
    GlassTab(
      icon: Icon(Icons.home_outlined),
      activeIcon: Icon(Icons.home_rounded),
      label: 'Home',
    ),
    GlassTab(
      icon: Icon(Icons.center_focus_weak_rounded),
      activeIcon: Icon(Icons.center_focus_strong_rounded),
      label: 'Scanner',
    ),
    GlassTab(
      icon: Icon(Icons.chat_bubble_outline_rounded),
      activeIcon: Icon(Icons.chat_bubble_rounded),
      label: 'Inbox',
    ),
    GlassTab(
      icon: Icon(Icons.person_outline_rounded),
      activeIcon: Icon(Icons.person_rounded),
      label: 'Profile',
    ),
  ];

  static const List<IconData> _activeTabIcons = [
    Icons.home_rounded,
    Icons.center_focus_strong_rounded,
    Icons.chat_bubble_rounded,
    Icons.person_rounded,
  ];

  // Stationary outer key locks exact rest bounds; inner key locks GlassTabBar state
  final GlobalKey _dockSlotKey = GlobalKey();
  final GlobalKey _tabBarKey = GlobalKey();
  final ValueNotifier<_DockTiltFrame> _tiltFrame =
      ValueNotifier<_DockTiltFrame>(_DockTiltFrame.rest);

  late final Ticker _ticker;
  // Continuous morph axis: 0.0 = full GlassTabBar, 1.0 = collapsed mini corner button
  late final AnimationController _collapseController;

  // Grounded dock tilt springs
  SpringSimulation? _springX;
  SpringSimulation? _springY;
  SpringSimulation? _springTilt;
  SpringSimulation? _springSkew;
  double _springStartSec = 0.0;

  // Shadow slider physics (drives tickles & end-wall bounce during drag AND free coast!)
  double _sliderPos = 0.0;
  double _sliderTargetPos = 0.0;
  double _sliderVel = 0.0;
  int _lastSliderTab = 0;
  SpringSimulation? _sliderSpring;
  double _sliderSpringStartSec = 0.0;
  bool _wallHitArmedLeft = false;
  bool _wallHitArmedRight = false;
  double _armedWallImpactSpeed = 0.0;

  late int _currentIndex;
  bool _isCollapsed = false;
  bool _collapsedToLeft = true; // Home (0) & Scanner (1) -> left; Inbox (2) & Profile (3) -> right

  // Live pointer & haptic state (zero setState during drags)
  int? _activePointerId;
  Rect? _dockRestRect;
  VelocityTracker? _velocityTracker;
  Offset _pointerDownGlobal = Offset.zero;
  double _pullAnchorU = 0.5;
  Offset _currentOffset = Offset.zero;
  double _currentAnchorX = 0.0;
  double _currentTiltRad = 0.0;
  double _currentSkewX = 0.0;

  double _rawStrainPx = 0.0;
  double _pullForce = 0.0;
  double _peakForce = 0.0;

  bool _didDragHorizontally = false;
  bool _isDraggingDownToCollapse = false;
  bool _collapseArmed = false;
  int? _selectedTabDuringPointer;
  bool _wasPulledOut = false;
  bool _pendingFirstTensionPulse = false;

  Duration _lastTickElapsed = Duration.zero;
  Duration _lastTensionHapticElapsed = Duration.zero;
  Duration? _lastSliderTickElapsed;

  late final List<Widget> _pages = const [
    HomeScreen(),
    ScanScreen(),
    InboxScreen(),
    ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, _tabs.length - 1);
    _collapsedToLeft = _currentIndex <= 1;
    _sliderPos = _currentIndex.toDouble();
    _sliderTargetPos = _sliderPos;
    _lastSliderTab = _currentIndex;

    _ticker = createTicker(_onTick);
    _collapseController = AnimationController.unbounded(
      vsync: this,
      value: 0.0,
    );

    FeedSearchBridge.instance.requestedTabIndex
        .addListener(_handleBridgeTabRequest);
  }

  @override
  void dispose() {
    FeedSearchBridge.instance.requestedTabIndex
        .removeListener(_handleBridgeTabRequest);
    _ticker.dispose();
    _collapseController.dispose();
    _tiltFrame.dispose();
    super.dispose();
  }

  void _handleBridgeTabRequest() {
    final target = FeedSearchBridge.instance.requestedTabIndex.value;
    if (target == null || !mounted) return;
    if (_isCollapsed) _expandFromCorner();
    _onTabSelected(target);
  }

  RenderBox? get _dockSlotBox {
    final renderObject = _dockSlotKey.currentContext?.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      return renderObject;
    }
    return null;
  }

  double _currentTickerSec() {
    return _ticker.isActive
        ? _lastTickElapsed.inMicroseconds / Duration.microsecondsPerSecond
        : 0.0;
  }

  void _ensureTickerRunning() {
    if (!_ticker.isActive) {
      _lastTickElapsed = Duration.zero;
      _lastTensionHapticElapsed = Duration.zero;
      _lastSliderTickElapsed = null;
      _ticker.start();
    }
  }

  void _emitFrame() {
    _tiltFrame.value = _DockTiltFrame(
      offset: _currentOffset,
      anchorX: _currentAnchorX,
      tiltRad: _currentTiltRad,
      skewX: _currentSkewX,
    );
  }

  double _globalXToSliderPos(double globalX, Rect restRect) {
    final innerLeft = restRect.left + _dockHorizontalInsetPx;
    final innerWidth = (restRect.width - (_dockHorizontalInsetPx * 2))
        .clamp(1.0, restRect.width);
    final tabWidth = innerWidth / _tabs.length;
    final pos = ((globalX - innerLeft) / tabWidth) - 0.5;
    return pos.clamp(0.0, (_tabs.length - 1).toDouble());
  }

  double _rubberBand(double delta, double maxTravel, double stiffness) {
    if (delta == 0.0) return 0.0;
    final absD = delta.abs();
    final damped = (absD * maxTravel) / (absD + stiffness);
    return delta.isNegative ? -damped : damped;
  }

  void _fireForceScaledTensionHaptic(double force) {
    if (force >= 0.84) {
      HapticFeedback.heavyImpact();
    } else if (force >= 0.54) {
      HapticFeedback.mediumImpact();
    } else if (force >= 0.24) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  // ---- Collapse / Expand Transitions ----

  void _collapseToCorner({
    required int tabIndex,
    double initialVelocity = 1.6,
  }) {
    final toLeft = tabIndex <= 1; // Home (0), Scanner (1) -> left | Inbox (2), Profile (3) -> right

    HapticFeedback.mediumImpact();

    setState(() {
      _isCollapsed = true;
      _collapsedToLeft = toLeft;
    });

    _collapseController.animateWith(
      SpringSimulation(
        _collapseSpring,
        _collapseController.value,
        1.0,
        initialVelocity.clamp(0.0, 6.0),
        tolerance: _collapseTolerance,
      ),
    );
  }

  void _expandFromCorner() {
    if (!_isCollapsed) return;

    HapticFeedback.mediumImpact();

    setState(() => _isCollapsed = false);

    _collapseController.animateWith(
      SpringSimulation(
        _expandSpring,
        _collapseController.value,
        0.0,
        -1.2,
        tolerance: _collapseTolerance,
      ),
    );
  }

  void _cancelCollapsePreview() {
    if (_collapseController.value <= 0.001 && !_collapseController.isAnimating) {
      return;
    }
    _collapseController.animateWith(
      SpringSimulation(
        _expandSpring,
        _collapseController.value,
        0.0,
        0.0,
        tolerance: _collapseTolerance,
      ),
    );
  }

  void _launchSliderCoast({
    required double targetTab,
    required double initialVelTabsPerSec,
  }) {
    final maxTab = (_tabs.length - 1).toDouble();
    final clampedTarget = targetTab.clamp(0.0, maxTab);
    final clampedVel = initialVelTabsPerSec.clamp(-24.0, 24.0);

    _sliderTargetPos = clampedTarget;
    _sliderSpringStartSec = _currentTickerSec();
    _sliderSpring = SpringSimulation(
      _sliderCoastSpring,
      _sliderPos,
      clampedTarget,
      clampedVel,
      tolerance: _sliderTolerance,
    );

    // Arm an end-wall impact ONLY on genuine fast flicks toward either end
    _wallHitArmedLeft = clampedTarget == 0.0 &&
        clampedVel <= -_flickVelocityThresholdTabsPerSec;
    _wallHitArmedRight = clampedTarget == maxTab &&
        clampedVel >= _flickVelocityThresholdTabsPerSec;
    _armedWallImpactSpeed = clampedVel.abs();

    _ensureTickerRunning();
  }

  /// Advances slider-crossing haptics one tab at a time with motor cooldown
  /// so fast flicks tick crisply across every single tab slot they fly past.
  void _processSliderHaptics(Duration elapsed) {
    final maxTab = _tabs.length - 1;
    final currentTab = _sliderPos.round().clamp(0, maxTab);

    if (currentTab != _lastSliderTab) {
      final canTick = _lastSliderTickElapsed == null ||
          (elapsed - _lastSliderTickElapsed!) >= _sliderTickCooldown;
      if (canTick) {
        _lastSliderTab += currentTab > _lastSliderTab ? 1 : -1;
        _lastSliderTickElapsed = elapsed;
        HapticFeedback.selectionClick();
      }
    }

    // Distinct end-wall bump when a fast free-coasting flick hits the edge
    if (_wallHitArmedLeft && _sliderPos <= 0.02) {
      _wallHitArmedLeft = false;
      _lastSliderTickElapsed = elapsed;
      if (_armedWallImpactSpeed >= 10.5) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.lightImpact();
      }
    } else if (_wallHitArmedRight && _sliderPos >= (maxTab - 0.02)) {
      _wallHitArmedRight = false;
      _lastSliderTickElapsed = elapsed;
      if (_armedWallImpactSpeed >= 10.5) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.lightImpact();
      }
    }
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_isCollapsed || _activePointerId != null) return;

    final box = _dockSlotBox;
    if (box == null) return;

    final restRect = box.localToGlobal(Offset.zero) & box.size;
    if (!restRect.contains(event.position)) return;

    // Cancel rebound & coast springs so thumb grabs live control cleanly
    _springX = null;
    _springY = null;
    _springTilt = null;
    _springSkew = null;
    _sliderSpring = null;
    _wallHitArmedLeft = false;
    _wallHitArmedRight = false;

    _activePointerId = event.pointer;
    _dockRestRect = restRect;
    _pointerDownGlobal = event.position;
    _pullAnchorU = ((event.position.dx - restRect.left) / restRect.width)
        .clamp(0.08, 0.92);

    // Pre-align target corner without unnecessary rebuilds
    _collapsedToLeft = _currentIndex <= 1;

    _velocityTracker = VelocityTracker.withKind(PointerDeviceKind.touch)
      ..addPosition(event.timeStamp, event.position);

    // Sync shadow slider to current resting tab on touch down
    _sliderPos = _currentIndex.toDouble();
    _sliderTargetPos = _sliderPos;
    _sliderVel = 0.0;
    _lastSliderTab = _currentIndex;

    _didDragHorizontally = false;
    _isDraggingDownToCollapse = false;
    _collapseArmed = false;
    _selectedTabDuringPointer = null;
    _rawStrainPx = 0.0;
    _pullForce = 0.0;
    _peakForce = 0.0;
    _wasPulledOut = false;
    _pendingFirstTensionPulse = false;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointerId) return;
    final rest = _dockRestRect;
    if (rest == null) return;

    _velocityTracker?.addPosition(event.timeStamp, event.position);

    final localX = event.position.dx - rest.left;
    final minX = _dockHorizontalInsetPx;
    final maxX = (rest.width - _dockHorizontalInsetPx).clamp(minX, rest.width);

    final rawDx = event.position.dx - _pointerDownGlobal.dx;
    final rawDy = event.position.dy - _pointerDownGlobal.dy;

    // 1. Deliberate downward pull vs normal horizontal tab slide
    final downDominant =
        rawDy >= _collapseStartDyPx && rawDy > (rawDx.abs() * 1.2);

    if (!_didDragHorizontally &&
        !downDominant &&
        rawDx.abs() >= _dragEngageSlopPx) {
      _didDragHorizontally = true;
    }

    // 2. Measure out-of-container pull vector (up, down, past left/right walls)
    double rawOverflowX = 0.0;
    if (localX < minX) {
      rawOverflowX = localX - minX;
    } else if (localX > maxX) {
      rawOverflowX = localX - maxX;
    }

    double rawOverflowY = 0.0;
    if (rawDy < -_verticalDeadzonePx) {
      rawOverflowY = rawDy + _verticalDeadzonePx;
    } else if (rawDy > _verticalDeadzonePx) {
      rawOverflowY = rawDy - _verticalDeadzonePx;
    }

    final prevStrain = _rawStrainPx;
    final strain = math.sqrt(
      (rawOverflowX * rawOverflowX) + (rawOverflowY * rawOverflowY),
    );
    _rawStrainPx = strain;

    // 3. Live downward tuck preview (pure geometry, ZERO Opacity!) + latch haptic
    if (downDominant) {
      _isDraggingDownToCollapse = true;
      final activeTab = _selectedTabDuringPointer ?? _currentIndex;
      _collapsedToLeft = activeTab <= 1;

      final progress = ((rawDy - _collapseStartDyPx) /
              (_collapsePullDistancePx - _collapseStartDyPx))
          .clamp(0.0, 1.0);
      _collapseController.stop();
      _collapseController.value = progress * 0.22;

      final nowArmed = rawDy >= _collapsePullDistancePx;
      if (nowArmed && !_collapseArmed) {
        _collapseArmed = true;
        HapticFeedback.heavyImpact();
      } else if (!nowArmed && _collapseArmed) {
        _collapseArmed = false;
        HapticFeedback.selectionClick();
      }
    } else if (_isDraggingDownToCollapse) {
      _isDraggingDownToCollapse = false;
      if (_collapseArmed) {
        _collapseArmed = false;
        HapticFeedback.selectionClick();
      }
      _cancelCollapsePreview();
    }

    // Feed live target to the shadow slider while sliding along the rail
    if (_didDragHorizontally && !_isDraggingDownToCollapse && strain < 34.0) {
      _sliderTargetPos = _globalXToSliderPos(event.position.dx, rest);
      _ensureTickerRunning();
    }

    final targetU = (localX / rest.width).clamp(0.08, 0.92);
    _pullAnchorU = lerpDouble(_pullAnchorU, targetU, 0.35)!;

    // 4. Grounded lever tilt + tiny shift (NEVER scales the container bigger!)
    final dampedX = _rubberBand(rawOverflowX, _maxSidePullPx, 78.0);
    final dampedY = rawOverflowY < 0.0
        ? _rubberBand(rawOverflowY, _maxLiftUpPx, 90.0)
        : _rubberBand(rawOverflowY, _maxDipDownPx, 58.0);
    _currentOffset = Offset(dampedX, dampedY);

    final centeredU = (_pullAnchorU - 0.5) * 2.0;
    final sideBias = (-dampedX / _maxSidePullPx) * 0.55;
    final verticalPinBias = -centeredU * (dampedY.abs() / _maxLiftUpPx);
    _currentAnchorX = (sideBias + verticalPinBias).clamp(-0.90, 0.90);

    final verticalNorm = dampedY < 0.0
        ? (-dampedY / _maxLiftUpPx)
        : -(dampedY / _maxDipDownPx) * 0.45;
    _currentTiltRad = (-centeredU * verticalNorm * _maxTiltRad)
        .clamp(-_maxTiltRad, _maxTiltRad);

    _currentSkewX = (-(dampedX / _maxSidePullPx) * _maxSkewX)
        .clamp(-_maxSkewX, _maxSkewX);

    // 5. Force-accelerated tension haptics for UP / SIDE pulls (downward uses clean latch)
    if (!_isDraggingDownToCollapse && strain > _strainStartPx) {
      final force =
          ((strain - _strainStartPx) / (_strainMaxPx - _strainStartPx))
              .clamp(0.0, 1.0);
      _pullForce = force;
      if (force > _peakForce) _peakForce = force;

      if (prevStrain <= _strainStartPx) {
        _wasPulledOut = true;
        _pendingFirstTensionPulse = true;
      }
      _ensureTickerRunning();
    } else {
      _pullForce = 0.0;
      if (!_isDraggingDownToCollapse &&
          _wasPulledOut &&
          prevStrain > _strainStartPx) {
        _wasPulledOut = false;
        HapticFeedback.selectionClick();
      }
    }

    _emitFrame();
  }

  void _handlePointerEnd(int pointerId, Offset endGlobalPos) {
    if (pointerId != _activePointerId) return;

    final rest = _dockRestRect;
    final velocity = _velocityTracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
    final vxPxPerSec = velocity.dx;
    final vyPxPerSec = velocity.dy;

    final rawDx = endGlobalPos.dx - _pointerDownGlobal.dx;
    final rawDy = endGlobalPos.dy - _pointerDownGlobal.dy;
    final downDominant = rawDy > 0.0 && rawDy > (rawDx.abs() * 1.15);

    final isForcefulDownCollapse = downDominant &&
        (_collapseArmed ||
            (vyPxPerSec >= _collapseFlickVelocityPxPerSec &&
                rawDy >= _collapseFlickMinDyPx));

    final didDrag = _didDragHorizontally;
    final selectedDuringPointer = _selectedTabDuringPointer;
    final activeTab = selectedDuringPointer ?? _currentIndex;

    final didPullOut = !_isDraggingDownToCollapse &&
        (_wasPulledOut ||
            _currentOffset.distance > 1.2 ||
            _currentTiltRad.abs() > 0.004);
    final snapForce = _peakForce;

    _activePointerId = null;
    _dockRestRect = null;
    _velocityTracker = null;
    _didDragHorizontally = false;
    _isDraggingDownToCollapse = false;
    _collapseArmed = false;
    _selectedTabDuringPointer = null;
    _rawStrainPx = 0.0;
    _pullForce = 0.0;
    _peakForce = 0.0;
    _wasPulledOut = false;
    _pendingFirstTensionPulse = false;

    // 1. Forceful downward drag -> morph dock cleanly into left/right corner button!
    if (isForcefulDownCollapse) {
      _startSpringBack();
      final boostVel = (vyPxPerSec / 320.0).clamp(1.2, 5.5);
      _collapseToCorner(tabIndex: activeTab, initialVelocity: boostVel);
      return;
    }

    // Released downward preview early -> snap back open smoothly
    _cancelCollapsePreview();

    // 2. Out-of-bounds snap-back thump (UP / SIDE pulls)
    if (didPullOut) {
      if (snapForce >= 0.68) {
        HapticFeedback.heavyImpact();
      } else if (snapForce >= 0.28) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.lightImpact();
      }
    }

    // 3. Launch free-coasting slider momentum haptics on drag/flick or tap glide
    final maxTab = _tabs.length - 1;
    if (didDrag && rest != null) {
      final innerWidth = (rest.width - (_dockHorizontalInsetPx * 2))
          .clamp(1.0, rest.width);
      final tabWidth = innerWidth / _tabs.length;
      final velTabs = vxPxPerSec / tabWidth;

      final projectedTab = selectedDuringPointer ??
          (_sliderPos + (velTabs * 0.16)).round().clamp(0, maxTab);

      _launchSliderCoast(
        targetTab: projectedTab.toDouble(),
        initialVelTabsPerSec: velTabs,
      );
    } else if (selectedDuringPointer != null) {
      if (selectedDuringPointer == _lastSliderTab) {
        HapticFeedback.selectionClick();
      } else {
        _launchSliderCoast(
          targetTab: selectedDuringPointer.toDouble(),
          initialVelTabsPerSec: 0.0,
        );
      }
    }

    _startSpringBack();
  }

  void _startSpringBack() {
    if (_currentOffset == Offset.zero &&
        _currentTiltRad == 0.0 &&
        _currentSkewX == 0.0) {
      return;
    }

    _springStartSec = _currentTickerSec();

    _springX = SpringSimulation(
      _returnSpring,
      _currentOffset.dx,
      0.0,
      0.0,
      tolerance: _pxTolerance,
    );
    _springY = SpringSimulation(
      _returnSpring,
      _currentOffset.dy,
      0.0,
      0.0,
      tolerance: _pxTolerance,
    );
    _springTilt = SpringSimulation(
      _returnSpring,
      _currentTiltRad,
      0.0,
      0.0,
      tolerance: const Tolerance(distance: 0.0004, velocity: 0.004),
    );
    _springSkew = SpringSimulation(
      _returnSpring,
      _currentSkewX,
      0.0,
      0.0,
      tolerance: const Tolerance(distance: 0.0004, velocity: 0.004),
    );

    _ensureTickerRunning();
  }

  void _onTick(Duration elapsed) {
    final dtSec = _lastTickElapsed == Duration.zero
        ? (1.0 / 120.0)
        : ((elapsed - _lastTickElapsed).inMicroseconds /
                Duration.microsecondsPerSecond)
            .clamp(0.001, 0.05);
    _lastTickElapsed = elapsed;
    final nowSec = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    bool keepRunning = false;

    // 1. Shadow slider tracking (smooth chase while dragging, momentum spring when released)
    if (_activePointerId != null &&
        _didDragHorizontally &&
        !_isDraggingDownToCollapse) {
      final prevPos = _sliderPos;
      final follow = (1.0 - math.exp(-32.0 * dtSec)).clamp(0.0, 1.0);
      _sliderPos = lerpDouble(_sliderPos, _sliderTargetPos, follow)!;
      _sliderVel = (_sliderPos - prevPos) / dtSec;
      _processSliderHaptics(elapsed);
      keepRunning = true;
    } else if (_sliderSpring != null) {
      final st = (nowSec - _sliderSpringStartSec).clamp(0.0, 10.0);
      if (_sliderSpring!.isDone(st)) {
        _sliderPos = _sliderSpring!.x(st);
        _sliderVel = 0.0;
        _sliderSpring = null;
      } else {
        _sliderPos = _sliderSpring!.x(st);
        _sliderVel = _sliderSpring!.dx(st);
        keepRunning = true;
      }
      _processSliderHaptics(elapsed);
    }

    // Drain any final queued tab tick if cooldown held it back for 1 frame
    final maxTab = _tabs.length - 1;
    if (_lastSliderTab != _sliderPos.round().clamp(0, maxTab)) {
      _processSliderHaptics(elapsed);
      keepRunning = true;
    }

    // 2. Force-accelerated tension pulses while pulling UP / SIDE out of container
    if (_activePointerId != null &&
        !_isDraggingDownToCollapse &&
        _rawStrainPx > _strainStartPx &&
        _pullForce > 0.0) {
      keepRunning = true;
      final accel = math.pow(_pullForce, 1.15).toDouble();
      final intervalMs = lerpDouble(155.0, 30.0, accel)!.round();
      final interval = Duration(milliseconds: intervalMs);

      if (_pendingFirstTensionPulse ||
          (elapsed - _lastTensionHapticElapsed) >= interval) {
        _pendingFirstTensionPulse = false;
        _lastTensionHapticElapsed = elapsed;
        _fireForceScaledTensionHaptic(_pullForce);
      }
    }

    // 3. Elastic grounded tilt rebound springs after release
    final t = (nowSec - _springStartSec).clamp(0.0, 10.0);
    bool springsActive = false;

    double nextX = _currentOffset.dx;
    double nextY = _currentOffset.dy;

    if (_springX != null) {
      if (_springX!.isDone(t)) {
        nextX = 0.0;
        _springX = null;
      } else {
        nextX = _springX!.x(t);
        springsActive = true;
      }
    }

    if (_springY != null) {
      if (_springY!.isDone(t)) {
        nextY = 0.0;
        _springY = null;
      } else {
        nextY = _springY!.x(t);
        springsActive = true;
      }
    }

    _currentOffset = Offset(nextX, nextY);

    if (_springTilt != null) {
      if (_springTilt!.isDone(t)) {
        _currentTiltRad = 0.0;
        _springTilt = null;
      } else {
        _currentTiltRad = _springTilt!.x(t);
        springsActive = true;
      }
    }

    if (_springSkew != null) {
      if (_springSkew!.isDone(t)) {
        _currentSkewX = 0.0;
        _springSkew = null;
      } else {
        _currentSkewX = _springSkew!.x(t);
        springsActive = true;
      }
    }

    if (springsActive) {
      keepRunning = true;
      _emitFrame();
    } else if (_activePointerId == null &&
        _tiltFrame.value != _DockTiltFrame.rest) {
      _tiltFrame.value = _DockTiltFrame.rest;
    }

    if (!keepRunning) {
      _ticker.stop();
    }
  }

  void _onTabSelected(int index) {
    if (index < 0 || index >= _tabs.length) return;

    if (_activePointerId != null) {
      _selectedTabDuringPointer = index;
    } else if (!_isCollapsed) {
      if (index == _lastSliderTab && _sliderSpring == null) {
        HapticFeedback.selectionClick();
      } else if (_sliderTargetPos != index.toDouble()) {
        _launchSliderCoast(
          targetTab: index.toDouble(),
          initialVelTabsPerSec: _sliderVel,
        );
      }
    }

    if (index == _currentIndex) return;
    setState(() {
      _currentIndex = index;
      if (!_isCollapsed) {
        _collapsedToLeft = index <= 1;
      }
    });
  }

  /// Pure 2D area-preserving tilt + shear matrix (det = 1.0 -> zero scale-up,
  /// zero perspective, 100% Impeller GlassQuality.premium safe).
  Matrix4 _buildGroundedTiltMatrix({
    required double tiltRad,
    required double skewX,
  }) {
    if (tiltRad.abs() < 0.0001 && skewX.abs() < 0.0001) {
      return Matrix4.identity();
    }

    final ct = math.cos(tiltRad);
    final st = math.sin(tiltRad);

    final m00 = ct;
    final m10 = st;
    final m01 = (ct * skewX) - st;
    final m11 = (st * skewX) + ct;

    return Matrix4(
      m00, m10, 0.0, 0.0, // col 0
      m01, m11, 0.0, 0.0, // col 1
      0.0, 0.0, 1.0, 0.0, // col 2
      0.0, 0.0, 0.0, 1.0, // col 3
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final miniBottomPad = bottomInset > 0 ? bottomInset + 6.0 : 18.0;
    final slotHeight = miniBottomPad + _miniButtonSize + 14.0;

    // Built once per selection change (never rebuilt on every animation frame)
    final tiltWrappedTabBar = KeyedSubtree(
      key: _dockSlotKey,
      child: ValueListenableBuilder<_DockTiltFrame>(
        valueListenable: _tiltFrame,
        child: GlassTabBar.bottom(
          key: _tabBarKey,
          tabs: _tabs,
          selectedIndex: _currentIndex,
          onTabSelected: _onTabSelected,
          quality: GlassQuality.premium,
          settings: _waterBubbleGlass,
          indicatorSettings: _waterBubbleSelectorGlass,
          indicatorColor: _settledIndicatorColor,
          selectedIconColor: AppColors.primary,
          unselectedIconColor: AppColors.textPrimary.withValues(alpha: 0.72),
        ),
        builder: (_, frame, child) {
          final anchorY = frame.offset.dy <= 0.0 ? 0.65 : -0.55;
          final matrix = _buildGroundedTiltMatrix(
            tiltRad: frame.tiltRad,
            skewX: frame.skewX,
          );

          return Transform.translate(
            offset: frame.offset,
            child: Transform(
              alignment: Alignment(frame.anchorX, anchorY),
              transform: matrix,
              child: child,
            ),
          );
        },
      ),
    );

    final miniNavButton = GestureDetector(
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0.0) < -180.0) {
          _expandFromCorner();
        }
      },
      child: GlassButton.custom(
        onTap: _expandFromCorner,
        width: _miniButtonSize,
        height: _miniButtonSize,
        useOwnLayer: true,
        quality: GlassQuality.premium,
        settings: _waterBubbleGlass,
        shape: _miniButtonShape,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 14,
                height: 2.5,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 4),
              Icon(
                _activeTabIcons[_currentIndex],
                size: 22,
                color: AppColors.primary,
              ),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _handlePointerDown,
        onPointerMove: _handlePointerMove,
        onPointerUp: (e) => _handlePointerEnd(e.pointer, e.position),
        onPointerCancel: (e) => _handlePointerEnd(e.pointer, e.position),
        child: GlassScaffold(
          backgroundColor: AppColors.surface,
          edgeFade: false,
          body: IndexedStack(
            index: _currentIndex,
            children: _pages,
          ),
          bottomBar: AnimatedBuilder(
            animation: _collapseController,
            child: tiltWrappedTabBar,
            builder: (_, barChild) {
              final rawT = _collapseController.value;
              final t = rawT.clamp(0.0, 1.0);
              final showFullBar = t < _handoffProgress;
              final cornerAlignX = _collapsedToLeft ? -0.88 : 0.88;

              // Phase 1 (0.0 -> 0.48): Full bar compresses straight into corner footprint.
              // ZERO Opacity / saveLayer -> Impeller Liquid Glass stays 100% pure!
              final barPhase = (t / _handoffProgress).clamp(0.0, 1.0);
              final easedBar = Curves.easeInOutCubic.transform(barPhase);
              final barScaleX = lerpDouble(1.0, 0.21, easedBar)!;
              final barScaleY = lerpDouble(1.0, 0.86, easedBar)!;
              final barDropY = lerpDouble(0.0, 6.0, easedBar)!;

              // Phase 2 (0.48 -> 1.0): Zero-overlap handoff to corner mini glass button.
              final btnPhase =
                  ((t - _handoffProgress) / (1.0 - _handoffProgress))
                      .clamp(0.0, 1.0);
              final easedBtn = Curves.easeOutBack.transform(btnPhase);
              final btnScale = lerpDouble(0.84, 1.0, easedBtn)!.clamp(0.80, 1.05);
              final btnSlideY = lerpDouble(-4.0, 0.0, btnPhase)!;

              return Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: [
                  // Constant non-interactive slot keeps Stack height stable when full bar is offstage
                  IgnorePointer(
                    child: SizedBox(
                      width: double.infinity,
                      height: slotHeight,
                    ),
                  ),

                  // 1. Full Liquid Glass Tab Bar (NO Opacity ancestor -> zero flicker, never vanishes!)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Offstage(
                      offstage: !showFullBar,
                      child: IgnorePointer(
                        ignoring: _isCollapsed,
                        child: Transform.translate(
                          offset: Offset(0, barDropY),
                          child: Transform(
                            alignment: Alignment(cornerAlignX, 0.45),
                            transform: Matrix4.diagonal3Values(
                              barScaleX,
                              barScaleY,
                              1.0,
                            ),
                            child: barChild,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 2. Corner Mini Liquid Glass Button (NO Opacity ancestor, zero overlap!)
                  Positioned(
                    left: _collapsedToLeft ? _miniButtonEdgeMargin : null,
                    right: _collapsedToLeft ? null : _miniButtonEdgeMargin,
                    bottom: miniBottomPad,
                    child: Offstage(
                      offstage: showFullBar,
                      child: Transform.translate(
                        offset: Offset(0, btnSlideY),
                        child: Transform.scale(
                          scale: btnScale,
                          child: miniNavButton,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}/// Manages the app’s primary screens with an animated, collapsible liquid-glass navigation bar.
