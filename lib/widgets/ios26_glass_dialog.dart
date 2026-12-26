import 'dart:ui';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// 全局静默记录最近一次指尖点击的屏幕坐标，让任意按钮触发的 iOS 26 弹窗
/// 都能自动从“被点击的那个按钮位置”弹跳飞出并展开，无需改造每个调用点！
class Ios26DialogOriginTracker {
  static bool _initialized = false;
  static Offset? lastTapGlobalPosition;

  static void ensureInitialized() {
    if (_initialized) return;
    _initialized = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute((PointerEvent event) {
      if (event is PointerDownEvent) {
        lastTapGlobalPosition = event.position;
      }
    });
  }
}

class Ios26DialogAction<T> {
  final String label;
  final T? result;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final bool isDestructive;

  const Ios26DialogAction({
    required this.label,
    this.result,
    this.onPressed,
    this.isPrimary = false,
    this.isDestructive = false,
  });
}

/// 1:1 还原 iOS 26 原生弹窗：
/// - 从点击按钮位置真实物理弹簧弹跳飞出并展开至屏幕中央（0.28 -> 1.05 过冲 -> 1.0）
/// - 展开与收回全程伴随高斯模糊渐显/渐隐（sigma 16 -> 0）
/// - 采用 BackdropFilter + 液态玻璃高光描边，彻底杜绝离屏着色器偏移残影，120Hz 满帧丝滑
Future<T?> showIos26Dialog<T>({
  required BuildContext context,
  String? title,
  String? message,
  Widget? content,
  required List<Ios26DialogAction<T>> actions,
  bool barrierDismissible = true,
  double maxWidth = 316,
  TextAlign messageAlign = TextAlign.start,
  Offset? origin,
}) {
  Ios26DialogOriginTracker.ensureInitialized();
  HapticFeedback.lightImpact();
  final Offset? tapOrigin = origin ?? Ios26DialogOriginTracker.lastTapGlobalPosition;

  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha: 0.44),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, animation, secondaryAnimation) {
      return _Ios26DialogSurface<T>(
        routeAnimation: animation,
        originGlobal: tapOrigin,
        title: title,
        message: message,
        content: content,
        actions: actions,
        maxWidth: maxWidth,
        messageAlign: messageAlign,
      );
    },
  );
}

/// 快捷确认弹窗（返回 true / false）
Future<bool> showIos26ConfirmDialog({
  required BuildContext context,
  String? title,
  required String message,
  String cancelText = '取消',
  String confirmText = '确定',
  bool isDestructive = false,
  Offset? origin,
}) async {
  final res = await showIos26Dialog<bool>(
    context: context,
    title: title,
    message: message,
    origin: origin,
    actions: [
      Ios26DialogAction<bool>(
        label: cancelText,
        result: false,
      ),
      Ios26DialogAction<bool>(
        label: confirmText,
        result: true,
        isPrimary: !isDestructive,
        isDestructive: isDestructive,
      ),
    ],
  );
  return res == true;
}

class _Ios26DialogSurface<T> extends StatefulWidget {
  final Animation<double> routeAnimation;
  final Offset? originGlobal;
  final String? title;
  final String? message;
  final Widget? content;
  final List<Ios26DialogAction<T>> actions;
  final double maxWidth;
  final TextAlign messageAlign;

  const _Ios26DialogSurface({
    required this.routeAnimation,
    required this.originGlobal,
    required this.title,
    required this.message,
    required this.content,
    required this.actions,
    required this.maxWidth,
    required this.messageAlign,
  });

  @override
  State<_Ios26DialogSurface<T>> createState() => _Ios26DialogSurfaceState<T>();
}

