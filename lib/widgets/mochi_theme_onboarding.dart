import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../src/shader_loader.dart';
import 'ios26_liquid_press_button.dart';

/// 启动时静默预加载 3D 水晶图标着色器与双 16-bit SDF 纹理，确保向导首帧 0 延迟满帧呈现
Future<void> precacheMochi3DGlassShader() async {
  await Future.wait<Object?>([
    _Interactive3DGlassModelState.ensureProgramLoaded(),
    _Icon3DSdfTextureCache.ensureLoaded(),
  ]);
}

/// Mochi 同款安卓原生 X 轴线性马达细腻触感引擎（含 24ms 防糊节流 + 鸿蒙/热更无缝兜底）
class MochiFineHaptics {
  MochiFineHaptics._();

  static const MethodChannel _channel =
      MethodChannel('dev.ghn.ui/haptics');

  static int _lastTickMs = 0;
  static int _lastSoftMs = 0;
  static bool _nativeAvailable = true;

  /// 清脆线性马达刻度微震（CLOCK_TICK，用于手写收笔提笔、戳动徽章、刻度切换）
  static Future<void> tick() async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastTickMs < 24) return;
    _lastTickMs = now;
    if (_nativeAvailable) {
      try {
        await _channel.invokeMethod<bool>('tick');
        return;
      } on MissingPluginException {
        _nativeAvailable = false;
      } catch (_) {}
    }
    await HapticFeedback.selectionClick();
  }

  /// 极轻丝绒摩擦微震（TEXT_HANDLE_MOVE，用于文字高斯聚焦落定、连笔转折、圆环蓄力）
  static Future<void> softTick() async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastSoftMs < 32) return;
    _lastSoftMs = now;
    if (_nativeAvailable) {
      try {
        await _channel.invokeMethod<bool>('softTick');
        return;
      } on MissingPluginException {
        _nativeAvailable = false;
      } catch (_) {}
    }
    await HapticFeedback.selectionClick();
  }

  /// 轻盈按键点击触感（CONTEXT_CLICK）
  static Future<void> contextClick() async {
    if (_nativeAvailable) {
      try {
        await _channel.invokeMethod<bool>('contextClick');
        return;
      } on MissingPluginException {
        _nativeAvailable = false;
      } catch (_) {}
    }
    await HapticFeedback.lightImpact();
  }

  /// 扎实双脉冲确认震动（CONFIRM，用于主题选定与准备就绪圆环闭合爆开瞬间）
  static Future<void> confirm() async {
    if (_nativeAvailable) {
      try {
        await _channel.invokeMethod<bool>('confirm');
        return;
      } on MissingPluginException {
        _nativeAvailable = false;
      } catch (_) {}
    }
    await HapticFeedback.mediumImpact();
  }
}

/// MochiBlurText：文字或颜色变化时，旧文本高斯散焦淡出，新文本由模糊收束聚焦浮现
class MochiBlurText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final TextAlign textAlign;
  final Duration duration;
  final bool hapticOnChange;

  const MochiBlurText(
    this.text, {
    super.key,
    required this.style,
    this.textAlign = TextAlign.center,
    this.duration = const Duration(milliseconds: 280),
    this.hapticOnChange = false,
  });

  @override
  State<MochiBlurText> createState() => _MochiBlurTextState();
}

