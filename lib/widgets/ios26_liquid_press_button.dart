import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// iOS 26 流体玻璃按钮长按放大包装器（方案 A：配合外部 AdaptiveLiquidGlassLayer(blendAmount) 实现水珠融球）：
/// - 使用 RawGestureDetector + LongPressGestureRecognizer(duration: 200ms)：
///   1. 短按（< 200ms）：子按钮 TapGestureRecognizer 零延迟获胜，正常点击
///   2. 长按（>= 200ms）：LongPressGestureRecognizer 赢得手势竞技场，自动取消子按钮 onTap（松手绝不误触），
///      同时触发中度触感反馈 + 欠阻尼 Q 弹弹簧放大（1.0 -> 1.42x）
///   3. 松手或取消：必然回调 onLongPressEnd / onLongPressCancel，丝滑回弹至 1.0，绝不卡死！
class Ios26LiquidPressScale extends StatefulWidget {
  final Widget child;
  final double maxScale;
  final Duration holdDelay;

  const Ios26LiquidPressScale({
    super.key,
    required this.child,
    this.maxScale = 1.42,
    this.holdDelay = const Duration(milliseconds: 200),
  });

  @override
  State<Ios26LiquidPressScale> createState() => _Ios26LiquidPressScaleState();
}

class _Ios26LiquidPressScaleState extends State<Ios26LiquidPressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  static final SpringDescription _kSpring = SpringDescription(
    mass: 1.0,
    stiffness: 220.0,
    damping: 2.0 * 0.65 * math.sqrt(220.0), // 柔和细腻慢动作 Q 弹果冻弹簧
  );

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController.unbounded(vsync: this, value: 1.0);
  }

  void _animateTo(double target) {
    if (!mounted) return;
    _ctrl.animateWith(
      SpringSimulation(_kSpring, _ctrl.value, target, _ctrl.velocity),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(duration: widget.holdDelay),
          (LongPressGestureRecognizer instance) {
            instance
              ..onLongPressStart = (_) {
                HapticFeedback.mediumImpact();
                _animateTo(widget.maxScale);
              }
              ..onLongPressEnd = (_) {
                _animateTo(1.0);
              }
              ..onLongPressCancel = () {
                _animateTo(1.0);
              };
          },
        ),
      },
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) {
          final s = _ctrl.value.clamp(0.88, 1.65);
          return Transform.scale(
            scale: s,
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}
