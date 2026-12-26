import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../src/shader_loader.dart';

/// 全局缓存并预热 Mochi 2-Blob `smin` 融球折射流体玻璃 + 面板退后圆角背景着色器 (`shaders/mochi_metaball_glass.frag`)
class MochiMetaballShaderCache {
  MochiMetaballShaderCache._();

  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram?>? _loadingFuture;

  static ui.FragmentShader? tryCreateSync() => _program?.fragmentShader();

  static Future<ui.FragmentProgram?> ensureLoaded() {
    if (_program != null) {
      return Future<ui.FragmentProgram?>.value(_program);
    }
    if (_loadingFuture != null) return _loadingFuture!;
    _loadingFuture = loadGhnShaderProgram('mochi_metaball_glass.frag').then<ui.FragmentProgram?>((prog) {
      _program = prog;
      return prog;
    }).catchError((Object e) {
      debugPrint('[MochiMetaballGlass] Failed to load shader: $e');
      return null;
    });
    return _loadingFuture!;
  }
}

/// 单通道 Impeller `BackdropFilterLayer` 实时 G2 超圆 + 2-Blob `smin` 融球光学折射流体玻璃渲染面：
/// - `platterRect == null` 时自动采用当前 `RenderBox` 布局后的精确 `Offset.zero & size`（彻底解决 `Row` 无限宽约束下胶囊被截断为圆的问题）；
/// - 支持单块胶囊/圆钮（`partnerRect == null`）以及按钮水滴 + 菜单面板双块拉丝平滑并集（`blendDp > 0`）；
/// - 1:1 移植 `LiquidShaders.kt` + `LiquidRecipe.kt` 双弯月面斜面折射、`erfp` 解析软投影、`FaceRegularDark` <-> `FaceThickDark` 材质连续变厚与亮底网页黑曜补偿。
class MochiMetaballGlassSurface extends StatefulWidget {
  final Rect? platterRect;
  final double platterRadius;
  final Rect? partnerRect;
  final double partnerRadius;
  final double blendDp;
  final double refractHeightDp;
  final double refractAmountDp;
  final double blurRadiusDp;
  final Color glassTint;
  final Offset? touchLocal;
  final double glowStrength;
  final double glowSigmaDp;
  final double shadowAlpha;
  final double overallAlpha;
  final double thick;
  final double mode;
  final bool rawRefractUniforms;
  final Listenable? ancestorMotion;
  final BackdropKey? blurBackdropKey;
  final Widget? child;

  const MochiMetaballGlassSurface({
    super.key,
    this.platterRect,
    required this.platterRadius,
    this.partnerRect,
    this.partnerRadius = 0.0,
    this.blendDp = 0.0,
    this.refractHeightDp = 12.0,
    this.refractAmountDp = 18.0,
    this.blurRadiusDp = 8.5,
    this.glassTint = const Color(0x00000000),
    this.touchLocal,
    this.glowStrength = 0.0,
    this.glowSigmaDp = 56.0,
    this.shadowAlpha = 0.0,
    this.overallAlpha = 1.0,
    this.thick = 0.0,
    this.mode = 0.0,
    this.rawRefractUniforms = false,
    this.ancestorMotion,
    this.blurBackdropKey,
    this.child,
  });

  /// 单通道 120Hz 原版 3D 球面色散折射流体玻璃（1:1 同源 `liquid_glass_widgets` `GlassQuality.premium` + 2-Blob `smoothUnion` 水滴融合 + 镂空外柔影）：
  /// 零 `Picture.toImageSync`、零每帧纹理创建销毁、零 `Path.combine`，全程满帧丝滑。
  const MochiMetaballGlassSurface.signatureLiquid({
    super.key,
    this.platterRect,
    required this.platterRadius,
    this.partnerRect,
    this.partnerRadius = 0.0,
    this.blendDp = 0.0,
    double thickness = 30.0,
    double refractiveIndex = 1.59,
    double blurSigmaDp = 3.5,
    Color glassColor = const Color(0x461C1C1E),
    double chromaticAberration = 0.30,
    this.touchLocal,
    this.glowStrength = 0.0,
    this.glowSigmaDp = 64.0,
    this.shadowAlpha = 0.0,
    this.overallAlpha = 1.0,
    this.ancestorMotion,
    this.blurBackdropKey,
    this.child,
  })  : refractHeightDp = thickness,
        refractAmountDp = refractiveIndex,
        blurRadiusDp = blurSigmaDp,
        glassTint = glassColor,
        thick = chromaticAberration,
        mode = 2.0,
        rawRefractUniforms = true;

  @override
  State<MochiMetaballGlassSurface> createState() =>
      _MochiMetaballGlassSurfaceState();
}