class _Ios26DialogSurfaceState<T> extends State<_Ios26DialogSurface<T>>
    with TickerProviderStateMixin {
  late final AnimationController _springCtrl;
  late final AnimationController _blurCtrl;
  late final List<GlobalKey> _actionKeys;
  int? _hoveredActionIndex;
  bool _settledLatch = false;
  Offset? _dragStart;
  Offset _dragOffset = Offset.zero;

  // 柔顺自然的高帧率物理弹簧（柔和弹射，无僵硬顿挫）
  static const SpringDescription _openSpring = SpringDescription(
    mass: 1.0,
    stiffness: 210.0,
    damping: 18.0,
  );

  // 落定后的真水滴折射流体玻璃（与首页底部栏、+ 菜单完全同款）
  static const LiquidGlassSettings _steadyLiquidGlass = LiquidGlassSettings(
    thickness: 30.0,
    blur: 4.5,
    chromaticAberration: 0.28,
    lightIntensity: 0.72,
    refractiveIndex: 1.59,
    saturation: 0.85,
    ambientStrength: 1.0,
    lightAngle: 0.75 * 3.14159265358979,
    glassColor: Color(0x4D1C1C1E),
  );

  @override
  void initState() {
    super.initState();
    _actionKeys = List.generate(widget.actions.length, (_) => GlobalKey());
    _springCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _blurCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _springCtrl.animateWith(SpringSimulation(_openSpring, 0.0, 1.0, 1.5));
    _blurCtrl.forward();
  }

  @override
  void dispose() {
    _springCtrl.dispose();
    _blurCtrl.dispose();
    super.dispose();
  }

  int? _hitTestActionIndex(Offset globalPos) {
    for (int i = 0; i < _actionKeys.length; i++) {
      final ctx = _actionKeys[i].currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final topLeft = box.localToGlobal(Offset.zero);
      final rect = topLeft & box.size;
      if (rect.contains(globalPos)) {
        return i;
      }
    }
    return null;
  }

  void _handlePointerDown(PointerDownEvent event) {
    _dragStart = event.position;
    final hit = _hitTestActionIndex(event.position);
    if (hit != null) {
      HapticFeedback.selectionClick();
      if (_hoveredActionIndex != hit) {
        setState(() => _hoveredActionIndex = hit);
      }
    } else {
      // 触摸流体玻璃本体时也给予细腻的轻触震动反馈
      HapticFeedback.lightImpact();
    }
  }

  void _handlePointerMove(PointerMoveEvent event) {
    final hit = _hitTestActionIndex(event.position);
    if (hit != _hoveredActionIndex && hit != null) {
      HapticFeedback.selectionClick();
    }
    Offset nextDrag = Offset.zero;
    if (_dragStart != null) {
      final raw = event.position - _dragStart!;
      nextDrag = Offset(
        (raw.dx * 0.14).clamp(-10.0, 10.0),
        (raw.dy * 0.14).clamp(-10.0, 10.0),
      );
    }
    setState(() {
      _hoveredActionIndex = hit;
      _dragOffset = nextDrag;
    });
  }

  void _handlePointerUp(PointerUpEvent event) {
    final hit = _hitTestActionIndex(event.position) ?? _hoveredActionIndex;
    _dragStart = null;
    if (_hoveredActionIndex != null || _dragOffset != Offset.zero) {
      setState(() {
        _hoveredActionIndex = null;
        _dragOffset = Offset.zero;
      });
    }
    if (hit != null && hit >= 0 && hit < widget.actions.length) {
      _invokeAction(context, widget.actions[hit]);
    }
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    _dragStart = null;
    if (_hoveredActionIndex != null || _dragOffset != Offset.zero) {
      setState(() {
        _hoveredActionIndex = null;
        _dragOffset = Offset.zero;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final double targetW = widget.maxWidth.clamp(240.0, size.width - 48.0);

    // 计算点击按钮相对于屏幕中心的偏移量（用于“从按钮弹跳飞出”）
    final Offset screenCenter = Offset(size.width / 2, (size.height - viewInsets.bottom) / 2);
    final Offset startOffset = widget.originGlobal != null
        ? Offset(
            (widget.originGlobal!.dx - screenCenter.dx).clamp(-size.width * 0.42, size.width * 0.42),
            (widget.originGlobal!.dy - screenCenter.dy).clamp(-size.height * 0.42, size.height * 0.42),
          )
        : const Offset(0, 36);

    final Widget dialogBody = SizedBox(
      width: targetW,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.title != null && widget.title!.trim().isNotEmpty) ...[
              Text(
                widget.title!,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17.5,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  letterSpacing: -0.2,
                ),
                textAlign: (widget.message == null && widget.content == null)
                    ? TextAlign.center
                    : TextAlign.start,
              ),
              const SizedBox(height: 10),
            ],
            if (widget.message != null && widget.message!.trim().isNotEmpty) ...[
              Text(
                widget.message!,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  height: 1.45,
                ),
                textAlign: widget.messageAlign,
              ),
              const SizedBox(height: 6),
            ],
            if (widget.content != null) ...[
              const SizedBox(height: 4),
              widget.content!,
              const SizedBox(height: 6),
            ],
            const SizedBox(height: 14),
            _buildActionCapsules(context),
          ],
        ),
      ),
    );

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + viewInsets.bottom),
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: AnimatedBuilder(
            animation: Listenable.merge([
              _springCtrl,
              _blurCtrl,
              widget.routeAnimation,
            ]),
            builder: (context, child) {
              final bool isClosing =
                  widget.routeAnimation.status == AnimationStatus.reverse;
              final double closeT =
                  Curves.easeInCubic.transform(widget.routeAnimation.value);

              // 打开：从按钮位置（startOffset）以 0.28 比例 Q 弹飞向中心（过冲 1.05 -> 1.0）
              // 关闭：平滑模糊缩回按钮方向（1.0 -> 0.36）
              final double s = isClosing ? closeT : _springCtrl.value;
              final double scale = isClosing
                  ? (0.36 + 0.64 * closeT)
                  : (0.28 + 0.72 * s).clamp(0.22, 1.08);

              final double travelT = isClosing ? closeT : s.clamp(0.0, 1.15);
              final Offset curOffset = Offset(
                startOffset.dx * (1.0 - travelT),
                startOffset.dy * (1.0 - travelT),
              );

              final double blurProgress = isClosing
                  ? closeT
                  : Curves.easeOutQuad.transform(_blurCtrl.value);
              final double contentBlur = (1.0 - blurProgress) * 16.0;
              final double opacity = isClosing
                  ? closeT
                  : Curves.easeOut.transform((_blurCtrl.value * 2.6).clamp(0.0, 1.0));

              // 落定单向锁存：一旦弹簧与模糊平滑到位即切入真流体玻璃，绝不来回跳变；
              // 飞出态与落定态模糊度严格对齐（blur: 4.5），彻底消除顿感！
              if (!isClosing &&
                  !_settledLatch &&
                  _blurCtrl.value >= 0.92 &&
                  (_springCtrl.value - 1.0).abs() < 0.025) {
                _settledLatch = true;
              }
              final bool isSettled = !isClosing && _settledLatch;

              if (isSettled) {
                final double sx = 1.0 +
                    (_dragOffset.dx.abs() * 0.0032) -
                    (_dragOffset.dy.abs() * 0.0016);
                final double sy = 1.0 +
                    (_dragOffset.dy.abs() * 0.0032) -
                    (_dragOffset.dx.abs() * 0.0016);
                final Matrix4 jellyMatrix = Matrix4.identity()
                  ..translateByDouble(_dragOffset.dx, _dragOffset.dy, 0.0, 1.0)
                  ..scaleByDouble(sx, sy, 1.0, 1.0);

                return SizedBox(
                  width: targetW,
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: _handlePointerDown,
                    onPointerMove: _handlePointerMove,
                    onPointerUp: _handlePointerUp,
                    onPointerCancel: _handlePointerCancel,
                    child: AnimatedContainer(
                      duration: _dragOffset == Offset.zero
                          ? const Duration(milliseconds: 360)
                          : const Duration(milliseconds: 45),
                      curve: _dragOffset == Offset.zero
                          ? Curves.elasticOut
                          : Curves.easeOut,
                      transformAlignment: Alignment.center,
                      transform: jellyMatrix,
                      child: BackdropGroup(
                        child: GlassContainer(
                          useOwnLayer: true,
                          quality: GlassQuality.premium,
                          allowElevation: false,
                          width: targetW,
                          shape: const LiquidRoundedSuperellipse(borderRadius: 32),
                          clipBehavior: Clip.antiAlias,
                          settings: _steadyLiquidGlass,
                          child: GlassGlow(
                            glowColor: Colors.white.withValues(alpha: 0.24),
                            glowRadius: 1.15,
                            child: child!,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }

              return Transform.translate(
                offset: curOffset,
                child: Transform.scale(
                  scale: scale,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(32),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: (4.5 * blurProgress * opacity).clamp(0.01, 10.0),
                        sigmaY: (4.5 * blurProgress * opacity).clamp(0.01, 10.0),
                      ),
                      child: Opacity(
                        opacity: opacity,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0x4D1C1C1E),
                            borderRadius: BorderRadius.circular(32),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.18),
                              width: 0.8,
                            ),
                          ),
                          child: ImageFiltered(
                            enabled: contentBlur > 0.15,
                            imageFilter: ImageFilter.blur(
                              sigmaX: contentBlur.clamp(0.01, 14.0),
                              sigmaY: contentBlur.clamp(0.01, 14.0),
                            ),
                            child: child,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
            child: dialogBody,
          ),
        ),
      ),
    );
  }

  Widget _buildActionCapsules(BuildContext context) {
    if (widget.actions.length <= 2) {
      return Row(
        children: [
          for (int i = 0; i < widget.actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: _Ios26CapsuleButton(
                key: _actionKeys[i],
                action: widget.actions[i],
                isHovered: _hoveredActionIndex == i,
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < widget.actions.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _Ios26CapsuleButton(
            key: _actionKeys[i],
            action: widget.actions[i],
            isHovered: _hoveredActionIndex == i,
          ),
        ],
      ],
    );
  }

  void _invokeAction(BuildContext context, Ios26DialogAction<T> action) {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(action.result);
    action.onPressed?.call();
  }
}

class _Ios26CapsuleButton<T> extends StatelessWidget {
  final Ios26DialogAction<T> action;
  final bool isHovered;

  const _Ios26CapsuleButton({
    super.key,
    required this.action,
    required this.isHovered,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDestructive = action.isDestructive;
    final bool isPrimary = action.isPrimary;

    Color bgColor;
    Color textColor;
    FontWeight weight;

    if (isDestructive) {
      bgColor = isHovered
          ? const Color(0x66FF453A)
          : const Color(0x33FF453A);
      textColor = isHovered ? Colors.white : const Color(0xFFFF6961);
      weight = FontWeight.w700;
    } else if (isPrimary) {
      bgColor = isHovered
          ? Colors.white.withValues(alpha: 0.38)
          : Colors.white.withValues(alpha: 0.24);
      textColor = Colors.white;
      weight = FontWeight.w700;
    } else {
      bgColor = isHovered
          ? Colors.white.withValues(alpha: 0.28)
          : Colors.white.withValues(alpha: 0.13);
      textColor = Colors.white.withValues(alpha: isHovered ? 1.0 : 0.92);
      weight = FontWeight.w600;
    }

    return AnimatedScale(
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      scale: isHovered ? 1.03 : 1.0,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isHovered
                ? (isDestructive
                    ? const Color(0xAAFF6961)
                    : Colors.white.withValues(alpha: 0.45))
                : (isDestructive
                    ? const Color(0x4DFF6961)
                    : Colors.white.withValues(alpha: isPrimary ? 0.24 : 0.12)),
            width: isHovered ? 1.0 : 0.7,
          ),
          boxShadow: isHovered
              ? [
                  BoxShadow(
                    color: (isDestructive
                            ? const Color(0xFFFF453A)
                            : Colors.white)
                        .withValues(alpha: 0.22),
                    blurRadius: 14,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          action.label,
          style: TextStyle(
            color: textColor,
            fontSize: 15.5,
            fontWeight: weight,
            letterSpacing: 0.2,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
