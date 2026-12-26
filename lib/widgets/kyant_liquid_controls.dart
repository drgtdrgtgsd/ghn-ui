// SPDX-License-Identifier: LicenseRef-MITNC-1.0-GHN

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../src/shader_loader.dart';

/// 共享加载 Kyant0 液态玻璃胶囊折射 Shader (`shaders/kyant_capsule_lens.frag`)
/// 修复多控件并发挂载竞态：复用同一个 in-flight Future，并支持在 `main()` 中预热。
class KyantLiquidControls {
  KyantLiquidControls._();

  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram?>? _inFlight;

  static ui.FragmentProgram? get programSync => _program;

  static Future<ui.FragmentProgram?> precache() {
    if (_program != null) return Future<ui.FragmentProgram?>.value(_program);
    if (_inFlight != null) return _inFlight!;
    _inFlight = loadGhnShaderProgram('kyant_capsule_lens.frag').then<ui.FragmentProgram?>((p) {
      _program = p;
      return p;
    }).catchError((Object e) {
      debugPrint('[KyantLiquidControls] Failed to load shader: $e');
      _inFlight = null;
      return null;
    });
    return _inFlight!;
  }

  static Future<ui.FragmentShader?> createShader() async {
    final program = _program ?? await precache();
    return program?.fragmentShader();
  }
}

/// 低死区水平拖拽识别器：
/// 让开关（20dp 行程）与滑块在横向移动 3dp 时立刻赢下 GestureArena，
/// 彻底避免被外层 ListView 吞掉或卡在 18dp 默认 touchSlop 死区，同时保留纵向顺滑滚动。
class _LowSlopHorizontalDragRecognizer extends HorizontalDragGestureRecognizer {
  _LowSlopHorizontalDragRecognizer({super.debugOwner});

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    return globalDistanceMoved.abs() > 3.0;
  }
}

/// 1:1 复刻 Kyant0/AndroidLiquidGlass `LiquidToggle.kt` 液态水珠开关：
/// - 静止态为纯净白色胶囊滑块；
/// - 按住或左右拖动时滑块膨胀 1.5 倍化作高透液态水珠，实时折射弯曲底下的彩色轨道与 7 波段色散边缘，松手弹性归位。
class KyantLiquidToggle extends StatefulWidget {
  const KyantLiquidToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final Color? activeColor;

  @override
  State<KyantLiquidToggle> createState() => _KyantLiquidToggleState();
}