class _MochiMetaballGlassSurfaceState extends State<MochiMetaballGlassSurface>
    with WidgetsBindingObserver {
  ui.FragmentShader? _shader;
  Timer? _metricsSettleTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _shader = MochiMetaballShaderCache.tryCreateSync();
    if (_shader == null) {
      MochiMetaballShaderCache.ensureLoaded().then((prog) {
        if (mounted && prog != null && _shader == null) {
          setState(() {
            _shader = prog.fragmentShader();
          });
        }
      });
    }
  }

  void _markRenderDirty() {
    if (!mounted) return;
    context.findRenderObject()?.markNeedsPaint();
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  void didChangeMetrics() {
    _markRenderDirty();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markRenderDirty());
    _metricsSettleTimer?.cancel();
    _metricsSettleTimer = Timer(const Duration(milliseconds: 160), _markRenderDirty);
  }

  @override
  void dispose() {
    _metricsSettleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double dpr = MediaQuery.devicePixelRatioOf(context);
    if (_shader == null) {
      return _FallbackMochiGlassBox(
        platterRect: widget.platterRect,
        platterRadius: widget.platterRadius,
        overallAlpha: widget.overallAlpha,
        child: widget.child,
      );
    }

    return _MochiMetaballRenderWidget(
      shader: _shader!,
      dpr: dpr,
      platterRect: widget.platterRect,
      platterRadius: widget.platterRadius,
      partnerRect: widget.partnerRect,
      partnerRadius: widget.partnerRadius,
      blendDp: widget.blendDp,
      refractHeightDp: widget.refractHeightDp,
      refractAmountDp: widget.refractAmountDp,
      blurRadiusDp: widget.blurRadiusDp,
      glassTint: widget.glassTint,
      touchLocal: widget.touchLocal,
      glowStrength: widget.glowStrength,
      glowSigmaDp: widget.glowSigmaDp,
      shadowAlpha: widget.shadowAlpha,
      overallAlpha: widget.overallAlpha,
      thick: widget.thick,
      mode: widget.mode,
      rawRefractUniforms: widget.rawRefractUniforms,
      ancestorMotion: widget.ancestorMotion,
      blurBackdropKey: widget.blurBackdropKey,
      child: widget.child,
    );
  }
}

class _FallbackMochiGlassBox extends StatelessWidget {
  final Rect? platterRect;
  final double platterRadius;
  final double overallAlpha;
  final Widget? child;

  const _FallbackMochiGlassBox({
    required this.platterRect,
    required this.platterRadius,
    required this.overallAlpha,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final Widget glass = Opacity(
      opacity: overallAlpha.clamp(0.0, 1.0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(platterRadius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xCC22242A),
              borderRadius: BorderRadius.circular(platterRadius),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
                width: 0.75,
              ),
            ),
            child: platterRect == null ? child : null,
          ),
        ),
      ),
    );

    if (platterRect == null) return glass;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(rect: platterRect!, child: glass),
        if (child != null) child!,
      ],
    );
  }
}

class _MochiMetaballRenderWidget extends SingleChildRenderObjectWidget {
  final ui.FragmentShader shader;
  final double dpr;
  final Rect? platterRect;
  final double platterRadius;
  final Rect? partnerRect;
  final double partnerRadius;
  final double blendDp;
  final double refractHeightDp;
  final double refractAmountDp;
  final double blurRadiusDp;
  final Color glassTint;
  final Offset? touchLocal;
  final double glowStrength;
  final double glowSigmaDp;
  final double shadowAlpha;
  final double overallAlpha;
  final double thick;
  final double mode;
  final bool rawRefractUniforms;
  final Listenable? ancestorMotion;
  final BackdropKey? blurBackdropKey;

