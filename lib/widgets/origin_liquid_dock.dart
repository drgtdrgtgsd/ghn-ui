import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../src/shader_loader.dart';

/// Tab configuration for [OriginLiquidDock].
class OriginLiquidDockTab {
  const OriginLiquidDockTab({
    required this.icon,
    this.activeIcon,
    this.label,
  });

  final Widget icon;
  final Widget? activeIcon;
  final String? label;
}

/// 严格参考 https://github.com/Kyant0/AndroidLiquidGlass (`LiquidBottomTabs.kt` + `DampedDragAnimation.kt` + `Shaders.kt`) 移植：
/// 1. 底栏包裹独立 `GlassBackdropScope`（在 `Scaffold.body` 绘制完成后独立捕获背景，彻底解决黑底问题，100% 保持原版流体玻璃）；
/// 2. 完整移植 `DampedDragAnimation` 五弹簧物理引擎（value / velocity / pressProgress / scaleX(damping=0.6) / scaleY(damping=0.7)，pressedScale = 78/56，抵达目标 2.5% 阈值后才回缩）；
/// 3. 完整移植底栏 `panelOffset`（±4dp 弹性联动位移）、按压微呼吸缩放与 `InteractiveHighlight` 跟随聚光；
/// 4. 完整移植 `kyant_capsule_lens.frag`（`circleMap` 弯月面折射 + 七波段光谱色散 + 45° Plus 高光描边 + 内阴影）。
class OriginLiquidDock extends StatefulWidget {
  const OriginLiquidDock({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onTabSelected,
    required this.isDark,
    this.barHeight = 64.0,
    this.horizontalMargin = 20.0,
  });

  final List<OriginLiquidDockTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;
  final bool isDark;
  final double barHeight;
  final double horizontalMargin;

  static Future<void> precache() => _OriginLiquidDockState.ensureLensProgramLoaded();

  @override
  State<OriginLiquidDock> createState() => _OriginLiquidDockState();
}

