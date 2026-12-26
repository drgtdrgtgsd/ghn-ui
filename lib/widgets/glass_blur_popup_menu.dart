import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'mochi_metaball_glass.dart';
import 'mochi_theme_onboarding.dart' show MochiFineHaptics;

class FluidPopupMenuItem {
  final IconData icon;
  final Widget Function(Color tint)? iconBuilder;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;
  final Color? textColor;
  final bool checked;
  final bool showDividerBelow;

  const FluidPopupMenuItem({
    this.icon = Icons.circle_outlined,
    this.iconBuilder,
    required this.label,
    required this.onTap,
    this.iconColor,
    this.textColor,
    this.checked = false,
    this.showDividerBelow = false,
  });
}

class _OpeningGeom {
  final Rect platter;
  final double radius;
  final Rect droplet;
  final double progress;

  const _OpeningGeom({
    required this.platter,
    required this.radius,
    required this.droplet,
    required this.progress,
  });
}

class _MorphFrame {
  final Rect platter;
  final double radius;
  final Rect droplet;
  final double blend;
  final double settled;
  final double reveal;
  final double blur;
  final double contentScale;
  final double glyphAlpha;
  final double glyphBlur;

  const _MorphFrame({
    required this.platter,
    required this.radius,
    required this.droplet,
    required this.blend,
    required this.settled,
    required this.reveal,
    required this.blur,
    required this.contentScale,
    required this.glyphAlpha,
    required this.glyphBlur,
  });
}

class _TouchInfo {
  final int? hoveredIndex;
  final bool isPressed;
  final Offset? globalFinger;

  const _TouchInfo({
    this.hoveredIndex,
    this.isPressed = false,
    this.globalFinger,
  });
}

/// 单通道满帧 120Hz 原版高折射水滴流体玻璃菜单（1:1 同源 `LiquidGlassSettings` + Mochi `DropdownMorph` 场景自适应水滴融球编排）：
/// 1. 材质：采用单通道 GPU 着色器 `MochiMetaballGlassSurface.signatureLiquid`（1:1 复刻 `liquid_glass_widgets`
///    `refractiveIndex: 1.59, thickness: 30, chromaticAberration: 0.30, blur: 3.5` 3D 球面色散折射与 135° 镜面高光），
///    彻底根除每帧 `Picture.toImageSync` 与 `Path.combine` 造成的掉帧；
/// 2. 零闪烁无缝交接：展开首帧与收起末帧始终保持 `min(dPlatter, dDroplet) == dDroplet == anchorRect` 同着色器位级对齐，
///    绝不提前卸载 `droplet` 水滴，彻底消除收起末尾胶囊压扁与圆钮消失闪烁；
/// 3. 因地制宜的灵动形变：根据按钮形状（圆钮 / 宽胶囊）、屏幕方位（左展 / 居中 / 右展、上涌 / 下落）与菜单项高度，
///    自动呈现各具张力的二维水滴弧线、拉丝细腰与微缩图标抬升回落（520ms 舒展 / 530ms 收拢，细腻丝滑不拖沓）。
class Ios26FluidPopupButton extends StatefulWidget {
  final List<FluidPopupMenuItem> items;
  final double menuWidth;
  final Widget? icon;
  final double buttonSize;
  final double? buttonWidth;
  final EdgeInsetsGeometry? buttonPadding;

  /// 当作为胶囊工具栏按钮组（如 `↑  🧭  •••`）内的一项时：
  /// - `plainTrigger: true` 仅渲染无独立外框的图标槽位；
  /// - 传入 `mergeGroupKey`、`mergeGroupHiddenNotifier`、`mergeGroupGlyph` 后，整颗流体玻璃胶囊化作水滴融球丝滑展开并带全组微缩图标收回。
  final bool plainTrigger;
  final GlobalKey? mergeGroupKey;
  final ValueNotifier<bool>? mergeGroupHiddenNotifier;
  final Widget? mergeGroupGlyph;

  /// 可选覆盖玻璃底色与静止态外阴影强度（使亮底网页胶囊与深色页圆钮在交接帧 100% 零色差）
  final Color? glassColor;
  final double restingShadowAlpha;
  final BackdropKey? blurBackdropKey;

  /// 全站统一的高透水滴折射流体玻璃基准参数
  static const LiquidGlassSettings signatureLiquidGlassSettings =
      LiquidGlassSettings(
    thickness: 30.0,
    blur: 3.5,
    chromaticAberration: 0.30,
    lightIntensity: 0.65,
    refractiveIndex: 1.59,
    saturation: 0.75,
    ambientStrength: 1.0,
    lightAngle: 0.75 * math.pi,
    glassColor: Color(0x461C1C1E),
  );

  const Ios26FluidPopupButton({
    super.key,
    required this.items,
    this.menuWidth = 220.0,
    this.icon,
    this.buttonSize = 40.0,
    this.buttonWidth,
    this.buttonPadding,
    this.plainTrigger = false,
    this.mergeGroupKey,
    this.mergeGroupHiddenNotifier,
    this.mergeGroupGlyph,
    this.glassColor,
    this.restingShadowAlpha = 0.0,
    this.blurBackdropKey,
  });

  @override
  State<Ios26FluidPopupButton> createState() => _Ios26FluidPopupButtonState();
}