  const _MochiMetaballRenderWidget({
    required this.shader,
    required this.dpr,
    required this.platterRect,
    required this.platterRadius,
    required this.partnerRect,
    required this.partnerRadius,
    required this.blendDp,
    required this.refractHeightDp,
    required this.refractAmountDp,
    required this.blurRadiusDp,
    required this.glassTint,
    required this.touchLocal,
    required this.glowStrength,
    required this.glowSigmaDp,
    required this.shadowAlpha,
    required this.overallAlpha,
    required this.thick,
    required this.mode,
    required this.rawRefractUniforms,
    this.ancestorMotion,
    this.blurBackdropKey,
    super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderMochiMetaballGlass(
      shader: shader,
      dpr: dpr,
      platterRect: platterRect,
      platterRadius: platterRadius,
      partnerRect: partnerRect,
      partnerRadius: partnerRadius,
      blendDp: blendDp,
      refractHeightDp: refractHeightDp,
      refractAmountDp: refractAmountDp,
      blurRadiusDp: blurRadiusDp,
      glassTint: glassTint,
      touchLocal: touchLocal,
      glowStrength: glowStrength,
      glowSigmaDp: glowSigmaDp,
      shadowAlpha: shadowAlpha,
      overallAlpha: overallAlpha,
      thick: thick,
      mode: mode,
      rawRefractUniforms: rawRefractUniforms,
      ancestorMotion: ancestorMotion,
      blurBackdropKey: blurBackdropKey,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderMochiMetaballGlass renderObject,
  ) {
    renderObject
      ..shader = shader
      ..dpr = dpr
      ..platterRect = platterRect
      ..platterRadius = platterRadius
      ..partnerRect = partnerRect
      ..partnerRadius = partnerRadius
      ..blendDp = blendDp
      ..refractHeightDp = refractHeightDp
      ..refractAmountDp = refractAmountDp
      ..blurRadiusDp = blurRadiusDp
      ..glassTint = glassTint
      ..touchLocal = touchLocal
      ..glowStrength = glowStrength
      ..glowSigmaDp = glowSigmaDp
      ..shadowAlpha = shadowAlpha
      ..overallAlpha = overallAlpha
      ..thick = thick
      ..mode = mode
      ..rawRefractUniforms = rawRefractUniforms
      ..ancestorMotion = ancestorMotion
      ..blurBackdropKey = blurBackdropKey;
  }
}

class _RenderMochiMetaballGlass extends RenderProxyBox {
  _RenderMochiMetaballGlass({
    required ui.FragmentShader shader,
    required double dpr,
    required Rect? platterRect,
    required double platterRadius,
    required Rect? partnerRect,
    required double partnerRadius,
    required double blendDp,
    required double refractHeightDp,
    required double refractAmountDp,
    required double blurRadiusDp,
    required Color glassTint,
    required Offset? touchLocal,
    required double glowStrength,
    required double glowSigmaDp,
    required double shadowAlpha,
    required double overallAlpha,
    required double thick,
    required double mode,
    required bool rawRefractUniforms,
    Listenable? ancestorMotion,
    BackdropKey? blurBackdropKey,
  })  : _shader = shader,
        _dpr = dpr,
        _platterRect = platterRect,
        _platterRadius = platterRadius,
        _partnerRect = partnerRect,
        _partnerRadius = partnerRadius,
        _blendDp = blendDp,
        _refractHeightDp = refractHeightDp,
        _refractAmountDp = refractAmountDp,
        _blurRadiusDp = blurRadiusDp,
        _glassTint = glassTint,
        _touchLocal = touchLocal,
        _glowStrength = glowStrength,
        _glowSigmaDp = glowSigmaDp,
        _shadowAlpha = shadowAlpha,
        _overallAlpha = overallAlpha,
        _thick = thick,
        _mode = mode,
        _rawRefractUniforms = rawRefractUniforms,
        _ancestorMotion = ancestorMotion,
        _blurBackdropKey = blurBackdropKey;

  ui.FragmentShader _shader;
  set shader(ui.FragmentShader v) {
    if (_shader == v) return;
    _shader = v;
    markNeedsPaint();
  }

  double _dpr;
  set dpr(double v) {
    if (_dpr == v) return;
    _dpr = v;
    markNeedsPaint();
  }

  Rect? _platterRect;
  set platterRect(Rect? v) {
    if (_platterRect == v) return;
    _platterRect = v;
    markNeedsPaint();
  }

  double _platterRadius;
  set platterRadius(double v) {
    if (_platterRadius == v) return;
    _platterRadius = v;
    markNeedsPaint();
  }

  Rect? _partnerRect;
  set partnerRect(Rect? v) {
    if (_partnerRect == v) return;
    _partnerRect = v;
    markNeedsPaint();
  }

  double _partnerRadius;
  set partnerRadius(double v) {
    if (_partnerRadius == v) return;
    _partnerRadius = v;
    markNeedsPaint();
  }

  double _blendDp;
  set blendDp(double v) {
    if (_blendDp == v) return;
    _blendDp = v;
    markNeedsPaint();
  }

  double _refractHeightDp;
  set refractHeightDp(double v) {
    if (_refractHeightDp == v) return;
    _refractHeightDp = v;
    markNeedsPaint();
  }

  double _refractAmountDp;
  set refractAmountDp(double v) {
    if (_refractAmountDp == v) return;
    _refractAmountDp = v;
    markNeedsPaint();
  }

  double _blurRadiusDp;
  set blurRadiusDp(double v) {
    if (_blurRadiusDp == v) return;
    _blurRadiusDp = v;
    markNeedsPaint();
  }

  Color _glassTint;
  set glassTint(Color v) {
    if (_glassTint == v) return;
    _glassTint = v;
    markNeedsPaint();
  }

  Offset? _touchLocal;
  set touchLocal(Offset? v) {
    if (_touchLocal == v) return;
    _touchLocal = v;
    markNeedsPaint();
  }

  double _glowStrength;
  set glowStrength(double v) {
    if (_glowStrength == v) return;
    _glowStrength = v;
    markNeedsPaint();
  }

  double _glowSigmaDp;
  set glowSigmaDp(double v) {
    if (_glowSigmaDp == v) return;
    _glowSigmaDp = v;
    markNeedsPaint();
  }

  double _shadowAlpha;
  set shadowAlpha(double v) {
    if (_shadowAlpha == v) return;
    _shadowAlpha = v;
    markNeedsPaint();
  }

  double _overallAlpha;
  set overallAlpha(double v) {
    if (_overallAlpha == v) return;
    _overallAlpha = v;
    markNeedsPaint();
  }

  double _thick;
  set thick(double v) {
    if (_thick == v) return;
    _thick = v;
    markNeedsPaint();
  }

  double _mode;
  set mode(double v) {
    if (_mode == v) return;
    _mode = v;
    markNeedsPaint();
  }

  bool _rawRefractUniforms;
  set rawRefractUniforms(bool v) {
    if (_rawRefractUniforms == v) return;
    _rawRefractUniforms = v;
    markNeedsPaint();
  }

  Listenable? _ancestorMotion;
  set ancestorMotion(Listenable? v) {
    if (_ancestorMotion == v) return;
    if (attached) {
      _ancestorMotion?.removeListener(markNeedsPaint);
      v?.addListener(markNeedsPaint);
    }
    _ancestorMotion = v;
  }

  BackdropKey? _blurBackdropKey;
  set blurBackdropKey(BackdropKey? v) {
    if (_blurBackdropKey == v) return;
    _blurBackdropKey = v;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _ancestorMotion?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _ancestorMotion?.removeListener(markNeedsPaint);
    super.detach();
  }

  final LayerHandle<_GlassTransformTrackingLayer> _trackerHandle =
      LayerHandle<_GlassTransformTrackingLayer>();
  final LayerHandle<ClipRRectLayer> _blurRRectHandle =
      LayerHandle<ClipRRectLayer>();
  final LayerHandle<ClipPathLayer> _blurClipHandle =
      LayerHandle<ClipPathLayer>();
  final LayerHandle<BackdropFilterLayer> _blurFilterHandle =
      LayerHandle<BackdropFilterLayer>();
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
    _trackerHandle.layer = null;
    _blurRRectHandle.layer = null;
    _blurClipHandle.layer = null;
    _blurFilterHandle.layer = null;
    _clipHandle.layer = null;
    _filterHandle.layer = null;
    super.dispose();
  }

  Path _buildBlurClipPath(
    Rect platterLocal,
    double platterR,
    Rect? partnerLocal,
    double partnerR,
    double blendDp,
    Offset offset,
  ) {
    final Rect pA = platterLocal.shift(offset);
    final Path path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          pA,
          Radius.circular(
            platterR.clamp(0.0, math.min(pA.width, pA.height) * 0.5),
          ),
        ),
      );
    if (partnerLocal != null && !partnerLocal.isEmpty) {
      final Rect pB = partnerLocal.shift(offset);
      path.addRRect(
        RRect.fromRectAndRadius(
          pB,
          Radius.circular(
            partnerR.clamp(0.0, math.min(pB.width, pB.height) * 0.5),
          ),
        ),
      );
      if (blendDp > 1.0) {
        final Offset mid = Offset.lerp(pA.center, pB.center, 0.5)!;
        final double neckW =
            math.min(pA.width, pB.width) * 0.88 + blendDp * 0.65;
        final double neckH =
            math.min(pA.height, pB.height) * 0.88 + blendDp * 0.65;
        final Rect neckRect =
            Rect.fromCenter(center: mid, width: neckW, height: neckH);
        if (pA.inflate(blendDp * 0.5).overlaps(neckRect) &&
            pB.inflate(blendDp * 0.5).overlaps(neckRect)) {
          path.addRRect(
            RRect.fromRectAndRadius(
              neckRect,
              Radius.circular(math.min(neckW, neckH) * 0.45),
            ),
          );
        }
      }
    }
    return path;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final Rect resolvedPlatter = _platterRect ?? (Offset.zero & size);
    if (resolvedPlatter.isEmpty ||
        _overallAlpha <= 0.002 ||
        !ui.ImageFilter.isShaderFilterSupported) {
      _trackerHandle.layer = null;
      _blurRRectHandle.layer = null;
      _blurClipHandle.layer = null;
      _blurFilterHandle.layer = null;
      _clipHandle.layer = null;
      _filterHandle.layer = null;
      super.paint(context, offset);
      return;
    }
    final Size screenSize = _rootScreenSize;
    if (screenSize.isEmpty) {
      super.paint(context, offset);
      return;
    }