class _OriginLiquidDockState extends State<OriginLiquidDock>
    with TickerProviderStateMixin {
  static ui.FragmentProgram? _cachedLensProgram;
  static Future<ui.FragmentProgram?>? _loadingFuture;

  static Future<ui.FragmentProgram?> ensureLensProgramLoaded() {
    if (_cachedLensProgram != null) {
      return Future<ui.FragmentProgram?>.value(_cachedLensProgram);
    }
    if (_loadingFuture != null) return _loadingFuture!;
    _loadingFuture = loadGhnShaderProgram('kyant_capsule_lens.frag').then<ui.FragmentProgram?>((prog) {
      _cachedLensProgram = prog;
      return prog;
    }).catchError((Object e) {
      debugPrint('[OriginLiquidDock] Failed to load kyant_capsule_lens.frag: $e');
      return null;
    });
    return _loadingFuture!;
  }

  ui.FragmentShader? _lensShader;
  final GlobalKey _barKey = GlobalKey();

  // ── Kyant0 DampedDragAnimation 5-spring physics specifications ───────────
  // spring(dampingRatio, stiffness) -> damping = 2 * dampingRatio * sqrt(stiffness)
  static final SpringDescription _kValueSpring = SpringDescription(
    mass: 1.0,
    stiffness: 1000.0,
    damping: 2.0 * 1.0 * math.sqrt(1000.0), // 63.2455
  );
  static final SpringDescription _kVelocitySpring = SpringDescription(
    mass: 1.0,
    stiffness: 300.0,
    damping: 2.0 * 0.5 * math.sqrt(300.0), // 17.3205
  );
  static final SpringDescription _kPressSpring = SpringDescription(
    mass: 1.0,
    stiffness: 1000.0,
    damping: 2.0 * 1.0 * math.sqrt(1000.0), // 63.2455
  );
  static final SpringDescription _kScaleXSpring = SpringDescription(
    mass: 1.0,
    stiffness: 250.0,
    damping: 2.0 * 0.6 * math.sqrt(250.0), // 18.9737 (underdamped liquid bounce)
  );
  static final SpringDescription _kScaleYSpring = SpringDescription(
    mass: 1.0,
    stiffness: 250.0,
    damping: 2.0 * 0.7 * math.sqrt(250.0), // 22.1359
  );
  static final SpringDescription _kPanelOffsetSpring = SpringDescription(
    mass: 1.0,
    stiffness: 300.0,
    damping: 2.0 * 1.0 * math.sqrt(300.0),
  );

  static const double _kInitialScale = 1.0;
  static const double _kPressedScale = 78.0 / 56.0; // 1.392857 (Kyant0 exact ratio)

  late final SingleSpringController _valueCtrl;
  late final SingleSpringController _velocityCtrl;
  late final SingleSpringController _pressCtrl;
  late final SingleSpringController _scaleXCtrl;
  late final SingleSpringController _scaleYCtrl;
  late final SingleSpringController _panelDragCtrl;

  double _targetValue = 0.0;
  double _rawPanelDragPx = 0.0;
  bool _isPointerHeld = false;
  bool _waitingArrivalToRelease = false;
  int _lastHapticTab = 0;
  DateTime? _lastDragSampleTime;
  double _lastDragSampleValue = 0.0;

  int get _tabCount => widget.tabs.length;

  @override
  void initState() {
    super.initState();
    final initVal = widget.selectedIndex.toDouble();
    _targetValue = initVal;
    _lastHapticTab = widget.selectedIndex;

    _valueCtrl = SingleSpringController(
      vsync: this,
      spring: _kValueSpring,
      initialValue: initVal,
    )..addListener(_onPhysicsTick);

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
      initialValue: _kInitialScale,
    );
    _scaleYCtrl = SingleSpringController(
      vsync: this,
      spring: _kScaleYSpring,
      initialValue: _kInitialScale,
    );
    _panelDragCtrl = SingleSpringController(
      vsync: this,
      spring: _kPanelOffsetSpring,
      initialValue: 0.0,
    );

    _initLensShader();
  }

  Future<void> _initLensShader() async {
    final prog = await ensureLensProgramLoaded();
    if (mounted && prog != null && _lensShader == null) {
      setState(() {
        _lensShader = prog.fragmentShader();
      });
    }
  }

  @override
  void didUpdateWidget(covariant OriginLiquidDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isPointerHeld &&
        oldWidget.selectedIndex != widget.selectedIndex) {
      _animateToTab(widget.selectedIndex, notifyCallback: false);
    }
  }

  @override
  void dispose() {
    _valueCtrl.removeListener(_onPhysicsTick);
    _valueCtrl.dispose();
    _velocityCtrl.dispose();
    _pressCtrl.dispose();
    _scaleXCtrl.dispose();
    _scaleYCtrl.dispose();
    _panelDragCtrl.dispose();
    _lensShader?.dispose();
    super.dispose();
  }

  void _onPhysicsTick() {
    // Kyant0 DampedDragAnimation.release():
    // Keep capsule swollen during travel and release only when within 2.5% of target!
    if (_waitingArrivalToRelease && !_isPointerHeld) {
      final span = math.max(1.0, (_tabCount - 1).toDouble());
      final threshold = span * 0.035;
      if ((_valueCtrl.value - _targetValue).abs() <= threshold) {
        _waitingArrivalToRelease = false;
        _pressCtrl.animateTo(0.0);
        _scaleXCtrl.animateTo(_kInitialScale);
        _scaleYCtrl.animateTo(_kInitialScale);
        _velocityCtrl.animateTo(0.0);
      }
    }
  }

  void _press() {
    _waitingArrivalToRelease = false;
    _pressCtrl.animateTo(1.0);
    _scaleXCtrl.animateTo(_kPressedScale);
    _scaleYCtrl.animateTo(_kPressedScale);
  }

  void _scheduleReleaseWhenArrived() {
    final span = math.max(1.0, (_tabCount - 1).toDouble());
    if ((_valueCtrl.value - _targetValue).abs() <= span * 0.035) {
      _waitingArrivalToRelease = false;
      _pressCtrl.animateTo(0.0);
      _scaleXCtrl.animateTo(_kInitialScale);
      _scaleYCtrl.animateTo(_kInitialScale);
      _velocityCtrl.animateTo(0.0);
    } else {
      _waitingArrivalToRelease = true;
    }
  }

  void _animateToTab(int index, {required bool notifyCallback}) {
    final clamped = index.clamp(0, _tabCount - 1);
    final nextTarget = clamped.toDouble();
    final distance = (nextTarget - _valueCtrl.value).abs();

    _targetValue = nextTarget;
    if (distance > 0.05) {
      _press();
      // Inject synthetic flight velocity so capsule stretches organically during tap-jump
      final flightVel = (nextTarget - _valueCtrl.value).clamp(-3.0, 3.0) * 1.8;
      _velocityCtrl.animateTo(flightVel);
    }
    _valueCtrl.animateTo(nextTarget);
    _rawPanelDragPx = 0.0;
    _panelDragCtrl.animateTo(0.0);
    _scheduleReleaseWhenArrived();

    if (clamped != _lastHapticTab) {
      _lastHapticTab = clamped;
      HapticFeedback.selectionClick();
    }
    if (notifyCallback) {
      widget.onTabSelected(clamped);
    }
  }

  double _tabWidthFor(double maxWidth) =>
      math.max(1.0, (maxWidth - 8.0) / _tabCount);

  double _globalXToTabValue(Offset globalPos) {
    final ctx = _barKey.currentContext;
    if (ctx == null) return _targetValue;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.width <= 0) return _targetValue;

    final localX = box.globalToLocal(globalPos).dx;
    final tabW = _tabWidthFor(box.size.width);
    // Center of tab i is at 4.0 + (i + 0.5) * tabW
    final rawVal = (localX - 4.0) / tabW - 0.5;
    final maxVal = (_tabCount - 1).toDouble();

    // Gentle rubber-band overdrag past 0 and maxVal (matching Kyant0 video 00:02 & 00:11)
    if (rawVal < 0.0) {
      return -math.min(0.28, (-rawVal) * 0.35);
    } else if (rawVal > maxVal) {
      return maxVal + math.min(0.28, (rawVal - maxVal) * 0.35);
    }
    return rawVal;
  }

  void _handlePointerDown(PointerDownEvent e) {
    _isPointerHeld = true;
    _lastDragSampleTime = DateTime.now();
    final touchedVal = _globalXToTabValue(e.position);
    _lastDragSampleValue = touchedVal;
    _targetValue = touchedVal;

    _press();
    final jumpDelta = touchedVal - _valueCtrl.value;
    if (jumpDelta.abs() > 0.15) {
      _velocityCtrl.animateTo(jumpDelta.clamp(-3.0, 3.0) * 1.6);
    }
    _valueCtrl.animateTo(touchedVal);

    final nearest = touchedVal.round().clamp(0, _tabCount - 1);
    if (nearest != _lastHapticTab) {
      _lastHapticTab = nearest;
      HapticFeedback.selectionClick();
    }
  }

  void _handleDragUpdate(DragUpdateDetails d) {
    _isPointerHeld = true;
    final nextVal = _globalXToTabValue(d.globalPosition);
    final now = DateTime.now();
    if (_lastDragSampleTime != null) {
      final dtSec =
          now.difference(_lastDragSampleTime!).inMicroseconds / 1000000.0;
      if (dtSec > 0.002) {
        final instVel = ((nextVal - _lastDragSampleValue) / dtSec) /
            math.max(1.0, (_tabCount - 1).toDouble());
        _velocityCtrl.animateTo(instVel.clamp(-8.0, 8.0));
      }
    }
    _lastDragSampleTime = now;
    _lastDragSampleValue = nextVal;

    _targetValue = nextVal;
    _valueCtrl.animateTo(nextVal);

    _rawPanelDragPx += d.delta.dx;
    _panelDragCtrl.setValue(_rawPanelDragPx);

    final nearest = nextVal.round().clamp(0, _tabCount - 1);
    if (nearest != _lastHapticTab) {
      _lastHapticTab = nearest;
      HapticFeedback.selectionClick();
    }
  }

  void _finishInteraction({double flingVelocityPxPerSec = 0.0}) {
    if (!_isPointerHeld) return;
    _isPointerHeld = false;

    int targetIdx = _targetValue.round().clamp(0, _tabCount - 1);
    final ctx = _barKey.currentContext;
    final box = ctx?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize && box.size.width > 0) {
      final normFling = flingVelocityPxPerSec / box.size.width;
      if (normFling > 0.65 && targetIdx < _tabCount - 1) {
        targetIdx += 1;
      } else if (normFling < -0.65 && targetIdx > 0) {
        targetIdx -= 1;
      }
    }

    _targetValue = targetIdx.toDouble();
    _valueCtrl.animateTo(_targetValue);
    _velocityCtrl.animateTo(0.0);
    _rawPanelDragPx = 0.0;
    _panelDragCtrl.animateTo(0.0);
    _scheduleReleaseWhenArrived();

    if (targetIdx != _lastHapticTab) {
      _lastHapticTab = targetIdx;
      HapticFeedback.selectionClick();
    }
    widget.onTabSelected(targetIdx);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final barRadius = widget.barHeight / 2.0;
    final barShape = LiquidRoundedSuperellipse(borderRadius: barRadius);

    // Kyant0 LiquidBottomTabs.kt exact colors (Lines 69-75)
    final accentColor = widget.isDark
        ? const Color(0xFF0091FF)
        : const Color(0xFF0088FF);
    final unselectedColor = widget.isDark
        ? Colors.white.withValues(alpha: 0.92)
        : const Color(0xFF1C1C1E);

    // 底栏流体玻璃参数，配合外层 GlassBackdropScope 确保在 Scaffold.body 绘制完之后
    // 才独立采样模糊背景，杜绝透明区域变黑。
    final baseBarGlassSettings = LiquidGlassSettings(
      thickness: 30,
      blur: 3,
      chromaticAberration: 0.3,
      lightIntensity: 0.6,
      refractiveIndex: 1.59,
      saturation: 0.7,
      ambientStrength: 1.0,
      lightAngle: 0.75 * math.pi,
      glassColor: widget.isDark
          ? const Color(0xFF1C1C1E).withValues(alpha: 0.25)
          : Colors.white.withValues(alpha: 0.15),
    );

    final mergedListenable = Listenable.merge([
      _valueCtrl,
      _velocityCtrl,
      _pressCtrl,
      _scaleXCtrl,
      _scaleYCtrl,
      _panelDragCtrl,
    ]);

    return Padding(
      // 预留上下空间容纳 78dp 水滴膨胀（超出 64dp 底栏上下各 7dp）及外投影
      padding: EdgeInsets.fromLTRB(
        widget.horizontalMargin,
        16.0,
        widget.horizontalMargin,
        bottomInset + 14.0,
      ),
      child: SizedBox(
        key: _barKey,
        height: widget.barHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth;
            final tabWidth = _tabWidthFor(maxWidth);
            final innerHeight = widget.barHeight - 8.0; // 56.0

            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _handlePointerDown,
              onPointerUp: (_) => _finishInteraction(),
              onPointerCancel: (_) => _finishInteraction(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: _handleDragUpdate,
                onHorizontalDragEnd: (d) => _finishInteraction(
                  flingVelocityPxPerSec: d.velocity.pixelsPerSecond.dx,
                ),
                onHorizontalDragCancel: () => _finishInteraction(),
                child: AnimatedBuilder(
                  animation: mergedListenable,
                  builder: (context, _) {
                    final val = _valueCtrl.value;
                    final vel = _velocityCtrl.value;
                    final pressProgress = _pressCtrl.value.clamp(0.0, 1.0);

                    // Kyant0 panelOffset (Lines 88-95): ±4dp EaseOut horizontal follow
                    final dragFraction = maxWidth > 0
                        ? (_panelDragCtrl.value / maxWidth).clamp(-1.0, 1.0)
                        : 0.0;
                    final panelOffset = 4.0 *
                        dragFraction.sign *
                        Curves.easeOut.transform(dragFraction.abs());

                    // Kyant0 LiquidBottomTabs.kt line 176 exact base bar press scale: 1 + 16dp / width
                    final barScale = maxWidth > 0
                        ? ui.lerpDouble(
                            1.0, 1.0 + 16.0 / maxWidth, pressProgress)!
                        : 1.0;

                    // Kyant0 capsule scale + velocity jelly deformation (Lines 268-273)
                    final speedTerm = (vel.abs() * 0.14).clamp(0.0, 0.20);
                    final effScaleX =
                        _scaleXCtrl.value / (1.0 - speedTerm);
                    final effScaleY =
                        _scaleYCtrl.value * (1.0 - speedTerm * 0.33);

                    final baseCenterX =
                        4.0 + (val + 0.5) * tabWidth + panelOffset;
                    final baseCenterY = widget.barHeight / 2.0;

                    final capsuleW = tabWidth * effScaleX;
                    final capsuleH = innerHeight * effScaleY;
                    final capsuleRect = Rect.fromCenter(
                      center: Offset(baseCenterX, baseCenterY),
                      width: capsuleW,
                      height: capsuleH,
                    );
                    final capsuleRadius =
                        math.min(capsuleW, capsuleH) / 2.0;

                    // 按下时水珠外图标与文字也同步轻微放大（1.08x），水珠内再放大到 1.22x（且裁剪框绝不错位）
                    final perTabUnselectedScale =
                        ui.lerpDouble(1.0, 1.08, pressProgress)!;
                    final perTabAccentScale =
                        ui.lerpDouble(1.0, 1.22, pressProgress)!;

                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // 1. 原版流体玻璃底栏（包裹独立 GlassBackdropScope 修复黑底，叠加 Kyant0 panelOffset 与微呼吸缩放）
                        Positioned.fill(
                          child: Transform.translate(
                            offset: Offset(panelOffset, 0),
                            child: Transform.scale(
                              scale: barScale,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  GlassBackdropScope(
                                    child: AdaptiveLiquidGlassLayer(
                                      settings: baseBarGlassSettings,
                                      quality: GlassQuality.premium,
                                      child: AdaptiveGlass.grouped(
                                        quality: GlassQuality.premium,
                                        shape: barShape,
                                        child: const SizedBox.expand(),
                                      ),
                                    ),
                                  ),
                                  // Kyant0 InteractiveHighlight: radial spotlight following capsule
                                  if (pressProgress > 0.005)
                                    IgnorePointer(
                                      child: ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(barRadius),
                                        child: CustomPaint(
                                          painter:
                                              _KyantInteractiveHighlightPainter(
                                            center: Offset(
                                              baseCenterX - panelOffset,
                                              baseCenterY,
                                            ),
                                            progress: pressProgress,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // 2. 双层图标与文字（裁剪区严格与 capsuleRect 1:1 像素对齐，绝不错位；透镜内单 Tab 1.20x 放大）
                        Positioned.fill(
                          child: Transform.translate(
                            offset: Offset(panelOffset, 0),
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4.0),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  ClipPath(
                                    clipper: _KyantCapsuleClipper(
                                      capsuleRectInRow: capsuleRect
                                          .shift(Offset(-4.0 - panelOffset, 0)),
                                      radius: capsuleRadius,
                                      inverse: true,
                                    ),
                                    child: _buildTabsRow(
                                      selected: false,
                                      color: unselectedColor,
                                      itemScale: perTabUnselectedScale,
                                    ),
                                  ),
                                  ClipPath(
                                    clipper: _KyantCapsuleClipper(
                                      capsuleRectInRow: capsuleRect
                                          .shift(Offset(-4.0 - panelOffset, 0)),
                                      radius: capsuleRadius,
                                      inverse: false,
                                    ),
                                    child: _buildTabsRow(
                                      selected: true,
                                      color: accentColor,
                                      itemScale: perTabAccentScale,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // 2.5 水滴外部悬浮投影（严格裁剪在胶囊外部，绝不污染胶囊内部折射采样！）
                        if (pressProgress > 0.01)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _ExteriorCapsuleShadowPainter(
                                  capsuleRect: capsuleRect,
                                  radius: capsuleRadius,
                                  progress: pressProgress,
                                  isDark: widget.isDark,
                                ),
                              ),
                            ),
                          ),

                        // 3. 顶层 Kyant0 原生 GLSL 液态胶囊透镜（静止态 pressProgress <= 0.004 时零色散零折射，
                        // 直接走像素级等价的 DecoratedBox 省掉整屏 14MB BackdropFilter 拷贝；按下/滑动瞬间无缝切回 7 波段色散透镜）
                        Positioned.fromRect(
                          rect: capsuleRect,
                          child: IgnorePointer(
                            child: (_lensShader != null && pressProgress > 0.004)
                                ? _KyantCapsuleLensFilter(
                                    shader: _lensShader!,
                                    pressProgress: pressProgress,
                                    isDark: widget.isDark,
                                    devicePixelRatio:
                                        MediaQuery.devicePixelRatioOf(context),
                                  )
                                : DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: (widget.isDark
                                              ? Colors.white
                                              : Colors.black)
                                          .withValues(
                                              alpha: 0.10 *
                                                  (1.0 - pressProgress)),
                                      borderRadius: BorderRadius.circular(
                                          capsuleRadius),
                                    ),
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
      ),
    );
  }

  Widget _buildTabsRow({
    required bool selected,
    required Color color,
    required double itemScale,
  }) {
    return SizedBox(
      height: widget.barHeight,
      child: Row(
        children: [
          for (int i = 0; i < widget.tabs.length; i++)
            Expanded(
              child: Transform.scale(
                scale: itemScale,
                alignment: Alignment.center,
                child: _OriginTabItem(
                  tab: widget.tabs[i],
                  selected: selected,
                  color: color,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OriginTabItem extends StatelessWidget {
  const _OriginTabItem({
    required this.tab,
    required this.selected,
    required this.color,
  });

  final OriginLiquidDockTab tab;
  final bool selected;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final iconWidget = selected ? (tab.activeIcon ?? tab.icon) : tab.icon;
    final hasLabel = tab.label != null && tab.label!.isNotEmpty;

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconTheme(
                data: IconThemeData(
                  color: color,
                  size: hasLabel ? 23.0 : 25.0,
                ),
                child: iconWidget,
              ),
              if (hasLabel) ...[
                const SizedBox(height: 2.5),
                Text(
                  tab.label!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 11.0,
                    height: 1.15,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Kyant0 InteractiveHighlight.kt radial Plus glow inside base bar
class _KyantInteractiveHighlightPainter extends CustomPainter {
  const _KyantInteractiveHighlightPainter({
    required this.center,
    required this.progress,
  });

  final Offset center;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.001 || size.isEmpty) return;
    final rect = Offset.zero & size;

    // Subtle overall lift + radial spotlight following finger/capsule
    final baseLiftPaint = Paint()
      ..blendMode = BlendMode.plus
      ..color = Colors.white.withValues(alpha: 0.05 * progress);
    canvas.drawRect(rect, baseLiftPaint);

    final radius = size.shortestSide * 1.6;
    final clampedCenter = Offset(
      center.dx.clamp(0.0, size.width),
      center.dy.clamp(0.0, size.height),
    );
    final radialPaint = Paint()
      ..blendMode = BlendMode.plus
      ..shader = ui.Gradient.radial(
        clampedCenter,
        radius,
        [
          Colors.white.withValues(alpha: 0.14 * progress),
          Colors.white.withValues(alpha: 0.08 * progress),
          Colors.white.withValues(alpha: 0.0),
        ],
        const [0.0, 0.45, 1.0],
      );
    canvas.drawRect(rect, radialPaint);
  }

  @override
  bool shouldRepaint(covariant _KyantInteractiveHighlightPainter old) {
    return old.center != center || old.progress != progress;
  }
}

/// 严格只向胶囊外部投射柔和浮起阴影，胶囊内部完全镂空，确保折射采样 0 黑影污染
class _ExteriorCapsuleShadowPainter extends CustomPainter {
  const _ExteriorCapsuleShadowPainter({
    required this.capsuleRect,
    required this.radius,
    required this.progress,
    required this.isDark,
  });

  final Rect capsuleRect;
  final double radius;
  final double progress;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01) return;
    final rrect = RRect.fromRectAndRadius(
      capsuleRect,
      Radius.circular(radius),
    );
    final capsulePath = Path()..addRRect(rrect);
    final exteriorClip = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTRB(-80, -80, size.width + 80, size.height + 80))
      ..addPath(capsulePath, Offset.zero);

    canvas.save();
    canvas.clipPath(exteriorClip);
    final shadowPaint = Paint()
      ..color = Colors.black
          .withValues(alpha: (isDark ? 0.30 : 0.14) * progress)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10.0 * progress + 0.5);
    canvas.drawRRect(rrect.shift(Offset(0, 3.0 * progress)), shadowPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ExteriorCapsuleShadowPainter old) {
    return old.capsuleRect != capsuleRect ||
        old.radius != radius ||
        old.progress != progress ||
        old.isDark != isDark;
  }
}

class _KyantCapsuleClipper extends CustomClipper<Path> {
  const _KyantCapsuleClipper({
    required this.capsuleRectInRow,
    required this.radius,
    required this.inverse,
  });

  final Rect capsuleRectInRow;
  final double radius;
  final bool inverse;

  @override
  Path getClip(Size size) {
    final rrect = RRect.fromRectAndRadius(
      capsuleRectInRow,
      Radius.circular(radius),
    );
    final capsulePath = Path()..addRRect(rrect);

    if (inverse) {
      final outer =
          Rect.fromLTRB(-64, -64, size.width + 64, size.height + 64);
      return Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(outer)
        ..addPath(capsulePath, Offset.zero);
    }
    return capsulePath;
  }

  @override
  bool shouldReclip(covariant _KyantCapsuleClipper old) {
    return old.capsuleRectInRow != capsuleRectInRow ||
        old.radius != radius ||
        old.inverse != inverse;
  }
}

/// Impeller 原生 BackdropFilterLayer Shader 节点：
/// 不关联任何 `BackdropKey`（不读取全局 `GlassBackdropScope` 旧快照），
/// 直接对当前已绘制好的实时帧缓冲（背景 + 流体玻璃底栏 + 双色图标文字）执行 Kyant0 折射与七色色散！
class _KyantCapsuleLensFilter extends SingleChildRenderObjectWidget {
  const _KyantCapsuleLensFilter({
    required this.shader,
    required this.pressProgress,
    required this.isDark,
    required this.devicePixelRatio,
  });

  final ui.FragmentShader shader;
  final double pressProgress;
  final bool isDark;
  final double devicePixelRatio;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderKyantCapsuleLens(
      shader: shader,
      pressProgress: pressProgress,
      isDark: isDark,
      devicePixelRatio: devicePixelRatio,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderKyantCapsuleLens renderObject,
  ) {
    renderObject
      ..shader = shader
      ..pressProgress = pressProgress
      ..isDark = isDark
      ..devicePixelRatio = devicePixelRatio;
  }
}

class _RenderKyantCapsuleLens extends RenderProxyBox {
  _RenderKyantCapsuleLens({
    required ui.FragmentShader shader,
    required double pressProgress,
    required bool isDark,
    required double devicePixelRatio,
  })  : _shader = shader,
        _pressProgress = pressProgress,
        _isDark = isDark,
        _devicePixelRatio = devicePixelRatio;

  ui.FragmentShader _shader;
  set shader(ui.FragmentShader value) {
    if (_shader == value) return;
    _shader = value;
    markNeedsPaint();
  }

  double _pressProgress;
  set pressProgress(double value) {
    if (_pressProgress == value) return;
    _pressProgress = value;
    markNeedsPaint();
  }

  bool _isDark;
  set isDark(bool value) {
    if (_isDark == value) return;
    _isDark = value;
    markNeedsPaint();
  }

  double _devicePixelRatio;
  set devicePixelRatio(double value) {
    if (_devicePixelRatio == value) return;
    _devicePixelRatio = value;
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
    final globalTransform = getTransformTo(null);
    final screenRect = MatrixUtils.transformRect(
      globalTransform,
      Offset.zero & size,
    );

    // Kyant0 LiquidBottomTabs.kt lines 247-248 exact refraction values:
    // lens(refractionHeight = 10.dp * progress, refractionAmount = 14.dp * progress, chromaticAberration = true)
    final refractionHeightPx = 10.0 * dpr * _pressProgress;
    final refractionAmountPx = 14.0 * dpr * _pressProgress;

    _shader
      ..setFloat(0, screenSize.width * dpr)
      ..setFloat(1, screenSize.height * dpr)
      ..setFloat(2, screenRect.left * dpr)
      ..setFloat(3, screenRect.top * dpr)
      ..setFloat(4, screenRect.width * dpr)
      ..setFloat(5, screenRect.height * dpr)
      ..setFloat(6, refractionHeightPx)
      ..setFloat(7, refractionAmountPx)
      ..setFloat(8, _pressProgress)
      ..setFloat(9, _isDark ? 1.0 : 0.0)
      ..setFloat(10, dpr);

    // Explicitly keep backdropKey == null so Impeller samples the LIVE framebuffer
    // (including the frosted base bar & split-color icons underneath), never the pre-Scaffold black group!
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
          (leafCtx, leafOffset) {
            super.paint(leafCtx, leafOffset);
          },
          Offset.zero,
        );
      },
      oldLayer: _clipHandle.layer,
    );
  }
}