class _Ios26FluidPopupButtonState extends State<Ios26FluidPopupButton>
    with TickerProviderStateMixin {
  final OverlayPortalController _portalCtrl = OverlayPortalController();

  // 黄金节奏高帧率线性时钟：520ms 细腻涌出 / 530ms 零拖尾水滴收拢
  late final AnimationController _clockCtrl;

  // 静止圆钮轻触微呼吸与发光（仅在未展开或松手回落时轻量响应）
  late final AnimationController _glowCtrl;

  // 前快后慢黏性双弹簧高亮滑块
  late final AnimationController _hlTopCtrl;
  late final AnimationController _hlBotCtrl;
  late final AnimationController _hlAlphaCtrl;
  late final AnimationController _hlPressCtrl;

  // 二维橡皮筋拖拽物理弹簧
  late final AnimationController _rubberXCtrl;
  late final AnimationController _rubberYCtrl;

  final ValueNotifier<bool> _ownButtonHiddenNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<_TouchInfo> _touchNotifier =
      ValueNotifier<_TouchInfo>(const _TouchInfo());

  Rect _anchorRect = Rect.zero;
  Rect _cardTargetRect = Rect.zero;
  Rect _livePlatterRect = Rect.zero;
  List<double> _itemTopOffsets = const <double>[];
  double _contentTotalHeight = 0.0;
  bool _openUpward = false;
  bool _isOpen = false;
  bool _isSelectingDwell = false;
  bool _hostTickerEnabled = true;
  Timer? _selectDwellTimer;
  double? _closeFrom;

  Offset _pointerDownGlobal = Offset.zero;
  bool _openedByCurrentPress = false;
  bool _hasDraggedFromTrigger = false;
  bool _closedByCurrentPress = false;
  DateTime _lastToggleAt = DateTime.fromMillisecondsSinceEpoch(0);

  // ─────── 1:1 Mochi DropdownMorph 相位锁定黄金微慢物理参数（细腻可见且零拖尾） ───────
  static const double _morphOpenSec = 0.52;
  static const double _morphCloseSec = 0.53;
  static const double _platterInControl = 0.41;
  static const double _dropletShare = 0.25;
  static const double _cornersDelay = 0.080;
  static const double _cornersReachPerWidth = 0.48;
  static const double _openContentBlur = 4.2;
  static const double _openBlurBump = 1.9;
  static const double _maxContentBlur = 7.6;
  static const double _contentOutSec = 0.110;
  static const double _glyphUnderAt = 0.26;
  static const double _glyphInSec = 0.48;
  static const double _blendRampSec = 0.135;
  static const double _morphBlendDp = 28.0;
  static const double _rimDepthDp = 8.0;

  // 面板与菜单项几何参数（28dp 圆润液态超椭圆）
  static const double _rowHeight = 48.0;
  static const double _dividerSpace = 9.0;
  static const double _inset = 8.0;
  static const double _cardRadius = 28.0;
  static const double _screenMargin = 12.0;
  static const int _dismissDelayMs = 145;

  static const Cubic _glyphCurve = Cubic(0.25, 0.10, 0.25, 1.0);
  static const Cubic _mochiEaseIn = Cubic(0.42, 0.0, 1.0, 1.0);
  static const Cubic _mochiEaseOut = Cubic(0.0, 0.0, 0.58, 1.0);

  static const SpringDescription _hlFastSpring = SpringDescription(
    mass: 1.0,
    stiffness: 640.0,
    damping: 44.0,
  );

  static const SpringDescription _hlSlowSpring = SpringDescription(
    mass: 1.0,
    stiffness: 250.0,
    damping: 28.0,
  );

  static const SpringDescription _rubberReleaseSpring = SpringDescription(
    mass: 1.0,
    stiffness: 260.0,
    damping: 25.0,
  );

  ValueNotifier<bool> get _activeHiddenNotifier =>
      widget.mergeGroupHiddenNotifier ?? _ownButtonHiddenNotifier;

  Color get _effectiveGlassColor =>
      widget.glassColor ??
      Ios26FluidPopupButton.signatureLiquidGlassSettings.glassColor;

  @override
  void initState() {
    super.initState();
    MochiMetaballShaderCache.ensureLoaded();
    _clockCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      reverseDuration: const Duration(milliseconds: 530),
    )..addStatusListener(_onClockStatus);

    _hlTopCtrl = AnimationController.unbounded(vsync: this, value: _inset);
    _hlBotCtrl =
        AnimationController.unbounded(vsync: this, value: _inset + _rowHeight);
    _hlAlphaCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1),
      reverseDuration: const Duration(milliseconds: 175),
    );
    _hlPressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1),
      reverseDuration: const Duration(milliseconds: 175),
      value: 0.0,
    );

    _rubberXCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _rubberYCtrl = AnimationController.unbounded(vsync: this, value: 0.0);

    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1),
      reverseDuration: const Duration(milliseconds: 220),
    );
  }

  void _onClockStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !_isOpen && mounted) {
      _closeFrom = null;
      _activeHiddenNotifier.value = false;
      if (_portalCtrl.isShowing) {
        _portalCtrl.hide();
      }
    }
  }

  void _forceDismissOverlayOnHidden() {
    _selectDwellTimer?.cancel();
    _isSelectingDwell = false;
    _isOpen = false;
    _closeFrom = null;
    _openedByCurrentPress = false;
    _hasDraggedFromTrigger = false;
    _closedByCurrentPress = false;
    _clockCtrl.stop();
    _clockCtrl.value = 0.0;
    _hlAlphaCtrl.stop();
    _hlAlphaCtrl.value = 0.0;
    _hlPressCtrl.stop();
    _hlPressCtrl.value = 0.0;
    _rubberXCtrl.stop();
    _rubberXCtrl.value = 0.0;
    _rubberYCtrl.stop();
    _rubberYCtrl.value = 0.0;
    _glowCtrl.stop();
    _glowCtrl.value = 0.0;
    _touchNotifier.value = const _TouchInfo();
    _activeHiddenNotifier.value = false;
    if (_portalCtrl.isShowing) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            !_isOpen &&
            !_clockCtrl.isAnimating &&
            _portalCtrl.isShowing) {
          _portalCtrl.hide();
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool enabled = TickerMode.valuesOf(context).enabled;
    _hostTickerEnabled = enabled;
    if (!enabled &&
        (_isOpen || _clockCtrl.isAnimating || _portalCtrl.isShowing)) {
      _forceDismissOverlayOnHidden();
    }
  }

  @override
  void deactivate() {
    if (_isOpen || _clockCtrl.isAnimating) {
      _selectDwellTimer?.cancel();
      _isSelectingDwell = false;
      _isOpen = false;
      _closeFrom = null;
      _clockCtrl.stop();
      _clockCtrl.value = 0.0;
      _activeHiddenNotifier.value = false;
    }
    super.deactivate();
  }

  @override
  void dispose() {
    _selectDwellTimer?.cancel();
    if (_activeHiddenNotifier != _ownButtonHiddenNotifier) {
      _activeHiddenNotifier.value = false;
    }
    _clockCtrl.dispose();
    _hlTopCtrl.dispose();
    _hlBotCtrl.dispose();
    _hlAlphaCtrl.dispose();
    _hlPressCtrl.dispose();
    _rubberXCtrl.dispose();
    _rubberYCtrl.dispose();
    _glowCtrl.dispose();
    _ownButtonHiddenNotifier.dispose();
    _touchNotifier.dispose();
    super.dispose();
  }

  // ─────────────── 相位锁定版 Mochi DropdownMorph 水滴融球物理核 ───────────────

  static double _spring(double stiffness, double ratio, double t) {
    if (t <= 0.0) return 0.0;
    final double w = math.sqrt(stiffness);
    final double zw = ratio * w;
    final double wd = w * math.sqrt(1.0 - ratio * ratio);
    return 1.0 -
        math.exp(-zw * t) * (math.cos(wd * t) + (zw / wd) * math.sin(wd * t));
  }

  // 展开刚度 310（比 Mochi 默认 400 柔和 ~15%，水滴涌出与圆角舒展清晰丝滑）；
  // 收起刚度 148（350ms 稳稳抵达按钮，420ms..530ms 柔顺刹停，绝无漫长拖尾与残影）
  static double _openSpring(double t) => _spring(310.0, 0.76, t);
  static double _cornersLeft(double t) => 1.0 - _spring(250.0, 0.755, t);
  static double _dropletSpring(double t) => _spring(148.0, 0.80, t);

  static double _riseAndFall(double t, double peak, double sharpness) {
    if (t <= 0.0) return 0.0;
    final double x = t / peak;
    return math.pow(x, sharpness).toDouble() * math.exp(sharpness * (1.0 - x));
  }

  static Size _beyondRound(Rect anchor) => Size(
        math.max(0.0, anchor.width - anchor.height),
        math.max(0.0, anchor.height - anchor.width),
      );

  static Rect _rectAt(Offset c, double w, double h) =>
      Rect.fromCenter(center: c, width: w, height: h);

  static double _sdPointToRoundRect(Offset p, Rect rRect, double radius) {
    final double r =
        math.min(radius, math.min(rRect.width, rRect.height) * 0.5);
    final double qx = (p.dx - rRect.center.dx).abs() - (rRect.width * 0.5 - r);
    final double qy = (p.dy - rRect.center.dy).abs() - (rRect.height * 0.5 - r);
    final double ox = math.max(qx, 0.0);
    final double oy = math.max(qy, 0.0);
    return math.sqrt(ox * ox + oy * oy) +
        math.min(math.max(qx, qy), 0.0) -
        r;
  }

  static bool _merged(Rect platter, double radius, Rect droplet, double blend) {
    final double outermost = math.max(
      math.max(
        _sdPointToRoundRect(droplet.topLeft, platter, radius),
        _sdPointToRoundRect(droplet.topRight, platter, radius),
      ),
      math.max(
        _sdPointToRoundRect(droplet.bottomLeft, platter, radius),
        _sdPointToRoundRect(droplet.bottomRight, platter, radius),
      ),
    );
    return -outermost - blend >= 0.0;
  }

  static double _insideGap(Rect outer, double outerR, Rect inner) {
    final double outermost = math.max(
      math.max(
        _sdPointToRoundRect(inner.topLeft, outer, outerR),
        _sdPointToRoundRect(inner.topRight, outer, outerR),
      ),
      math.max(
        _sdPointToRoundRect(inner.bottomLeft, outer, outerR),
        _sdPointToRoundRect(inner.bottomRight, outer, outerR),
      ),
    );
    return -outermost;
  }

  static double _containedBlend(
    double blend,
    Rect platter,
    double radius,
    Rect droplet,
  ) {
    if (blend <= 0.0) return 0.0;
    final double pill = math.min(droplet.width, droplet.height) * 0.5;
    final double c = math.max(
      _insideGap(droplet, pill, platter),
      _insideGap(platter, radius, droplet),
    );
    return math.min(blend, c.abs());
  }

  static _OpeningGeom _opening(
    double t,
    Rect anchor,
    Rect card,
    double cardRadius,
  ) {
    final double progress = _openSpring(t);
    final double scale = lerpDouble(
      _platterInControl *
          math.min(anchor.width, anchor.height) /
          math.max(1.0, card.width),
      1.0,
      progress,
    )!;
    final double height = lerpDouble(card.width, card.height, progress)!;

    // 随每个按钮的位置、方向与菜单高度自适应二维冲量弧线（上涌/下落 + 左展/右展各不相同）
    final double toCardY = card.center.dy - anchor.center.dy;
    final double toCardX = card.center.dx - anchor.center.dx;
    final double distY = toCardY.abs();
    final double signY = toCardY == 0.0 ? 0.0 : (toCardY > 0.0 ? 1.0 : -1.0);
    final double impulse = _riseAndFall(t, 0.111, 3.3);
    final double dipY = signY *
        (math.min(1.0, distY / 30.0) * 23.0 + 0.124 * distY) *
        impulse;
    final double dipX = (toCardX * 0.12).clamp(-14.0, 14.0) * impulse;

    final Size beyond = _beyondRound(anchor);
    final double left = (1.0 - progress).clamp(0.0, 1.0);
    final double platterW =
        math.max(4.0, card.width * scale + beyond.width * left);
    final double platterH =
        math.max(4.0, height * scale + beyond.height * left);
    final Offset center = Offset(
      lerpDouble(anchor.center.dx, card.center.dx, progress)! + dipX,
      lerpDouble(anchor.center.dy, card.center.dy, progress)! + dipY,
    );
    final Rect platter = _rectAt(center, platterW, platterH);

    final double corners = cardRadius +
        card.width *
            _cornersReachPerWidth *
            _cornersLeft(math.max(0.0, t - _cornersDelay));
    final double radius = math
        .max(2.0, math.min(height * 0.5, corners) * scale)
        .clamp(2.0, math.min(platterW, platterH) * 0.5);

    final double extent = lerpDouble(1.0, _dropletShare, progress)!;
    final double inset = math.max(anchor.width, anchor.height) *
            _dropletShare *
            0.5 +
        _morphBlendDp +
        _rimDepthDp;
    final Offset sunk = Offset(
      lerpDouble(anchor.center.dx, card.center.dx, _dropletShare)!,
      lerpDouble(anchor.center.dy, card.center.dy, _dropletShare)!,
    );
    final Offset target =
        (card.width <= inset * 2.0 || card.height <= inset * 2.0)
            ? card.center
            : Offset(
                sunk.dx.clamp(card.left + inset, card.right - inset),
                sunk.dy.clamp(card.top + inset, card.bottom - inset),
              );
    final Rect droplet = _rectAt(
      Offset(
        lerpDouble(anchor.center.dx, target.dx, progress)!,
        lerpDouble(anchor.center.dy, target.dy, progress)!,
      ),
      math.max(4.0, anchor.width * extent),
      math.max(4.0, anchor.height * extent),
    );
    return _OpeningGeom(
      platter: platter,
      radius: radius,
      droplet: droplet,
      progress: progress,
    );
  }

  static _MorphFrame _morphOpen(
    double t,
    Rect anchor,
    Rect card,
    double cardRadius,
  ) {
    final _OpeningGeom o = _opening(t, anchor, card, cardRadius);
    final double settled = o.progress.clamp(0.0, 1.0);
    final double ramp =
        _mochiEaseOut.transform((t / _blendRampSec).clamp(0.0, 1.0));
    final double blend = _merged(o.platter, o.radius, o.droplet, _morphBlendDp)
        ? 0.0
        : _containedBlend(
            _morphBlendDp * ramp,
            o.platter,
            o.radius,
            o.droplet,
          );
    final double under = math.min(1.0, settled / _glyphUnderAt);
    final double bA = _openContentBlur * (1.0 - settled);
    final double bB = _openBlurBump * _riseAndFall(t, 0.078, 2.1);
    final double blur = math.sqrt(bA * bA + bB * bB);

    return _MorphFrame(
      platter: o.platter,
      radius: o.radius,
      droplet: o.droplet,
      blend: blend,
      settled: settled,
      reveal: settled,
      blur: blur,
      contentScale:
          (o.platter.width / math.max(1.0, card.width)).clamp(0.16, 1.14),
      glyphAlpha: (1.0 - under).clamp(0.0, 1.0),
      glyphBlur: _openContentBlur * under,
    );
  }

  static _MorphFrame _morphClose(
    double t,
    double? startT,
    Rect anchor,
    Rect card,
    double cardRadius,
  ) {
    final _OpeningGeom? o =
        startT != null ? _opening(startT, anchor, card, cardRadius) : null;
    final Rect from = o?.platter ?? card;
    final double fromRadius = o?.radius ?? cardRadius;
    final Rect fromDroplet = o?.droplet ??
        _rectAt(
          Offset(
            lerpDouble(anchor.center.dx, from.center.dx, _dropletShare)!,
            lerpDouble(anchor.center.dy, from.center.dy, _dropletShare)!,
          ),
          anchor.width * _dropletShare,
          anchor.height * _dropletShare,
        );

    final double ringStart = _morphCloseSec - 0.11;
    final double ringing = 1.0 -
        _mochiEaseIn.transform(
          ((t - ringStart) / 0.11).clamp(0.0, 1.0),
        );
    final double progress = 1.0 + (_dropletSpring(t) - 1.0) * ringing;

    final double toCardY = from.center.dy - anchor.center.dy;
    final double toCardX = from.center.dx - anchor.center.dx;
    final double awayY = toCardY == 0.0 ? 0.0 : (toCardY > 0.0 ? 1.0 : -1.0);
    final double distY = toCardY.abs();
    final double dip =
        math.min(0.21 * distY, 22.0) * _riseAndFall(t, 0.076, 2.4);
    final double lift =
        math.min(0.25 * distY, 19.0) * _riseAndFall(t, 0.186, 4.9);
    final double liftX =
        (toCardX * 0.10).clamp(-10.0, 10.0) * _riseAndFall(t, 0.186, 4.9);

    final double scale = lerpDouble(
      1.0,
      _platterInControl *
          math.min(anchor.width, anchor.height) /
          math.max(1.0, math.max(from.width, from.height)),
      progress,
    )!;
    final Size beyond = _beyondRound(anchor);
    final double pc = progress.clamp(0.0, 1.0);
    final double platterW =
        math.max(4.0, from.width * scale + beyond.width * pc);
    final double platterH = math.max(
      4.0,
      lerpDouble(from.height, from.width, progress)! * scale +
          beyond.height * pc,
    );
    final Offset platterCenter = Offset(
      lerpDouble(from.center.dx, anchor.center.dx, progress)!,
      lerpDouble(from.center.dy, anchor.center.dy, progress)! +
          awayY * dip * ringing,
    );
    final Rect platter = _rectAt(platterCenter, platterW, platterH);
    final double radius = math
        .max(2.0, lerpDouble(fromRadius, from.width * 0.5, progress)! * scale)
        .clamp(2.0, math.min(platterW, platterH) * 0.5);

    final Rect droplet = _rectAt(
      Offset(
        lerpDouble(fromDroplet.center.dx, anchor.center.dx, progress)! -
            liftX * ringing,
        lerpDouble(fromDroplet.center.dy, anchor.center.dy, progress)! -
            awayY * lift * ringing,
      ),
      math.max(4.0, lerpDouble(fromDroplet.width, anchor.width, progress)!),
      math.max(4.0, lerpDouble(fromDroplet.height, anchor.height, progress)!),
    );

    // 关键修复：不提前通过 absorbed 杀死水滴融合，交由 _containedBlend 在托盘缩进按钮时自然归零为精确并集 min(dPlatter, dDroplet) == dDroplet
    final double blend = _containedBlend(
      _morphBlendDp * math.min(1.0, t / 0.055),
      platter,
      radius,
      droplet,
    );
    final double outT =
        _mochiEaseOut.transform((t / _contentOutSec).clamp(0.0, 1.0));
    final double reveal =
        ((o?.progress.clamp(0.0, 1.0) ?? 1.0) * (1.0 - outT)).clamp(0.0, 1.0);

    final double glyphT =
        _glyphCurve.transform((t / _glyphInSec).clamp(0.0, 1.0));

    return _MorphFrame(
      platter: platter,
      radius: radius,
      droplet: droplet,
      blend: blend,
      settled: (1.0 - progress).clamp(0.0, 1.0),
      reveal: reveal,
      blur: _maxContentBlur * (1.0 - reveal),
      contentScale: math
          .min(
            platter.width / math.max(1.0, card.width),
            platter.height / math.max(1.0, card.height),
          )
          .clamp(0.16, 1.12),
      glyphAlpha: lerpDouble(0.22, 1.0, glyphT)!.clamp(0.0, 1.0),
      glyphBlur: 0.0,
    );
  }

  static double _morphReopenProgress(double closeFrom, double value) {
    final double t = (1.0 - value / math.max(1e-3, closeFrom)).clamp(0.0, 1.0) *
        _morphCloseSec;
    final double ringStart = _morphCloseSec - 0.11;
    final double ringing = 1.0 -
        _mochiEaseIn.transform(
          ((t - ringStart) / 0.11).clamp(0.0, 1.0),
        );
    final double closing = 1.0 + (_dropletSpring(t) - 1.0) * ringing;
    final double opened = closeFrom >= 1.0
        ? 1.0
        : _openSpring(closeFrom * _morphOpenSec).clamp(0.0, 1.0);
    final double settled = (1.0 - closing).clamp(0.0, 1.0) * opened;

    // _openSpring(310, 0.76, t) 首个峰值在 pi / wd ≈ 0.274s，在此区间严格单调
    double lo = 0.0;
    double hi = 0.27;
    if (_openSpring(hi) < settled) {
      return (hi / _morphOpenSec).clamp(0.0, 1.0);
    }
    for (int i = 0; i < 20; i++) {
      final double mid = (lo + hi) * 0.5;
      if (_openSpring(mid) < settled) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (hi / _morphOpenSec).clamp(0.0, 1.0);
  }

  // ─────────────────── 手势、橡皮筋与高显眼度滑选胶囊 ───────────────────

  static double _tanh(double x) {
    final double clamped = x.clamp(-10.0, 10.0);
    final double e2x = math.exp(2.0 * clamped);
    return (e2x - 1.0) / (e2x + 1.0);
  }

  double _rubberDamp(double delta, double maxPull) {
    if (delta == 0.0) return 0.0;
    return maxPull * (delta / (delta.abs() + 76.0));
  }

  void _setRubberPull(double dx, double dy) {
    _rubberXCtrl.stop();
    _rubberYCtrl.stop();
    final bool towardAnchor = _openUpward ? dy > 0 : dy < 0;
    final double adjDy = towardAnchor ? dy * 0.45 : dy;
    _rubberXCtrl.value = _rubberDamp(dx, 24.0);
    _rubberYCtrl.value = _rubberDamp(adjDy, 28.0);
  }

  void _releaseRubberPull() {
    if (_rubberXCtrl.value.abs() > 0.1) {
      _rubberXCtrl.animateWith(
        SpringSimulation(_rubberReleaseSpring, _rubberXCtrl.value, 0.0, 0.0),
      );
    } else {
      _rubberXCtrl.value = 0.0;
    }
    if (_rubberYCtrl.value.abs() > 0.1) {
      _rubberYCtrl.animateWith(
        SpringSimulation(_rubberReleaseSpring, _rubberYCtrl.value, 0.0, 0.0),
      );
    } else {
      _rubberYCtrl.value = 0.0;
    }
  }

  Rect _applyRubberStretch(Rect base, double rx, double ry, double weight) {
    if (rx == 0.0 && ry == 0.0) return base;
    final double dx = rx * weight;
    final double dy = ry * weight;
    final double left = base.left + (dx < 0 ? dx * 1.15 : dx * 0.55);
    final double right = base.right + (dx > 0 ? dx * 1.15 : dx * 0.55);
    final double top = base.top + (dy < 0 ? dy * 1.15 : dy * 0.55);
    final double bottom = base.bottom + (dy > 0 ? dy * 1.15 : dy * 0.55);
    return Rect.fromLTRB(left, top, right, bottom);
  }

  void _updateHighlight(int? nextIndex, {bool pressed = true}) {
    final int? prev = _touchNotifier.value.hoveredIndex;
    if (nextIndex == null ||
        nextIndex < 0 ||
        nextIndex >= _itemTopOffsets.length) {
      _hlPressCtrl.reverse();
      _hlAlphaCtrl.reverse();
      return;
    }
    final double targetTop = _itemTopOffsets[nextIndex];
    final double targetBot = targetTop + _rowHeight;

    if (prev == null || _hlAlphaCtrl.value < 0.05) {
      _hlTopCtrl.stop();
      _hlBotCtrl.stop();
      _hlTopCtrl.value = targetTop;
      _hlBotCtrl.value = targetBot;
    } else if (nextIndex != prev) {
      final bool movingDown = nextIndex > prev;
      _hlTopCtrl.animateWith(
        SpringSimulation(
          movingDown ? _hlSlowSpring : _hlFastSpring,
          _hlTopCtrl.value,
          targetTop,
          _hlTopCtrl.velocity.clamp(-560.0, 560.0),
        ),
      );
      _hlBotCtrl.animateWith(
        SpringSimulation(
          movingDown ? _hlFastSpring : _hlSlowSpring,
          _hlBotCtrl.value,
          targetBot,
          _hlBotCtrl.velocity.clamp(-560.0, 560.0),
        ),
      );
    }
    if (pressed) {
      _hlPressCtrl.stop();
      _hlPressCtrl.value = 1.0;
    } else {
      _hlPressCtrl.reverse();
    }
    // 按下去立刻满浓度显现，绝不渐深拖沓；仅松手或移出时柔顺淡出
    _hlAlphaCtrl.stop();
    _hlAlphaCtrl.value = 1.0;
  }

  int? _hitIndex(Offset localInMenu, double menuW, double menuH) {
    if (localInMenu.dx < -38.0 ||
        localInMenu.dx > menuW + 38.0 ||
        localInMenu.dy < -30.0 ||
        localInMenu.dy > menuH + 30.0 ||
        widget.items.isEmpty) {
      return null;
    }
    if (localInMenu.dy <= _inset) return 0;
    if (localInMenu.dy >= menuH - _inset) return widget.items.length - 1;

    for (int i = 0; i < _itemTopOffsets.length; i++) {
      final double top = _itemTopOffsets[i];
      final double nextTop = (i + 1 < _itemTopOffsets.length)
          ? _itemTopOffsets[i + 1]
          : (menuH - _inset);
      if (localInMenu.dy >= top && localInMenu.dy < nextTop) {
        return i;
      }
    }
    return widget.items.length - 1;
  }

  void _computeTargetGeometry() {
    RenderBox? anchorBox;
    if (widget.mergeGroupKey?.currentContext != null) {
      anchorBox = widget.mergeGroupKey!.currentContext!.findRenderObject()
          as RenderBox?;
    }
    anchorBox ??= context.findRenderObject() as RenderBox?;
    if (anchorBox == null || !anchorBox.hasSize) return;

    final RenderObject? rootOverlayObj =
        Overlay.maybeOf(context, rootOverlay: true)?.context.findRenderObject();
    final Matrix4 toRoot = anchorBox.getTransformTo(rootOverlayObj);
    if (widget.mergeGroupKey != null ||
        widget.buttonWidth != null ||
        widget.buttonPadding != null) {
      _anchorRect =
          MatrixUtils.transformRect(toRoot, Offset.zero & anchorBox.size);
    } else {
      final Rect localBox = Rect.fromCenter(
        center: anchorBox.size.center(Offset.zero),
        width: widget.buttonSize,
        height: widget.buttonSize,
      );
      _anchorRect = MatrixUtils.transformRect(toRoot, localBox);
    }

    final List<double> tops = <double>[];
    double yCursor = _inset;
    for (int i = 0; i < widget.items.length; i++) {
      tops.add(yCursor);
      yCursor += _rowHeight;
      if (widget.items[i].showDividerBelow && i < widget.items.length - 1) {
        yCursor += _dividerSpace;
      }
    }
    _itemTopOffsets = tops;
    _contentTotalHeight = yCursor + _inset;

    final media = MediaQuery.of(context);
    final double screenW = media.size.width;
    final double screenH = media.size.height;
    final double safeTop = media.padding.top + 8.0;
    final double safeBottom = screenH -
        math.max(media.padding.bottom, media.viewInsets.bottom) -
        _screenMargin;
    final double maxAvailH = math.max(_rowHeight + _inset * 2, safeBottom - safeTop);

    final double targetW = math.min(
      math.max(widget.menuWidth, _anchorRect.width),
      math.max(120.0, screenW - _screenMargin * 2),
    );
    final double targetH = math.min(_contentTotalHeight, maxAvailH);

    // 随按钮所在屏幕水平分区自动选择 左对齐(Start) / 居中(Center) / 右对齐(End)
    final double cxRatio = _anchorRect.center.dx / math.max(1.0, screenW);
    final double rawLeft;
    if (cxRatio < 0.36) {
      rawLeft = _anchorRect.left;
    } else if (cxRatio > 0.64) {
      rawLeft = _anchorRect.right - targetW;
    } else {
      rawLeft = _anchorRect.center.dx - targetW * 0.5;
    }

    final double spaceBelow = safeBottom - _anchorRect.top;
    final double spaceAbove = _anchorRect.bottom - safeTop;
    _openUpward = spaceBelow < targetH && spaceAbove > spaceBelow;

    final double rawTop =
        _openUpward ? (_anchorRect.bottom - targetH) : _anchorRect.top;

    final double clampedLeft = rawLeft.clamp(
      _screenMargin,
      math.max(_screenMargin, screenW - targetW - _screenMargin),
    );
    final double clampedTop =
        rawTop.clamp(safeTop, math.max(safeTop, safeBottom - targetH));

    _cardTargetRect = Rect.fromLTWH(clampedLeft, clampedTop, targetW, targetH);
  }

  void _openMenu() {
    _selectDwellTimer?.cancel();
    _isSelectingDwell = false;
    _computeTargetGeometry();
    if (_anchorRect.isEmpty) return;

    _isOpen = true;
    final bool shouldHideAnchor =
        !widget.plainTrigger || widget.mergeGroupHiddenNotifier != null;
    if (shouldHideAnchor) {
      _activeHiddenNotifier.value = true;
    }
    _touchNotifier.value = const _TouchInfo(isPressed: true);
    _hlAlphaCtrl.value = 0.0;
    _hlPressCtrl.value = 0.0;
    _rubberXCtrl.value = 0.0;
    _rubberYCtrl.value = 0.0;
    _glowCtrl.value = 0.0;

    if (!_portalCtrl.isShowing) {
      _portalCtrl.show();
    }

    final int openFullMs = (_morphOpenSec * 1000.0).round();
    if (_closeFrom != null && _clockCtrl.isAnimating) {
      final double reopenAt =
          _morphReopenProgress(_closeFrom!, _clockCtrl.value);
      _closeFrom = null;
      _clockCtrl.value = reopenAt;
      final int remMs =
          ((1.0 - reopenAt) * openFullMs).round().clamp(16, openFullMs);
      _clockCtrl.animateTo(
        1.0,
        duration: Duration(milliseconds: remMs),
        curve: Curves.linear,
      );
    } else {
      _closeFrom = null;
      if (!_clockCtrl.isAnimating && _clockCtrl.value < 0.02) {
        _clockCtrl.value = 0.0;
      }
      final int remMs = ((1.0 - _clockCtrl.value) * openFullMs)
          .round()
          .clamp(16, openFullMs);
      _clockCtrl.animateTo(
        1.0,
        duration: Duration(milliseconds: remMs),
        curve: Curves.linear,
      );
    }
  }

  void _commitSelection(int idx) {
    if (idx < 0 || idx >= widget.items.length || _isSelectingDwell) return;
    _isSelectingDwell = true;
    MochiFineHaptics.confirm();
    _releaseRubberPull();
    _updateHighlight(idx, pressed: false);
    _hlAlphaCtrl.value = 1.0;
    _touchNotifier.value = _TouchInfo(hoveredIndex: idx, isPressed: false);

    final VoidCallback action = widget.items[idx].onTap;
    _selectDwellTimer?.cancel();
    _selectDwellTimer = Timer(const Duration(milliseconds: _dismissDelayMs), () {
      _isSelectingDwell = false;
      if (!mounted) return;
      _closeMenu(action);
    });
  }

  void _closeMenu([VoidCallback? onSelectedAction]) {
    _selectDwellTimer?.cancel();
    _isSelectingDwell = false;
    if (!_isOpen && !_clockCtrl.isAnimating) return;
    _isOpen = false;
    _updateHighlight(null, pressed: false);
    _releaseRubberPull();
    _glowCtrl.reverse();
    _touchNotifier.value = const _TouchInfo();

    final double cur = _clockCtrl.value.clamp(0.005, 1.0);
    _closeFrom ??= cur;
    final int closeMs = (_morphCloseSec * 1000.0).round();
    // 恒定 530ms 线性逆向时钟驱动 _morphClose(closeElapsed)，无论何时关闭速度曲线都恒定一致
    _clockCtrl.animateBack(
      0.0,
      duration: Duration(milliseconds: closeMs),
      curve: Curves.linear,
    );

    if (onSelectedAction != null) {
      Future.microtask(onSelectedAction);
    }
  }

  Offset _globalToMenuContent(Offset globalPos) {
    final double targetW = _cardTargetRect.width;
    final double targetH = _cardTargetRect.height;
    final double curW = math.max(1.0, _livePlatterRect.width);
    final double curH = math.max(1.0, _livePlatterRect.height);
    final Offset rel = globalPos - _livePlatterRect.topLeft;
    return Offset(
      rel.dx * (targetW / curW),
      rel.dy * (targetH / curH),
    );
  }

  void _onTriggerPointerDown(PointerDownEvent e) {
    final now = DateTime.now();
    if (now.difference(_lastToggleAt).inMilliseconds < 40) return;
    _lastToggleAt = now;
    _pointerDownGlobal = e.position;
    _hasDraggedFromTrigger = false;

    if (_isOpen) {
      MochiFineHaptics.tick();
      _openedByCurrentPress = false;
      _closedByCurrentPress = true;
      _closeMenu();
    } else {
      MochiFineHaptics.contextClick();
      _closedByCurrentPress = false;
      _openedByCurrentPress = true;
      _openMenu();
      _touchNotifier.value = _TouchInfo(
        isPressed: true,
        globalFinger: e.position,
      );
    }
  }

  void _onTriggerPointerMove(PointerMoveEvent e) {
    if (!_isOpen ||
        _isSelectingDwell ||
        !_openedByCurrentPress ||
        _livePlatterRect.isEmpty) {
      return;
    }
    final Offset delta = e.position - _pointerDownGlobal;

    if (!_hasDraggedFromTrigger) {
      if (delta.distance < 4.5 && _anchorRect.inflate(2).contains(e.position)) {
        _touchNotifier.value = _TouchInfo(
          isPressed: true,
          globalFinger: e.position,
        );
        return;
      }
      _hasDraggedFromTrigger = true;
    }

    final Offset mapped = _globalToMenuContent(e.position);
    final int? prev = _touchNotifier.value.hoveredIndex;
    final int? idx =
        _hitIndex(mapped, _cardTargetRect.width, _cardTargetRect.height);
    if (idx != prev && idx != null) {
      MochiFineHaptics.tick();
    }
    if (idx != null) {
      _glowCtrl.stop();
      _glowCtrl.value = 1.0;
    }
    _updateHighlight(idx, pressed: true);
    _setRubberPull(delta.dx, delta.dy);
    _touchNotifier.value = _TouchInfo(
      hoveredIndex: idx,
      isPressed: true,
      globalFinger: e.position,
    );
  }

  void _onTriggerPointerUp(PointerUpEvent e) {
    if (_closedByCurrentPress) {
      _closedByCurrentPress = false;
      return;
    }
    if (!_openedByCurrentPress) return;
    _openedByCurrentPress = false;

    if (_hasDraggedFromTrigger) {
      final int? idx = _touchNotifier.value.hoveredIndex;
      _hasDraggedFromTrigger = false;
      if (idx != null && idx >= 0 && idx < widget.items.length) {
        _commitSelection(idx);
        return;
      }
    }
    _hasDraggedFromTrigger = false;
    _releaseRubberPull();
    _glowCtrl.reverse();
    _updateHighlight(null, pressed: false);
    _touchNotifier.value = const _TouchInfo();
  }

  void _onTriggerPointerCancel(PointerCancelEvent _) {
    _openedByCurrentPress = false;
    _hasDraggedFromTrigger = false;
    _releaseRubberPull();
    _glowCtrl.reverse();
    _updateHighlight(null, pressed: false);
    _touchNotifier.value = const _TouchInfo();
  }

  void _handlePanelPointer(Offset globalPos, {required bool isDown}) {
    if (!_isOpen || _isSelectingDwell || _livePlatterRect.isEmpty) return;
    if (isDown) {
      _pointerDownGlobal = globalPos;
      _glowCtrl.stop();
      _glowCtrl.value = 1.0;
    }
    final Offset delta = globalPos - _pointerDownGlobal;
    final Offset mapped = _globalToMenuContent(globalPos);

    final int? prev = _touchNotifier.value.hoveredIndex;
    final int? idx =
        _hitIndex(mapped, _cardTargetRect.width, _cardTargetRect.height);
    if ((idx != prev || isDown) && idx != null) {
      MochiFineHaptics.tick();
    }
    _updateHighlight(idx, pressed: true);
    if (!isDown) {
      _setRubberPull(delta.dx, delta.dy);
    }
    _touchNotifier.value = _TouchInfo(
      hoveredIndex: idx,
      isPressed: true,
      globalFinger: globalPos,
    );
  }

  Widget _buildStaticRows() {
    final int count = widget.items.length;
    return RepaintBoundary(
      key: const ValueKey('mochi_static_rows'),
      child: Stack(
        children: [
          for (int i = 0; i < count; i++) ...[
            Positioned(
              left: _inset,
              right: _inset,
              top: _itemTopOffsets[i],
              height: _rowHeight,
              child: _buildMenuRow(widget.items[i]),
            ),
            if (widget.items[i].showDividerBelow && i < count - 1)
              Positioned(
                left: _inset + 12.0,
                right: _inset + 12.0,
                top: _itemTopOffsets[i] +
                    _rowHeight +
                    (_dividerSpace - 0.6) * 0.5,
                height: 0.6,
                child: ColoredBox(
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildOverlay(BuildContext context) {
    final Widget cachedStaticRows = _buildStaticRows();
    final Listenable overlayMotion = Listenable.merge([
      _clockCtrl,
      _hlTopCtrl,
      _hlBotCtrl,
      _hlAlphaCtrl,
      _hlPressCtrl,
      _rubberXCtrl,
      _rubberYCtrl,
      _glowCtrl,
      _touchNotifier,
    ]);

    return AnimatedBuilder(
      animation: overlayMotion,
      builder: (context, _) {
        if (!_hostTickerEnabled ||
            (!_isOpen && !_clockCtrl.isAnimating && _clockCtrl.value <= 0.001) ||
            _anchorRect.isEmpty ||
            _cardTargetRect.isEmpty) {
          return const SizedBox.shrink();
        }

        final double v = _clockCtrl.value;
        final bool isClosing = _closeFrom != null;
        final _MorphFrame morph;
        if (!isClosing) {
          morph = _morphOpen(
            v.clamp(0.0, 1.0) * _morphOpenSec,
            _anchorRect,
            _cardTargetRect,
            _cardRadius,
          );
        } else {
          final double from = math.max(1e-3, _closeFrom!);
          final double closeElapsed =
              (1.0 - (v / from)).clamp(0.0, 1.0) * _morphCloseSec;
          morph = _morphClose(
            closeElapsed,
            from >= 0.999 ? null : from * _morphOpenSec,
            _anchorRect,
            _cardTargetRect,
            _cardRadius,
          );
        }

        final Rect panel = _applyRubberStretch(
          morph.platter,
          _rubberXCtrl.value,
          _rubberYCtrl.value,
          morph.settled,
        );
        _livePlatterRect = panel;

        final double panelR = morph.radius.clamp(
          2.0,
          math.min(panel.width, panel.height) * 0.5,
        );
        final double dropletR =
            math.min(morph.droplet.width, morph.droplet.height) * 0.5;

        // 零闪烁核心不变量：只要水滴尚未完全沉入托盘内部（含展开第 0 帧与收起末尾全程），
        // 即使 blend == 0 也必须保留 partnerRect，使 smoothUnion(dPanel, dDroplet, 0) === min(dPanel, dDroplet) === dDroplet!
        final bool hasDropletPartner =
            !_merged(panel, panelR, morph.droplet, _morphBlendDp);

        final _TouchInfo touch = _touchNotifier.value;
        final double targetW = _cardTargetRect.width;
        final double targetH = _cardTargetRect.height;

        // ─── 高显眼度前快后慢液态滑动印记胶囊 ───
        final double hlAlpha =
            (_hlAlphaCtrl.value * morph.reveal).clamp(0.0, 1.0);
        final double hlTop = math.min(_hlTopCtrl.value, _hlBotCtrl.value);
        final double hlHeight = (_hlBotCtrl.value - _hlTopCtrl.value)
            .abs()
            .clamp(_rowHeight * 0.85, _rowHeight * 2.65);
        final double hlStretch =
            ((hlHeight - _rowHeight) / _rowHeight).clamp(0.0, 1.0);
        final double pressT = _hlPressCtrl.value.clamp(0.0, 1.0);
        final double hlPressScale = lerpDouble(1.0, 0.968, pressT)!;
        final double hlSideInset = _inset + hlStretch * 5.6;
        final double hlRadius = math.max(
          14.0,
          (_cardRadius - _inset + hlStretch * 4.5) * hlPressScale,
        );

        Offset? mappedFinger;
        Offset hlFollowShift = Offset.zero;
        if (touch.globalFinger != null) {
          mappedFinger = _globalToMenuContent(touch.globalFinger!);
          if (pressT > 0.01) {
            final Offset pillCenter =
                Offset(targetW * 0.5, hlTop + hlHeight * 0.5);
            final double followPx = 3.5 * pressT;
            hlFollowShift = Offset(
              followPx *
                  _tanh((mappedFinger.dx - pillCenter.dx) /
                      math.max(1.0, (targetW - hlSideInset * 2.0) * 0.5)),
              2.6 *
                  pressT *
                  _tanh((mappedFinger.dy - pillCenter.dy) /
                      math.max(1.0, hlHeight * 0.5)),
            );
          }
        }

        // 仅在开合过渡期（blur >= 0.55）启用高斯虚化，落定悬停滑选时 0 离屏 FBO 开销
        final bool blurContent = morph.blur >= 0.55;
        final bool scrollable = _contentTotalHeight - targetH > 1.0;
        final double pillLeft = hlSideInset + hlFollowShift.dx;
        final double pillTop = hlTop + hlFollowShift.dy;
        final double pillWidth = math.max(12.0, targetW - hlSideInset * 2.0);
        final Alignment fingerAlign;
        if (mappedFinger != null) {
          final double fx = (((mappedFinger.dx - pillLeft) / pillWidth) * 2.0 - 1.0)
              .clamp(-1.1, 1.1);
          final double fy = (((mappedFinger.dy - pillTop) / math.max(1.0, hlHeight)) *
                      2.0 -
                  1.0)
              .clamp(-1.1, 1.1);
          fingerAlign = Alignment(fx, fy);
        } else {
          fingerAlign = Alignment.center;
        }

        Widget innerCanvas = SizedBox(
          width: targetW,
          height: math.max(targetH, _contentTotalHeight),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (hlAlpha > 0.01)
                Positioned(
                  key: const ValueKey('mochi_sliding_pill'),
                  left: pillLeft,
                  top: pillTop,
                  width: pillWidth,
                  height: hlHeight,
                  child: Transform.scale(
                    scale: hlPressScale,
                    child: _MochiSlidingPillSurface(
                      radius: hlRadius,
                      alpha: hlAlpha,
                      fingerAlign: fingerAlign,
                      hasFinger: mappedFinger != null,
                    ),
                  ),
                ),
              cachedStaticRows,
            ],
          ),
        );

        if (scrollable) {
          innerCanvas = SizedBox(
            width: targetW,
            height: targetH,
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: innerCanvas,
            ),
          );
        }

        final Widget menuListContent = ImageFiltered(
          enabled: blurContent,
          imageFilter: ImageFilter.blur(
            sigmaX: blurContent ? morph.blur.clamp(0.55, 11.0) : 0.0,
            sigmaY: blurContent ? morph.blur.clamp(0.55, 11.0) : 0.0,
          ),
          child: Opacity(
            opacity: morph.reveal.clamp(0.0, 1.0),
            child: innerCanvas,
          ),
        );

        final Widget dropletGlyphWidget = Material(
          type: MaterialType.transparency,
          child: widget.mergeGroupGlyph ??
              (widget.buttonPadding != null
                  ? Padding(
                      padding: widget.buttonPadding!,
                      child: Center(
                        child: widget.icon ??
                            const Icon(Icons.add, size: 22, color: Colors.white),
                      ),
                    )
                  : Center(
                      child: widget.icon ??
                          const Icon(Icons.add, size: 22, color: Colors.white),
                    )),
        );
        final double dropletScaleX =
            morph.droplet.width / math.max(1.0, _anchorRect.width);
        final double dropletScaleY =
            morph.droplet.height / math.max(1.0, _anchorRect.height);
        final bool blurGlyph = morph.glyphBlur >= 0.50;

        final bool hideAnchorMode =
            !widget.plainTrigger || widget.mergeGroupHiddenNotifier != null;
        final double liveShadowAlpha = lerpDouble(
          widget.restingShadowAlpha,
          0.30,
          morph.settled.clamp(0.0, 1.0),
        )!;

        return IgnorePointer(
          ignoring: !_isOpen,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_isOpen)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) {},
                    onVerticalDragUpdate: (_) {},
                    onVerticalDragEnd: (_) {},
                    onHorizontalDragStart: (_) {},
                    onHorizontalDragUpdate: (_) {},
                    onHorizontalDragEnd: (_) {},
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (_) => _closeMenu(),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),

              // 1. 单通道 120Hz 原版 3D 球面折射水滴融球流体玻璃（含外部镂空软投影 + 实时指尖聚光，零 toImageSync 卡顿）
              Positioned.fill(
                child: MochiMetaballGlassSurface.signatureLiquid(
                  platterRect: panel,
                  platterRadius: panelR,
                  partnerRect: hasDropletPartner ? morph.droplet : null,
                  partnerRadius: dropletR,
                  blendDp: morph.blend,
                  thickness: Ios26FluidPopupButton
                      .signatureLiquidGlassSettings.thickness,
                  refractiveIndex: Ios26FluidPopupButton
                      .signatureLiquidGlassSettings.refractiveIndex,
                  blurSigmaDp: lerpDouble(
                    Ios26FluidPopupButton.signatureLiquidGlassSettings.blur,
                    6.2,
                    morph.settled.clamp(0.0, 1.0),
                  )!,
                  glassColor: _effectiveGlassColor,
                  chromaticAberration: Ios26FluidPopupButton
                      .signatureLiquidGlassSettings.chromaticAberration,
                  touchLocal: touch.globalFinger,
                  glowStrength: _glowCtrl.value * 0.45,
                  glowSigmaDp: 72.0,
                  shadowAlpha: liveShadowAlpha,
                ),
              ),

              // 2. 面板交互与随水滴同步缩放对焦的菜单项内容
              Positioned(
                left: panel.left,
                top: panel.top,
                width: math.max(4.0, panel.width),
                height: math.max(4.0, panel.height),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: scrollable ? null : (_) {},
                  onVerticalDragUpdate: scrollable ? null : (_) {},
                  onVerticalDragEnd: scrollable ? null : (_) {},
                  onHorizontalDragStart: (_) {},
                  onHorizontalDragUpdate: (_) {},
                  onHorizontalDragEnd: (_) {},
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (ev) => _handlePanelPointer(
                      ev.position,
                      isDown: true,
                    ),
                    onPointerMove: (ev) => _handlePanelPointer(
                      ev.position,
                      isDown: false,
                    ),
                    onPointerUp: (ev) {
                      if (!_isOpen || _isSelectingDwell) return;
                      final Offset mapped = _globalToMenuContent(ev.position);
                      final int? idx =
                          (scrollable ? null : _hitIndex(mapped, targetW, targetH)) ??
                              _touchNotifier.value.hoveredIndex;
                      if (idx != null &&
                          idx >= 0 &&
                          idx < widget.items.length) {
                        _commitSelection(idx);
                      } else if (!scrollable) {
                        _releaseRubberPull();
                        _glowCtrl.reverse();
                        _updateHighlight(null, pressed: false);
                        _touchNotifier.value = const _TouchInfo();
                      }
                    },
                    onPointerCancel: (_) {
                      if (_isSelectingDwell) return;
                      _releaseRubberPull();
                      _glowCtrl.reverse();
                      _updateHighlight(null, pressed: false);
                      _touchNotifier.value = const _TouchInfo();
                    },
                    child: morph.reveal <= 0.005
                        ? const SizedBox.expand()
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(panelR),
                            child: OverflowBox(
                              alignment: Alignment.center,
                              minWidth: targetW,
                              maxWidth: targetW,
                              minHeight: targetH,
                              maxHeight: targetH,
                              child: Transform.scale(
                                alignment: Alignment.center,
                                scale: morph.contentScale,
                                child: menuListContent,
                              ),
                            ),
                          ),
                  ),
                ),
              ),

              // 3. 沉入/浮出晶透流体水滴的微缩按钮图标（支持单图标 + / ⋮ 以及整组 ↑ 🧭 •••）
              if (hideAnchorMode && morph.glyphAlpha > 0.01)
                Positioned(
                  left: morph.droplet.center.dx - _anchorRect.width * 0.5,
                  top: morph.droplet.center.dy - _anchorRect.height * 0.5,
                  width: _anchorRect.width,
                  height: _anchorRect.height,
                  child: IgnorePointer(
                    child: ImageFiltered(
                      enabled: blurGlyph,
                      imageFilter: ImageFilter.blur(
                        sigmaX: blurGlyph
                            ? morph.glyphBlur.clamp(0.5, 5.0)
                            : 0.0,
                        sigmaY: blurGlyph
                            ? morph.glyphBlur.clamp(0.5, 5.0)
                            : 0.0,
                      ),
                      child: Opacity(
                        opacity: morph.glyphAlpha,
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.diagonal3Values(
                            dropletScaleX.clamp(0.18, 1.15),
                            dropletScaleY.clamp(0.18, 1.15),
                            1.0,
                          ),
                          child: dropletGlyphWidget,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMenuRow(FluidPopupMenuItem item) {
    final Color fg = item.textColor ?? Colors.white.withValues(alpha: 0.96);
    final Color ic =
        item.iconColor ?? item.textColor ?? Colors.white.withValues(alpha: 0.93);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            height: 22,
            child: Center(
              child: item.iconBuilder != null
                  ? item.iconBuilder!(ic)
                  : Icon(item.icon, size: 19.5, color: ic),
            ),
          ),
          const SizedBox(width: 13.5),
          Expanded(
            child: Text(
              item.label,
              style: TextStyle(
                color: fg,
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.12,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (item.checked) ...[
            const SizedBox(width: 8),
            Icon(
              Icons.check_rounded,
              size: 18,
              color: item.iconColor ?? Colors.white,
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget defaultGlyph =
        widget.icon ?? const Icon(Icons.add, size: 22, color: Colors.white);

    // 静止触发按钮（圆钮或胶囊选择钮）与展开态浮层共用同一个单通道 120Hz 原版 3D 球面折射着色器，首尾帧 100% 位级对齐无闪烁
    final Widget innerGlyph = widget.buttonPadding != null
        ? Padding(
            padding: widget.buttonPadding!,
            child: Center(widthFactor: 1.0, child: defaultGlyph),
          )
        : Center(child: defaultGlyph);

    Widget wrapTriggerSize(Widget child) {
      if (widget.buttonPadding != null) {
        return ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: widget.buttonWidth ?? widget.buttonSize,
            minHeight: widget.buttonSize,
            maxHeight: widget.buttonSize,
          ),
          child: child,
        );
      }
      return SizedBox(
        width: widget.buttonWidth ?? widget.buttonSize,
        height: widget.buttonSize,
        child: child,
      );
    }

    final Widget triggerButton = widget.plainTrigger
        ? wrapTriggerSize(innerGlyph)
        : ValueListenableBuilder<bool>(
            valueListenable: _ownButtonHiddenNotifier,
            child: wrapTriggerSize(
              MochiMetaballGlassSurface.signatureLiquid(
                platterRect: null,
                platterRadius: widget.buttonSize * 0.5,
                thickness: Ios26FluidPopupButton
                    .signatureLiquidGlassSettings.thickness,
                refractiveIndex: Ios26FluidPopupButton
                    .signatureLiquidGlassSettings.refractiveIndex,
                blurSigmaDp:
                    Ios26FluidPopupButton.signatureLiquidGlassSettings.blur,
                glassColor: _effectiveGlassColor,
                chromaticAberration: Ios26FluidPopupButton
                    .signatureLiquidGlassSettings.chromaticAberration,
                shadowAlpha: widget.restingShadowAlpha,
                blurBackdropKey: widget.blurBackdropKey,
                child: innerGlyph,
              ),
            ),
            builder: (context, hidden, child) {
              return Opacity(
                opacity: hidden ? 0.0 : 1.0,
                child: child,
              );
            },
          );

    return OverlayPortal(
      controller: _portalCtrl,
      overlayLocation: OverlayChildLocation.rootOverlay,
      overlayChildBuilder: _buildOverlay,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {},
        onVerticalDragStart: (_) {},
        onVerticalDragUpdate: (_) {},
        onVerticalDragEnd: (_) {},
        onHorizontalDragStart: (_) {},
        onHorizontalDragUpdate: (_) {},
        onHorizontalDragEnd: (_) {},
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onTriggerPointerDown,
          onPointerMove: _onTriggerPointerMove,
          onPointerUp: _onTriggerPointerUp,
          onPointerCancel: _onTriggerPointerCancel,
          child: triggerButton,
        ),
      ),
    );
  }
}

/// 原生硬件加速深印记液态玻璃滑选胶囊（纯 `DecoratedBox` 渲染，零 `MaskFilter` 兼容隐患，按下去即刻满浓度清晰显现）
class _MochiSlidingPillSurface extends StatelessWidget {
  final double radius;
  final double alpha;
  final Alignment fingerAlign;
  final bool hasFinger;

  const _MochiSlidingPillSurface({
    required this.radius,
    required this.alpha,
    required this.fingerAlign,
    required this.hasFinger,
  });

  @override
  Widget build(BuildContext context) {
    final double a = alpha.clamp(0.0, 1.0);
    if (a <= 0.01) return const SizedBox.shrink();
    final BorderRadius br = BorderRadius.circular(radius);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: br,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.48 * a),
            Colors.white.withValues(alpha: 0.39 * a),
            Colors.white.withValues(alpha: 0.33 * a),
          ],
          stops: const [0.0, 0.52, 1.0],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.72 * a),
          width: 1.15,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.18 * a),
            blurRadius: 10.0,
            spreadRadius: 0.4,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: br,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 顶部微拱高光层
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0.16 * a),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.56],
                ),
              ),
            ),
            // 胶囊内指尖实时聚光点
            if (hasFinger)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: fingerAlign,
                    radius: 0.95,
                    colors: [
                      Colors.white.withValues(alpha: 0.26 * a),
                      Colors.white.withValues(alpha: 0.08 * a),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.48, 1.0],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