    // 实时追踪祖先路由侧推 / 抽屉滑动 / 列表滚动矩阵变化，并在变化时确保触发下一帧精确重绘（彻底根除 RepaintBoundary 内位移后透明消失）
    final tracker = (_trackerHandle.layer ??= _GlassTransformTrackingLayer())
      ..renderObject = this
      ..onTransformChanged = () {
        if (attached) {
          markNeedsPaint();
          SchedulerBinding.instance.ensureVisualUpdate();
        }
      };
    context.pushLayer(tracker, (_, _) {}, offset);

    final double dpr = _dpr;
    final Matrix4 toRoot = getTransformTo(null);

    final Rect platterScreen =
        MatrixUtils.transformRect(toRoot, resolvedPlatter);
    final double scaleApprox =
        platterScreen.width / math.max(1e-3, resolvedPlatter.width);

    final bool hasPartner =
        _partnerRect != null && !_partnerRect!.isEmpty;
    final Rect partnerScreen = hasPartner
        ? MatrixUtils.transformRect(toRoot, _partnerRect!)
        : platterScreen;

    final Offset touchScreen = _touchLocal != null
        ? MatrixUtils.transformPoint(toRoot, _touchLocal!)
        : platterScreen.center;

    // 单胶囊外投影走 Impeller 原生解析 RRect 镂空阴影（0 离屏纹理），将 BackdropFilter 像素面积骤降 5~6 倍！
    // 双水滴融合态仍由着色器 erfp 无缝绘制融球联体投影，外观 100% 保持不变。
    final bool useCanvasSingleShadow =
        !hasPartner && _mode >= 1.5 && _shadowAlpha > 0.002;
    if (useCanvasSingleShadow) {
      final Rect pA = resolvedPlatter.shift(offset);
      final double clampedR =
          _platterRadius.clamp(0.0, math.min(pA.width, pA.height) * 0.5);
      final RRect pillRRect = RRect.fromRectAndRadius(
        pA,
        Radius.circular(clampedR),
      );
      final Path exteriorClip = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(pA.inflate(36.0))
        ..addRRect(pillRRect);
      final double shAlpha =
          (_shadowAlpha * _overallAlpha).clamp(0.0, 0.36);
      final Canvas canvas = context.canvas;
      canvas.save();
      canvas.clipPath(exteriorClip);
      canvas.drawRRect(
        pillRRect.shift(const Offset(0.0, 5.5)),
        Paint()
          ..color = Colors.black.withValues(alpha: shAlpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9.9),
      );
      canvas.restore();
    }

