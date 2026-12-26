import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:soft_edge_blur/soft_edge_blur.dart';

import '../src/shader_loader.dart';

/// Zero-`toImageSync` Impeller GPU progressive top-edge blur.
///
/// Computes physical distance from top `yPx = uv.y * u_size.y` normalized by
/// `u_band_height_px` so BOTH Pass 1 (full-screen backdrop input texture) and
/// Pass 2 (band-clipped intermediate texture) taper smoothly from full creamy
/// Gaussian blur at `y = 0` down to `0.0` BEFORE the `ClipRect` bottom edge —
/// eliminating any hard cutoff line while keeping locked 120Hz.
class FastTopEdgeBlur extends StatefulWidget {
  final List<EdgeBlur> edges;
  final Widget child;

  const FastTopEdgeBlur({
    super.key,
    required this.edges,
    required this.child,
  });

  static ui.FragmentProgram? _program;
  static bool _loading = false;

  static Future<void> precache() async {
    if (_program != null || _loading) return;
    _loading = true;
    try {
      _program = await loadGhnShaderProgram('top_edge_blur.frag');
    } catch (e) {
      debugPrint('[FastTopEdgeBlur] shader load skipped: $e');
    } finally {
      _loading = false;
    }
  }

  @override
  State<FastTopEdgeBlur> createState() => _FastTopEdgeBlurState();
}

class _FastTopEdgeBlurState extends State<FastTopEdgeBlur> {
  ui.FragmentShader? _topShaderX;
  ui.FragmentShader? _topShaderY;
  ui.ImageFilter? _topFilter;
  double? _lastTopBandHeightPx;
  double? _lastTopSigmaPx;

  ui.FragmentShader? _botShaderX;
  ui.FragmentShader? _botShaderY;
  ui.ImageFilter? _botFilter;
  double? _lastBotBandHeightPx;
  double? _lastBotSigmaPx;