class _MochiBlurTextState extends State<MochiBlurText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  String? _outgoingText;
  TextStyle? _outgoingStyle;
  late String _currentText;

  @override
  void initState() {
    super.initState();
    _currentText = widget.text;
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant MochiBlurText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _outgoingText = _currentText;
      _outgoingStyle = oldWidget.style;
      _currentText = widget.text;
      if (widget.hapticOnChange) {
        MochiFineHaptics.softTick();
      }
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final double t = Curves.easeOutCubic.transform(_ctrl.value);
        final double inBlur = (1.0 - t) * 7.5;
        final double outBlur = t * 7.5;
        final bool outBlurActive = outBlur > 0.22;
        final bool inBlurActive = inBlur > 0.22;

        return Stack(
          alignment: Alignment.center,
          children: [
            if (_outgoingText != null && t < 0.99)
              ImageFiltered(
                enabled: outBlurActive,
                imageFilter: ImageFilter.blur(
                  sigmaX: outBlurActive ? outBlur.clamp(0.01, 10.0) : 0.0,
                  sigmaY: outBlurActive ? outBlur.clamp(0.01, 10.0) : 0.0,
                ),
                child: Opacity(
                  opacity: (1.0 - t).clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: lerpDouble(1.0, 0.94, t)!,
                    child: RepaintBoundary(
                      child: Text(
                        _outgoingText!,
                        style: _outgoingStyle ?? widget.style,
                        textAlign: widget.textAlign,
                      ),
                    ),
                  ),
                ),
              ),
            ImageFiltered(
              enabled: inBlurActive,
              imageFilter: ImageFilter.blur(
                sigmaX: inBlurActive ? inBlur.clamp(0.01, 10.0) : 0.0,
                sigmaY: inBlurActive ? inBlur.clamp(0.01, 10.0) : 0.0,
              ),
              child: Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: lerpDouble(1.04, 1.0, t)!,
                  child: RepaintBoundary(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 240),
                      style: widget.style,
                      child: Text(
                        _currentText,
                        textAlign: widget.textAlign,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ─────────────────── 1:1 移植 Mochi HelloInk.kt 逐笔手写引擎 ───────────────────

class _InkWord {
  final List<Path> strokes;
  final List<List<ui.PathMetric>> cachedMetrics;
  final List<double> lengths;
  final List<double> durations;
  final List<double> starts;
  final double gap;
  final double end;
  final Rect box;
  final bool lift;
  final Cubic easing;

  _InkWord._({
    required this.strokes,
    required this.cachedMetrics,
    required this.lengths,
    required this.durations,
    required this.starts,
    required this.gap,
    required this.end,
    required this.box,
    required this.lift,
    required this.easing,
  });

  factory _InkWord.parse(List<String> rawPaths, Rect box, {required bool lift}) {
    final List<Path> strokes = rawPaths.map(_parseSimpleSvgPath).toList();
    final List<List<ui.PathMetric>> cachedMetrics =
        strokes.map((p) => p.computeMetrics().toList(growable: false)).toList();
    final List<double> lengths = cachedMetrics.map((metrics) {
      double total = 0.0;
      for (final m in metrics) {
        total += m.length;
      }
      return total;
    }).toList();

    final List<double> durations = List<double>.generate(
      strokes.length,
      (i) => lift ? (90.0 + lengths[i] * 1.35) : (120.0 + lengths[i] * 1.55),
    );
    final double gap = lift ? 42.0 : 0.0;
    final List<double> starts = List<double>.filled(strokes.length, 0.0);
    double acc = 0.0;
    for (int i = 0; i < strokes.length; i++) {
      starts[i] = acc;
      acc += durations[i] + gap;
    }
    final double end = starts.last + durations.last;
    final Cubic easing = lift
        ? const Cubic(0.30, 0.15, 0.35, 1.0)
        : const Cubic(0.32, 0.12, 0.50, 0.90);

    return _InkWord._(
      strokes: strokes,
      cachedMetrics: cachedMetrics,
      lengths: lengths,
      durations: durations,
      starts: starts,
      gap: gap,
      end: end,
      box: box,
      lift: lift,
      easing: easing,
    );
  }

  double written(int index, double clockMs) {
    final double t =
        ((clockMs - starts[index]) / durations[index]).clamp(0.0, 1.0);
    return lengths[index] * easing.transform(t);
  }

  static Path _parseSimpleSvgPath(String d) {
    final Path path = Path();
    final RegExp tokenRe = RegExp(r'[MLC]|-?\d+(?:\.\d+)?');
    final List<String> tokens =
        tokenRe.allMatches(d).map((m) => m.group(0)!).toList();
    int i = 0;
    String cmd = '';
    while (i < tokens.length) {
      final String tk = tokens[i];
      if (tk == 'M' || tk == 'L' || tk == 'C') {
        cmd = tk;
        i++;
        continue;
      }
      if (cmd == 'M') {
        final double x = double.parse(tokens[i]);
        final double y = double.parse(tokens[i + 1]);
        path.moveTo(x, y);
        i += 2;
      } else if (cmd == 'L') {
        final double x = double.parse(tokens[i]);
        final double y = double.parse(tokens[i + 1]);
        path.lineTo(x, y);
        i += 2;
      } else if (cmd == 'C') {
        final double x1 = double.parse(tokens[i]);
        final double y1 = double.parse(tokens[i + 1]);
        final double x2 = double.parse(tokens[i + 2]);
        final double y2 = double.parse(tokens[i + 3]);
        final double x = double.parse(tokens[i + 4]);
        final double y = double.parse(tokens[i + 5]);
        path.cubicTo(x1, y1, x2, y2, x, y);
        i += 6;
      } else {
        i++;
      }
    }
    return path;
  }
}

/// Mochi HelloInk.kt 同款「你好」↔「hello」逐笔手写连笔动画 + 落笔粗细回弹 + 提笔线性马达微震
class MochiHandwrittenGreeting extends StatefulWidget {
  final Color color;
  final bool active;

  const MochiHandwrittenGreeting({
    super.key,
    required this.color,
    this.active = true,
  });

  @override
  State<MochiHandwrittenGreeting> createState() =>
      _MochiHandwrittenGreetingState();
}

class _MochiHandwrittenGreetingState extends State<MochiHandwrittenGreeting>
    with TickerProviderStateMixin {
  static final _InkWord _nihao = _InkWord.parse(
    const [
      // 你 (7 笔)
      'M30,8 C26,22 18,34 8,44',
      'M21,30 L21,94',
      'M52,8 C49,18 44,26 38,32',
      'M44,22 L86,22 C84,30 80,36 76,40',
      'M64,34 L64,88 C64,94 60,95 54,90',
      'M48,52 C45,62 40,70 34,76',
      'M78,52 C84,60 88,68 90,74',
      // 好 (6 笔)
      'M130,8 C126,30 120,48 116,58 C128,66 140,78 148,90',
      'M142,30 C140,56 130,78 114,92',
      'M110,46 L152,42',
      'M160,18 L192,16 C186,26 180,32 174,38',
      'M176,38 L176,88 C176,94 172,96 166,92',
      'M156,58 L200,54',
    ],
    const Rect.fromLTRB(0, 0, 208, 102),
    lift: true,
  );

  static final _InkWord _hello = _InkWord.parse(
    const [
      // h
      'M14,104 C34,92 56,62 58,38 C60,18 50,12 44,16 C36,22 34,60 33,104 C38,84 48,72 58,72 C68,72 70,82 70,92 C70,100 72,104 80,103',
      // e
      'M80,103 C92,101 106,92 108,82 C110,72 100,68 94,72 C86,78 86,98 100,103 C112,107 124,98 132,86',
      // l
      'M132,86 C142,70 152,48 152,32 C152,18 144,14 140,18 C134,26 132,64 134,90 C135,100 140,104 148,102',
      // l
      'M148,102 C160,98 170,72 174,50 C177,32 172,16 166,18 C160,22 158,62 160,88 C161,100 168,104 176,100',
      // o
      'M176,100 C184,96 186,84 196,76 C206,70 218,74 218,88 C218,100 206,106 198,102 C190,98 190,82 202,76 C212,72 222,76 232,70',
    ],
    const Rect.fromLTRB(6, 6, 240, 112),
    lift: false,
  );

  static final List<_InkWord> _words = [_nihao, _hello];

  late final AnimationController _clockCtrl;
  late final AnimationController _fadeCtrl;
  int _wordIndex = 0;
  int _runToken = 0;

  @override
  void initState() {
    super.initState();
    _clockCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
      value: 1.0,
    );
    _startLoop();
  }

  Future<void> _animateClockTo(double targetMs, int durationMs, int token) async {
    if (!mounted || token != _runToken || durationMs <= 0) return;
    final double from = _clockCtrl.value;
    final AnimationController step = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: durationMs),
    );
    step.addListener(() {
      if (mounted && token == _runToken) {
        _clockCtrl.value = lerpDouble(from, targetMs, step.value)!;
      }
    });
    try {
      await step.forward();
    } finally {
      step.dispose();
    }
  }

  Future<void> _startLoop() async {
    final int token = ++_runToken;
    await Future<void>.delayed(const Duration(milliseconds: 480));
    while (mounted && token == _runToken) {
      for (int wIdx = 0; wIdx < _words.length; wIdx++) {
        if (!mounted || token != _runToken) return;
        final _InkWord word = _words[wIdx];
        setState(() => _wordIndex = wIdx);
        _fadeCtrl.value = 1.0;
        _clockCtrl.value = 0.0;

        for (int s = 0; s < word.strokes.length; s++) {
          if (!mounted || token != _runToken) return;
          final double end = word.starts[s] + word.durations[s];
          await _animateClockTo(end, word.durations[s].round(), token);
          if (!mounted || token != _runToken) return;

          if (widget.active) {
            if (word.lift || s == word.strokes.length - 1) {
              // 每笔提笔（你好 13 笔）与 hello 结笔瞬间触发清脆线性马达微震
              MochiFineHaptics.tick();
            } else {
              // 英文连笔字母转折处给予极轻丝绒摩擦感
              MochiFineHaptics.softTick();
            }
          }

          if (word.lift && s < word.strokes.length - 1) {
            await _animateClockTo(end + word.gap, word.gap.round(), token);
          }
        }

        // 写完停留 1450ms（期间驱动整词缩放回弹）
        await _animateClockTo(word.end + 1450.0, 1450, token);
        if (!mounted || token != _runToken) return;

        // 460ms 高斯散焦柔化渐隐切换下一词
        await _fadeCtrl.reverse(from: 1.0);
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }
    }
  }

  @override
  void dispose() {
    _runToken++;
    _clockCtrl.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  static double _wordBounce(double afterMs) {
    if (afterMs < 0.0) return 0.0;
    return 0.045 * math.exp(-afterMs / 210.0) * math.sin(afterMs / 62.0);
  }

  @override
  Widget build(BuildContext context) {
    final _InkWord word = _words[_wordIndex];
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_clockCtrl, _fadeCtrl]),
        builder: (context, _) {
          final double fade = Curves.fastOutSlowIn.transform(_fadeCtrl.value);
          final double scale =
              (1.0 + _wordBounce(_clockCtrl.value - word.end)) *
                  (0.94 + 0.06 * fade);
          // Mochi HelloInk 标志性墨迹高斯散焦消融：书写期间 fade==1 零模糊开销，消融阶段化为 11.5dp 柔光墨雾
          final double dissolveBlur = ((1.0 - fade) * 11.5).clamp(0.0, 11.5);
          final bool blurActive = dissolveBlur > 0.22;

          return ImageFiltered(
            enabled: blurActive,
            imageFilter: ImageFilter.blur(
              sigmaX: blurActive ? dissolveBlur : 0.0,
              sigmaY: blurActive ? dissolveBlur : 0.0,
            ),
            child: Opacity(
              opacity: fade.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: scale,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _HandwrittenInkPainter(
                      word: word,
                      clockMs: _clockCtrl.value,
                      color: widget.color,
                    ),
                    size: const Size(double.infinity, 92),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HandwrittenInkPainter extends CustomPainter {
  final _InkWord word;
  final double clockMs;
  final Color color;

  const _HandwrittenInkPainter({
    required this.word,
    required this.clockMs,
    required this.color,
  });

  static double _strokeBounce(double afterMs, double amount) {
    if (afterMs < 0.0 || afterMs > 520.0) return 0.0;
    return amount * math.exp(-afterMs / 150.0) * math.sin(afterMs / 46.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double k = math.min(
      size.width / word.box.width,
      size.height / word.box.height,
    );
    final double dx =
        (size.width - word.box.width * k) * 0.5 - word.box.left * k;
    final double dy =
        (size.height - word.box.height * k) * 0.5 - word.box.top * k;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(k, k);

    final Paint haloPaint = Paint()
      ..color = color.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final Paint inkPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (int i = 0; i < word.strokes.length; i++) {
      final double totalLen = word.lengths[i];
      final double len = word.written(i, clockMs);
      if (len <= 0.0) break;

      final Path drawTarget;
      if (len >= totalLen - 0.05) {
        // 已写完的笔画直接复用原始 Path，0 PathMetric 计算与 0 内存分配！
        drawTarget = word.strokes[i];
      } else {
        final Path partial = Path();
        double remaining = len;
        for (final metric in word.cachedMetrics[i]) {
          if (remaining <= 0.0) break;
          final double take = math.min(remaining, metric.length);
          partial.addPath(metric.extractPath(0.0, take), Offset.zero);
          remaining -= take;
        }
        drawTarget = partial;
      }

      final double doneAt = word.starts[i] + word.durations[i];
      final double strokeW = 7.0 *
          (1.0 + _strokeBounce(clockMs - doneAt, word.lift ? 0.12 : 0.28));

      haloPaint.strokeWidth = strokeW * 1.75;
      inkPaint.strokeWidth = strokeW;
      canvas.drawPath(drawTarget, haloPaint);
      canvas.drawPath(drawTarget, inkPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HandwrittenInkPainter oldDelegate) {
    return oldDelegate.clockMs != clockMs ||
        oldDelegate.word != word ||
        oldDelegate.color != color;
  }
}

// ─────────────────── 可复用「经典 vs 极光」双微缩手机实时选择器 ───────────────────

class MochiDualThemeCards extends StatelessWidget {
  final String selectedThemeId;
  final ValueChanged<String> onSelect;

  const MochiDualThemeCards({
    super.key,
    required this.selectedThemeId,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final bool isAurora = selectedThemeId == 'aurora';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _SingleThemePhoneOption(
            label: '经典',
            subtitle: '沉浸纯黑',
            selected: !isAurora,
            accentColor: const Color(0xFF0A84FF),
            onTap: () {
              if (isAurora) {
                MochiFineHaptics.confirm();
                onSelect('default');
              } else {
                MochiFineHaptics.tick();
              }
            },
            preview: const _ClassicMiniPhonePreview(),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: _SingleThemePhoneOption(
            label: '极光',
            subtitle: '星夜樱花',
            selected: isAurora,
            accentColor: const Color(0xFFFF6B9E),
            onTap: () {
              if (!isAurora) {
                MochiFineHaptics.confirm();
                onSelect('aurora');
              } else {
                MochiFineHaptics.tick();
              }
            },
            preview: const _AuroraMiniPhonePreview(),
          ),
        ),
      ],
    );
  }
}

class _SingleThemePhoneOption extends StatefulWidget {
  final String label;
  final String subtitle;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;
  final Widget preview;

  const _SingleThemePhoneOption({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.accentColor,
    required this.onTap,
    required this.preview,
  });

  @override
  State<_SingleThemePhoneOption> createState() =>
      _SingleThemePhoneOptionState();
}

class _SingleThemePhoneOptionState extends State<_SingleThemePhoneOption>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressCtrl;

  @override
  void initState() {
    super.initState();
    _pressCtrl = AnimationController.unbounded(vsync: this, value: 1.0);
  }

  @override
  void didUpdateWidget(covariant _SingleThemePhoneOption oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.selected && widget.selected) {
      // 选中瞬间给一次 Q 弹微回弹（Mochi Bounce 档位）
      _pressCtrl.animateWith(
        SpringSimulation(
          const SpringDescription(mass: 1.0, stiffness: 360.0, damping: 18.0),
          0.95,
          1.0,
          1.2,
        ),
      );
    }
  }

  @override
  void dispose() {
    _pressCtrl.dispose();
    super.dispose();
  }

  void _onDown() {
    _pressCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 600.0, damping: 36.0),
        _pressCtrl.value,
        0.955,
        0.0,
      ),
    );
  }

  void _onUpOrCancel() {
    _pressCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 380.0, damping: 20.0),
        _pressCtrl.value,
        1.0,
        0.0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final LiquidRoundedSuperellipse outerShape =
        const LiquidRoundedSuperellipse(borderRadius: 30);
    final LiquidRoundedSuperellipse innerShape =
        const LiquidRoundedSuperellipse(borderRadius: 26);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _onDown(),
      onTapUp: (_) {
        _onUpOrCancel();
        widget.onTap();
      },
      onTapCancel: _onUpOrCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _pressCtrl,
            builder: (context, child) {
              return Transform.scale(
                scale: _pressCtrl.value.clamp(0.88, 1.08),
                child: child,
              );
            },
            child: AspectRatio(
              aspectRatio: 0.57,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.all(3.5),
                decoration: ShapeDecoration(
                  shape: outerShape,
                  color: Colors.transparent,
                  shadows: widget.selected
                      ? [
                          BoxShadow(
                            color: widget.accentColor.withValues(alpha: 0.28),
                            blurRadius: 22,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: CustomPaint(
                  foregroundPainter: _G2SelectionBorderPainter(
                    shape: outerShape,
                    color: widget.selected
                        ? widget.accentColor
                        : Colors.white.withValues(alpha: 0.14),
                    strokeWidth: widget.selected ? 2.4 : 1.1,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(2.5),
                    child: ClipPath(
                      clipper: ShapeBorderClipper(shape: innerShape),
                      child: widget.preview,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            widget.label,
            style: TextStyle(
              color: widget.selected
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.78),
              fontSize: 16,
              fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            widget.subtitle,
            style: TextStyle(
              color: widget.selected
                  ? widget.accentColor
                  : Colors.white.withValues(alpha: 0.42),
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 9),
          _MochiSelectionCheckCircle(
            selected: widget.selected,
            color: widget.accentColor,
          ),
        ],
      ),
    );
  }
}

class _G2SelectionBorderPainter extends CustomPainter {
  final LiquidShape shape;
  final Color color;
  final double strokeWidth;

  const _G2SelectionBorderPainter({
    required this.shape,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Rect bounds = (Offset.zero & size).deflate(strokeWidth * 0.5);
    canvas.drawPath(
      shape.getOuterPath(bounds),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
  }

  @override
  bool shouldRepaint(covariant _G2SelectionBorderPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.shape != shape;
  }
}

class _MochiSelectionCheckCircle extends StatelessWidget {
  final bool selected;
  final Color color;

  const _MochiSelectionCheckCircle({
    required this.selected,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 24,
      height: 24,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected
                    ? color
                    : Colors.white.withValues(alpha: 0.24),
                width: 1.6,
              ),
            ),
          ),
          AnimatedScale(
            scale: selected ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 280),
            curve: Curves.elasticOut,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 15,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 左卡微缩界面：经典纯黑 OLED + 标准 iOS 分组列表 + 悬浮流体底栏
class _ClassicMiniPhonePreview extends StatelessWidget {
  const _ClassicMiniPhonePreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF000000),
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 顶部状态栏 + 灵动岛
          Row(
            children: [
              Text(
                '9:41',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 7.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                width: 32,
                height: 8,
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1E),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                    width: 0.5,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                width: 13,
                height: 6.5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.55),
                    width: 0.7,
                  ),
                ),
                padding: const EdgeInsets.all(1),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(0.8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          const Text(
            'GHN UI',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 9),
          // 分组卡片 1（标准 iOS Inset Grouped）
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1C1C1E),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.08),
                width: 0.5,
              ),
            ),
            child: Column(
              children: [
                const _MiniSettingRow(
                  icon: Icons.water_drop_rounded,
                  tileColor: Color(0xFF0A84FF),
                  label: '流体玻璃',
                  trailing: _MiniSwitch(on: true, activeColor: Color(0xFF30D158)),
                ),
                const SizedBox(height: 7),
                _MiniSettingRow(
                  icon: Icons.blur_on_rounded,
                  tileColor: const Color(0xFF5E5CE6),
                  label: '渐进模糊',
                  trailing: Text(
                    '120Hz',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45),
                      fontSize: 8.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                _MiniSettingRow(
                  icon: Icons.tune_rounded,
                  tileColor: const Color(0xFF30D158),
                  label: '水珠滑块',
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    size: 13,
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // 分组卡片 2（滑块条示意）
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1C1C1E),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.07),
                width: 0.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _MiniSettingRow(
                  icon: Icons.dark_mode_rounded,
                  tileColor: Color(0xFF3A3A3C),
                  label: '纯黑 OLED',
                  trailing: _MiniSwitch(on: true, activeColor: Color(0xFF0A84FF)),
                ),
                const SizedBox(height: 8),
                Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 3.5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: 0.65,
                      child: Container(
                        height: 3.5,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A84FF),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Align(
                      alignment: const Alignment(0.28, 0),
                      child: Container(
                        width: 14,
                        height: 8.5,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Spacer(),
          // 悬浮液态底栏示意
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
                width: 0.6,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    Icons.grid_view_rounded,
                    size: 10.5,
                    color: Color(0xFF0A84FF),
                  ),
                ),
                Icon(Icons.tune_rounded,
                    size: 10.5, color: Colors.white.withValues(alpha: 0.45)),
                Icon(Icons.layers_rounded,
                    size: 10.5, color: Colors.white.withValues(alpha: 0.45)),
                Icon(Icons.palette_rounded,
                    size: 10.5, color: Colors.white.withValues(alpha: 0.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 右卡微缩界面：星夜极光靛蓝 + 樱花粉点缀 + 悬浮液态底栏
class _AuroraMiniPhonePreview extends StatelessWidget {
  const _AuroraMiniPhonePreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF1D235C),
            Color(0xFF11153B),
          ],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 顶部状态栏 + 灵动岛
          Row(
            children: [
              Text(
                '9:41',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 7.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                width: 32,
                height: 8,
                decoration: BoxDecoration(
                  color: const Color(0xFF2B3278),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: const Color(0xFFFF86B0).withValues(alpha: 0.35),
                    width: 0.5,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                width: 13,
                height: 6.5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(
                    color: const Color(0xFFFF9EC0).withValues(alpha: 0.65),
                    width: 0.7,
                  ),
                ),
                padding: const EdgeInsets.all(1),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF86B0),
                    borderRadius: BorderRadius.circular(0.8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          const Text(
            'GHN UI',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 9),
          // 极光卡片 1
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF252C70).withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: const Color(0xFFFF86B0).withValues(alpha: 0.34),
                width: 0.65,
              ),
            ),
            child: Column(
              children: [
                const _MiniSettingRow(
                  icon: Icons.water_drop_rounded,
                  tileColor: Color(0xFFFF5D8F),
                  label: '流体玻璃',
                  trailing: _MiniSwitch(on: true, activeColor: Color(0xFFFF5D8F)),
                ),
                const SizedBox(height: 7),
                _MiniSettingRow(
                  icon: Icons.blur_on_rounded,
                  tileColor: const Color(0xFF818CF8),
                  label: '渐进模糊',
                  trailing: Text(
                    '120Hz',
                    style: TextStyle(
                      color: const Color(0xFFFF9EC0).withValues(alpha: 0.85),
                      fontSize: 8.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                _MiniSettingRow(
                  icon: Icons.tune_rounded,
                  tileColor: const Color(0xFFF472B6),
                  label: '水珠滑块',
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    size: 13,
                    color: const Color(0xFFFF9EC0).withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // 极光卡片 2
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF252C70).withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.10),
                width: 0.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _MiniSettingRow(
                  icon: Icons.auto_awesome_rounded,
                  tileColor: Color(0xFFFF5D8F),
                  label: '星夜极光',
                  trailing: _MiniSwitch(on: true, activeColor: Color(0xFFFF5D8F)),
                ),
                const SizedBox(height: 8),
                Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 3.5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: 0.72,
                      child: Container(
                        height: 3.5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF5D8F),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Align(
                      alignment: const Alignment(0.42, 0),
                      child: Container(
                        width: 14,
                        height: 8.5,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Spacer(),
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF2C3482).withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFFF86B0).withValues(alpha: 0.42),
                width: 0.65,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF5D8F).withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    Icons.grid_view_rounded,
                    size: 10.5,
                    color: Color(0xFFFF86B0),
                  ),
                ),
                Icon(Icons.tune_rounded,
                    size: 10.5, color: Colors.white.withValues(alpha: 0.55)),
                Icon(Icons.layers_rounded,
                    size: 10.5, color: Colors.white.withValues(alpha: 0.55)),
                Icon(Icons.palette_rounded,
                    size: 10.5, color: Colors.white.withValues(alpha: 0.55)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniSettingRow extends StatelessWidget {
  final IconData icon;
  final Color tileColor;
  final String label;
  final Widget trailing;

  const _MiniSettingRow({
    required this.icon,
    required this.tileColor,
    required this.label,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 17,
          height: 17,
          decoration: BoxDecoration(
            color: tileColor,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Icon(icon, size: 10.5, color: Colors.white),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        trailing,
      ],
    );
  }
}

class _MiniSwitch extends StatelessWidget {
  final bool on;
  final Color activeColor;

  const _MiniSwitch({
    required this.on,
    required this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 14,
      padding: const EdgeInsets.all(1.6),
      decoration: BoxDecoration(
        color: on ? activeColor : Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(7),
      ),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: 10.8,
        height: 10.8,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

// ─────────────────── 全屏 3 步式 Mochi 首次主题向导浮层 ───────────────────

class MochiThemeOnboardingOverlay extends StatefulWidget {
  final String initialThemeId;
  final ValueChanged<String> onPreviewThemeChanged;
  final ValueChanged<String> onFinish;
  final VoidCallback onSkip;

  final ValueChanged<bool>? onFullyOpaqueChanged;

  /// 可选配置自定义双图标透明底 PNG/WebP 资产路径；不传则使用内置过程式 3D 水晶徽章
  static void configure3DIconAssets({
    String? primaryAsset,
    String? secondaryAsset,
  }) {
    _Icon3DSdfTextureCache.configureAssets(
      primaryAsset: primaryAsset,
      secondaryAsset: secondaryAsset,
    );
  }

  /// 提前在后台预热 3D 折射着色器与双图标 16 位欧氏距离场（SDF）纹理（约 5ms，二次打开 0ms）
  static void prewarm3DAssets() {
    unawaited(_Icon3DSdfTextureCache.ensureLoaded());
    unawaited(_Interactive3DGlassModelState.ensureProgramLoaded());
  }

  const MochiThemeOnboardingOverlay({
    super.key,
    required this.initialThemeId,
    required this.onPreviewThemeChanged,
    required this.onFinish,
    required this.onSkip,
    this.onFullyOpaqueChanged,
  });

  @override
  State<MochiThemeOnboardingOverlay> createState() =>
      _MochiThemeOnboardingOverlayState();
}

class _MochiThemeOnboardingOverlayState
    extends State<MochiThemeOnboardingOverlay> with TickerProviderStateMixin {
  static const int _pageCount = 3;

  // 整层进退场弹簧（0.92x -> 1.0x + 24dp 模糊收束 + 44dp G2 圆角展开）
  late final AnimationController _layerOpenCtrl;
  // 跨页视差模糊滑动弹簧
  late final AnimationController _pagerCtrl;
  // 每页内部元素 70ms 错峰高斯显影时间轴
  late final List<AnimationController> _staggerCtrls;

  int _step = 0;
  late String _draftThemeId;
  bool? _welcomeShowcaseAurora;
  bool _isClosing = false;
  bool _reportedFullyOpaque = false;

  @override
  void initState() {
    super.initState();
    MochiThemeOnboardingOverlay.prewarm3DAssets();
    _draftThemeId = widget.initialThemeId == 'aurora' ? 'aurora' : 'default';

    _layerOpenCtrl = AnimationController.unbounded(vsync: this, value: 0.0)
      ..addListener(_checkOpaqueState);
    _pagerCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _staggerCtrls = List<AnimationController>.generate(
      _pageCount,
      (_) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 920),
      ),
    );

    _layerOpenCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 260.0, damping: 24.0),
        0.0,
        1.0,
        0.0,
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 140), () {
      if (mounted) {
        _staggerCtrls[0].forward(from: 0.0);
      }
    });
  }

  void _checkOpaqueState() {
    final bool nowOpaque = !_isClosing && _layerOpenCtrl.value >= 0.985;
    if (nowOpaque != _reportedFullyOpaque) {
      _reportedFullyOpaque = nowOpaque;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.onFullyOpaqueChanged?.call(_reportedFullyOpaque);
        }
      });
    }
  }

  @override
  void dispose() {
    _layerOpenCtrl.dispose();
    _pagerCtrl.dispose();
    for (final c in _staggerCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _effectiveVisualAurora =>
      (_step == 0 && _welcomeShowcaseAurora != null)
          ? _welcomeShowcaseAurora!
          : (_draftThemeId == 'aurora');

  Color get _accentColor => _effectiveVisualAurora
      ? const Color(0xFFFF5D8F)
      : const Color(0xFF0A84FF);

  void _goToStep(int nextStep) {
    if (_isClosing || nextStep < 0 || nextStep >= _pageCount || nextStep == _step) {
      return;
    }
    MochiFineHaptics.contextClick();
    setState(() => _step = nextStep);
    _pagerCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 215.0, damping: 26.8),
        _pagerCtrl.value,
        nextStep.toDouble(),
        _pagerCtrl.velocity.clamp(-4.0, 4.0),
      ),
    );
    _staggerCtrls[nextStep].forward(from: 0.0);
    Future<void>.delayed(const Duration(milliseconds: 180), () {
      if (mounted && !_isClosing) {
        MochiFineHaptics.softTick();
      }
    });
  }

  Future<void> _closeWithCallback(VoidCallback done) async {
    if (_isClosing) return;
    _isClosing = true;
    if (_reportedFullyOpaque) {
      _reportedFullyOpaque = false;
      widget.onFullyOpaqueChanged?.call(false);
    }
    MochiFineHaptics.confirm();
    await _layerOpenCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 320.0, damping: 35.8),
        _layerOpenCtrl.value.clamp(0.0, 1.05),
        0.0,
        0.0,
      ),
    );
    if (mounted) {
      done();
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bool isAurora = _effectiveVisualAurora;

    return Material(
      type: MaterialType.transparency,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_step > 0) {
            _goToStep(_step - 1);
          } else {
            _closeWithCallback(widget.onSkip);
          }
        },
        child: AnimatedBuilder(
        animation: _layerOpenCtrl,
        builder: (context, child) {
          final double p = _layerOpenCtrl.value.clamp(0.0, 1.06);
          final double pc = p.clamp(0.0, 1.0);
          final double scale = 0.93 + 0.07 * p;
          final double corner = (1.0 - pc) * 38.0;
          final double layerBlur = ((1.0 - pc) * 16.0).clamp(0.0, 16.0);
          final bool blurLayer = layerBlur > 0.32;

          Widget content = child!;
          if (corner > 0.6) {
            content = ClipRRect(
              borderRadius: BorderRadius.circular(corner),
              child: content,
            );
          }

          return ImageFiltered(
            enabled: blurLayer,
            imageFilter: ImageFilter.blur(
              sigmaX: blurLayer ? layerBlur : 0.0,
              sigmaY: blurLayer ? layerBlur : 0.0,
            ),
            child: Opacity(
              opacity: pc,
              child: Transform.scale(
                scale: scale,
                child: content,
              ),
            ),
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 360),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isAurora
                  ? const [Color(0xFF0E112D), Color(0xFF060712)]
                  : const [Color(0xFF08080A), Color(0xFF000000)],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                // 顶栏：零离屏采样高帧率 G2 胶囊玻璃按钮（满血 120Hz）
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        _MochiTopIconReveal(
                          visible: _step > 0,
                          child: _FastMochiTopIconButton(
                            icon: Icons.arrow_back_ios_new_rounded,
                            iconSize: 17,
                            onTap: () => _goToStep(_step - 1),
                          ),
                        ),
                        const Spacer(),
                        _MochiTopIconReveal(
                          visible: _step < _pageCount - 1,
                          child: _FastMochiTopIconButton(
                            icon: Icons.close_rounded,
                            iconSize: 20,
                            onTap: () => _closeWithCallback(widget.onSkip),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 主舞台：120Hz 满帧硬件图层视差推拉（移除全屏双份实时高斯 FBO 重分配，零掉帧）
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final double width = constraints.maxWidth;
                      return ClipRect(
                        child: AnimatedBuilder(
                          animation: _pagerCtrl,
                          builder: (context, _) {
                            return Stack(
                              children: List.generate(_pageCount, (i) {
                                final double d = i - _pagerCtrl.value;
                                if (d.abs() > 1.05 && (i - _step).abs() > 1) {
                                  return const SizedBox.shrink();
                                }

                                final double tx =
                                    d >= 0.0 ? d * width : d * width * 0.28;
                                final double sc = d >= 0.0
                                    ? (1.0 - d * 0.04).clamp(0.92, 1.0)
                                    : (1.0 + d * 0.06).clamp(0.88, 1.0);
                                final double alpha = d >= 0.0
                                    ? (1.0 - d * 0.90).clamp(0.0, 1.0)
                                    : (1.0 + d * 1.15).clamp(0.0, 1.0);
                                final double pageBlur =
                                    (d.abs() * 9.0).clamp(0.0, 9.0);
                                final bool blurPage = pageBlur > 0.28;

                                return IgnorePointer(
                                  ignoring: i != _step,
                                  child: Transform.translate(
                                    offset: Offset(tx, 0),
                                    child: Transform.scale(
                                      scale: sc,
                                      child: ImageFiltered(
                                        enabled: blurPage,
                                        imageFilter: ImageFilter.blur(
                                          sigmaX: blurPage ? pageBlur : 0.0,
                                          sigmaY: blurPage ? pageBlur : 0.0,
                                        ),
                                        child: Opacity(
                                          opacity: alpha,
                                          child: RepaintBoundary(
                                            child: _buildStepPage(i),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),

                // 底部分页胶囊指示器
                AnimatedBuilder(
                  animation: _pagerCtrl,
                  builder: (context, _) {
                    final double reveal = _pagerCtrl.value.clamp(0.0, 1.0);
                    return IgnorePointer(
                      ignoring: _step == 0,
                      child: Opacity(
                        opacity: reveal,
                        child: Transform.scale(
                          scale: 0.9 + 0.1 * reveal,
                          child: _MochiPageControlDots(
                            count: _pageCount,
                            position: _pagerCtrl.value,
                            activeColor: _accentColor,
                            onTapDot: _goToStep,
                          ),
                        ),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 14),

                // 底部主胶囊按钮（「继续」↔「开始使用」模糊变形 + 主题色平滑流转）
                Padding(
                  padding: EdgeInsets.only(
                    left: 28,
                    right: 28,
                    bottom: math.max(16.0, media.padding.bottom > 0 ? 10.0 : 18.0),
                  ),
                  child: Ios26LiquidPressScale(
                    maxScale: 1.08,
                    child: GestureDetector(
                      onTap: () {
                        if (_step < _pageCount - 1) {
                          _goToStep(_step + 1);
                        } else {
                          _closeWithCallback(
                            () => widget.onFinish(_draftThemeId),
                          );
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        width: 148,
                        height: 52,
                        decoration: ShapeDecoration(
                          color: _accentColor,
                          shape: const LiquidRoundedSuperellipse(
                            borderRadius: 26,
                          ),
                          shadows: [
                            BoxShadow(
                              color: _accentColor.withValues(alpha: 0.38),
                              blurRadius: 20,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: MochiBlurText(
                          _step < _pageCount - 1 ? '继续' : '开始使用',
                          hapticOnChange: true,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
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
    );
  }

  Widget _buildStepPage(int index) {
    switch (index) {
      case 0:
        return _WelcomeStepView(
          stagger: _staggerCtrls[0],
          accentColor: _accentColor,
          isAurora: _draftThemeId == 'aurora',
          active: _step == 0 && !_isClosing,
          onShowcaseModelChanged: (bool showingAurora) {
            if (_welcomeShowcaseAurora != showingAurora) {
              setState(() => _welcomeShowcaseAurora = showingAurora);
            }
          },
          onSelectModelTheme: (bool toAurora) {
            final String nextId = toAurora ? 'aurora' : 'default';
            setState(() {
              _welcomeShowcaseAurora = toAurora;
              _draftThemeId = nextId;
            });
            widget.onPreviewThemeChanged(nextId);
          },
        );
      case 1:
        return _ChooseThemeStepView(
          stagger: _staggerCtrls[1],
          selectedThemeId: _draftThemeId,
          onSelect: (id) {
            setState(() => _draftThemeId = id);
            widget.onPreviewThemeChanged(id);
          },
        );
      default:
        return _DoneStepView(
          stagger: _staggerCtrls[2],
          selectedThemeId: _draftThemeId,
          accentColor: _accentColor,
          active: _step == 2 && !_isClosing,
        );
    }
  }
}

class _FastMochiTopIconButton extends StatelessWidget {
  final IconData icon;
  final double iconSize;
  final VoidCallback onTap;

  const _FastMochiTopIconButton({
    required this.icon,
    required this.iconSize,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Ios26LiquidPressScale(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.10),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.22),
              width: 0.8,
            ),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: iconSize, color: Colors.white),
        ),
      ),
    );
  }
}

class _MochiTopIconReveal extends StatelessWidget {
  final bool visible;
  final Widget child;

  const _MochiTopIconReveal({
    required this.visible,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: visible ? 1.0 : 0.78,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        child: IgnorePointer(
          ignoring: !visible,
          child: child,
        ),
      ),
    );
  }
}

/// Mochi 同款错峰高斯模糊显影包装器（RepaintBoundary 纹理缓存 + 静止态 enabled:false 零 FBO 开销，满血 120Hz）
class _MochiStaggerReveal extends StatelessWidget {
  final Animation<double> timeline;
  final int order;
  final bool popScale;
  final Widget child;

  const _MochiStaggerReveal({
    required this.timeline,
    required this.order,
    this.popScale = false,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: timeline,
      child: RepaintBoundary(child: child),
      builder: (context, cachedChild) {
        final double totalMs = timeline.value * 920.0;
        final double ms = totalMs - order * 65.0;
        final double v = (ms / (popScale ? 340.0 : 400.0)).clamp(0.0, 1.0);
        final double ease = 1.0 - math.pow(1.0 - v, 3).toDouble();

        final double dy = (1.0 - ease) * (popScale ? 16.0 : 20.0);
        final double blur = ((1.0 - ease) * 9.5).clamp(0.0, 9.5);
        final bool blurActive = blur > 0.25;
        double scale = 1.0;
        if (popScale) {
          final double k = ms <= 0.0
              ? 0.0
              : 1.0 - math.exp(-ms / 115.0) * math.cos(ms / 72.0);
          scale = 0.86 + 0.14 * k;
        }

        return ImageFiltered(
          enabled: blurActive,
          imageFilter: ImageFilter.blur(
            sigmaX: blurActive ? blur : 0.0,
            sigmaY: blurActive ? blur : 0.0,
          ),
          child: Opacity(
            opacity: ease.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, dy),
              child: scale == 1.0
                  ? cachedChild
                  : Transform.scale(
                      scale: scale,
                      child: cachedChild,
                    ),
            ),
          ),
        );
      },
    );
  }
}

/// 第 1 步：欢迎页（经典水晶 & 极光星棱双真 3D 光学折射模型自由旋转 + 逐笔手写连笔微震 + 错峰模糊文案）
class _WelcomeStepView extends StatefulWidget {
  final Animation<double> stagger;
  final Color accentColor;
  final bool isAurora;
  final bool active;
  final ValueChanged<bool> onShowcaseModelChanged;
  final ValueChanged<bool> onSelectModelTheme;

  const _WelcomeStepView({
    required this.stagger,
    required this.accentColor,
    required this.isAurora,
    required this.active,
    required this.onShowcaseModelChanged,
    required this.onSelectModelTheme,
  });

  @override
  State<_WelcomeStepView> createState() => _WelcomeStepViewState();
}

class _WelcomeStepViewState extends State<_WelcomeStepView> {
  late bool _showingAuroraModel;
  Timer? _autoShowcaseTimer;
  bool _userInteractedWithModel = false;

  @override
  void initState() {
    super.initState();
    _showingAuroraModel = widget.isAurora;
    _scheduleAutoShowcase();
  }

  @override
  void didUpdateWidget(covariant _WelcomeStepView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isAurora != widget.isAurora) {
      _showingAuroraModel = widget.isAurora;
    }
    if (oldWidget.active != widget.active) {
      if (widget.active) {
        _scheduleAutoShowcase();
      } else {
        _autoShowcaseTimer?.cancel();
      }
    }
  }

  void _scheduleAutoShowcase() {
    _autoShowcaseTimer?.cancel();
    if (!widget.active || _userInteractedWithModel) return;
    _autoShowcaseTimer = Timer.periodic(
      const Duration(milliseconds: 4200),
      (_) {
        if (!mounted || !widget.active || _userInteractedWithModel) return;
        final bool next = !_showingAuroraModel;
        setState(() {
          _showingAuroraModel = next;
        });
        widget.onShowcaseModelChanged(next);
      },
    );
  }

  void _handleUserPickModel(bool toAurora) {
    _userInteractedWithModel = true;
    _autoShowcaseTimer?.cancel();
    if (_showingAuroraModel != toAurora) {
      setState(() => _showingAuroraModel = toAurora);
    }
    widget.onSelectModelTheme(toAurora);
  }

  void _handleUserDragModel() {
    if (!_userInteractedWithModel) {
      _userInteractedWithModel = true;
      _autoShowcaseTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _autoShowcaseTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color liveInkColor = _showingAuroraModel
        ? const Color(0xFFFF5D8F)
        : const Color(0xFF0A84FF);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _MochiStaggerReveal(
              timeline: widget.stagger,
              order: 0,
              popScale: true,
              child: _Interactive3DGlassModel(
                isAurora: _showingAuroraModel,
                active: widget.active,
                onTapToggle: () => _handleUserPickModel(!_showingAuroraModel),
                onDragInteraction: _handleUserDragModel,
              ),
            ),
            const SizedBox(height: 8),
            _MochiStaggerReveal(
              timeline: widget.stagger,
              order: 1,
              child: _Mochi3DIconSwitchPill(
                isAurora: _showingAuroraModel,
                onChanged: _handleUserPickModel,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 82,
              width: double.infinity,
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: liveInkColor),
                duration: const Duration(milliseconds: 360),
                builder: (context, animColor, _) {
                  return MochiHandwrittenGreeting(
                    color: animColor ?? liveInkColor,
                    active: widget.active,
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            _MochiStaggerReveal(
              timeline: widget.stagger,
              order: 2,
              child: const Text(
                '欢迎使用 GHN UI',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 8),
            _MochiStaggerReveal(
              timeline: widget.stagger,
              order: 3,
              child: Text(
                '流体玻璃与动效组件库，\n先选一套喜欢的界面风格。',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.60),
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  height: 1.48,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Mochi3DIconSwitchPill extends StatelessWidget {
  final bool isAurora;
  final ValueChanged<bool> onChanged;

  const _Mochi3DIconSwitchPill({
    required this.isAurora,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final Color activeAccent =
        isAurora ? const Color(0xFFFF5D8F) : const Color(0xFF0A84FF);

    return Container(
      height: 30,
      width: 164,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.13),
          width: 0.7,
        ),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: isAurora ? Alignment.centerRight : Alignment.centerLeft,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutBack,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                decoration: BoxDecoration(
                  color: activeAccent.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(12.5),
                  border: Border.all(
                    color: activeAccent.withValues(alpha: 0.65),
                    width: 0.8,
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    MochiFineHaptics.tick();
                    onChanged(false);
                  },
                  child: Center(
                    child: Text(
                      '经典水晶',
                      style: TextStyle(
                        color: !isAurora
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.50),
                        fontSize: 11.5,
                        fontWeight:
                            !isAurora ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    MochiFineHaptics.tick();
                    onChanged(true);
                  },
                  child: Center(
                    child: Text(
                      '星夜极光',
                      style: TextStyle(
                        color: isAurora
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.50),
                        fontSize: 11.5,
                        fontWeight:
                            isAurora ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────── 双图标（支持自定义资产与内置过程式徽章）16 位欧氏距离场 + Voronoi 扩边纹理烘焙器 ───────────────

class _Baked3DIconTextures {
  final ui.Image colorClassic;
  final ui.Image colorAurora;
  final ui.Image sdfClassic;
  final ui.Image sdfAurora;

  const _Baked3DIconTextures({
    required this.colorClassic,
    required this.colorAurora,
    required this.sdfClassic,
    required this.sdfAurora,
  });
}

class _Icon3DSdfTextureCache {
  _Icon3DSdfTextureCache._();

  static const int _colRes = 288;
  static const int _sdfRes = 192;
  static const double _maxModelDist = 0.65;
  static const double _inf = 1e8;

  static String? _primaryAsset;
  static String? _secondaryAsset;
  static _Baked3DIconTextures? _cached;
  static Future<_Baked3DIconTextures>? _inFlight;

  static _Baked3DIconTextures? get cachedSync => _cached;

  static void configureAssets({
    String? primaryAsset,
    String? secondaryAsset,
  }) {
    _primaryAsset = primaryAsset;
    _secondaryAsset = secondaryAsset;
    _cached = null;
    _inFlight = null;
  }

  static Future<_Baked3DIconTextures> ensureLoaded() {
    if (_cached != null) return Future<_Baked3DIconTextures>.value(_cached!);
    if (_inFlight != null) return _inFlight!;
    _inFlight = _bakeAll();
    return _inFlight!;
  }

  static Future<_Baked3DIconTextures> _bakeAll() async {
    final results = await Future.wait<List<ui.Image>>([
      _bakeSingleIcon(_primaryAsset, isAurora: false),
      _bakeSingleIcon(_secondaryAsset, isAurora: true),
    ]);
    final baked = _Baked3DIconTextures(
      colorClassic: results[0][0],
      sdfClassic: results[0][1],
      colorAurora: results[1][0],
      sdfAurora: results[1][1],
    );
    _cached = baked;
    return baked;
  }

  static Future<List<ui.Image>> _bakeSingleIcon(
    String? assetPath, {
    required bool isAurora,
  }) async {
    ui.Image? src;
    if (assetPath != null && assetPath.isNotEmpty) {
      try {
        final ByteData data = await rootBundle.load(assetPath);
        final ui.Codec codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(),
        );
        final ui.FrameInfo frame = await codec.getNextFrame();
        src = frame.image;
        codec.dispose();
      } catch (_) {
        src = null;
      }
    }

    final Uint8List colRaw = src != null
        ? await _rasterizeCenteredRgba(src, _colRes)
        : await _renderProceduralEmblemRgba(_colRes, isAurora: isAurora);
    final Uint8List sdfSrcRaw = src != null
        ? await _rasterizeCenteredRgba(src, _sdfRes)
        : await _renderProceduralEmblemRgba(_sdfRes, isAurora: isAurora);
    src?.dispose();

    final ui.Image bledColorImg = await _buildVoronoiBledColorImage(
      colRaw,
      _colRes,
    );
    final ui.Image sdf16Img = await _build16BitSdfAndReliefImage(
      sdfSrcRaw,
      _sdfRes,
      isAurora: isAurora,
    );
    return <ui.Image>[bledColorImg, sdf16Img];
  }

  /// 零外部资源依赖的高精度过程式 3D 徽章绘制器：
  /// - Model A (经典): G2 超椭圆蓝宝石结晶棱镜 + 内雕暗槽光学光圈 + 流体水滴核（高对比暗槽让 3D 着色器雕出清晰内浮雕）
  /// - Model B (极光): 多面体星芒八棱水晶宝石 + 紫红极光刻面 + 暗靛精雕棱线（与 Model A 轮廓反差极大，3D SDF 形变极具质感）
  static Future<Uint8List> _renderProceduralEmblemRgba(
    int targetSize, {
    required bool isAurora,
  }) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    final double s = targetSize.toDouble();
    final Offset c = Offset(s * 0.5, s * 0.5);
    final double r = s * 0.345;

    if (!isAurora) {
      // Model A: Sculpted G2 Squircle Sapphire Crystal Emblem with carved internal lens rings
      final RRect squircle = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: r * 1.94, height: r * 1.94),
        Radius.circular(r * 0.54),
      );
      canvas.drawRRect(
        squircle,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(c.dx - r, c.dy - r),
            Offset(c.dx + r, c.dy + r),
            const [
              Color(0xFF0A3981),
              Color(0xFF0A84FF),
              Color(0xFF38BDF8),
              Color(0xFF1D4ED8),
            ],
            const [0.0, 0.40, 0.76, 1.0],
          )
          ..isAntiAlias = true,
      );

      // Deep dark recessed bevel frame (creates crisp 3D inner crystal embossing)
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: r * 1.66, height: r * 1.66),
          Radius.circular(r * 0.42),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.115
          ..color = const Color(0xFF041A3D)
          ..isAntiAlias = true,
      );

      // Precision optical lens aperture ring
      canvas.drawCircle(
        c,
        r * 0.64,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.055
          ..color = const Color(0xFFE0F7FF)
          ..isAntiAlias = true,
      );

      // Dark carved recess behind droplet for pronounced 3D relief
      final Path dropOuter = Path()
        ..moveTo(c.dx, c.dy - r * 0.50)
        ..cubicTo(
          c.dx + r * 0.46,
          c.dy + r * 0.02,
          c.dx + r * 0.40,
          c.dy + r * 0.48,
          c.dx,
          c.dy + r * 0.48,
        )
        ..cubicTo(
          c.dx - r * 0.40,
          c.dy + r * 0.48,
          c.dx - r * 0.46,
          c.dy + r * 0.02,
          c.dx,
          c.dy - r * 0.50,
        )
        ..close();

      canvas.drawPath(
        dropOuter,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.095
          ..color = const Color(0xFF051C42)
          ..isAntiAlias = true,
      );

      canvas.drawPath(
        dropOuter,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(c.dx - r * 0.2, c.dy - r * 0.45),
            Offset(c.dx + r * 0.25, c.dy + r * 0.45),
            const [
              Color(0xFFFFFFFF),
              Color(0xFFBAE6FD),
              Color(0xFF0EA5E9),
              Color(0xFF0369A1),
            ],
            const [0.0, 0.35, 0.72, 1.0],
          )
          ..isAntiAlias = true,
      );

      // Crescent inner caustic highlight inside droplet
      final Path caustic = Path()
        ..addArc(
          Rect.fromCircle(center: Offset(c.dx, c.dy + r * 0.14), radius: r * 0.21),
          math.pi * 0.62,
          math.pi * 0.72,
        );
      canvas.drawPath(
        caustic,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = r * 0.075
          ..color = const Color(0xF5FFFFFF)
          ..isAntiAlias = true,
      );
    } else {
      // Model B: Faceted 4-Point Aurora Starlight Crystal Crest with sculpted diamond facets
      Path buildStarPath(double outerR, double innerR, double phase) {
        final Path p = Path();
        const int points = 4;
        for (int i = 0; i < points * 2; i++) {
          final double a = phase + (i * math.pi / points);
          final double rad = i.isEven ? outerR : innerR;
          final double px = c.dx + rad * math.cos(a);
          final double py = c.dy + rad * math.sin(a);
          if (i == 0) {
            p.moveTo(px, py);
          } else {
            p.lineTo(px, py);
          }
        }
        p.close();
        return p;
      }

      // Secondary diagonal diamond aura layer (gives rich 8-vertex crystal silhouette)
      final Path diagStar = buildStarPath(r * 0.84, r * 0.48, -math.pi / 4.0);
      canvas.drawPath(
        diagStar,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(c.dx - r, c.dy - r),
            Offset(c.dx + r, c.dy + r),
            const [Color(0xFF4F46E5), Color(0xFF9333EA), Color(0xFFEC4899)],
            const [0.0, 0.5, 1.0],
          )
          ..isAntiAlias = true,
      );

      // Primary 4-point rounded star prism
      final Path mainStar = Path();
      const int steps = 160;
      for (int i = 0; i <= steps; i++) {
        final double a = (i / steps) * math.pi * 2.0 - math.pi / 2.0;
        final double c4 = math.cos(4.0 * a);
        final double rad = r * (0.72 + 0.34 * (c4 * 0.72 + 0.28 * c4 * c4 * c4));
        final double px = c.dx + rad * math.cos(a);
        final double py = c.dy + rad * math.sin(a);
        if (i == 0) {
          mainStar.moveTo(px, py);
        } else {
          mainStar.lineTo(px, py);
        }
      }
      mainStar.close();

      canvas.drawPath(
        mainStar,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(c.dx - r, c.dy - r),
            Offset(c.dx + r, c.dy + r),
            const [
              Color(0xFFFF3D7F),
              Color(0xFFFF7EB3),
              Color(0xFFA855F7),
              Color(0xFF6366F1),
            ],
            const [0.0, 0.36, 0.72, 1.0],
          )
          ..isAntiAlias = true,
      );

      // Faceted crystalline rib lines for real 3D relief shading
      final Paint ribPaint = Paint()
        ..color = const Color(0xFF2B1055)
        ..strokeWidth = r * 0.045
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;
      for (int i = 0; i < 4; i++) {
        final double a = -math.pi / 2.0 + i * math.pi / 2.0;
        canvas.drawLine(
          c,
          Offset(c.dx + r * 0.78 * math.cos(a), c.dy + r * 0.78 * math.sin(a)),
          ribPaint,
        );
      }

      // Inner faceted rose-pearl crystal diamond
      final Path coreDiamond = buildStarPath(r * 0.44, r * 0.24, -math.pi / 2.0);
      canvas.drawPath(
        coreDiamond,
        Paint()
          ..shader = ui.Gradient.radial(
            c,
            r * 0.44,
            const [Color(0xFFFFFFFF), Color(0xFFFFC1DC), Color(0xFFFF4D8D)],
            const [0.0, 0.52, 1.0],
          )
          ..isAntiAlias = true,
      );
      canvas.drawCircle(
        c,
        r * 0.13,
        Paint()..color = const Color(0xFFFFFFFF),
      );
    }

    final ui.Picture pic = recorder.endRecording();
    final ui.Image img = await pic.toImage(targetSize, targetSize);
    pic.dispose();
    final ByteData? bytes = await img.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    img.dispose();
    return bytes!.buffer.asUint8List();
  }

  static Future<Uint8List> _rasterizeCenteredRgba(
    ui.Image src,
    int targetSize,
  ) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    // 四周预留 16% 安全边距，保证 3D 厚体凸面玻璃外轮廓与倒角永不触边裁切
    final double inner = targetSize * 0.68;
    final double scale = math.min(inner / src.width, inner / src.height);
    final double drawW = src.width * scale;
    final double drawH = src.height * scale;
    final Rect dst = Rect.fromLTWH(
      (targetSize - drawW) * 0.5,
      (targetSize - drawH) * 0.5,
      drawW,
      drawH,
    );
    canvas.drawImageRect(
      src,
      Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
      dst,
      Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true,
    );
    final ui.Picture pic = recorder.endRecording();
    final ui.Image img = await pic.toImage(targetSize, targetSize);
    pic.dispose();
    final ByteData? bytes = await img.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    img.dispose();
    return bytes!.buffer.asUint8List();
  }

  /// O(N) 双通道抛物线包络 Voronoi 最近邻颜色外扩：
  /// 1. 彻底消除半透明抗锯齿边缘在折射采样下的黑边；
  /// 2. 让 3D 内核侧面拉伸壁自动继承最近轮廓处的真实色彩。
  static Future<ui.Image> _buildVoronoiBledColorImage(
    Uint8List rgba,
    int n,
  ) {
    final int count = n * n;
    final List<bool> isSeed = List<bool>.filled(count, false);
    bool anySeed = false;
    for (int i = 0; i < count; i++) {
      if (rgba[i * 4 + 3] >= 155) {
        isSeed[i] = true;
        anySeed = true;
      }
    }
    if (!anySeed) {
      for (int i = 0; i < count; i++) {
        if (rgba[i * 4 + 3] > 24) {
          isSeed[i] = true;
        }
      }
    }

    final Int32List nearestIdx = Int32List(count);
    _compute2DEdt(isSeed, n, null, nearestIdx);

    final Uint8List out = Uint8List(count * 4);
    for (int i = 0; i < count; i++) {
      final int p = i * 4;
      final int a = rgba[p + 3];
      if (a >= 225) {
        out[p] = rgba[p];
        out[p + 1] = rgba[p + 1];
        out[p + 2] = rgba[p + 2];
        out[p + 3] = 255;
      } else {
        final int sp = nearestIdx[i] * 4;
        final int sr = rgba[sp];
        final int sg = rgba[sp + 1];
        final int sb = rgba[sp + 2];
        if (a <= 8) {
          out[p] = sr;
          out[p + 1] = sg;
          out[p + 2] = sb;
        } else {
          final double t = (a / 225.0).clamp(0.0, 1.0);
          out[p] = (sr + (rgba[p] - sr) * t).round().clamp(0, 255);
          out[p + 1] = (sg + (rgba[p + 1] - sg) * t).round().clamp(0, 255);
          out[p + 2] = (sb + (rgba[p + 2] - sb) * t).round().clamp(0, 255);
        }
        out[p + 3] = 255;
      }
    }
    return _rgbaToImage(out, n, n);
  }

  /// O(N) 精确二维欧氏有向距离场（Signed Distance Field）+ 16 位无损 RG 编码 + B 通道 3D 微浮雕高度图
  static Future<ui.Image> _build16BitSdfAndReliefImage(
    Uint8List rgba,
    int n, {
    required bool isAurora,
  }) {
    final int count = n * n;
    final List<bool> inside = List<bool>.filled(count, false);
    final List<bool> outside = List<bool>.filled(count, true);

    for (int i = 0; i < count; i++) {
      final bool fg = rgba[i * 4 + 3] >= 96;
      inside[i] = fg;
      outside[i] = !fg;
    }

    final Float32List distOutSq = Float32List(count);
    final Float32List distInSq = Float32List(count);
    _compute2DEdt(inside, n, distOutSq, null);
    _compute2DEdt(outside, n, distInSq, null);

    Float32List sdfTexels = Float32List(count);
    Float32List relief = Float32List(count);

    for (int i = 0; i < count; i++) {
      final int p = i * 4;
      final double alphaNorm = rgba[p + 3] / 255.0;
      double dTex = inside[i]
          ? -(math.sqrt(distInSq[i]) - 0.5)
          : (math.sqrt(distOutSq[i]) - 0.5);
      // 轮廓交界处融合原始抗锯齿 alpha 亚像素偏移，消除离散锯齿
      if (dTex.abs() < 1.15) {
        dTex = dTex * 0.65 + (0.42 - alphaNorm) * 0.85;
      }
      sdfTexels[i] = dTex;

      final double r = rgba[p] / 255.0;
      final double g = rgba[p + 1] / 255.0;
      final double b = rgba[p + 2] / 255.0;
      if (!isAurora) {
        // 主图标：提取深色线条与核心纹样作为 3D 晶体内部微浮雕凸起
        final double minRgb = math.min(r, math.min(g, b));
        final double ink = (1.0 - minRgb / 0.95).clamp(0.0, 1.0);
        relief[i] = inside[i] ? ink : 0.0;
      } else {
        // 副图标：饱满立体软垫浮雕 + 线条层次感
        final double lum = 0.299 * r + 0.587 * g + 0.114 * b;
        final double cushion = (-dTex / 18.0).clamp(0.0, 1.0);
        relief[i] = inside[i] ? (0.58 * cushion + 0.42 * lum) : 0.0;
      }
    }

    // 两次快速可分离 [1, 2, 1]/4 亚像素平滑（保持距离斜率 |∇d|=1 不变，令曲面玻璃高光如镜面般顺滑）
    sdfTexels = _smoothFieldSeparable(sdfTexels, n);
    sdfTexels = _smoothFieldSeparable(sdfTexels, n);
    relief = _smoothFieldSeparable(relief, n);

    final double texelToModel = 2.0 / n;
    final Uint8List out = Uint8List(count * 4);
    for (int i = 0; i < count; i++) {
      final double dModel = sdfTexels[i] * texelToModel;
      final double enc =
          (0.5 + 0.5 * (dModel / _maxModelDist)).clamp(0.0, 1.0);
      final int q16 = (enc * 65535.0).round().clamp(0, 65535);
      final int p = i * 4;
      out[p] = (q16 >> 8) & 0xFF;
      out[p + 1] = q16 & 0xFF;
      out[p + 2] = (relief[i] * 255.0).round().clamp(0, 255);
      // Alpha 固定 255，杜绝 GPU 纹理上传时的预乘 Alpha 破坏 16 位 SDF 高低字节精度！
      out[p + 3] = 255;
    }
    return _rgbaToImage(out, n, n);
  }

  static Float32List _smoothFieldSeparable(Float32List src, int n) {
    final Float32List tmp = Float32List(n * n);
    final Float32List dst = Float32List(n * n);
    for (int y = 0; y < n; y++) {
      final int row = y * n;
      for (int x = 0; x < n; x++) {
        final int x0 = x > 0 ? x - 1 : 0;
        final int x2 = x + 1 < n ? x + 1 : n - 1;
        tmp[row + x] =
            (src[row + x0] + 2.0 * src[row + x] + src[row + x2]) * 0.25;
      }
    }
    for (int y = 0; y < n; y++) {
      final int y0 = (y > 0 ? y - 1 : 0) * n;
      final int y1 = y * n;
      final int y2 = (y + 1 < n ? y + 1 : n - 1) * n;
      for (int x = 0; x < n; x++) {
        dst[y1 + x] =
            (tmp[y0 + x] + 2.0 * tmp[y1 + x] + tmp[y2 + x]) * 0.25;
      }
    }
    return dst;
  }

  /// Felzenszwalb & Huttenlocher (2012) O(N) 精确二维抛物线包络欧氏距离变换
  static void _compute2DEdt(
    List<bool> seeds,
    int n,
    Float32List? outDistSq,
    Int32List? outNearestIdx,
  ) {
    final int count = n * n;
    final Float32List colDist = Float32List(count);
    final Int32List colBestY = Int32List(count);

    final Float32List f = Float32List(n);
    final Float32List d = Float32List(n);
    final Int32List arg = Int32List(n);
    final Int32List v = Int32List(n);
    final Float32List z = Float32List(n + 1);

    // Pass 1: 纵向 1D EDT
    for (int x = 0; x < n; x++) {
      for (int y = 0; y < n; y++) {
        f[y] = seeds[y * n + x] ? 0.0 : _inf;
      }
      _edt1D(f, n, d, arg, v, z);
      for (int y = 0; y < n; y++) {
        final int idx = y * n + x;
        colDist[idx] = d[y];
        colBestY[idx] = arg[y];
      }
    }

    // Pass 2: 横向 1D EDT
    for (int y = 0; y < n; y++) {
      final int row = y * n;
      for (int x = 0; x < n; x++) {
        f[x] = colDist[row + x];
      }
      _edt1D(f, n, d, arg, v, z);
      for (int x = 0; x < n; x++) {
        final int idx = row + x;
        if (outDistSq != null) {
          outDistSq[idx] = d[x];
        }
        if (outNearestIdx != null) {
          final int bestX = arg[x];
          final int bestY = colBestY[row + bestX];
          outNearestIdx[idx] = bestY * n + bestX;
        }
      }
    }
  }

  static void _edt1D(
    Float32List f,
    int n,
    Float32List dOut,
    Int32List argOut,
    Int32List v,
    Float32List z,
  ) {
    int k = 0;
    v[0] = 0;
    z[0] = -1e20;
    z[1] = 1e20;

    for (int q = 1; q < n; q++) {
      double s = ((f[q] + q * q) - (f[v[k]] + v[k] * v[k])) /
          (2.0 * (q - v[k]));
      while (s <= z[k]) {
        if (k == 0) break;
        k--;
        s = ((f[q] + q * q) - (f[v[k]] + v[k] * v[k])) /
            (2.0 * (q - v[k]));
      }
      k++;
      v[k] = q;
      z[k] = s;
      z[k + 1] = 1e20;
    }

    k = 0;
    for (int q = 0; q < n; q++) {
      while (z[k + 1] < q) {
        k++;
      }
      final int best = v[k];
      final double diff = (q - best).toDouble();
      dOut[q] = diff * diff + f[best];
      argOut[q] = best;
    }
  }

  static Future<ui.Image> _rgbaToImage(Uint8List bytes, int w, int h) {
    final Completer<ui.Image> completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      bytes,
      w,
      h,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }
}

/// 真 3D 光线步进（Raymarched SDF）双图标光学折射水晶玻璃立体模型：
/// - 同时支持双套图标真 3D 轮廓厚体凸面水晶建模与实时 3D 流体几何形变；
/// - 绝非 2D 卡片倾斜：拥有真实三维厚度、立体浮雕内雕核心、三通道斯涅尔色散折射与背面出射/全反射焦散；
/// - 支持手指上下左右 360° 无死角轨迹球自由旋转 + 惯性滑行 + 晶格旋转微刻度线性震动。
class _Interactive3DGlassModel extends StatefulWidget {
  final bool isAurora;
  final bool active;
  final VoidCallback? onTapToggle;
  final VoidCallback? onDragInteraction;

  const _Interactive3DGlassModel({
    required this.isAurora,
    required this.active,
    this.onTapToggle,
    this.onDragInteraction,
  });

  @override
  State<_Interactive3DGlassModel> createState() =>
      _Interactive3DGlassModelState();
}

class _Glass3DRenderDriver extends ChangeNotifier {
  double elapsedSec = 0.0;
  // 初始微侧倾 ~15° 立体视角，开屏第一帧即可同时看清正面折射与厚实 3D 水晶倒角侧壁
  List<double> rot = <double>[
    0.962, -0.045, 0.269,
    0.068, 0.994, -0.082,
    -0.264, 0.097, 0.960,
  ];

  void markDirty() => notifyListeners();
}

class _Interactive3DGlassModelState extends State<_Interactive3DGlassModel>
    with TickerProviderStateMixin {
  static ui.FragmentProgram? _cachedProgram;
  static Future<ui.FragmentProgram?>? _programFuture;

  static Future<ui.FragmentProgram?> ensureProgramLoaded() {
    if (_cachedProgram != null) {
      return Future<ui.FragmentProgram?>.value(_cachedProgram);
    }
    if (_programFuture != null) return _programFuture!;
    _programFuture = loadGhnShaderProgram('mochi_3d_glass_emblem.frag').then<ui.FragmentProgram?>((p) {
      _cachedProgram = p;
      return p;
    }).catchError((Object e) {
      debugPrint('3D Glass Shader load error: $e');
      return null;
    });
    return _programFuture!;
  }

  ui.FragmentShader? _shader;
  _Baked3DIconTextures? _textures;
  late final Ticker _ticker;
  late final AnimationController _pulseCtrl;
  late final AnimationController _modelMixCtrl;
  final _Glass3DRenderDriver _driver = _Glass3DRenderDriver();

  bool _isDragging = false;
  double _velYaw = 0.0;
  double _velPitch = 0.0;
  Duration? _lastTick;
  double _dragArcAccum = 0.0;

  @override
  void initState() {
    super.initState();
    _orthonormalize();
    _textures = _Icon3DSdfTextureCache.cachedSync;
    if (_cachedProgram != null) {
      _shader = _cachedProgram!.fragmentShader();
    }
    _pulseCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _modelMixCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
      value: widget.isAurora ? 1.0 : 0.0,
    );
    if (_shader == null || _textures == null) {
      _initAssetsAsync();
    }
    _ticker = createTicker(_onTick);
    if (widget.active) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(covariant _Interactive3DGlassModel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isAurora != widget.isAurora) {
      _trigger3DSpinMorph(widget.isAurora);
    }
    if (oldWidget.active != widget.active) {
      if (widget.active && !_ticker.isActive) {
        _lastTick = null;
        _ticker.start();
      } else if (!widget.active && _ticker.isActive) {
        _ticker.stop();
        _lastTick = null;
      }
    }
  }

  void _trigger3DSpinMorph(bool toAurora) {
    _modelMixCtrl.animateTo(
      toAurora ? 1.0 : 0.0,
      curve: Curves.easeInOutCubic,
    );
    // 赋予精确 360° 旋转冲量（∫ (2π·k)·e^(-k·t) dt = 2π），在立体旋转中完成两个 3D 图标的流体形变并朝正前方落定！
    if (!_isDragging) {
      final double dir = toAurora ? 1.0 : -1.0;
      _velYaw = dir * (2.0 * math.pi * 3.1);
    }
    _pulseCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 360.0, damping: 12.5),
        1.0,
        0.0,
        -4.5,
      ),
    );
  }

  Future<void> _initAssetsAsync() async {
    final results = await Future.wait<Object?>([
      ensureProgramLoaded(),
      _Icon3DSdfTextureCache.ensureLoaded(),
    ]);
    final ui.FragmentProgram? prog = results[0] as ui.FragmentProgram?;
    final _Baked3DIconTextures tex = results[1] as _Baked3DIconTextures;
    if (mounted && prog != null) {
      setState(() {
        _shader ??= prog.fragmentShader();
        _textures = tex;
      });
    }
  }

  void _onTick(Duration elapsed) {
    final double dt = _lastTick == null
        ? 0.016
        : ((elapsed - _lastTick!).inMicroseconds / 1000000.0).clamp(0.0, 0.05);
    _lastTick = elapsed;
    _driver.elapsedSec += dt;

    if (!_isDragging) {
      // 指数阻尼 k = 3.1，兼具顺滑跟手惯性与呼吸微摆浮游感（不会把图标转到背面停住）
      final double damping = math.exp(-3.1 * dt);
      _velYaw *= damping;
      _velPitch *= damping;

      final double t = _driver.elapsedSec;
      final double breatheYaw = 0.22 * math.cos(t * 1.15);
      final double breathePitch = 0.14 * math.sin(t * 1.45);

      _applyScreenRotation(
        (_velYaw + breatheYaw) * dt,
        (_velPitch + breathePitch) * dt,
      );
    }

    // 仅通知 CustomPainter 重绘，0 Widget setState 重建，满血 120Hz！
    _driver.markDirty();
  }

  void _applyScreenRotation(double dYaw, double dPitch) {
    if (dYaw == 0.0 && dPitch == 0.0) return;

    final List<double> rot = _driver.rot;
    final double cy = math.cos(dYaw);
    final double sy = math.sin(dYaw);
    final double a00 = cy * rot[0] + sy * rot[6];
    final double a01 = cy * rot[1] + sy * rot[7];
    final double a02 = cy * rot[2] + sy * rot[8];
    final double a10 = rot[3];
    final double a11 = rot[4];
    final double a12 = rot[5];
    final double a20 = -sy * rot[0] + cy * rot[6];
    final double a21 = -sy * rot[1] + cy * rot[7];
    final double a22 = -sy * rot[2] + cy * rot[8];

    final double cx = math.cos(dPitch);
    final double sx = math.sin(dPitch);
    rot[0] = a00;
    rot[1] = a01;
    rot[2] = a02;
    rot[3] = cx * a10 - sx * a20;
    rot[4] = cx * a11 - sx * a21;
    rot[5] = cx * a12 - sx * a22;
    rot[6] = sx * a10 + cx * a20;
    rot[7] = sx * a11 + cx * a21;
    rot[8] = sx * a12 + cx * a22;
    _orthonormalize();
  }

  void _orthonormalize() {
    final List<double> rot = _driver.rot;
    double r0x = rot[0], r0y = rot[1], r0z = rot[2];
    final double l0 =
        math.max(1e-6, math.sqrt(r0x * r0x + r0y * r0y + r0z * r0z));
    r0x /= l0;
    r0y /= l0;
    r0z /= l0;

    double r1x = rot[3], r1y = rot[4], r1z = rot[5];
    final double dot01 = r0x * r1x + r0y * r1y + r0z * r1z;
    r1x -= dot01 * r0x;
    r1y -= dot01 * r0y;
    r1z -= dot01 * r0z;
    final double l1 =
        math.max(1e-6, math.sqrt(r1x * r1x + r1y * r1y + r1z * r1z));
    r1x /= l1;
    r1y /= l1;
    r1z /= l1;

    rot[0] = r0x;
    rot[1] = r0y;
    rot[2] = r0z;
    rot[3] = r1x;
    rot[4] = r1y;
    rot[5] = r1z;
    rot[6] = r0y * r1z - r0z * r1y;
    rot[7] = r0z * r1x - r0x * r1z;
    rot[8] = r0x * r1y - r0y * r1x;
  }

  void _onPanStart(DragStartDetails d) {
    _isDragging = true;
    _dragArcAccum = 0.0;
    widget.onDragInteraction?.call();
    if (widget.active) {
      MochiFineHaptics.softTick();
    }
  }

  void _onPanUpdate(DragUpdateDetails d) {
    const double sensitivity = 0.0155;
    final double dYaw = d.delta.dx * sensitivity;
    // 屏幕向下拖动 (dy > 0) 对应模型正面向下倾转 (-dPitch)，1:1 物理跟手
    final double dPitch = -d.delta.dy * sensitivity;
    _applyScreenRotation(dYaw, dPitch);
    _driver.markDirty();

    _velYaw = (dYaw / 0.016).clamp(-16.0, 16.0);
    _velPitch = (dPitch / 0.016).clamp(-16.0, 16.0);

    final double arc = math.sqrt(dYaw * dYaw + dPitch * dPitch);
    _dragArcAccum += arc;
    if (_dragArcAccum >= 0.36) {
      _dragArcAccum = 0.0;
      if (widget.active) {
        MochiFineHaptics.softTick();
      }
    }
  }

  void _onPanEnd(DragEndDetails d) {
    _isDragging = false;
    final Offset pxPerSec = d.velocity.pixelsPerSecond;
    const double sensitivity = 0.0085;
    if (pxPerSec.distance > 40.0) {
      _velYaw = (pxPerSec.dx * sensitivity).clamp(-18.0, 18.0);
      _velPitch = (-pxPerSec.dy * sensitivity).clamp(-18.0, 18.0);
    }
  }

  void _onTap() {
    if (widget.active) {
      MochiFineHaptics.tick();
    }
    if (widget.onTapToggle != null) {
      widget.onTapToggle!();
    } else {
      _trigger3DSpinMorph(_modelMixCtrl.value < 0.5);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _pulseCtrl.dispose();
    _modelMixCtrl.dispose();
    _driver.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool ready = _shader != null && _textures != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: _onPanStart,
      onPanUpdate: _onPanUpdate,
      onPanEnd: _onPanEnd,
      onPanCancel: () => _isDragging = false,
      onTap: _onTap,
      child: RepaintBoundary(
        child: SizedBox(
          width: 258,
          height: 258,
          child: !ready
              ? const SizedBox.expand()
              : CustomPaint(
                  painter: _Raymarched3DGlassPainter(
                    shader: _shader!,
                    textures: _textures!,
                    driver: _driver,
                    modelMixAnim: _modelMixCtrl,
                    pulseAnim: _pulseCtrl,
                  ),
                ),
        ),
      ),
    );
  }
}

class _Raymarched3DGlassPainter extends CustomPainter {
  final ui.FragmentShader shader;
  final _Baked3DIconTextures textures;
  final _Glass3DRenderDriver driver;
  final Animation<double> modelMixAnim;
  final Animation<double> pulseAnim;

  _Raymarched3DGlassPainter({
    required this.shader,
    required this.textures,
    required this.driver,
    required this.modelMixAnim,
    required this.pulseAnim,
  }) : super(repaint: Listenable.merge([driver, modelMixAnim, pulseAnim]));

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final matrix = canvas.getTransform();
    final List<double> rot = driver.rot;

    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, matrix[12])
      ..setFloat(3, matrix[13])
      ..setFloat(4, matrix[0])
      ..setFloat(5, matrix[5])
      ..setFloat(6, driver.elapsedSec)
      ..setFloat(7, modelMixAnim.value.clamp(0.0, 1.0))
      ..setFloat(8, pulseAnim.value.clamp(-0.6, 1.4))
      ..setFloat(9, rot[0])
      ..setFloat(10, rot[1])
      ..setFloat(11, rot[2])
      ..setFloat(12, rot[3])
      ..setFloat(13, rot[4])
      ..setFloat(14, rot[5])
      ..setFloat(15, rot[6])
      ..setFloat(16, rot[7])
      ..setFloat(17, rot[8])
      ..setImageSampler(0, textures.colorClassic)
      ..setImageSampler(1, textures.colorAurora)
      ..setImageSampler(2, textures.sdfClassic)
      ..setImageSampler(3, textures.sdfAurora);

    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(covariant _Raymarched3DGlassPainter oldDelegate) {
    return oldDelegate.shader != shader || oldDelegate.textures != textures;
  }
}

/// 第 2 步：选择主题（经典 vs 极光 双微缩手机同屏实时对比）
class _ChooseThemeStepView extends StatelessWidget {
  final Animation<double> stagger;
  final String selectedThemeId;
  final ValueChanged<String> onSelect;

  const _ChooseThemeStepView({
    required this.stagger,
    required this.selectedThemeId,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final bool isAurora = selectedThemeId == 'aurora';
    final String desc = isAurora
        ? '星夜靛蓝搭配樱花粉流光与光谱折射流体玻璃。'
        : '深邃纯黑 OLED 搭配 120Hz 水滴折射流体玻璃。';

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
      child: Column(
        children: [
          _MochiStaggerReveal(
            timeline: stagger,
            order: 0,
            child: const Text(
              '选择主题',
              style: TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          _MochiStaggerReveal(
            timeline: stagger,
            order: 1,
            child: SizedBox(
              height: 42,
              child: Center(
                child: MochiBlurText(
                  desc,
                  hapticOnChange: true,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.64),
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          _MochiStaggerReveal(
            timeline: stagger,
            order: 2,
            popScale: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: MochiDualThemeCards(
                selectedThemeId: selectedThemeId,
                onSelect: onSelect,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 第 3 步：准备就绪（圆环 360° 蓄力扫满 -> 实心圆 Q 弹爆开 + 对勾一笔画出 + 确认震动）
class _DoneStepView extends StatefulWidget {
  final Animation<double> stagger;
  final String selectedThemeId;
  final Color accentColor;
  final bool active;

  const _DoneStepView({
    required this.stagger,
    required this.selectedThemeId,
    required this.accentColor,
    required this.active,
  });

  @override
  State<_DoneStepView> createState() => _DoneStepViewState();
}

class _DoneStepViewState extends State<_DoneStepView>
    with TickerProviderStateMixin {
  late final AnimationController _ringCtrl;
  late final AnimationController _tickCtrl;
  late final AnimationController _popCtrl;
  int _runId = 0;

  @override
  void initState() {
    super.initState();
    _ringCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _tickCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _popCtrl = AnimationController.unbounded(vsync: this, value: 0.72);
    if (widget.active) {
      _playSequence();
    }
  }

  @override
  void didUpdateWidget(covariant _DoneStepView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      _playSequence();
    } else if (oldWidget.active && !widget.active) {
      _runId++;
    }
  }

  Future<void> _playSequence() async {
    final int id = ++_runId;
    _ringCtrl.value = 0.0;
    _tickCtrl.value = 0.0;
    _popCtrl.value = 0.72;

    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted || id != _runId) return;

    // 1. 圆环弹出 + 360° 蓄力扫过，途中配 3 次递进丝绒微刻度震动
    _popCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 260.0, damping: 13.5),
        0.72,
        1.0,
        0.8,
      ),
    );

    bool t1 = false, t2 = false, t3 = false;
    void onRingTick() {
      if (!widget.active || id != _runId) return;
      final double v = _ringCtrl.value;
      if (!t1 && v >= 0.25) {
        t1 = true;
        MochiFineHaptics.softTick();
      } else if (!t2 && v >= 0.58) {
        t2 = true;
        MochiFineHaptics.softTick();
      } else if (!t3 && v >= 0.85) {
        t3 = true;
        MochiFineHaptics.softTick();
      }
    }

    _ringCtrl.addListener(onRingTick);
    try {
      await _ringCtrl.forward(from: 0.0);
    } finally {
      _ringCtrl.removeListener(onRingTick);
    }
    if (!mounted || id != _runId) return;

    // 2. 圆环闭合瞬间：实心主题色爆开 + 扎实确认震动 + 300ms 画出白色圆头对勾！
    if (widget.active) {
      MochiFineHaptics.confirm();
    }
    _popCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 340.0, damping: 14.0),
        0.94,
        1.0,
        1.6,
      ),
    );
    await _tickCtrl.forward(from: 0.0);
  }

  @override
  void dispose() {
    _runId++;
    _ringCtrl.dispose();
    _tickCtrl.dispose();
    _popCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isAurora = widget.selectedThemeId == 'aurora';
    final String summary = isAurora
        ? '星夜极光 · 靛蓝与樱花粉折射流体玻璃'
        : '经典纯黑 · 沉浸 OLED 与水滴流体玻璃';

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: Listenable.merge([_ringCtrl, _tickCtrl, _popCtrl]),
              builder: (context, _) {
                final double ring =
                    Curves.fastOutSlowIn.transform(_ringCtrl.value);
                final double tick =
                    Curves.fastOutSlowIn.transform(_tickCtrl.value);
                final double scale = _popCtrl.value.clamp(0.5, 1.25);

                return Opacity(
                  opacity: (ring * 3.0).clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: scale,
                    child: CustomPaint(
                      size: const Size(112, 112),
                      painter: _MochiDoneBadgePainter(
                        ringProgress: ring,
                        tickProgress: tick,
                        color: widget.accentColor,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 28),
            _MochiStaggerReveal(
              timeline: widget.stagger,
              order: 1,
              child: const Text(
                '准备就绪',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 10),
            _MochiStaggerReveal(
              timeline: widget.stagger,
              order: 2,
              child: MochiBlurText(
                summary,
                style: TextStyle(
                  color: widget.accentColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
            _MochiStaggerReveal(
              timeline: widget.stagger,
              order: 3,
              child: Text(
                '这些设置随时可在「外观」页自由修改。',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.54),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MochiDoneBadgePainter extends CustomPainter {
  final double ringProgress;
  final double tickProgress;
  final Color color;

  const _MochiDoneBadgePainter({
    required this.ringProgress,
    required this.tickProgress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double stroke = 5.5;
    final Offset center = Offset(size.width * 0.5, size.height * 0.5);
    final double r = size.shortestSide * 0.5 - stroke * 0.5;

    if (tickProgress > 0.005) {
      // 柔和外光晕
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = color.withValues(alpha: 0.36 * tickProgress)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18.0),
      );
      canvas.drawCircle(
        center,
        r,
        Paint()..color = color.withValues(alpha: tickProgress),
      );
    }

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      -math.pi * 0.5,
      2.0 * math.pi * ringProgress,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );

    if (tickProgress > 0.005) {
      final Path fullCheck = Path()
        ..moveTo(size.width * 0.30, size.height * 0.52)
        ..lineTo(size.width * 0.44, size.height * 0.66)
        ..lineTo(size.width * 0.71, size.height * 0.37);

      final Path drawn = Path();
      for (final m in fullCheck.computeMetrics()) {
        drawn.addPath(m.extractPath(0.0, m.length * tickProgress), Offset.zero);
      }

      canvas.drawPath(
        drawn,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 1.28
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MochiDoneBadgePainter oldDelegate) {
    return oldDelegate.ringProgress != ringProgress ||
        oldDelegate.tickProgress != tickProgress ||
        oldDelegate.color != color;
  }
}

class _MochiPageControlDots extends StatelessWidget {
  final int count;
  final double position;
  final Color activeColor;
  final ValueChanged<int> onTapDot;

  const _MochiPageControlDots({
    required this.count,
    required this.position,
    required this.activeColor,
    required this.onTapDot,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        final double selectedness = (1.0 - (position - i).abs()).clamp(0.0, 1.0);
        final double w = lerpDouble(7.5, 22.0, selectedness)!;
        final Color c = Color.lerp(
          Colors.white.withValues(alpha: 0.24),
          Colors.white,
          selectedness,
        )!;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTapDot(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Container(
              width: w,
              height: 7.5,
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        );
      }),
    );
  }
}