    final double shaderShadowAlpha =
        useCanvasSingleShadow ? 0.0 : _shadowAlpha.clamp(0.0, 1.0);

    _shader
      ..setFloat(0, screenSize.width * dpr)
      ..setFloat(1, screenSize.height * dpr)
      ..setFloat(2, platterScreen.center.dx * dpr)
      ..setFloat(3, platterScreen.center.dy * dpr)
      ..setFloat(4, platterScreen.width * 0.5 * dpr)
      ..setFloat(5, platterScreen.height * 0.5 * dpr)
      ..setFloat(6, _platterRadius * scaleApprox * dpr)
      ..setFloat(7, partnerScreen.center.dx * dpr)
      ..setFloat(8, partnerScreen.center.dy * dpr)
      ..setFloat(9, partnerScreen.width * 0.5 * dpr)
      ..setFloat(10, partnerScreen.height * 0.5 * dpr)
      ..setFloat(11, _partnerRadius * scaleApprox * dpr)
      ..setFloat(12, _blendDp * scaleApprox * dpr)
      ..setFloat(13, hasPartner ? 1.0 : 0.0)
      ..setFloat(14, dpr)
      ..setFloat(
          15, _rawRefractUniforms ? _refractHeightDp : _refractHeightDp * dpr)
      ..setFloat(
          16, _rawRefractUniforms ? _refractAmountDp : _refractAmountDp * dpr)
      ..setFloat(17, _blurRadiusDp * dpr)
      ..setFloat(18, _glassTint.r)
      ..setFloat(19, _glassTint.g)
      ..setFloat(20, _glassTint.b)
      ..setFloat(21, _glassTint.a)
      ..setFloat(22, touchScreen.dx * dpr)
      ..setFloat(23, touchScreen.dy * dpr)
      ..setFloat(24, _glowStrength.clamp(0.0, 1.0))
      ..setFloat(25, _glowSigmaDp * dpr)
      ..setFloat(26, shaderShadowAlpha)
      ..setFloat(27, _overallAlpha.clamp(0.0, 1.0))
      ..setFloat(28, _thick.clamp(0.0, 2.0))
      ..setFloat(29, _mode);

    final BackdropFilterLayer filterLayer =
        (_filterHandle.layer ??= BackdropFilterLayer())
          ..backdropKey = null
          ..filter = ui.ImageFilter.shader(_shader);

    Rect unionLocal = resolvedPlatter;
    if (hasPartner) {
      unionLocal = unionLocal.expandToInclude(_partnerRect!);
    }