class _KyantLiquidToggleState extends State<KyantLiquidToggle>
    with TickerProviderStateMixin {
  static final SpringDescription _kValueSpring = SpringDescription(
    mass: 1.0,
    stiffness: 900.0,
    damping: 2.0 * 0.96 * math.sqrt(900.0),
  );
  static final SpringDescription _kVelocitySpring = SpringDescription(
    mass: 1.0,
    stiffness: 300.0,
    damping: 2.0 * 0.52 * math.sqrt(300.0),
  );
  static final SpringDescription _kPressSpring = SpringDescription(
    mass: 1.0,
    stiffness: 820.0,
    damping: 2.0 * 0.92 * math.sqrt(820.0),
  );
  static final SpringDescription _kScaleXSpring = SpringDescription(
    mass: 1.0,
    stiffness: 260.0,
    damping: 2.0 * 0.62 * math.sqrt(260.0),
  );
  static final SpringDescription _kScaleYSpring = SpringDescription(
    mass: 1.0,
    stiffness: 260.0,
    damping: 2.0 * 0.68 * math.sqrt(260.0),
  );

  static const double _kTrackW = 64.0;
  static const double _kTrackH = 28.0;
  static const double _kThumbW = 40.0;
  static const double _kThumbH = 24.0;
  static const double _kDragWidth = 20.0;
  static const double _kPressedScale = 1.5;

  late final SingleSpringController _valueCtrl;
  late final SingleSpringController _velocityCtrl;
  late final SingleSpringController _pressCtrl;
  late final SingleSpringController _scaleXCtrl;
  late final SingleSpringController _scaleYCtrl;

  ui.FragmentShader? _shader;
  double _targetVal = 0.0;
  bool _isHeld = false;
  bool _didDrag = false;
  bool _waitingRelease = false;
  DateTime? _lastSampleTime;
  double _lastSampleVal = 0.0;

  @override
  void initState() {
    super.initState();
    _targetVal = widget.value ? 1.0 : 0.0;
    _valueCtrl = SingleSpringController(
      vsync: this,
      spring: _kValueSpring,
      initialValue: _targetVal,
    )..addListener(_onTick);
    _velocityCtrl = SingleSpringController(
      vsync: this,
      spring: _kVelocitySpring,
      initialValue: 0.0,
    );
    _pressCtrl = SingleSpringController(
      vsync: this,
      spring: _kPressSpring,
      initialValue: 0.0,
    );
    _scaleXCtrl = SingleSpringController(
      vsync: this,
      spring: _kScaleXSpring,
      initialValue: 1.0,
    );
    _scaleYCtrl = SingleSpringController(
      vsync: this,
      spring: _kScaleYSpring,
      initialValue: 1.0,
    );
    final syncProg = KyantLiquidControls.programSync;
    if (syncProg != null) {
      _shader = syncProg.fragmentShader();
    } else {
      _loadShader();
    }
  }

  Future<void> _loadShader() async {
    final s = await KyantLiquidControls.createShader();
    if (mounted && s != null) setState(() => _shader = s);
  }

  @override
  void didUpdateWidget(covariant KyantLiquidToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isHeld && oldWidget.value != widget.value) {
      final target = widget.value ? 1.0 : 0.0;
      _targetVal = target;
      _press();
      _valueCtrl.animateTo(target);
      _scheduleRelease();
    }
  }

  @override
  void dispose() {
    _valueCtrl.removeListener(_onTick);
    _valueCtrl.dispose();
    _velocityCtrl.dispose();
    _pressCtrl.dispose();
    _scaleXCtrl.dispose();
    _scaleYCtrl.dispose();
    _shader?.dispose();
    super.dispose();
  }

  void _onTick() {
    if (_waitingRelease && !_isHeld) {
      if ((_valueCtrl.value - _targetVal).abs() <= 0.03) {
        _waitingRelease = false;
        _pressCtrl.animateTo(0.0);
        _scaleXCtrl.animateTo(1.0);
        _scaleYCtrl.animateTo(1.0);
        _velocityCtrl.animateTo(0.0);
      }
    }
  }

  void _press() {
    _waitingRelease = false;
    _pressCtrl.animateTo(1.0);
    _scaleXCtrl.animateTo(_kPressedScale);
    _scaleYCtrl.animateTo(_kPressedScale);
  }

  void _scheduleRelease() {
    if ((_valueCtrl.value - _targetVal).abs() <= 0.03) {
      _waitingRelease = false;
      _pressCtrl.animateTo(0.0);
      _scaleXCtrl.animateTo(1.0);
      _scaleYCtrl.animateTo(1.0);
      _velocityCtrl.animateTo(0.0);
    } else {
      _waitingRelease = true;
    }
  }

  void _onPointerDown(PointerDownEvent e) {
    _isHeld = true;
    _didDrag = false;
    _lastSampleTime = DateTime.now();
    _lastSampleVal = _targetVal;
    _press();
    HapticFeedback.selectionClick();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    _isHeld = true;
    if (d.delta.dx.abs() > 0.25) _didDrag = true;
    final next = (_targetVal + d.delta.dx / _kDragWidth).clamp(0.0, 1.0);
    final now = DateTime.now();
    if (_lastSampleTime != null) {
      final dt = now.difference(_lastSampleTime!).inMicroseconds / 1000000.0;
      if (dt > 0.002) {
        final v = ((next - _lastSampleVal) / dt).clamp(-12.0, 12.0);
        _velocityCtrl.animateTo(v);
      }
    }
    _lastSampleTime = now;
    _lastSampleVal = next;
    _targetVal = next;
    _valueCtrl.animateTo(next);
  }

  void _finish({bool cancelled = false}) {
    if (!_isHeld) return;
    _isHeld = false;
    final bool nextBool = cancelled
        ? widget.value
        : (_didDrag ? (_targetVal >= 0.5) : !widget.value);
    final nextVal = nextBool ? 1.0 : 0.0;
    _targetVal = nextVal;
    _valueCtrl.animateTo(nextVal);
    _velocityCtrl.animateTo(0.0);
    _scheduleRelease();
    if (!cancelled && nextBool != widget.value) {
      HapticFeedback.lightImpact();
      widget.onChanged(nextBool);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = widget.activeColor ??
        (isDark ? const Color(0xFF30D158) : const Color(0xFF34C759));
    final trackOffColor = isDark
        ? const Color(0xFF787880).withValues(alpha: 0.36)
        : const Color(0xFF787878).withValues(alpha: 0.22);

    final merged = Listenable.merge([
      _valueCtrl,
      _velocityCtrl,
      _pressCtrl,
      _scaleXCtrl,
      _scaleYCtrl,
    ]);

    return SizedBox(
      width: _kTrackW,
      height: _kTrackH,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onPointerDown,
        onPointerUp: (_) => _finish(),
        onPointerCancel: (_) => _finish(cancelled: true),
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            _LowSlopHorizontalDragRecognizer:
                GestureRecognizerFactoryWithHandlers<
                    _LowSlopHorizontalDragRecognizer>(
              () => _LowSlopHorizontalDragRecognizer(debugOwner: this),
              (_LowSlopHorizontalDragRecognizer instance) {
                instance.dragStartBehavior = DragStartBehavior.down;
                instance.onStart = (_) {
                  _isHeld = true;
                  _press();
                };
                instance.onUpdate = _onDragUpdate;
                instance.onEnd = (_) => _finish();
                instance.onCancel = () => _finish(cancelled: true);
              },
            ),
          },
          child: AnimatedBuilder(
            animation: merged,
            builder: (context, _) {
              final frac = _valueCtrl.value.clamp(0.0, 1.0);
              final press = _pressCtrl.value.clamp(0.0, 1.0);
              final speedTerm =
                  (_velocityCtrl.value.abs() * 0.045).clamp(0.0, 0.22);
              final sx = _scaleXCtrl.value / (1.0 - speedTerm);
              final sy = _scaleYCtrl.value * (1.0 - speedTerm * 0.33);

              final thumbW = _kThumbW * sx;
              final thumbH = _kThumbH * sy;
              final cx = 2.0 + _kThumbW / 2.0 + frac * _kDragWidth;
              final cy = _kTrackH / 2.0;
              final thumbRect = Rect.fromCenter(
                center: Offset(cx, cy),
                width: thumbW,
                height: thumbH,
              );

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Track capsule
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color.lerp(trackOffColor, accentColor, frac),
                        borderRadius: BorderRadius.circular(_kTrackH / 2),
                      ),
                    ),
                  ),
                  // Thumb: solid white at rest -> crystal refractive water droplet when held/dragged
                  Positioned.fromRect(
                    rect: thumbRect,
                    child: IgnorePointer(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_shader != null && press > 0.01)
                            _KyantThumbLensFilter(
                              shader: _shader!,
                              pressProgress: press,
                              isDark: isDark,
                              refractionHeightDp: 11.5,
                              refractionAmountDp: 16.5,
                              devicePixelRatio:
                                  MediaQuery.devicePixelRatioOf(context),
                            ),
                          if (1.0 - press > 0.01)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(
                                  alpha: (1.0 - press).clamp(0.0, 1.0),
                                ),
                                borderRadius:
                                    BorderRadius.circular(thumbH / 2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: 0.16 * (1.0 - press),
                                    ),
                                    blurRadius: 5,
                                    offset: const Offset(0, 1.5),
                                  ),
                                ],
                              ),
                            ),
                        ],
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
}