  @override
  void initState() {
    super.initState();
    if (ui.ImageFilter.isShaderFilterSupported && FastTopEdgeBlur._program == null) {
      FastTopEdgeBlur.precache().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _disposeTopShaders() {
    _topShaderX?.dispose();
    _topShaderY?.dispose();
    _topShaderX = null;
    _topShaderY = null;
    _topFilter = null;
  }

  void _disposeBotShaders() {
    _botShaderX?.dispose();
    _botShaderY?.dispose();
    _botShaderX = null;
    _botShaderY = null;
    _botFilter = null;
  }

  @override
  void dispose() {
    _disposeTopShaders();
    _disposeBotShaders();
    super.dispose();
  }

  ui.ImageFilter? _ensureEdgeFilter({
    required bool isBottom,
    required double bandHeightPx,
    required double sigmaPx,
  }) {
    final program = FastTopEdgeBlur._program;
    if (program == null) return null;

    if (!isBottom) {
      if (_topFilter != null &&
          _lastTopBandHeightPx == bandHeightPx &&
          _lastTopSigmaPx == sigmaPx) {
        return _topFilter;
      }
      _disposeTopShaders();
      final xShader = program.fragmentShader();
      final yShader = program.fragmentShader();
      xShader
        ..setFloat(0, 1.0)
        ..setFloat(1, 1.0)
        ..setFloat(2, bandHeightPx)
        ..setFloat(3, sigmaPx)
        ..setFloat(4, 1.0)
        ..setFloat(5, 0.0)
        ..setFloat(6, 0.0)
        ..setFloat(7, 0.0);
      yShader
        ..setFloat(0, 1.0)
        ..setFloat(1, 1.0)
        ..setFloat(2, bandHeightPx)
        ..setFloat(3, sigmaPx)
        ..setFloat(4, 0.0)
        ..setFloat(5, 1.0)
        ..setFloat(6, 0.0)
        ..setFloat(7, 0.0);
      _topShaderX = xShader;
      _topShaderY = yShader;
      _lastTopBandHeightPx = bandHeightPx;
      _lastTopSigmaPx = sigmaPx;
      _topFilter = ui.ImageFilter.compose(
        outer: ui.ImageFilter.shader(yShader),
        inner: ui.ImageFilter.shader(xShader),
      );
      return _topFilter;
    } else {
      if (_botFilter != null &&
          _lastBotBandHeightPx == bandHeightPx &&
          _lastBotSigmaPx == sigmaPx) {
        return _botFilter;
      }
      _disposeBotShaders();
      final xShader = program.fragmentShader();
      final yShader = program.fragmentShader();
      xShader
        ..setFloat(0, 1.0)
        ..setFloat(1, 1.0)
        ..setFloat(2, bandHeightPx)
        ..setFloat(3, sigmaPx)
        ..setFloat(4, 1.0)
        ..setFloat(5, 0.0)
        ..setFloat(6, 0.0)
        ..setFloat(7, 1.0);
      yShader
        ..setFloat(0, 1.0)
        ..setFloat(1, 1.0)
        ..setFloat(2, bandHeightPx)
        ..setFloat(3, sigmaPx)
        ..setFloat(4, 0.0)
        ..setFloat(5, 1.0)
        ..setFloat(6, 0.0)
        ..setFloat(7, 1.0);
      _botShaderX = xShader;
      _botShaderY = yShader;
      _lastBotBandHeightPx = bandHeightPx;
      _lastBotSigmaPx = sigmaPx;
      _botFilter = ui.ImageFilter.compose(
        outer: ui.ImageFilter.shader(yShader),
        inner: ui.ImageFilter.shader(xShader),
      );
      return _botFilter;
    }
  }

  Widget? _buildTintOverlay(EdgeBlur edge, {required bool isBottom}) {
    final Color? tintColor = edge.tintColor;
    if (tintColor == null || tintColor.a <= 0.001) return null;
    final List<ControlPoint> sortedPoints = List<ControlPoint>.from(
      edge.controlPoints,
    )..sort((a, b) => a.position.compareTo(b.position));
    final List<Color> gradColors = <Color>[];
    final List<double> gradStops = <double>[];
    if (sortedPoints.isEmpty) {
      gradColors.addAll([tintColor, tintColor.withValues(alpha: 0.0)]);
      gradStops.addAll([0.0, 1.0]);
    } else {
      if (sortedPoints.first.position > 0.0) {
        gradColors.add(
          sortedPoints.first.type == ControlPointType.visible
              ? tintColor
              : tintColor.withValues(alpha: 0.0),
        );
        gradStops.add(0.0);
      }
      for (final cp in sortedPoints) {
        gradColors.add(
          cp.type == ControlPointType.visible
              ? tintColor
              : tintColor.withValues(alpha: 0.0),
        );
        gradStops.add(cp.position.clamp(0.0, 1.0));
      }
      if (sortedPoints.last.position < 1.0) {
        gradColors.add(tintColor.withValues(alpha: 0.0));
        gradStops.add(1.0);
      }
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: isBottom ? Alignment.bottomCenter : Alignment.topCenter,
          end: isBottom ? Alignment.topCenter : Alignment.bottomCenter,
          colors: gradColors,
          stops: gradStops,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool allSupportedVertical = widget.edges.isNotEmpty &&
        widget.edges.every(
          (e) => e.type == EdgeType.topEdge || e.type == EdgeType.bottomEdge,
        );

    if (!allSupportedVertical ||
        !ui.ImageFilter.isShaderFilterSupported ||
        FastTopEdgeBlur._program == null) {
      return SoftEdgeBlur(
        edges: widget.edges,
        child: widget.child,
      );
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final List<Widget> overlays = <Widget>[];

    for (final edge in widget.edges) {
      if (edge.sigma <= 0.05 || edge.size <= 1.5) continue;
      final bool isBottom = edge.type == EdgeType.bottomEdge;
      final effectiveHeight = edge.size + 6.0;
      final bandHeightPx = (effectiveHeight * dpr).clamp(1.0, 4096.0);
      final sigmaPx = (edge.sigma * dpr).clamp(0.0, 34.0);
      final filter = _ensureEdgeFilter(
        isBottom: isBottom,
        bandHeightPx: bandHeightPx,
        sigmaPx: sigmaPx,
      );
      if (filter == null) continue;
      final tintOverlay = _buildTintOverlay(edge, isBottom: isBottom);

      overlays.add(
        Positioned(
          top: isBottom ? null : 0,
          bottom: isBottom ? 0 : null,
          left: 0,
          right: 0,
          height: effectiveHeight,
          child: IgnorePointer(
            child: ClipRect(
              child: BackdropFilter(
                filter: filter,
                child: tintOverlay ?? const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
    }

    if (overlays.isEmpty) return widget.child;

    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        ...overlays,
      ],
    );
  }
}

/// 可置于任意纵向偏移位置（如 Mochi 网页抽屉顶部）的 120Hz 硬件连续渐变模糊带：
/// 当位于 `ClipRRect` 子通道顶部时传入 `useLocalOrigin: true`（`topOffsetPx = 0.0`），
/// 彻底消除 `ClipRRect` 离屏子通道坐标系偏移导致的底部截断硬线。
class PositionedProgressiveTopBlur extends StatefulWidget {
  final double height;
  final double sigma;
  final bool useLocalOrigin;
  final Listenable? ancestorMotion;

  const PositionedProgressiveTopBlur({
    super.key,
    required this.height,
    this.sigma = 24.0,
    this.useLocalOrigin = false,
    this.ancestorMotion,
  });

  @override
  State<PositionedProgressiveTopBlur> createState() =>
      _PositionedProgressiveTopBlurState();
}

class _PositionedProgressiveTopBlurState
    extends State<PositionedProgressiveTopBlur> {
  ui.FragmentShader? _shaderX;
  ui.FragmentShader? _shaderY;

  @override
  void initState() {
    super.initState();
    final prog = FastTopEdgeBlur._program;
    if (prog != null) {
      _shaderX = prog.fragmentShader();
      _shaderY = prog.fragmentShader();
    } else if (ui.ImageFilter.isShaderFilterSupported) {
      FastTopEdgeBlur.precache().then((_) {
        final loaded = FastTopEdgeBlur._program;
        if (mounted && loaded != null && _shaderX == null) {
          setState(() {
            _shaderX = loaded.fragmentShader();
            _shaderY = loaded.fragmentShader();
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _shaderX?.dispose();
    _shaderY?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_shaderX == null ||
        _shaderY == null ||
        !ui.ImageFilter.isShaderFilterSupported) {
      return const SizedBox.expand();
    }
    return _PositionedTopBlurRenderWidget(
      shaderX: _shaderX!,
      shaderY: _shaderY!,
      dpr: MediaQuery.devicePixelRatioOf(context),
      heightDp: widget.height,
      sigmaDp: widget.sigma,
      useLocalOrigin: widget.useLocalOrigin,
      ancestorMotion: widget.ancestorMotion,
    );
  }
}

class _PositionedTopBlurRenderWidget extends LeafRenderObjectWidget {
  final ui.FragmentShader shaderX;
  final ui.FragmentShader shaderY;
  final double dpr;
  final double heightDp;
  final double sigmaDp;
  final bool useLocalOrigin;
  final Listenable? ancestorMotion;

  const _PositionedTopBlurRenderWidget({
    required this.shaderX,
    required this.shaderY,
    required this.dpr,
    required this.heightDp,
    required this.sigmaDp,
    required this.useLocalOrigin,
    this.ancestorMotion,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderPositionedTopBlur(
      shaderX: shaderX,
      shaderY: shaderY,
      dpr: dpr,
      heightDp: heightDp,
      sigmaDp: sigmaDp,
      useLocalOrigin: useLocalOrigin,
      ancestorMotion: ancestorMotion,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderPositionedTopBlur renderObject,
  ) {
    renderObject
      ..shaderX = shaderX
      ..shaderY = shaderY
      ..dpr = dpr
      ..heightDp = heightDp
      ..sigmaDp = sigmaDp
      ..useLocalOrigin = useLocalOrigin
      ..ancestorMotion = ancestorMotion;
  }
}

class _TopBlurTransformTrackerLayer extends OffsetLayer {
  RenderObject? renderObject;
  VoidCallback? onTransformChanged;
  Matrix4? _lastTransform;

  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    final Matrix4? cur = renderObject?.getTransformTo(null);
    if (cur != null && !MatrixUtils.matrixEquals(cur, _lastTransform)) {
      _lastTransform = cur;
      onTransformChanged?.call();
    }
  }
}

class _RenderPositionedTopBlur extends RenderBox {
  _RenderPositionedTopBlur({
    required ui.FragmentShader shaderX,
    required ui.FragmentShader shaderY,
    required double dpr,
    required double heightDp,
    required double sigmaDp,
    required bool useLocalOrigin,
    Listenable? ancestorMotion,
  })  : _shaderX = shaderX,
        _shaderY = shaderY,
        _dpr = dpr,
        _heightDp = heightDp,
        _sigmaDp = sigmaDp,
        _useLocalOrigin = useLocalOrigin,
        _ancestorMotion = ancestorMotion;

  ui.FragmentShader _shaderX;
  set shaderX(ui.FragmentShader v) {
    if (_shaderX == v) return;
    _shaderX = v;
    markNeedsPaint();
  }

  ui.FragmentShader _shaderY;
  set shaderY(ui.FragmentShader v) {
    if (_shaderY == v) return;
    _shaderY = v;
    markNeedsPaint();
  }

  double _dpr;
  set dpr(double v) {
    if (_dpr == v) return;
    _dpr = v;
    markNeedsPaint();
  }

  double _heightDp;
  set heightDp(double v) {
    if (_heightDp == v) return;
    _heightDp = v;
    markNeedsPaint();
  }

  double _sigmaDp;
  set sigmaDp(double v) {
    if (_sigmaDp == v) return;
    _sigmaDp = v;
    markNeedsPaint();
  }

  bool _useLocalOrigin;
  set useLocalOrigin(bool v) {
    if (_useLocalOrigin == v) return;
    _useLocalOrigin = v;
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

  final LayerHandle<_TopBlurTransformTrackerLayer> _trackerHandle =
      LayerHandle<_TopBlurTransformTrackerLayer>();
  final LayerHandle<ClipRectLayer> _clipHandle = LayerHandle<ClipRectLayer>();
  final LayerHandle<BackdropFilterLayer> _filterHandle =
      LayerHandle<BackdropFilterLayer>();

  @override
  bool get sizedByParent => true;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void dispose() {
    _trackerHandle.layer = null;
    _clipHandle.layer = null;
    _filterHandle.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty || !ui.ImageFilter.isShaderFilterSupported) return;

    if (!_useLocalOrigin) {
      final tracker = (_trackerHandle.layer ??= _TopBlurTransformTrackerLayer())
        ..renderObject = this
        ..onTransformChanged = () {
          if (attached) {
            markNeedsPaint();
            SchedulerBinding.instance.ensureVisualUpdate();
          }
        };
      context.pushLayer(tracker, (_, _) {}, offset);
    } else {
      _trackerHandle.layer = null;
    }

    final double bandHeightPx = (size.height * _dpr).clamp(1.0, 4096.0);
    final double sigmaPx = (_sigmaDp * _dpr).clamp(0.0, 34.0);
    final double topOffsetPx = _useLocalOrigin
        ? 0.0
        : MatrixUtils.transformPoint(getTransformTo(null), Offset.zero).dy *
            _dpr;

    _shaderX
      ..setFloat(0, 1.0)
      ..setFloat(1, 1.0)
      ..setFloat(2, bandHeightPx)
      ..setFloat(3, sigmaPx)
      ..setFloat(4, 1.0)
      ..setFloat(5, 0.0)
      ..setFloat(6, topOffsetPx)
      ..setFloat(7, 0.0);

    _shaderY
      ..setFloat(0, 1.0)
      ..setFloat(1, 1.0)
      ..setFloat(2, bandHeightPx)
      ..setFloat(3, sigmaPx)
      ..setFloat(4, 0.0)
      ..setFloat(5, 1.0)
      ..setFloat(6, topOffsetPx)
      ..setFloat(7, 0.0);

    final filterLayer = (_filterHandle.layer ??= BackdropFilterLayer())
      ..backdropKey = null
      ..filter = ui.ImageFilter.compose(
        outer: ui.ImageFilter.shader(_shaderY),
        inner: ui.ImageFilter.shader(_shaderX),
      );

    _clipHandle.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      (innerCtx, _) {
        innerCtx.pushLayer(filterLayer, (_, _) {}, Offset.zero);
      },
      oldLayer: _clipHandle.layer,
    );
  }
}