    // Mode 2 (原版 3D 球面折射流体玻璃)：
    // Pass 1 使用 Impeller 原生多通道连续高斯模糊（彻底消除背面文字离散重影）；
    // 单胶囊时走硬件解析 ClipRRectLayer（零 Path 分配与模板细分）并支持同级 BackdropGroup 共享一次背景捕获！
    if (_mode >= 1.5 && _blurRadiusDp > 0.05) {
      final BackdropFilterLayer blurLayer =
          (_blurFilterHandle.layer ??= BackdropFilterLayer())
            ..backdropKey = _blurBackdropKey
            ..filter = ui.ImageFilter.blur(
              sigmaX: _blurRadiusDp,
              sigmaY: _blurRadiusDp,
              tileMode: TileMode.mirror,
            );
      if (!hasPartner) {
        _blurClipHandle.layer = null;
        final Rect pA = resolvedPlatter.shift(offset);
        final RRect rrect = RRect.fromRectAndRadius(
          pA,
          Radius.circular(
            _platterRadius.clamp(0.0, math.min(pA.width, pA.height) * 0.5),
          ),
        );
        _blurRRectHandle.layer = context.pushClipRRect(
          needsCompositing,
          Offset.zero,
          pA,
          rrect,
          (PaintingContext blurCtx, Offset _) {
            blurCtx.pushLayer(
              blurLayer,
              (PaintingContext _, Offset _) {},
              Offset.zero,
            );
          },
          oldLayer: _blurRRectHandle.layer,
        );
      } else {
        _blurRRectHandle.layer = null;
        final Path blurClipPath = _buildBlurClipPath(
          resolvedPlatter,
          _platterRadius,
          _partnerRect,
          _partnerRadius,
          _blendDp,
          offset,
        );
        _blurClipHandle.layer = context.pushClipPath(
          needsCompositing,
          Offset.zero,
          unionLocal.inflate(_blendDp * 0.35 + 2.0).shift(offset),
          blurClipPath,
          (PaintingContext blurCtx, Offset _) {
            blurCtx.pushLayer(
              blurLayer,
              (PaintingContext _, Offset _) {},
              Offset.zero,
            );
          },
          oldLayer: _blurClipHandle.layer,
        );
      }
    } else {
      _blurFilterHandle.layer = null;
      _blurRRectHandle.layer = null;
      _blurClipHandle.layer = null;
    }

    // 紧致非对称裁切框：单胶囊仅扩 2.5dp；双水滴融合有外投影时仅按 erfp 真实衰减域（左/右 26、上 21、下 31）裁切
    final double extraBlend = hasPartner ? _blendDp * 0.35 : 0.0;
    final Rect clipLocal;
    if (shaderShadowAlpha > 0.002) {
      final Rect shifted = unionLocal.shift(offset);
      clipLocal = Rect.fromLTRB(
        shifted.left - (26.0 + extraBlend),
        shifted.top - (21.0 + extraBlend),
        shifted.right + (26.0 + extraBlend),
        shifted.bottom + (31.0 + extraBlend),
      );
    } else {
      clipLocal = unionLocal.inflate(2.5 + extraBlend).shift(offset);
    }

    _clipHandle.layer = context.pushClipRect(
      needsCompositing,
      Offset.zero,
      clipLocal,
      (PaintingContext innerCtx, Offset _) {
        innerCtx.pushLayer(
          filterLayer,
          (PaintingContext leafCtx, Offset _) {
            super.paint(leafCtx, offset);
          },
          Offset.zero,
        );
      },
      oldLayer: _clipHandle.layer,
    );
  }
}

class _GlassTransformTrackingLayer extends OffsetLayer {
  _RenderMochiMetaballGlass? renderObject;
  VoidCallback? onTransformChanged;
  Matrix4? _lastTransform;
  Size? _lastScreenSize;

  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    final ro = renderObject;
    if (ro == null || !ro.attached) return;
    final Matrix4 current = ro.getTransformTo(null);
    final Size curScreen = ro._rootScreenSize;
    if (!MatrixUtils.matrixEquals(current, _lastTransform) ||
        curScreen != _lastScreenSize) {
      _lastTransform = current;
      _lastScreenSize = curScreen;
      onTransformChanged?.call();
    }
  }
}

/// 1:1 Mochi `Modifier.mochiSheetBackdrop` 实时 GPU 退后圆角背景层（`uMode = 1.0`）：
/// 将抽屉底部真实的活动页面按顶部中心缩至 `0.93x`、下移至 `statusTop` 并裁出 `32dp` G2 超圆圆角叠于纯黑背景上，
/// 仅在抽屉上沿可见区执行采样，零额外页面重组与离屏重光栅化。
class MochiSheetBackdropSurface extends StatefulWidget {
  final double largeness;
  final double statusTopDp;
  final double visibleBottomDp;

  const MochiSheetBackdropSurface({
    super.key,
    required this.largeness,
    required this.statusTopDp,
    required this.visibleBottomDp,
  });

  @override
  State<MochiSheetBackdropSurface> createState() =>
      _MochiSheetBackdropSurfaceState();
}