/// 1:1 复刻 Kyant0/AndroidLiquidGlass `LiquidSlider.kt` 液态水珠滑块：
/// - 静止态为纯净白色胶囊滑块；
/// - 按住或拖动时滑块膨胀 1.5 倍化作高透液态水珠，实时折射弯曲底下的彩色进度条与轨道，带果冻拉伸与弹簧回弹。
class KyantLiquidSlider extends StatefulWidget {
  const KyantLiquidSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0.0,
    this.max = 1.0,
    this.activeColor,
    this.trackHeight = 6.5,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final Color? activeColor;
  final double trackHeight;

  @override
  State<KyantLiquidSlider> createState() => _KyantLiquidSliderState();
}

class _KyantLiquidSliderState extends State<KyantLiquidSlider>
    with TickerProviderStateMixin {
  static final SpringDescription _kValueSpring = SpringDescription(
    mass: 1.0,
    stiffness: 920.0,
    damping: 2.0 * 0.96 * math.sqrt(920.0),
  );
  static final SpringDescription _kVelocitySpring = SpringDescription(
    mass: 1.0,
    stiffness: 300.0,
    damping: 2.0 * 0.52 * math.sqrt(300.0),
  );
  static final SpringDescription _kPressSpring = SpringDescription(
    mass: 1.0,
    stiffness: 820.0,
    damping: 2.0 * 0.92 * math.sqrt(820.0),
  );
  static final SpringDescription _kScaleXSpring = SpringDescription(
    mass: 1.0,
    stiffness: 260.0,
    damping: 2.0 * 0.62 * math.sqrt(260.0),
  );
  static final SpringDescription _kScaleYSpring = SpringDescription(
    mass: 1.0,
    stiffness: 260.0,
    damping: 2.0 * 0.68 * math.sqrt(260.0),
  );

  static const double _kThumbW = 40.0;
  static const double _kThumbH = 24.0;
  static const double _kPressedScale = 1.52;

  final GlobalKey _trackKey = GlobalKey();
  late final SingleSpringController _fracCtrl;
  late final SingleSpringController _velocityCtrl;
  late final SingleSpringController _pressCtrl;
  late final SingleSpringController _scaleXCtrl;
  late final SingleSpringController _scaleYCtrl;

  ui.FragmentShader? _shader;
  double _targetFrac = 0.0;
  bool _isHeld = false;
  bool _waitingRelease = false;
  DateTime? _lastSampleTime;
  double _lastSampleFrac = 0.0;
  bool _hitBoundary = false;

  double get _span => math.max(1e-6, widget.max - widget.min);

  double _valToFrac(double v) => ((v - widget.min) / _span).clamp(0.0, 1.0);
  double _fracToVal(double f) => widget.min + f.clamp(0.0, 1.0) * _span;

  @override
  void initState() {
    super.initState();
    _targetFrac = _valToFrac(widget.value);
    _fracCtrl = SingleSpringController(
      vsync: this,
      spring: _kValueSpring,
      initialValue: _targetFrac,
    )..addListener(_onTick);
    _velocityCtrl = SingleSpringController(
      vsync: this,
      spring: _kVelocitySpring,
      initialValue: 0.0,
    );
    _pressCtrl = SingleSpringController(
      vsync: this,
      spring: _kPressSpring,
      initialValue: 0.0,
    );
    _scaleXCtrl = SingleSpringController(
      vsync: this,
      spring: _kScaleXSpring,
      initialValue: 1.0,
    );
    _scaleYCtrl = SingleSpringController(
      vsync: this,
      spring: _kScaleYSpring,
      initialValue: 1.0,
    );
    final syncProg = KyantLiquidControls.programSync;
    if (syncProg != null) {
      _shader = syncProg.fragmentShader();
    } else {
      _loadShader();
    }
  }

  Future<void> _loadShader() async {
    final s = await KyantLiquidControls.createShader();
    if (mounted && s != null) setState(() => _shader = s);
  }

  @override
  void didUpdateWidget(covariant KyantLiquidSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isHeld) {
      final f = _valToFrac(widget.value);
      if ((f - _targetFrac).abs() > 0.001) {
        _targetFrac = f;
        _fracCtrl.animateTo(f);
      }
    }
  }

  @override
  void dispose() {
    _fracCtrl.removeListener(_onTick);
    _fracCtrl.dispose();
    _velocityCtrl.dispose();
    _pressCtrl.dispose();
    _scaleXCtrl.dispose();
    _scaleYCtrl.dispose();
    _shader?.dispose();
    super.dispose();
  }

  void _onTick() {
    if (_waitingRelease && !_isHeld) {
      if ((_fracCtrl.value - _targetFrac).abs() <= 0.025) {
        _waitingRelease = false;
        _pressCtrl.animateTo(0.0);
        _scaleXCtrl.animateTo(1.0);
        _scaleYCtrl.animateTo(1.0);
        _velocityCtrl.animateTo(0.0);
      }
    }
  }

  void _press() {
    _waitingRelease = false;
    _pressCtrl.animateTo(1.0);
    _scaleXCtrl.animateTo(_kPressedScale);
    _scaleYCtrl.animateTo(_kPressedScale);
  }

  void _scheduleRelease() {
    if ((_fracCtrl.value - _targetFrac).abs() <= 0.025) {
      _waitingRelease = false;
      _pressCtrl.animateTo(0.0);
      _scaleXCtrl.animateTo(1.0);
      _scaleYCtrl.animateTo(1.0);
      _velocityCtrl.animateTo(0.0);
    } else {
      _waitingRelease = true;
    }
  }

  double _globalToFrac(Offset globalPos) {
    final box = _trackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.width <= 0) return _targetFrac;
    final localX = box.globalToLocal(globalPos).dx;
    return (localX / box.size.width).clamp(0.0, 1.0);
  }

  void _updateFromGlobal(Offset globalPos) {
    final nextFrac = _globalToFrac(globalPos);
    final atEdge = nextFrac <= 0.001 || nextFrac >= 0.999;
    if (atEdge && !_hitBoundary) {
      _hitBoundary = true;
      HapticFeedback.lightImpact();
    } else if (!atEdge) {
      _hitBoundary = false;
    }
    final now = DateTime.now();
    if (_lastSampleTime != null) {
      final dt = now.difference(_lastSampleTime!).inMicroseconds / 1000000.0;
      if (dt > 0.002) {
        final v = ((nextFrac - _lastSampleFrac) / dt).clamp(-10.0, 10.0);
        _velocityCtrl.animateTo(v);
      }
    }
    _lastSampleTime = now;
    _lastSampleFrac = nextFrac;
    _targetFrac = nextFrac;
    _fracCtrl.animateTo(nextFrac);
    widget.onChanged(_fracToVal(nextFrac));
  }

  void _finish() {
    if (!_isHeld) return;
    _isHeld = false;
    _hitBoundary = false;
    _velocityCtrl.animateTo(0.0);
    _scheduleRelease();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = widget.activeColor ??
        (isDark ? const Color(0xFF0091FF) : const Color(0xFF0088FF));
    final trackColor = isDark
        ? const Color(0xFF787880).withValues(alpha: 0.36)
        : const Color(0xFF787878).withValues(alpha: 0.22);

    final merged = Listenable.merge([
      _fracCtrl,
      _velocityCtrl,
      _pressCtrl,
      _scaleXCtrl,
      _scaleYCtrl,
    ]);

    return SizedBox(
      key: _trackKey,
      height: 40.0,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final trackW = constraints.maxWidth;

          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              _isHeld = true;
              _lastSampleTime = DateTime.now();
              _lastSampleFrac = _targetFrac;
              _press();
              HapticFeedback.selectionClick();
              _updateFromGlobal(e.position);
            },
            onPointerUp: (_) => _finish(),
            onPointerCancel: (_) => _finish(),
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: <Type, GestureRecognizerFactory>{
                _LowSlopHorizontalDragRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                        _LowSlopHorizontalDragRecognizer>(
                  () => _LowSlopHorizontalDragRecognizer(debugOwner: this),
                  (_LowSlopHorizontalDragRecognizer instance) {
                    instance.dragStartBehavior = DragStartBehavior.down;
                    instance.onStart = (_) {
                      _isHeld = true;
                      _press();
                    };
                    instance.onUpdate = (d) {
                      _isHeld = true;
                      _updateFromGlobal(d.globalPosition);
                    };
                    instance.onEnd = (_) => _finish();
                    instance.onCancel = _finish;
                  },
                ),
              },
              child: AnimatedBuilder(
                animation: merged,
                builder: (context, _) {
                  final frac = _fracCtrl.value.clamp(0.0, 1.0);
                  final press = _pressCtrl.value.clamp(0.0, 1.0);
                  final speedTerm =
                      (_velocityCtrl.value.abs() * 0.085).clamp(0.0, 0.22);
                  final sx = _scaleXCtrl.value / (1.0 - speedTerm);
                  final sy = _scaleYCtrl.value * (1.0 - speedTerm * 0.33);

                  final thumbW = _kThumbW * sx;
                  final thumbH = _kThumbH * sy;
                  final double cx = (trackW * frac)
                      .clamp(
                        _kThumbW * 0.38,
                        math.max(_kThumbW * 0.38, trackW - _kThumbW * 0.38),
                      )
                      .toDouble();
                  const cy = 20.0;
                  final thumbRect = Rect.fromCenter(
                    center: Offset(cx, cy),
                    width: thumbW,
                    height: thumbH,
                  );

                  return Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.centerLeft,
                    children: [
                      // Full track
                      Container(
                        height: widget.trackHeight,
                        width: trackW,
                        decoration: BoxDecoration(
                          color: trackColor,
                          borderRadius:
                              BorderRadius.circular(widget.trackHeight / 2),
                        ),
                      ),
                      // Active fill
                      Container(
                        height: widget.trackHeight,
                        width: (trackW * frac).clamp(0.0, trackW),
                        decoration: BoxDecoration(
                          color: accentColor,
                          borderRadius:
                              BorderRadius.circular(widget.trackHeight / 2),
                        ),
                      ),
                      // Thumb: white capsule -> refractive crystal droplet when held/dragged
                      Positioned.fromRect(
                        rect: thumbRect,
                        child: IgnorePointer(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (_shader != null && press > 0.01)
                                _KyantThumbLensFilter(
                                  shader: _shader!,
                                  pressProgress: press,
                                  isDark: isDark,
                                  refractionHeightDp: 13.5,
                                  refractionAmountDp: 19.0,
                                  devicePixelRatio:
                                      MediaQuery.devicePixelRatioOf(context),
                                ),
                              if (1.0 - press > 0.01)
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(
                                      alpha: (1.0 - press).clamp(0.0, 1.0),
                                    ),
                                    borderRadius:
                                        BorderRadius.circular(thumbH / 2),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.16 * (1.0 - press),
                                        ),
                                        blurRadius: 5,
                                        offset: const Offset(0, 1.5),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _KyantThumbLensFilter extends SingleChildRenderObjectWidget {
  const _KyantThumbLensFilter({
    required this.shader,
    required this.pressProgress,
    required this.isDark,
    required this.refractionHeightDp,
    required this.refractionAmountDp,
    required this.devicePixelRatio,
  });

  final ui.FragmentShader shader;
  final double pressProgress;
  final bool isDark;
  final double refractionHeightDp;
  final double refractionAmountDp;
  final double devicePixelRatio;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderKyantThumbLens(
      shader: shader,
      pressProgress: pressProgress,
      isDark: isDark,
      refractionHeightDp: refractionHeightDp,
      refractionAmountDp: refractionAmountDp,
      devicePixelRatio: devicePixelRatio,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderKyantThumbLens renderObject,
  ) {
    renderObject
      ..shader = shader
      ..pressProgress = pressProgress
      ..isDark = isDark
      ..refractionHeightDp = refractionHeightDp
      ..refractionAmountDp = refractionAmountDp
      ..devicePixelRatio = devicePixelRatio;
  }
}

class _RenderKyantThumbLens extends RenderProxyBox {
  _RenderKyantThumbLens({
    required ui.FragmentShader shader,
    required double pressProgress,
    required bool isDark,
    required double refractionHeightDp,
    required double refractionAmountDp,
    required double devicePixelRatio,
  })  : _shader = shader,
        _pressProgress = pressProgress,
        _isDark = isDark,
        _refractionHeightDp = refractionHeightDp,
        _refractionAmountDp = refractionAmountDp,
        _devicePixelRatio = devicePixelRatio;

  ui.FragmentShader _shader;
  set shader(ui.FragmentShader v) {
    if (_shader == v) return;
    _shader = v;
    markNeedsPaint();
  }

  double _pressProgress;
  set pressProgress(double v) {
    if (_pressProgress == v) return;
    _pressProgress = v;
    markNeedsPaint();
  }

  bool _isDark;
  set isDark(bool v) {
    if (_isDark == v) return;
    _isDark = v;
    markNeedsPaint();
  }

  double _refractionHeightDp;
  set refractionHeightDp(double v) {
    if (_refractionHeightDp == v) return;
    _refractionHeightDp = v;
    markNeedsPaint();
  }

  double _refractionAmountDp;
  set refractionAmountDp(double v) {
    if (_refractionAmountDp == v) return;
    _refractionAmountDp = v;
    markNeedsPaint();
  }

  double _devicePixelRatio;
  set devicePixelRatio(double v) {
    if (_devicePixelRatio == v) return;
    _devicePixelRatio = v;
    markNeedsPaint();
  }

  final LayerHandle<ClipRectLayer> _clipHandle = LayerHandle<ClipRectLayer>();
  final LayerHandle<BackdropFilterLayer> _filterHandle =
      LayerHandle<BackdropFilterLayer>();

  @override
  bool get alwaysNeedsCompositing => true;

  Size get _rootScreenSize => switch (owner?.rootNode) {
        final RenderView rv => rv.size,
        final RenderBox rb => rb.size,
        _ => Size.zero,
      };

  @override
  void dispose() {
    _clipHandle.layer = null;
    _filterHandle.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty || !ui.ImageFilter.isShaderFilterSupported) {
      super.paint(context, offset);
      return;
    }
    final screenSize = _rootScreenSize;
    if (screenSize.isEmpty) return;

    final dpr = _devicePixelRatio;
    final screenRect = MatrixUtils.transformRect(
      getTransformTo(null),
      Offset.zero & size,
    );

    _shader
      ..setFloat(0, screenSize.width * dpr)
      ..setFloat(1, screenSize.height * dpr)
      ..setFloat(2, screenRect.left * dpr)
      ..setFloat(3, screenRect.top * dpr)
      ..setFloat(4, screenRect.width * dpr)
      ..setFloat(5, screenRect.height * dpr)
      ..setFloat(6, _refractionHeightDp * dpr * _pressProgress)
      ..setFloat(7, _refractionAmountDp * dpr * _pressProgress)
      ..setFloat(8, _pressProgress)
      ..setFloat(9, _isDark ? 1.0 : 0.0)
      ..setFloat(10, dpr);

    final filterLayer = (_filterHandle.layer ??= BackdropFilterLayer())
      ..backdropKey = null
      ..filter = ui.ImageFilter.shader(_shader);

    final localBounds = (offset & size).inflate(4.0);
    _clipHandle.layer = context.pushClipRect(
      needsCompositing,
      Offset.zero,
      localBounds,
      (innerCtx, _) {
        innerCtx.pushLayer(
          filterLayer,
          (leafCtx, leafOffset) => super.paint(leafCtx, leafOffset),
          Offset.zero,
        );
      },
      oldLayer: _clipHandle.layer,
    );
  }
}

/// 高透顺滑的 Kyant0 液态玻璃胶囊容器（无锯齿、无毛糙颗粒、纯折射高光）
class KyantLiquidPill extends StatefulWidget {
  final Widget child;
  final double refractionHeightDp;
  final double refractionAmountDp;
  final Color tintColor;
  final bool isDark;

  const KyantLiquidPill({
    super.key,
    required this.child,
    this.refractionHeightDp = 12.0,
    this.refractionAmountDp = 16.0,
    this.tintColor = const Color(0x1E1C1C1E),
    this.isDark = true,
  });

  @override
  State<KyantLiquidPill> createState() => _KyantLiquidPillState();
}

class _KyantLiquidPillState extends State<KyantLiquidPill> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    final syncProg = KyantLiquidControls.programSync;
    if (syncProg != null) {
      _shader = syncProg.fragmentShader();
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final s = await KyantLiquidControls.createShader();
    if (mounted && s != null) setState(() => _shader = s);
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final inner = ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.tintColor,
          borderRadius: BorderRadius.circular(999),
        ),
        child: widget.child,
      ),
    );
    if (_shader == null) return inner;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: _KyantThumbLensFilter(
              shader: _shader!,
              devicePixelRatio: dpr,
              pressProgress: 1.0,
              refractionHeightDp: widget.refractionHeightDp,
              refractionAmountDp: widget.refractionAmountDp,
              isDark: widget.isDark,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: widget.tintColor,
              borderRadius: BorderRadius.circular(999),
            ),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