class _MochiSheetBackdropSurfaceState extends State<MochiSheetBackdropSurface> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _shader = MochiMetaballShaderCache.tryCreateSync();
    if (_shader == null) {
      MochiMetaballShaderCache.ensureLoaded().then((prog) {
        if (mounted && prog != null && _shader == null) {
          setState(() {
            _shader = prog.fragmentShader();
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double l = widget.largeness.clamp(0.0, 1.0);
    if (l <= 0.002 || widget.visibleBottomDp <= 0.5) {
      return const SizedBox.shrink();
    }
    if (_shader == null) {
      return ColoredBox(
        color: Colors.black.withValues(alpha: (0.68 * l).clamp(0.0, 0.72)),
      );
    }
    return _MochiSheetBackdropRenderWidget(
      shader: _shader!,
      dpr: MediaQuery.devicePixelRatioOf(context),
      largeness: l,
      statusTopDp: widget.statusTopDp,
      visibleBottomDp: widget.visibleBottomDp,
    );
  }
}

class _MochiSheetBackdropRenderWidget extends LeafRenderObjectWidget {
  final ui.FragmentShader shader;
  final double dpr;
  final double largeness;
  final double statusTopDp;
  final double visibleBottomDp;

  const _MochiSheetBackdropRenderWidget({
    required this.shader,
    required this.dpr,
    required this.largeness,
    required this.statusTopDp,
    required this.visibleBottomDp,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderMochiSheetBackdrop(
      shader: shader,
      dpr: dpr,
      largeness: largeness,
      statusTopDp: statusTopDp,
      visibleBottomDp: visibleBottomDp,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderMochiSheetBackdrop renderObject,
  ) {
    renderObject
      ..shader = shader
      ..dpr = dpr
      ..largeness = largeness
      ..statusTopDp = statusTopDp
      ..visibleBottomDp = visibleBottomDp;
  }
}

class _RenderMochiSheetBackdrop extends RenderBox {
  _RenderMochiSheetBackdrop({
    required ui.FragmentShader shader,
    required double dpr,
    required double largeness,
    required double statusTopDp,
    required double visibleBottomDp,
  })  : _shader = shader,
        _dpr = dpr,
        _largeness = largeness,
        _statusTopDp = statusTopDp,
        _visibleBottomDp = visibleBottomDp;

  ui.FragmentShader _shader;
  set shader(ui.FragmentShader v) {
    if (_shader == v) return;
    _shader = v;
    markNeedsPaint();
  }

  double _dpr;
  set dpr(double v) {
    if (_dpr == v) return;
    _dpr = v;
    markNeedsPaint();
  }

  double _largeness;
  set largeness(double v) {
    if (_largeness == v) return;
    _largeness = v;
    markNeedsPaint();
  }

  double _statusTopDp;
  set statusTopDp(double v) {
    if (_statusTopDp == v) return;
    _statusTopDp = v;
    markNeedsPaint();
  }

  double _visibleBottomDp;
  set visibleBottomDp(double v) {
    if (_visibleBottomDp == v) return;
    _visibleBottomDp = v;
    markNeedsPaint();
  }

  final LayerHandle<ClipRectLayer> _clipHandle = LayerHandle<ClipRectLayer>();
  final LayerHandle<BackdropFilterLayer> _filterHandle =
      LayerHandle<BackdropFilterLayer>();

  @override
  bool get sizedByParent => true;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  Size get _rootScreenSize => switch (owner?.rootNode) {
        final RenderView rv => rv.size,
        final RenderBox rb => rb.size,
        _ => size,
      };

  @override
  void dispose() {
    _clipHandle.layer = null;
    _filterHandle.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_largeness <= 0.002 ||
        _visibleBottomDp <= 0.5 ||
        size.isEmpty ||
        !ui.ImageFilter.isShaderFilterSupported) {
      return;
    }

    final Size screenSize = _rootScreenSize;
    final double dpr = _dpr;

    for (int i = 0; i < 29; i++) {
      _shader.setFloat(i, 0.0);
    }
    _shader
      ..setFloat(0, screenSize.width * dpr)
      ..setFloat(1, screenSize.height * dpr)
      ..setFloat(2, _largeness.clamp(0.0, 1.0))
      ..setFloat(3, _statusTopDp * dpr)
      ..setFloat(14, dpr)
      ..setFloat(27, 1.0)
      ..setFloat(29, 1.0);

    final BackdropFilterLayer filterLayer =
        (_filterHandle.layer ??= BackdropFilterLayer())
          ..backdropKey = null
          ..filter = ui.ImageFilter.shader(_shader);

    final Rect clipRect = Rect.fromLTWH(
      offset.dx,
      offset.dy,
      size.width,
      math.min(size.height, _visibleBottomDp),
    );

    _clipHandle.layer = context.pushClipRect(
      needsCompositing,
      Offset.zero,
      clipRect,
      (PaintingContext innerCtx, Offset _) {
        innerCtx.pushLayer(
          filterLayer,
          (PaintingContext _, Offset _) {},
          Offset.zero,
        );
      },
      oldLayer: _clipHandle.layer,
    );
  }
}

/// Mochi 光学折射流体玻璃胶囊/圆形栏控件：
/// - 自适应子内容真实宽高（`platterRect: null` 直接读取 `RenderBox.size`，绝不因 `Row` 无界宽度坍缩）；
/// - 1:1 复刻 Mochi `_UIFlexInteraction` 按压微放大（`Grow` `1.0 -> 1.055`）+ 朝手指弹性轻移 + 实时折射弯曲 + 径向指尖光晕。
class MochiRefractiveBarSurface extends StatefulWidget {
  final double? width;
  final double height;
  final double? borderRadius;
  final EdgeInsetsGeometry padding;
  final Color glassTint;
  final double blurRadiusDp;
  final double refractHeightDp;
  final double refractAmountDp;
  final double shadowAlpha;
  final double pressGrowScale;
  final GlobalKey? surfaceKey;
  final Listenable? ancestorMotion;
  final Widget child;

  const MochiRefractiveBarSurface({
    super.key,
    this.width,
    required this.height,
    this.borderRadius,
    this.padding = EdgeInsets.zero,
    this.glassTint = const Color(0x00000000),
    this.blurRadiusDp = 8.5,
    this.refractHeightDp = 11.5,
    this.refractAmountDp = 18.0,
    this.shadowAlpha = 0.0,
    this.pressGrowScale = 1.055,
    this.surfaceKey,
    this.ancestorMotion,
    required this.child,
  });

  @override
  State<MochiRefractiveBarSurface> createState() =>
      _MochiRefractiveBarSurfaceState();
}

class _MochiRefractiveBarSurfaceState extends State<MochiRefractiveBarSurface>
    with TickerProviderStateMixin {
  late final AnimationController _glowCtrl;
  late final AnimationController _flexCtrl;
  Offset? _touchLocal;
  Offset _pointerDownLocal = Offset.zero;
  Offset _flexShift = Offset.zero;

  static const SpringDescription _pressSpring = SpringDescription(
    mass: 1.0,
    stiffness: 620.0,
    damping: 36.0,
  );

  @override
  void initState() {
    super.initState();
    MochiMetaballShaderCache.ensureLoaded();
    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 85),
      reverseDuration: const Duration(milliseconds: 240),
    );
    _flexCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
  }

  @override
  void dispose() {
    _glowCtrl.dispose();
    _flexCtrl.dispose();
    super.dispose();
  }

  static double _dampShift(double d, double limit) {
    if (d == 0.0) return 0.0;
    return limit * (d / (d.abs() + 48.0));
  }

  void _onDown(PointerDownEvent e) {
    _pointerDownLocal = e.localPosition;
    _touchLocal = e.localPosition;
    _flexShift = Offset.zero;
    _glowCtrl.forward();
    _flexCtrl.animateWith(
      SpringSimulation(_pressSpring, _flexCtrl.value, 1.0, 0.0),
    );
  }

  void _onMove(PointerMoveEvent e) {
    final Offset delta = e.localPosition - _pointerDownLocal;
    setState(() {
      _touchLocal = e.localPosition;
      _flexShift = Offset(
        _dampShift(delta.dx, 4.5),
        _dampShift(delta.dy, 3.5),
      );
    });
  }

  void _onRelease() {
    _glowCtrl.reverse();
    _flexCtrl.animateWith(
      SpringSimulation(_pressSpring, _flexCtrl.value, 0.0, 0.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double radius = widget.borderRadius ?? (widget.height * 0.5);
    final Listenable combinedMotion = widget.ancestorMotion != null
        ? Listenable.merge([widget.ancestorMotion!, _glowCtrl, _flexCtrl])
        : Listenable.merge([_glowCtrl, _flexCtrl]);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: (_) => _onRelease(),
      onPointerCancel: (_) => _onRelease(),
      child: AnimatedBuilder(
        animation: Listenable.merge([_glowCtrl, _flexCtrl]),
        builder: (context, innerChild) {
          final double f = _flexCtrl.value.clamp(-0.05, 1.25);
          final double scale = 1.0 + (widget.pressGrowScale - 1.0) * f;
          final Offset shift = _flexShift * f.clamp(0.0, 1.0);

          return Transform.translate(
            offset: shift,
            child: Transform.scale(
              scale: scale,
              child: SizedBox(
                key: widget.surfaceKey,
                width: widget.width,
                height: widget.height,
                child: MochiMetaballGlassSurface(
                  platterRect: null,
                  platterRadius: radius,
                  blurRadiusDp: widget.blurRadiusDp,
                  refractHeightDp: widget.refractHeightDp,
                  refractAmountDp: widget.refractAmountDp,
                  glassTint: widget.glassTint,
                  touchLocal: _touchLocal,
                  glowStrength: _glowCtrl.value,
                  glowSigmaDp: 36.0,
                  shadowAlpha: widget.shadowAlpha,
                  thick: 0.0,
                  ancestorMotion: combinedMotion,
                  child: innerChild,
                ),
              ),
            ),
          );
        },
        child: Padding(
          padding: widget.padding,
          child: widget.child,
        ),
      ),
    );
  }
}
