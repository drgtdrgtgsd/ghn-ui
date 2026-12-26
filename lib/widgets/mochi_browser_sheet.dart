import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_android/webview_flutter_android.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'fast_top_edge_blur.dart';
import 'glass_blur_popup_menu.dart';
import 'ios26_glass_dialog.dart';
import 'ios26_liquid_press_button.dart';
import 'mochi_metaball_glass.dart'
    show
        MochiMetaballGlassSurface,
        MochiMetaballShaderCache,
        MochiSheetBackdropSurface;
import 'mochi_theme_onboarding.dart' show MochiBlurText, MochiFineHaptics;

enum MochiBrowserSecurity {
  https,
  cleartext,
  untrusted,
  internal,
}

class MochiBrowserError {
  final int code;
  final String description;
  final String failingUrl;

  const MochiBrowserError({
    required this.code,
    required this.description,
    required this.failingUrl,
  });
}

class MochiBrowserController {
  _MochiBrowserViewState? _state;

  Future<void> loadUrl(String url) async {
    await _state?._externalLoadUrl(url);
  }

  Future<void> reload() async {
    await _state?._reload();
  }
}

/// 1:1 结合 `feice11/mochi-compose` 网页抽屉架构 + 全站统一原版高折射水滴流体玻璃材质 + 慢节奏细腻丝滑动效：
/// - `PopupRoute` 无损挂载 + `MochiSheetBackdropSurface` 将底层真实活动页面按 `580ms` 舒缓节奏缩至 `0.93x`、`statusTop` 退后、`32dp` G2 超圆圆角叠于纯黑背景之上；
/// - 顶栏：悬浮 `36×4.5dp` 抓手、同心 `44dp` 柔顺按压放大发光圆钮、居中 `🔒 域名` 点击弹出原版流体玻璃胶囊 `Toast`（「已复制链接」）、滚动后渐显的 `0.5dp` 细线 + `2.5dp` 进度条；
/// - 底栏：原版 `BackdropGroup` + `GlassContainer(GlassQuality.premium)` 真 3D 球面折射流体玻璃双胶囊（`<  >` 与 `↑  🧭  •••`，配镂空外柔影与精细图标阴影，暗底与纯白网页皆晶莹清晰），向下阅读 `380ms` 丝滑收起、上滑即时唤出；
/// - 右下 `•••` 点击时，整颗 `↑  🧭  •••` 流体玻璃胶囊按 `680ms / 720ms` 慢动作水滴融球丝滑展开为 4 项原生 Lucide 菜单，收起时三枚微缩图标在晶透水滴中浮现长回原胶囊。
class MochiBrowserSheet {
  MochiBrowserSheet._();

  static String normalizeUrl(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('about:') ||
        trimmed.startsWith('data:')) {
      return trimmed;
    }
    return 'https://$trimmed';
  }

  static String extractDisplayHost(String rawUrl, {String? fallbackTitle}) {
    final String trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return fallbackTitle ?? '网页';
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      return (fallbackTitle != null && fallbackTitle.isNotEmpty)
          ? fallbackTitle
          : '网页';
    }
    String host = uri.host.toLowerCase();
    if (host.startsWith('www.') && host.length > 4) {
      host = host.substring(4);
    }
    return host;
  }

  static Future<T?> open<T>(
    BuildContext context, {
    required String url,
    String? fallbackTitle,
    bool allowExternalShare = true,
    bool clearSessionOnInit = false,
    MochiBrowserController? controller,
    NavigationDecision Function(String url)? onCustomNavigationRequest,
    void Function(String url)? onCustomPageStarted,
    void Function(String url)? onCustomPageFinished,
    Widget? overlayChild,
  }) {
    final String normalized = normalizeUrl(url);
    if (normalized.isEmpty) return Future<T?>.value(null);

    return openCustomSheet<T>(
      context,
      builder: (
        sheetCtx,
        onClose,
        onDragStart,
        onDragUpdate,
        onDragEnd,
        sheetMotion,
      ) {
        return MochiBrowserView(
          controller: controller,
          initialUrl: normalized,
          fallbackTitle: fallbackTitle,
          inSheet: true,
          allowExternalShare: allowExternalShare,
          clearSessionOnInit: clearSessionOnInit,
          onClose: onClose,
          onHeaderDragStart: onDragStart,
          onHeaderDragUpdate: onDragUpdate,
          onHeaderDragEnd: onDragEnd,
          sheetMotion: sheetMotion,
          onCustomNavigationRequest: onCustomNavigationRequest,
          onCustomPageStarted: onCustomPageStarted,
          onCustomPageFinished: onCustomPageFinished,
          overlayChild: overlayChild,
        );
      },
    );
  }

  static Future<T?> openCustomSheet<T>(
    BuildContext context, {
    required Widget Function(
      BuildContext sheetCtx,
      VoidCallback onClose,
      GestureDragStartCallback onDragStart,
      GestureDragUpdateCallback onDragUpdate,
      GestureDragEndCallback onDragEnd,
      Listenable sheetMotion,
    ) builder,
  }) {
    MochiMetaballShaderCache.ensureLoaded();
    MochiFineHaptics.contextClick();
    return Navigator.of(context, rootNavigator: true).push<T>(
      _MochiSheetPopupRoute<T>(builder: builder),
    );
  }
}

class _MochiSheetPopupRoute<T> extends PopupRoute<T> {
  final Widget Function(
    BuildContext sheetCtx,
    VoidCallback onClose,
    GestureDragStartCallback onDragStart,
    GestureDragUpdateCallback onDragUpdate,
    GestureDragEndCallback onDragEnd,
    Listenable sheetMotion,
  ) builder;

  _MochiSheetPopupRoute({required this.builder});

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => null;

  // 对齐 MochiMotionTokens.Present (0.42s) 与 Settle (0.32s)，既优雅丝滑又干脆不拖沓
  @override
  Duration get transitionDuration => const Duration(milliseconds: 460);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 340);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _MochiCustomSheetShell(
      routeAnimation: animation,
      builder: builder,
    );
  }
}

class _MochiCustomSheetShell extends StatefulWidget {
  final Animation<double> routeAnimation;
  final Widget Function(
    BuildContext sheetCtx,
    VoidCallback onClose,
    GestureDragStartCallback onDragStart,
    GestureDragUpdateCallback onDragUpdate,
    GestureDragEndCallback onDragEnd,
    Listenable sheetMotion,
  ) builder;

  const _MochiCustomSheetShell({
    required this.routeAnimation,
    required this.builder,
  });

  @override
  State<_MochiCustomSheetShell> createState() => _MochiCustomSheetShellState();
}

class _MochiCustomSheetShellState extends State<_MochiCustomSheetShell>
    with SingleTickerProviderStateMixin {
  static const Cubic _silkyOpenCurve = Cubic(0.16, 1.0, 0.30, 1.0);
  static const Cubic _silkyCloseCurve = Cubic(0.32, 0.0, 0.62, 1.0);

  late final AnimationController _dragResetCtrl;
  final ValueNotifier<double> _dragOffsetNotifier = ValueNotifier<double>(0.0);

  @override
  void initState() {
    super.initState();
    _dragResetCtrl = AnimationController.unbounded(vsync: this, value: 0.0)
      ..addListener(() {
        _dragOffsetNotifier.value = _dragResetCtrl.value;
      });
  }

  @override
  void dispose() {
    _dragResetCtrl.dispose();
    _dragOffsetNotifier.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails _) {
    _dragResetCtrl.stop();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    final double next = _dragOffsetNotifier.value + d.delta.dy;
    _dragOffsetNotifier.value = next < 0 ? next * 0.14 : next;
  }

  void _onDragEnd(DragEndDetails d) {
    final double vy = d.velocity.pixelsPerSecond.dy;
    final double cur = _dragOffsetNotifier.value;
    if (cur > 125.0 || vy > 680.0) {
      MochiFineHaptics.tick();
      Navigator.of(context).maybePop();
      return;
    }
    _dragResetCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 260.0, damping: 27.0),
        cur,
        0.0,
        vy * 0.001,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets pad = MediaQuery.paddingOf(context);
    final Size screenSize = MediaQuery.sizeOf(context);
    final double statusTop = pad.top;
    final double largeTop = math.max(statusTop + 12.0, 32.0);
    final double screenH = screenSize.height;
    final double sheetH = math.max(240.0, screenH - largeTop);
    final Listenable combinedMotion =
        Listenable.merge([widget.routeAnimation, _dragOffsetNotifier]);

    return AnimatedBuilder(
      animation: combinedMotion,
      builder: (context, sheetBody) {
        final double raw = widget.routeAnimation.value.clamp(0.0, 1.0);
        final bool reversing =
            widget.routeAnimation.status == AnimationStatus.reverse;
        final double slide = reversing
            ? (1.0 - _silkyCloseCurve.transform(1.0 - raw))
            : _silkyOpenCurve.transform(raw);
        final double dragY = _dragOffsetNotifier.value;
        final double routeDy = (1.0 - slide) * sheetH;
        final double totalDy = math.max(-18.0, routeDy + dragY);

        final double largeness =
            (1.0 - (totalDy / math.max(1.0, sheetH))).clamp(0.0, 1.0);
        final double sheetTopOnScreen = largeTop + totalDy;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. 真实活动页面按顶边中心丝滑缩至 0.93x + 32dp G2 圆角叠于纯黑背景
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).maybePop(),
                child: RepaintBoundary(
                  child: MochiSheetBackdropSurface(
                    largeness: largeness,
                    statusTopDp: statusTop,
                    visibleBottomDp: math.min(
                      screenH,
                      math.max(0.0, sheetTopOnScreen + 34.0),
                    ),
                  ),
                ),
              ),
            ),

            // 2. Mochi 浏览器主面板（绝不在外层挂 Clip.antiAlias 离屏子层，确保底部悬浮流体玻璃胶囊处于根屏幕坐标系）
            Align(
              alignment: Alignment.bottomCenter,
              child: Transform.translate(
                offset: Offset(0, totalDy),
                child: SizedBox(
                  width: double.infinity,
                  height: sheetH,
                  child: RepaintBoundary(child: sheetBody),
                ),
              ),
            ),
          ],
        );
      },
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0x01000000),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(34)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.48),
                blurRadius: 28,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: widget.builder(
            context,
            () => Navigator.of(context).pop(),
            _onDragStart,
            _onDragUpdate,
            _onDragEnd,
            combinedMotion,
          ),
        ),
      ),
    );
  }
}

/// 可嵌入独立路由也可置于 `MochiBrowserSheet` 底部面板中的 Mochi 浏览器主体
class MochiBrowserView extends StatefulWidget {
  final MochiBrowserController? controller;
  final String initialUrl;
  final String? fallbackTitle;
  final bool inSheet;
  final bool allowExternalShare;
  final bool clearSessionOnInit;
  final VoidCallback? onClose;
  final GestureDragStartCallback? onHeaderDragStart;
  final GestureDragUpdateCallback? onHeaderDragUpdate;
  final GestureDragEndCallback? onHeaderDragEnd;
  final Listenable? sheetMotion;
  final NavigationDecision Function(String url)? onCustomNavigationRequest;
  final void Function(String url)? onCustomPageStarted;
  final void Function(String url)? onCustomPageFinished;
  final Widget? overlayChild;

  const MochiBrowserView({
    super.key,
    this.controller,
    required this.initialUrl,
    this.fallbackTitle,
    this.inSheet = false,
    this.allowExternalShare = true,
    this.clearSessionOnInit = false,
    this.onClose,
    this.onHeaderDragStart,
    this.onHeaderDragUpdate,
    this.onHeaderDragEnd,
    this.sheetMotion,
    this.onCustomNavigationRequest,
    this.onCustomPageStarted,
    this.onCustomPageFinished,
    this.overlayChild,
  });

  @override
  State<MochiBrowserView> createState() => _MochiBrowserViewState();
}

class _MochiBrowserViewState extends State<MochiBrowserView>
    with TickerProviderStateMixin {
  static const String _desktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  // 与全站同源的原版高折射水滴流体玻璃（微增底色通透深邃度以兼顾纯白网页上的白色图标对比度）
  static const LiquidGlassSettings _browserPillLiquidGlass =
      LiquidGlassSettings(
    thickness: 30.0,
    blur: 3.5,
    chromaticAberration: 0.30,
    lightIntensity: 0.66,
    refractiveIndex: 1.59,
    saturation: 0.78,
    ambientStrength: 1.0,
    lightAngle: 0.75 * math.pi,
    glassColor: Color(0x521C1C1E),
  );

  String _buildScrollAndThemeBridgeJs(double topHeaderSpaceDp) {
    final int padPx = topHeaderSpaceDp.round().clamp(48, 84);
    return '''
(function() {
  function parseRgb(str) {
    if (!str || str === 'transparent') return null;
    var m = str.match(/rgba?\\(\\s*(\\d+)\\s*,\\s*(\\d+)\\s*,\\s*(\\d+)(?:\\s*,\\s*([\\d.]+))?\\s*\\)/i);
    if (!m) return null;
    var a = m[4] === undefined ? 1 : parseFloat(m[4]);
    if (isNaN(a) || a < 0.08) return null;
    return [parseInt(m[1], 10), parseInt(m[2], 10), parseInt(m[3], 10)];
  }
  function parseGradientFirstRgb(bgImg) {
    if (!bgImg || bgImg === 'none' || bgImg.indexOf('gradient') < 0) return null;
    var c = parseRgb(bgImg);
    if (c) return c;
    var hm = bgImg.match(/#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})\\b/);
    if (hm) {
      var h = hm[1];
      if (h.length === 3) {
        return [parseInt(h[0]+h[0],16), parseInt(h[1]+h[1],16), parseInt(h[2]+h[2],16)];
      }
      return [parseInt(h.slice(0,2),16), parseInt(h.slice(2,4),16), parseInt(h.slice(4,6),16)];
    }
    return null;
  }
  var __imgSampleCache = {};
  var __bgImgObjs = {};
  function sampleImageTopRgb(imgEl, rect) {
    try {
      if (!imgEl || !imgEl.complete || !imgEl.naturalWidth || !imgEl.naturalHeight) return null;
      var nw = imgEl.naturalWidth, nh = imgEl.naturalHeight;
      var rw = rect ? rect.width : (window.innerWidth || 360);
      var rh = rect ? rect.height : (window.innerHeight || 640);
      var rt = rect ? rect.top : 0;
      if (rw <= 0 || rh <= 0) return null;
      // Approximate object-fit: cover crop mapping for top 64px strip
      var scale = Math.max(rw / nw, rh / nh);
      var visW = rw / scale;
      var visH = rh / scale;
      var cropX = Math.max(0, (nw - visW) * 0.5);
      var cropY = Math.max(0, (nh - visH) * 0.5 + Math.max(0, -rt) / scale);
      var stripH = Math.min(nh - cropY, Math.max(4, 68 / scale));
      if (stripH <= 1) return null;
      var key = (imgEl.currentSrc || imgEl.src || '') + '@' + Math.round(cropY / 12);
      if (__imgSampleCache[key] !== undefined) return __imgSampleCache[key];
      var cv = document.createElement('canvas');
      cv.width = 16;
      cv.height = 4;
      var ctx = cv.getContext('2d');
      if (!ctx) return null;
      ctx.drawImage(imgEl, cropX, cropY, Math.min(nw - cropX, visW), stripH, 0, 0, 16, 4);
      var data = ctx.getImageData(0, 0, 16, 4).data;
      var r = 0, g = 0, b = 0, cnt = 0;
      for (var i = 0; i < data.length; i += 4) {
        if (data[i + 3] > 20) {
          r += data[i]; g += data[i + 1]; b += data[i + 2]; cnt++;
        }
      }
      if (!cnt) return null;
      var res = [Math.round(r / cnt), Math.round(g / cnt), Math.round(b / cnt)];
      __imgSampleCache[key] = res;
      return res;
    } catch(e) {
      return null;
    }
  }
  function sampleBgUrlTopRgb(bgImg, rect, onReady) {
    try {
      var m = bgImg && bgImg.match(/url\\(\\s*["']?([^"')]+)["']?\\s*\\)/i);
      if (!m || !m[1]) return null;
      var src = m[1];
      var cached = __bgImgObjs[src];
      if (!cached) {
        var im = new Image();
        try {
          var u = new URL(src, location.href);
          if (u.origin !== location.origin) im.crossOrigin = 'anonymous';
        } catch(_) {}
        __bgImgObjs[src] = { img: im, done: false };
        im.onload = function() {
          __bgImgObjs[src].done = true;
          if (onReady) onReady();
        };
        im.onerror = function() {
          __bgImgObjs[src].done = true;
        };
        im.src = src;
        return null;
      }
      if (cached.done && cached.img.naturalWidth > 0) {
        return sampleImageTopRgb(cached.img, rect);
      }
    } catch(e) {}
    return null;
  }
  function findScrollContainer() {
    try {
      var h = window.innerHeight || 600;
      var bcs = document.body ? getComputedStyle(document.body) : null;
      var hcs = document.documentElement ? getComputedStyle(document.documentElement) : null;
      var docScrolls = ((document.documentElement.scrollHeight || 0) > h + 8)
        && (!bcs || bcs.overflowY !== 'hidden')
        && (!hcs || hcs.overflowY !== 'hidden');
      if (docScrolls) return document.body;
      var root = document.body;
      if (!root) return null;
      var cur = root;
      for (var d = 0; d < 5 && cur; d++) {
        var kids = cur.children || [];
        var best = null;
        for (var i = 0; i < kids.length; i++) {
          var k = kids[i];
          if (k.getAttribute && k.getAttribute('data-mochi-spacer')) continue;
          var cs = getComputedStyle(k);
          var oy = cs ? cs.overflowY : '';
          var isRowFlex = cs && cs.display && cs.display.indexOf('flex') >= 0 && (!cs.flexDirection || cs.flexDirection.indexOf('column') < 0);
          if (!isRowFlex && (oy === 'auto' || oy === 'scroll') && (k.scrollHeight > k.clientHeight + 4 || k.clientHeight >= h * 0.6)) {
            return k;
          }
          if (!best || k.offsetHeight > best.offsetHeight) best = k;
        }
        cur = best;
      }
      return document.body;
    } catch(e) { return document.body; }
  }
  function inspectTopVisual() {
    var visual = false;
    var sampled = null;
    try {
      var w = window.innerWidth || 360;
      var pts = [[w * 0.5, 22], [w * 0.22, 26], [w * 0.78, 26]];
      for (var i = 0; i < pts.length; i++) {
        var list = document.elementsFromPoint ? document.elementsFromPoint(pts[i][0], pts[i][1]) : [];
        for (var j = 0; j < list.length; j++) {
          var el = list[j];
          if (!el || el === document.documentElement) continue;
          if (el.getAttribute && el.getAttribute('data-mochi-spacer')) continue;
          var tag = (el.tagName || '').toUpperCase();
          if (tag === 'IMG' || tag === 'VIDEO' || tag === 'CANVAS') {
            var r = el.getBoundingClientRect();
            if (r.width >= w * 0.55 && r.height >= 90 && r.top <= 48) {
              visual = true;
              if (!sampled && tag === 'IMG') sampled = sampleImageTopRgb(el, r);
            }
          }
          var cs = getComputedStyle(el);
          if (cs && cs.backgroundImage && cs.backgroundImage !== 'none') {
            var rb = el.getBoundingClientRect();
            if (rb.width >= w * 0.55 && rb.height >= 90 && rb.top <= 48) {
              visual = true;
              if (!sampled) {
                sampled = parseGradientFirstRgb(cs.backgroundImage)
                  || sampleBgUrlTopRgb(cs.backgroundImage, rb, function() { detectBgAndSpacing(false); });
              }
            }
          }
          if (cs && (cs.position === 'fixed' || cs.position === 'sticky')) {
            var rf = el.getBoundingClientRect();
            if (rf.top <= 16 && rf.height >= 36 && rf.height <= 120 && rf.width >= w * 0.6) {
              visual = true;
            }
          }
        }
      }
      var bcs = document.body ? getComputedStyle(document.body) : null;
      if (bcs && bcs.backgroundImage && bcs.backgroundImage !== 'none') {
        visual = true;
        if (!sampled) {
          sampled = parseGradientFirstRgb(bcs.backgroundImage)
            || sampleBgUrlTopRgb(bcs.backgroundImage, document.body.getBoundingClientRect(), function() { detectBgAndSpacing(false); });
        }
      }
      var hcs = document.documentElement ? getComputedStyle(document.documentElement) : null;
      if (hcs && hcs.backgroundImage && hcs.backgroundImage !== 'none') {
        visual = true;
        if (!sampled) {
          sampled = parseGradientFirstRgb(hcs.backgroundImage)
            || sampleBgUrlTopRgb(hcs.backgroundImage, document.documentElement.getBoundingClientRect(), function() { detectBgAndSpacing(false); });
        }
      }
    } catch(e) {}
    return { visual: visual, sampled: sampled };
  }
  var lastBgMsg = '';
  function detectBgAndSpacing(allowSpacer) {
    try {
      var info = inspectTopVisual();
      var visual = info.visual;
      var sampledVisual = info.sampled;
      var bg = sampledVisual;
      var hasSampled = !!sampledVisual;
      var w = window.innerWidth || 360;
      if (!bg && document.elementsFromPoint) {
        var xs = [w * 0.5, w * 0.22, w * 0.78];
        var sumR = 0, sumG = 0, sumB = 0, cnt = 0;
        for (var xi = 0; xi < xs.length; xi++) {
          var els = document.elementsFromPoint(xs[xi], 24);
          for (var k = 0; k < els.length; k++) {
            var el = els[k];
            if (el && el.getAttribute && el.getAttribute('data-mochi-spacer')) continue;
            var cs = getComputedStyle(el);
            var c = parseRgb(cs.backgroundColor) || parseGradientFirstRgb(cs.backgroundImage);
            if (c) { sumR += c[0]; sumG += c[1]; sumB += c[2]; cnt++; break; }
          }
        }
        if (cnt > 0) {
          bg = [Math.round(sumR / cnt), Math.round(sumG / cnt), Math.round(sumB / cnt)];
          if (!visual) hasSampled = true;
        }
      }
      if (!bg && document.body) {
        bg = parseRgb(getComputedStyle(document.body).backgroundColor);
        if (bg && !visual) hasSampled = true;
      }
      if (!bg && document.documentElement) {
        bg = parseRgb(getComputedStyle(document.documentElement).backgroundColor);
        if (bg && !visual) hasSampled = true;
      }
      if (!bg) bg = [255, 255, 255];
      var msg = 'bg:' + bg[0] + ',' + bg[1] + ',' + bg[2] + ',' + (visual ? '1' : '0') + ',' + (hasSampled ? '1' : '0');
      if (msg !== lastBgMsg) {
        lastBgMsg = msg;
        MochiScrollBridge.postMessage(msg);
      }

      // 绝不改 body.paddingTop（防止 Vue/SPA 内层 100% 滚动容器在顶部出现硬截断边）；
      // 仅对纯色文档页在实际滚动容器最前面插一块随滚动一同移出屏幕的透明占位块，初始不挡页面顶部 Logo 与标题、上滑时内容直达最顶部融入渐变模糊！
      if (allowSpacer && document.body) {
        var existing = document.querySelector('[data-mochi-spacer="1"]');
        if (!visual && !existing) {
          var target = findScrollContainer() || document.body;
          var tcs = getComputedStyle(target);
          var isRowFlex = tcs && tcs.display && tcs.display.indexOf('flex') >= 0 && (!tcs.flexDirection || tcs.flexDirection.indexOf('column') < 0);
          if (!isRowFlex) {
            var sp = document.createElement('div');
            sp.setAttribute('data-mochi-spacer', '1');
            sp.style.cssText = 'height:${padPx}px;width:100%;pointer-events:none;background:transparent;display:block;flex-shrink:0;';
            target.insertBefore(sp, target.firstChild);
          }
        } else if (visual && existing && existing.parentNode) {
          existing.parentNode.removeChild(existing);
        }
      }
    } catch(e) {}
  }
  detectBgAndSpacing(true);
  setTimeout(function() { detectBgAndSpacing(true); }, 280);
  setTimeout(function() { detectBgAndSpacing(true); }, 900);
  if (window.__mochiScrollHooked) return;
  window.__mochiScrollHooked = true;
  var lastY = window.scrollY || document.documentElement.scrollTop || 0;
  try { MochiScrollBridge.postMessage('' + Math.round(lastY)); } catch(e) {}
  var bgCheckTimer = null;
  function onAnyScroll(y) {
    if (Math.abs(y - lastY) >= 2 || y <= 2) {
      lastY = y;
      try { MochiScrollBridge.postMessage('' + Math.round(y)); } catch(e) {}
      if (!bgCheckTimer) {
        bgCheckTimer = setTimeout(function() {
          bgCheckTimer = null;
          detectBgAndSpacing(false);
        }, 120);
      }
    }
  }
  window.addEventListener('scroll', function() {
    onAnyScroll(window.scrollY || document.documentElement.scrollTop || 0);
  }, {passive: true});
  document.addEventListener('scroll', function(ev) {
    var t = ev && ev.target;
    if (t && typeof t.scrollTop === 'number') {
      onAnyScroll(t.scrollTop);
    }
  }, {passive: true, capture: true});
})();
''';
  }

  late final WebViewController _controller;

  // 底栏收起/展开柔顺动画控制器
  late final AnimationController _barCollapseCtrl;

  // Mochi 面板顶中流体玻璃胶囊 Toast 状态（「已复制链接」等）
  late final AnimationController _toastCtrl;
  String _toastMessage = '';
  Timer? _toastHideTimer;

  // 右下 `↑  🧭  •••` 胶囊整块融合变形锚点与隐藏通知器
  final GlobalKey _rightBarGroupKey = GlobalKey();
  final ValueNotifier<bool> _rightGroupHiddenNotifier =
      ValueNotifier<bool>(false);

  late String _currentUrl;
  String _pageTitle = '';
  double _shownProgress = 0.08;
  bool _isLoading = true;
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _desktopMode = false;
  MochiBrowserSecurity _security = MochiBrowserSecurity.https;
  MochiBrowserError? _lastError;

  double _webScrollY = 0.0;
  double _jsScrollAccum = 0.0;
  bool _bottomBarCollapsed = false;
  int _activePointers = 0;
  Offset? _lastPointerPos;
  double _pointerDragAccum = 0.0;
  DateTime _lastUserTouchAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _jsHookInjectedForLoad = false;
  Color _pageBgColor = const Color(0xFFFFFFFF);
  bool _hasTopVisualBg = false;
  bool _hasSampledTopColor = false;

  bool get _isLightPage => _pageBgColor.computeLuminance() > 0.48;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _barCollapseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: 0.0,
    );
    _toastCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _currentUrl = MochiBrowserSheet.normalizeUrl(widget.initialUrl);
    _pageTitle = widget.fallbackTitle ?? '';
    _security = _resolveSecurity(_currentUrl);
    _initController();
  }

  @override
  void didUpdateWidget(covariant MochiBrowserView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._state = null;
      widget.controller?._state = this;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) {
      widget.controller?._state = null;
    }
    _toastHideTimer?.cancel();
    _barCollapseCtrl.dispose();
    _toastCtrl.dispose();
    _rightGroupHiddenNotifier.dispose();
    super.dispose();
  }

  void _setBottomBarCollapsed(bool collapse) {
    if (_bottomBarCollapsed == collapse) return;
    _bottomBarCollapsed = collapse;
    _barCollapseCtrl.animateTo(
      collapse ? 1.0 : 0.0,
      curve: Curves.easeOutQuart,
    );
    setState(() {});
  }

  void _showInSheetToast(String text) {
    _toastHideTimer?.cancel();
    setState(() => _toastMessage = text);
    _toastCtrl.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1.0, stiffness: 245.0, damping: 21.5),
        _toastCtrl.value.clamp(0.0, 0.3),
        1.0,
        0.9,
      ),
    );
    _toastHideTimer = Timer(const Duration(milliseconds: 2100), () {
      if (!mounted) return;
      _toastCtrl.animateWith(
        SpringSimulation(
          const SpringDescription(mass: 1.0, stiffness: 280.0, damping: 28.0),
          _toastCtrl.value,
          0.0,
          0.0,
        ),
      );
    });
  }

  Future<void> _externalLoadUrl(String url) async {
    final String norm = MochiBrowserSheet.normalizeUrl(url);
    if (norm.isEmpty || !mounted) return;
    setState(() {
      _currentUrl = norm;
      _security = _resolveSecurity(norm);
      _lastError = null;
      _isLoading = true;
      _shownProgress = 0.10;
      _webScrollY = 0.0;
      _jsHookInjectedForLoad = false;
    });
    _setBottomBarCollapsed(false);
    await _controller.loadRequest(Uri.parse(norm));
  }

  MochiBrowserSecurity _resolveSecurity(String url) {
    final String lower = url.trim().toLowerCase();
    if (lower.startsWith('https://')) return MochiBrowserSecurity.https;
    if (lower.startsWith('http://')) return MochiBrowserSecurity.cleartext;
    return MochiBrowserSecurity.internal;
  }

  void _onJsScrollMessage(JavaScriptMessage msg) {
    if (!mounted) return;
    final String raw = msg.message.trim();
    if (raw.startsWith('bg:')) {
      final List<String> parts = raw.substring(3).split(',');
      if (parts.length >= 3) {
        final int? r = int.tryParse(parts[0].trim());
        final int? g = int.tryParse(parts[1].trim());
        final int? b = int.tryParse(parts[2].trim());
        final bool nextVisual =
            parts.length >= 4 ? parts[3].trim() == '1' : false;
        final bool nextSampled =
            parts.length >= 5 ? parts[4].trim() == '1' : !nextVisual;
        if (r != null && g != null && b != null) {
          final Color next = Color.fromARGB(
            255,
            r.clamp(0, 255),
            g.clamp(0, 255),
            b.clamp(0, 255),
          );
          if (next != _pageBgColor ||
              nextVisual != _hasTopVisualBg ||
              nextSampled != _hasSampledTopColor) {
            setState(() {
              _pageBgColor = next;
              _hasTopVisualBg = nextVisual;
              _hasSampledTopColor = nextSampled;
            });
            if (!nextVisual) {
              unawaited(_controller.setBackgroundColor(next));
            }
          }
        }
      }
      return;
    }

    final double? nextY = double.tryParse(raw);
    if (nextY == null) return;
    final double clampedY = math.max(0.0, nextY);
    final double deltaY = clampedY - _webScrollY;
    final bool crossedTop = (_webScrollY <= 4.0) != (clampedY <= 4.0);
    _webScrollY = clampedY;
    if (crossedTop) {
      setState(() {});
    }

    if (clampedY <= 24.0) {
      _jsScrollAccum = 0.0;
      if (_bottomBarCollapsed) {
        _setBottomBarCollapsed(false);
      }
      return;
    }

    if ((_jsScrollAccum > 0 && deltaY < 0) ||
        (_jsScrollAccum < 0 && deltaY > 0)) {
      _jsScrollAccum = 0.0;
    }
    _jsScrollAccum += deltaY;
    if (_jsScrollAccum > 24.0 && !_bottomBarCollapsed && !_isLoading) {
      _jsScrollAccum = 0.0;
      _setBottomBarCollapsed(true);
    } else if (_jsScrollAccum < -12.0 && _bottomBarCollapsed) {
      _jsScrollAccum = 0.0;
      _setBottomBarCollapsed(false);
    }
  }

  Future<void> _injectScrollBridgeSafe() async {
    try {
      final double topSafePad =
          widget.inSheet ? 0.0 : MediaQuery.paddingOf(context).top;
      final double topSpace = topSafePad + (widget.inSheet ? 62.0 : 56.0);
      await _controller.runJavaScript(_buildScrollAndThemeBridgeJs(topSpace));
    } catch (_) {}
  }

  void _initController() {
    late final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    _controller = WebViewController.fromPlatformCreationParams(params);
    _controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_pageBgColor)
      ..addJavaScriptChannel(
        'MochiScrollBridge',
        onMessageReceived: _onJsScrollMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (!mounted) return;
            final double next = (progress / 100.0).clamp(0.08, 1.0);
            if (next > _shownProgress || progress < 15) {
              setState(() => _shownProgress = math.max(0.08, next));
            }
            if (progress >= 35 && !_jsHookInjectedForLoad) {
              _jsHookInjectedForLoad = true;
              unawaited(_injectScrollBridgeSafe());
            }
          },
          onPageStarted: (String url) {
            widget.onCustomPageStarted?.call(url);
            if (!mounted) return;
            _jsHookInjectedForLoad = false;
            setState(() {
              if (url.isNotEmpty && url != 'about:blank') {
                _currentUrl = url;
                _security = _resolveSecurity(url);
              }
              _lastError = null;
              _isLoading = true;
              _shownProgress = 0.10;
              _webScrollY = 0.0;
            });
            _setBottomBarCollapsed(false);
            _syncHistoryState();
          },
          onPageFinished: (String url) {
            widget.onCustomPageFinished?.call(url);
            if (!mounted) return;
            setState(() {
              if (url.isNotEmpty && url != 'about:blank') {
                _currentUrl = url;
                _security = _resolveSecurity(url);
              }
              _shownProgress = 1.0;
              _isLoading = false;
            });
            unawaited(_injectScrollBridgeSafe());
            _syncHistoryState();
            _fetchTitleSafe();
          },
          onWebResourceError: (WebResourceError error) {
            if (!mounted) return;
            if (error.isForMainFrame == true) {
              if (error.errorCode == -999 || error.errorCode == -10) return;
              setState(() {
                _isLoading = false;
                _lastError = MochiBrowserError(
                  code: error.errorCode,
                  description: _friendlyErrorText(error),
                  failingUrl: error.url ?? _currentUrl,
                );
              });
            }
          },
          onNavigationRequest: (NavigationRequest request) {
            final String url = request.url.trim();
            if (widget.onCustomNavigationRequest != null) {
              final NavigationDecision custom =
                  widget.onCustomNavigationRequest!(url);
              if (custom == NavigationDecision.prevent) {
                return NavigationDecision.prevent;
              }
            }

            if (url.startsWith('http://') ||
                url.startsWith('https://') ||
                url.startsWith('about:') ||
                url.startsWith('data:')) {
              return NavigationDecision.navigate;
            }

            final bool hasRecentUserGesture = DateTime.now()
                    .difference(_lastUserTouchAt)
                    .inMilliseconds <=
                1600;
            if (hasRecentUserGesture && request.isMainFrame) {
              _handleExternalSchemeRequest(url);
            }
            return NavigationDecision.prevent;
          },
        ),
      );

    if (_controller.platform is AndroidWebViewController) {
      AndroidWebViewController.enableDebugging(kDebugMode);
      final androidCtrl = _controller.platform as AndroidWebViewController;
      androidCtrl.setMediaPlaybackRequiresUserGesture(false);
      try {
        androidCtrl.enableZoom(true);
      } catch (_) {}
    }

    _startInitialLoad();
  }

  Future<void> _startInitialLoad() async {
    if (widget.clearSessionOnInit) {
      try {
        await WebViewCookieManager().clearCookies();
        await _controller.clearCache();
        await _controller.clearLocalStorage();
      } catch (_) {}
    }
    if (!mounted) return;
    await _controller.loadRequest(Uri.parse(_currentUrl));
  }

  String _friendlyErrorText(WebResourceError error) {
    final String raw = error.description.trim();
    if (raw.contains('ERR_INTERNET_DISCONNECTED') ||
        raw.contains('ERR_NAME_NOT_RESOLVED')) {
      return '网络连接不可用或无法解析该域名，请检查网络后重试。';
    }
    if (raw.contains('ERR_CONNECTION_TIMED_OUT') ||
        raw.contains('ERR_TIMED_OUT')) {
      return '服务器响应超时，若为校园内网系统请确认网络环境。';
    }
    if (raw.contains('ERR_SSL') || raw.contains('ERR_CERT')) {
      _security = MochiBrowserSecurity.untrusted;
      return '该网站安全证书校验未通过，为保护账号安全已中止连接。';
    }
    return raw.isNotEmpty ? raw : '页面加载遇到问题（错误码 ${error.errorCode}）';
  }

  Future<void> _syncHistoryState() async {
    try {
      final bool back = await _controller.canGoBack();
      bool forward = false;
      try {
        forward = await _controller.canGoForward();
      } catch (_) {}
      final String? liveUrl = await _controller.currentUrl();
      if (!mounted) return;
      setState(() {
        _canGoBack = back;
        _canGoForward = forward;
        if (liveUrl != null &&
            liveUrl.isNotEmpty &&
            liveUrl != 'about:blank') {
          _currentUrl = liveUrl;
          _security = _resolveSecurity(liveUrl);
        }
      });
    } catch (_) {}
  }

  Future<void> _fetchTitleSafe() async {
    try {
      final String? t = await _controller.getTitle();
      if (mounted && t != null && t.trim().isNotEmpty) {
        setState(() => _pageTitle = t.trim());
      }
    } catch (_) {}
  }

  Future<void> _handleExternalSchemeRequest(String rawUrl) async {
    if (rawUrl.startsWith('intent://')) {
      final RegExp fbRe = RegExp(r'S\.browser_fallback_url=([^;]+)');
      final Match? m = fbRe.firstMatch(rawUrl);
      if (m != null) {
        final String decoded = Uri.decodeComponent(m.group(1)!);
        if (decoded.startsWith('https://') || decoded.startsWith('http://')) {
          await _controller.loadRequest(Uri.parse(decoded));
          return;
        }
      }
      return;
    }

    final Uri? uri = Uri.tryParse(rawUrl);
    if (uri == null || !mounted) return;

    final bool? confirmed = await showIos26Dialog<bool>(
      context: context,
      title: '打开外部应用',
      message: '是否允许网页唤起外部应用？\n$rawUrl',
      actions: const [
        Ios26DialogAction<bool>(label: '取消', result: false),
        Ios26DialogAction<bool>(label: '打开', result: true, isPrimary: true),
      ],
    );
    if (confirmed == true && mounted) {
      try {
        final bool ok =
            await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!ok && mounted) {
          _showInSheetToast('未找到可打开此链接的应用');
        }
      } catch (_) {
        if (mounted) {
          _showInSheetToast('未找到可打开此链接的应用');
        }
      }
    }
  }

  Future<void> _goBack() async {
    MochiFineHaptics.tick();
    try {
      if (await _controller.canGoBack()) {
        setState(() => _lastError = null);
        await _controller.goBack();
        unawaited(_syncHistoryState());
      }
    } catch (_) {}
  }

  Future<void> _goForward() async {
    MochiFineHaptics.tick();
    try {
      if (await _controller.canGoForward()) {
        setState(() => _lastError = null);
        await _controller.goForward();
        unawaited(_syncHistoryState());
      }
    } catch (_) {}
  }

  Future<void> _reload() async {
    MochiFineHaptics.tick();
    if (!mounted) return;
    _jsHookInjectedForLoad = false;
    setState(() {
      _lastError = null;
      _isLoading = true;
      _shownProgress = 0.10;
    });
    try {
      await _controller.reload();
    } catch (_) {
      await _controller.loadRequest(Uri.parse(_currentUrl));
    }
  }

  Future<void> _stopLoading() async {
    MochiFineHaptics.tick();
    try {
      await _controller.runJavaScript('window.stop();');
    } catch (_) {}
    if (mounted) {
      setState(() {
        _isLoading = false;
        _shownProgress = 1.0;
      });
    }
  }

  Future<void> _toggleDesktopMode() async {
    MochiFineHaptics.confirm();
    final bool next = !_desktopMode;
    setState(() {
      _desktopMode = next;
      _lastError = null;
      _isLoading = true;
      _shownProgress = 0.10;
    });
    try {
      await _controller.setUserAgent(next ? _desktopUserAgent : null);
    } catch (_) {}
    await _reload();
    if (mounted) {
      _showInSheetToast(next ? '已切换为桌面版网站' : '已切换回移动版网站');
    }
  }

  Future<void> _copyCurrentUrl() async {
    if (_currentUrl.isEmpty) return;
    MochiFineHaptics.tick();
    await Clipboard.setData(ClipboardData(text: _currentUrl));
    if (mounted) {
      _showInSheetToast('已复制链接');
    }
  }

  Future<void> _shareCurrentUrl() async {
    if (_currentUrl.isEmpty) return;
    MochiFineHaptics.contextClick();
    final String text = _pageTitle.isNotEmpty
        ? '$_pageTitle\n$_currentUrl'
        : _currentUrl;
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (_) {}
  }

  Future<void> _openInSystemBrowser() async {
    if (_currentUrl.isEmpty) return;
    MochiFineHaptics.contextClick();
    final Uri? uri = Uri.tryParse(_currentUrl);
    if (uri == null) return;
    try {
      final bool ok =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        _showInSheetToast('未找到默认浏览器');
      }
    } catch (_) {
      if (mounted) {
        _showInSheetToast('未找到默认浏览器');
      }
    }
  }

  void _onBodyPointerDown(PointerDownEvent e) {
    _activePointers++;
    _lastPointerPos = e.position;
    _lastUserTouchAt = DateTime.now();
  }

  void _onBodyPointerMove(PointerMoveEvent e) {
    _lastUserTouchAt = DateTime.now();
    if (_activePointers != 1 || _lastPointerPos == null || _isLoading) {
      _lastPointerPos = e.position;
      return;
    }
    final Offset delta = e.position - _lastPointerPos!;
    _lastPointerPos = e.position;
    if (delta.dx.abs() > delta.dy.abs() * 1.15) return;

    if ((_pointerDragAccum > 0 && delta.dy < 0) ||
        (_pointerDragAccum < 0 && delta.dy > 0)) {
      _pointerDragAccum = 0.0;
    }
    _pointerDragAccum += delta.dy;
    if (_pointerDragAccum < -36.0 && !_bottomBarCollapsed) {
      _pointerDragAccum = 0.0;
      _setBottomBarCollapsed(true);
    } else if (_pointerDragAccum > 18.0 && _bottomBarCollapsed) {
      _pointerDragAccum = 0.0;
      _setBottomBarCollapsed(false);
    }
  }

  void _onBodyPointerUpOrCancel() {
    _activePointers = math.max(0, _activePointers - 1);
    if (_activePointers == 0) {
      _lastPointerPos = null;
      _pointerDragAccum = 0.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safePad = MediaQuery.paddingOf(context);
    final double imeBottom = MediaQuery.viewInsetsOf(context).bottom;
    final bool keyboardOpen = imeBottom > 56.0;
    final double topSafePad = widget.inSheet ? 0.0 : safePad.top;
    final double bottomSafePad = safePad.bottom;
    final BorderRadius sheetTopRadius = widget.inSheet
        ? const BorderRadius.vertical(top: Radius.circular(34))
        : BorderRadius.zero;
    final double progressiveBlurHeight =
        topSafePad + (widget.inSheet ? 100.0 : 92.0);
    final bool hasVisual = _hasTopVisualBg;
    final bool hasSampled = _hasSampledTopColor;
    // 亮暗自适应：纯色页看背景亮度；壁纸/头图页若成功采样到顶部真实像素色调也直接按真实亮度切换，仅在跨域无法采样时稳妥取白字微阴影
    final bool useLightHeader = hasVisual
        ? (hasSampled && _isLightPage)
        : _isLightPage;
    final Color veilTint = _pageBgColor;
    final List<Color> progressiveVeilColors = hasVisual
        ? (hasSampled
            ? [
                veilTint.withValues(alpha: 0.34),
                veilTint.withValues(alpha: 0.14),
                veilTint.withValues(alpha: 0.00),
              ]
            : [
                Colors.black.withValues(alpha: 0.14),
                Colors.black.withValues(alpha: 0.04),
                Colors.transparent,
              ])
        : [
            veilTint.withValues(alpha: 0.62),
            veilTint.withValues(alpha: 0.28),
            veilTint.withValues(alpha: 0.00),
          ];
    final String displayHost = MochiBrowserSheet.extractDisplayHost(
      _currentUrl,
      fallbackTitle:
          _pageTitle.isNotEmpty ? _pageTitle : widget.fallbackTitle,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? _) async {
        if (didPop) return;
        try {
          if (await _controller.canGoBack()) {
            await _goBack();
            return;
          }
        } catch (_) {}
        if (!context.mounted) return;
        if (widget.onClose != null) {
          widget.onClose!();
        } else {
          Navigator.of(context).maybePop();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. 全出血网页画布 + 对齐反馈社区/全站风格的 120Hz 顶部真渐变模糊（动态跟随网页顶部背景颜色与壁纸状态）
          ClipRRect(
            borderRadius: sheetTopRadius,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              color: _pageBgColor,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: _onBodyPointerDown,
                        onPointerMove: _onBodyPointerMove,
                        onPointerUp: (_) => _onBodyPointerUpOrCancel(),
                        onPointerCancel: (_) => _onBodyPointerUpOrCancel(),
                        child: WebViewWidget(controller: _controller),
                      ),
                    ),
                  ),

                  if (_lastError != null)
                    Positioned.fill(
                      child: _buildErrorState(_lastError!),
                    ),

                  if (widget.overlayChild != null) widget.overlayChild!,

                  // 2. 120Hz 顶部真渐进高斯模糊（对齐反馈社区顶部渐进柔化，实时跟随网页背后真实颜色与壁纸色调平滑变化，无硬切线、无黑边渗透）
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: progressiveBlurHeight,
                    child: IgnorePointer(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PositionedProgressiveTopBlur(
                            height: progressiveBlurHeight,
                            sigma: 26.0,
                            useLocalOrigin: false,
                            ancestorMotion: widget.sheetMotion,
                          ),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: progressiveVeilColors,
                                stops: const [0.00, 0.50, 1.00],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 3. 简洁原生感顶栏（无灰色胶囊外框，图标与域名颜色随背后网页亮暗/壁纸真实色调平滑自适应）
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: _buildTopBar(
                      topSafePad,
                      displayHost,
                      isLight: useLightHeader,
                      overWallpaper: hasVisual,
                    ),
                  ),

                  if (widget.inSheet)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 36,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: sheetTopRadius,
                            border: Border(
                              top: BorderSide(
                                color: useLightHeader
                                    ? Colors.black.withValues(alpha: 0.06)
                                    : Colors.white.withValues(alpha: 0.18),
                                width: 0.8,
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

          // 4. 根屏幕坐标系下的底部双原版高折射水滴流体玻璃胶囊（键盘弹起时自动隐退，收起后零错位恢复）
          Positioned(
            left: 16,
            right: 16,
            bottom: math.max(12.0, bottomSafePad + 8.0),
            child: _buildBottomFloatingToolbar(keyboardOpen: keyboardOpen),
          ),

          // 5. 顶中悬浮原版流体玻璃胶囊提示（「已复制链接」）
          Positioned(
            top: topSafePad + (widget.inSheet ? 10.0 : 8.0),
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: AnimatedBuilder(
                  animation: _toastCtrl,
                  builder: (context, _) {
                    final double v = _toastCtrl.value;
                    final double vc = v.clamp(0.0, 1.0);
                    if (vc <= 0.005 || _toastMessage.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    final double blur = ((1.0 - vc) * 7.5).clamp(0.0, 7.5);
                    final bool blurOn = blur > 0.20;
                    final double scale = 0.86 + 0.14 * v.clamp(0.0, 1.09);
                    final double dy = (1.0 - vc) * -12.0;

                    return Transform.translate(
                      offset: Offset(0, dy),
                      child: Transform.scale(
                        scale: scale,
                        child: MochiMetaballGlassSurface.signatureLiquid(
                          platterRect: null,
                          platterRadius: 22.0,
                          glassColor: _browserPillLiquidGlass.glassColor,
                          shadowAlpha: 0.22,
                          overallAlpha: vc,
                          child: ImageFiltered(
                            enabled: blurOn,
                            imageFilter: ImageFilter.blur(
                              sigmaX: blurOn ? blur : 0.0,
                              sigmaY: blurOn ? blur : 0.0,
                            ),
                            child: Opacity(
                              opacity: vc,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 10,
                                ),
                                child: Text(
                                  _toastMessage,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.12,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(
    double topSafePad,
    String displayHost, {
    required bool isLight,
    required bool overWallpaper,
  }) {
    final Color primaryFg = isLight ? const Color(0xFF1C1C1E) : Colors.white;
    final Color subtleFg = isLight
        ? const Color(0xFF1C1C1E).withValues(alpha: 0.52)
        : Colors.white.withValues(alpha: 0.72);
    final List<Shadow>? titleShadows = (overWallpaper && !isLight)
        ? [
            Shadow(
              color: Colors.black.withValues(alpha: 0.36),
              blurRadius: 6,
              offset: const Offset(0, 1),
            ),
          ]
        : null;

    final Widget securityIcon;
    switch (_security) {
      case MochiBrowserSecurity.https:
        securityIcon = MochiBrowserGlyph(
          key: ValueKey('https_${isLight}_$overWallpaper'),
          kind: MochiBrowserGlyphKind.lock,
          size: 13.0,
          color: subtleFg,
          withMicroShadow: overWallpaper && !isLight,
        );
      case MochiBrowserSecurity.cleartext:
        securityIcon = const MochiBrowserGlyph(
          key: ValueKey('http'),
          kind: MochiBrowserGlyphKind.warning,
          size: 14.0,
          color: Color(0xFFFF9F0A),
        );
      case MochiBrowserSecurity.untrusted:
        securityIcon = const MochiBrowserGlyph(
          key: ValueKey('untrusted'),
          kind: MochiBrowserGlyphKind.warning,
          size: 14.0,
          color: Color(0xFFFF453A),
        );
      case MochiBrowserSecurity.internal:
        securityIcon = MochiBrowserGlyph(
          key: ValueKey('internal_${isLight}_$overWallpaper'),
          kind: MochiBrowserGlyphKind.globe,
          size: 13.0,
          color: subtleFg,
          withMicroShadow: overWallpaper && !isLight,
        );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: widget.onHeaderDragStart,
      onVerticalDragUpdate: widget.onHeaderDragUpdate,
      onVerticalDragEnd: widget.onHeaderDragEnd,
      child: Padding(
        padding: EdgeInsets.only(top: topSafePad),
        child: Stack(
          children: [
            if (widget.inSheet)
              Positioned(
                top: 6.5,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: isLight
                            ? Colors.black.withValues(alpha: 0.18)
                            : Colors.white.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(2.5),
                      ),
                    ),
                  ),
                ),
              ),

            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    widget.inSheet ? 12 : 7,
                    12,
                    4,
                  ),
                  child: Row(
                    children: [
                      if (widget.onClose != null)
                        _MochiCircleHeaderButton(
                          isLight: isLight,
                          overWallpaper: overWallpaper,
                          onTap: () {
                            MochiFineHaptics.contextClick();
                            widget.onClose!();
                          },
                          child: MochiBrowserGlyph(
                            kind: MochiBrowserGlyphKind.close,
                            size: 14.5,
                            color: primaryFg,
                            withMicroShadow: overWallpaper && !isLight,
                          ),
                        )
                      else
                        const SizedBox(width: 42),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Center(
                          child: Ios26LiquidPressScale(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: widget.allowExternalShare
                                  ? _copyCurrentUrl
                                  : null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _MochiBlurIconSwap(
                                      swapKey:
                                          '${_security}_${isLight}_$overWallpaper',
                                      child: securityIcon,
                                    ),
                                    const SizedBox(width: 5.5),
                                    Flexible(
                                      child: MochiBlurText(
                                        displayHost,
                                        duration:
                                            const Duration(milliseconds: 300),
                                        style: TextStyle(
                                          color: primaryFg,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: -0.15,
                                          shadows: titleShadows,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _MochiCircleHeaderButton(
                        isLight: isLight,
                        overWallpaper: overWallpaper,
                        onTap: _isLoading ? _stopLoading : _reload,
                        child: _MochiBlurIconSwap(
                          swapKey: '${_isLoading}_${isLight}_$overWallpaper',
                          child: MochiBrowserGlyph(
                            kind: _isLoading
                                ? MochiBrowserGlyphKind.close
                                : MochiBrowserGlyphKind.reload,
                            size: _isLoading ? 14.5 : 18.0,
                            color: primaryFg,
                            withMicroShadow: overWallpaper && !isLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(
                  height: 2.2,
                  width: double.infinity,
                  child: AnimatedOpacity(
                    opacity: _isLoading ? 1.0 : 0.0,
                    duration: Duration(milliseconds: _isLoading ? 160 : 320),
                    curve: Curves.easeOut,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        end: _shownProgress.clamp(0.0, 1.0),
                      ),
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      builder: (context, val, _) {
                        return FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: val.clamp(0.0, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF2B8EFF),
                              borderRadius: BorderRadius.circular(1.5),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(MochiBrowserError err) {
    return ColoredBox(
      color: const Color(0xFF0E0F12),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 34),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MochiBrowserGlyph(
                kind: MochiBrowserGlyphKind.offline,
                size: 46,
                color: Colors.white.withValues(alpha: 0.44),
              ),
              const SizedBox(height: 16),
              const Text(
                '无法打开页面',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                err.description,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.56),
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              Ios26LiquidPressScale(
                child: GestureDetector(
                  onTap: _reload,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 26,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                        width: 0.8,
                      ),
                    ),
                    child: const Text(
                      '重试',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomFloatingToolbar({bool keyboardOpen = false}) {
    final bool interactive = !_bottomBarCollapsed && !keyboardOpen;

    final List<FluidPopupMenuItem> moreItems = <FluidPopupMenuItem>[
      FluidPopupMenuItem(
        iconBuilder: (tint) => MochiBrowserGlyph(
          kind: _isLoading
              ? MochiBrowserGlyphKind.close
              : MochiBrowserGlyphKind.reload,
          size: _isLoading ? 15.5 : 18.0,
          color: tint,
        ),
        label: _isLoading ? '停止加载' : '刷新',
        onTap: () {
          if (_isLoading) {
            _stopLoading();
          } else {
            _reload();
          }
        },
      ),
      if (widget.allowExternalShare)
        FluidPopupMenuItem(
          iconBuilder: (tint) => MochiBrowserGlyph(
            kind: MochiBrowserGlyphKind.copy,
            size: 18.0,
            color: tint,
          ),
          label: '复制链接',
          showDividerBelow: true,
          onTap: _copyCurrentUrl,
        ),
      FluidPopupMenuItem(
        iconBuilder: (tint) => MochiBrowserGlyph(
          kind: MochiBrowserGlyphKind.desktop,
          size: 18.0,
          color: tint,
        ),
        label: '请求桌面网站',
        checked: _desktopMode,
        showDividerBelow: widget.allowExternalShare,
        onTap: _toggleDesktopMode,
      ),
      if (widget.allowExternalShare)
        FluidPopupMenuItem(
          iconBuilder: (tint) => MochiBrowserGlyph(
            kind: MochiBrowserGlyphKind.compass,
            size: 18.5,
            color: tint,
          ),
          label: '在默认浏览器中打开',
          onTap: _openInSystemBrowser,
        ),
    ];

    final Widget rightGroupDropletGlyph = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          if (widget.allowExternalShare) ...[
            const SizedBox(
              width: 44,
              height: 46,
              child: Center(
                child: MochiBrowserGlyph(
                  kind: MochiBrowserGlyphKind.share,
                  size: 18.0,
                  color: Colors.white,
                  withMicroShadow: true,
                ),
              ),
            ),
            const SizedBox(
              width: 44,
              height: 46,
              child: Center(
                child: MochiBrowserGlyph(
                  kind: MochiBrowserGlyphKind.compass,
                  size: 19.0,
                  color: Colors.white,
                  withMicroShadow: true,
                ),
              ),
            ),
          ],
          const SizedBox(
            width: 44,
            height: 46,
            child: Center(
              child: MochiBrowserGlyph(
                kind: MochiBrowserGlyphKind.ellipsis,
                size: 18.0,
                color: Colors.white,
                withMicroShadow: true,
              ),
            ),
          ),
        ],
      ),
    );

    final Listenable pillAncestorMotion = widget.sheetMotion != null
        ? Listenable.merge([widget.sheetMotion!, _barCollapseCtrl])
        : _barCollapseCtrl;

    return IgnorePointer(
      ignoring: !interactive,
      child: AnimatedBuilder(
        animation: _barCollapseCtrl,
        builder: (context, _) {
          final double c = keyboardOpen
              ? 1.0
              : _barCollapseCtrl.value.clamp(0.0, 1.0);
          final double barAlpha = (1.0 - c).clamp(0.0, 1.0);

          return Transform.translate(
            offset: Offset(0, c * 70.0),
            child: BackdropGroup(
              child: Builder(
                builder: (barCtx) {
                  final BackdropKey? sharedBarKey =
                      BackdropGroup.of(barCtx)?.backdropKey;
                  return Row(
                    children: [
                      // 左胶囊：单通道 120Hz 原版高折射水滴流体玻璃 `<  >`（与右胶囊共享 Pass-1 背景捕获）
                      _SignatureLiquidPillBar(
                        settings: _browserPillLiquidGlass,
                        overallAlpha: barAlpha,
                        ancestorMotion: pillAncestorMotion,
                        blurBackdropKey: sharedBarKey,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _MochiBarGroupIconButton(
                              glyphKind: MochiBrowserGlyphKind.chevronLeft,
                              glyphSize: 18.0,
                              enabled: _canGoBack,
                              onTap: _goBack,
                            ),
                            _MochiBarGroupIconButton(
                              glyphKind: MochiBrowserGlyphKind.chevronRight,
                              glyphSize: 18.0,
                              enabled: _canGoForward,
                              onTap: _goForward,
                            ),
                          ],
                        ),
                      ),

                      const Spacer(),

                      // 右胶囊：单通道 120Hz 原版高折射水滴流体玻璃 `↑  🧭  •••`（与展开浮层同源同着色器，收起 0 闪烁）
                      ValueListenableBuilder<bool>(
                        valueListenable: _rightGroupHiddenNotifier,
                        builder: (context, groupHidden, _) {
                          return _SignatureLiquidPillBar(
                            surfaceKey: _rightBarGroupKey,
                            settings: _browserPillLiquidGlass,
                            overallAlpha: groupHidden ? 0.0 : barAlpha,
                            hiddenNotifier: _rightGroupHiddenNotifier,
                            ancestorMotion: pillAncestorMotion,
                            blurBackdropKey: sharedBarKey,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (widget.allowExternalShare) ...[
                                  _MochiBarGroupIconButton(
                                    glyphKind: MochiBrowserGlyphKind.share,
                                    glyphSize: 18.0,
                                    enabled: _currentUrl.isNotEmpty,
                                    onTap: _shareCurrentUrl,
                                  ),
                                  _MochiBarGroupIconButton(
                                    glyphKind: MochiBrowserGlyphKind.compass,
                                    glyphSize: 19.0,
                                    enabled: _currentUrl.startsWith('http'),
                                    onTap: _openInSystemBrowser,
                                  ),
                                ],
                                Ios26FluidPopupButton(
                                  plainTrigger: true,
                                  buttonSize: 44,
                                  menuWidth: 222,
                                  mergeGroupKey: _rightBarGroupKey,
                                  mergeGroupHiddenNotifier:
                                      _rightGroupHiddenNotifier,
                                  mergeGroupGlyph: rightGroupDropletGlyph,
                                  glassColor: _browserPillLiquidGlass.glassColor,
                                  restingShadowAlpha: 0.22,
                                  icon: const MochiBrowserGlyph(
                                    kind: MochiBrowserGlyphKind.ellipsis,
                                    size: 18.0,
                                    color: Colors.white,
                                    withMicroShadow: true,
                                  ),
                                  items: moreItems,
                                ),
                              ],
                            ),
                          );
                        },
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

/// 浏览器底部浮动胶囊栏：采用与弹出菜单浮层 100% 同源的单通道 120Hz 原版 3D 球面折射流体玻璃着色器
/// + 镂空外部柔影 + 指尖实时聚光 + 弹性按压微呼吸（当菜单接管整颗胶囊时自动冻结自身缩放，确保收起交接 0 闪烁）
class _SignatureLiquidPillBar extends StatefulWidget {
  final GlobalKey? surfaceKey;
  final LiquidGlassSettings settings;
  final double overallAlpha;
  final ValueNotifier<bool>? hiddenNotifier;
  final Listenable? ancestorMotion;
  final BackdropKey? blurBackdropKey;
  final Widget child;

  const _SignatureLiquidPillBar({
    this.surfaceKey,
    required this.settings,
    this.overallAlpha = 1.0,
    this.hiddenNotifier,
    this.ancestorMotion,
    this.blurBackdropKey,
    required this.child,
  });

  @override
  State<_SignatureLiquidPillBar> createState() =>
      _SignatureLiquidPillBarState();
}

class _SignatureLiquidPillBarState extends State<_SignatureLiquidPillBar>
    with TickerProviderStateMixin {
  late final AnimationController _flexCtrl;
  late final AnimationController _glowCtrl;
  Offset _downLocal = Offset.zero;
  Offset? _touchLocal;
  Offset _shift = Offset.zero;

  static const SpringDescription _softSpring = SpringDescription(
    mass: 1.0,
    stiffness: 360.0,
    damping: 28.0,
  );

  @override
  void initState() {
    super.initState();
    _flexCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 95),
      reverseDuration: const Duration(milliseconds: 250),
    );
    widget.hiddenNotifier?.addListener(_onHiddenChanged);
  }

  @override
  void didUpdateWidget(covariant _SignatureLiquidPillBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hiddenNotifier != widget.hiddenNotifier) {
      oldWidget.hiddenNotifier?.removeListener(_onHiddenChanged);
      widget.hiddenNotifier?.addListener(_onHiddenChanged);
    }
  }

  void _onHiddenChanged() {
    if (widget.hiddenNotifier?.value == true) {
      _flexCtrl.stop();
      _flexCtrl.value = 0.0;
      _glowCtrl.value = 0.0;
      _shift = Offset.zero;
    }
  }

  @override
  void dispose() {
    widget.hiddenNotifier?.removeListener(_onHiddenChanged);
    _flexCtrl.dispose();
    _glowCtrl.dispose();
    super.dispose();
  }

  static double _damp(double d, double maxShift) {
    if (d == 0.0) return 0.0;
    return maxShift * (d / (d.abs() + 48.0));
  }

  @override
  Widget build(BuildContext context) {
    final Listenable paintMotion = widget.ancestorMotion != null
        ? Listenable.merge([widget.ancestorMotion!, _flexCtrl, _glowCtrl])
        : Listenable.merge([_flexCtrl, _glowCtrl]);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        if (widget.hiddenNotifier?.value == true ||
            widget.overallAlpha <= 0.05) {
          return;
        }
        _downLocal = e.localPosition;
        _touchLocal = e.localPosition;
        _shift = Offset.zero;
        _glowCtrl.forward();
        _flexCtrl.animateWith(
          SpringSimulation(_softSpring, _flexCtrl.value, 1.0, 0.0),
        );
      },
      onPointerMove: (e) {
        if (widget.hiddenNotifier?.value == true ||
            widget.overallAlpha <= 0.05) {
          return;
        }
        final Offset d = e.localPosition - _downLocal;
        setState(() {
          _touchLocal = e.localPosition;
          _shift = Offset(_damp(d.dx, 4.0), _damp(d.dy, 3.0));
        });
      },
      onPointerUp: (_) {
        _glowCtrl.reverse();
        if (widget.hiddenNotifier?.value == true) {
          _flexCtrl.value = 0.0;
          return;
        }
        _flexCtrl.animateWith(
          SpringSimulation(_softSpring, _flexCtrl.value, 0.0, 0.0),
        );
      },
      onPointerCancel: (_) {
        _glowCtrl.reverse();
        if (widget.hiddenNotifier?.value == true) {
          _flexCtrl.value = 0.0;
          return;
        }
        _flexCtrl.animateWith(
          SpringSimulation(_softSpring, _flexCtrl.value, 0.0, 0.0),
        );
      },
      child: AnimatedBuilder(
        animation: Listenable.merge([_flexCtrl, _glowCtrl]),
        builder: (context, inner) {
          final double f = _flexCtrl.value.clamp(-0.05, 1.25);
          final double scale = 1.0 + 0.052 * f;
          final Offset curShift = _shift * f.clamp(0.0, 1.0);
          final double alpha = widget.overallAlpha.clamp(0.0, 1.0);

          return Transform.translate(
            offset: curShift,
            child: Transform.scale(
              scale: scale,
              child: SizedBox(
                key: widget.surfaceKey,
                height: 46,
                child: MochiMetaballGlassSurface.signatureLiquid(
                  platterRect: null,
                  platterRadius: 23.0,
                  thickness: widget.settings.thickness,
                  refractiveIndex: widget.settings.refractiveIndex,
                  blurSigmaDp: widget.settings.blur,
                  glassColor: widget.settings.glassColor,
                  chromaticAberration: widget.settings.chromaticAberration,
                  touchLocal: _touchLocal,
                  glowStrength: _glowCtrl.value,
                  glowSigmaDp: 42.0,
                  shadowAlpha: 0.22,
                  overallAlpha: alpha,
                  ancestorMotion: paintMotion,
                  blurBackdropKey: widget.blurBackdropKey,
                  child: Opacity(
                    opacity: alpha,
                    child: inner,
                  ),
                ),
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: widget.child,
        ),
      ),
    );
  }
}

/// 顶栏同心 `42dp` 轻盈圆形按钮（自适应亮页/暗页/壁纸通透质感 + 柔顺按压微放大）
class _MochiCircleHeaderButton extends StatefulWidget {
  final VoidCallback onTap;
  final bool isLight;
  final bool overWallpaper;
  final Widget child;

  const _MochiCircleHeaderButton({
    required this.onTap,
    this.isLight = false,
    this.overWallpaper = false,
    required this.child,
  });

  @override
  State<_MochiCircleHeaderButton> createState() =>
      _MochiCircleHeaderButtonState();
}

class _MochiCircleHeaderButtonState extends State<_MochiCircleHeaderButton>
    with TickerProviderStateMixin {
  late final AnimationController _glowCtrl;
  late final AnimationController _scaleCtrl;

  static const SpringDescription _spring = SpringDescription(
    mass: 1.0,
    stiffness: 340.0,
    damping: 26.0,
  );

  @override
  void initState() {
    super.initState();
    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 115),
      reverseDuration: const Duration(milliseconds: 280),
    );
    _scaleCtrl = AnimationController.unbounded(vsync: this, value: 1.0);
  }

  @override
  void dispose() {
    _glowCtrl.dispose();
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _pressIn() {
    _glowCtrl.forward();
    _scaleCtrl.animateWith(
      SpringSimulation(_spring, _scaleCtrl.value, 1.08, 0.0),
    );
  }

  void _pressOut() {
    _glowCtrl.reverse();
    _scaleCtrl.animateWith(
      SpringSimulation(_spring, _scaleCtrl.value, 1.0, 0.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isLight = widget.isLight;
    final bool overWallpaper = widget.overWallpaper;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _pressIn(),
      onTapUp: (_) {
        _pressOut();
        widget.onTap();
      },
      onTapCancel: _pressOut,
      child: AnimatedBuilder(
        animation: Listenable.merge([_glowCtrl, _scaleCtrl]),
        builder: (context, child) {
          final double g = _glowCtrl.value;
          final double s = _scaleCtrl.value.clamp(0.92, 1.18);
          final Color fill = overWallpaper
              ? (isLight
                  ? Color.lerp(
                      Colors.white.withValues(alpha: 0.40),
                      Colors.white.withValues(alpha: 0.62),
                      g,
                    )!
                  : Color.lerp(
                      Colors.black.withValues(alpha: 0.24),
                      Colors.black.withValues(alpha: 0.40),
                      g,
                    )!)
              : (isLight
                  ? Color.lerp(
                      Colors.black.withValues(alpha: 0.06),
                      Colors.black.withValues(alpha: 0.13),
                      g,
                    )!
                  : Color.lerp(
                      Colors.white.withValues(alpha: 0.12),
                      Colors.white.withValues(alpha: 0.22),
                      g,
                    )!);
          final Color borderColor = overWallpaper
              ? (isLight
                  ? Colors.white.withValues(alpha: 0.55 + 0.18 * g)
                  : Colors.white.withValues(alpha: 0.20 + 0.16 * g))
              : (isLight
                  ? Colors.black.withValues(alpha: 0.08 + 0.10 * g)
                  : Colors.white.withValues(alpha: 0.18 + 0.16 * g));

          return Transform.scale(
            scale: s,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: fill,
                shape: BoxShape.circle,
                border: Border.all(
                  color: borderColor,
                  width: 0.75,
                ),
                boxShadow: g > 0.01
                    ? [
                        BoxShadow(
                          color: (isLight ? Colors.black : Colors.white)
                              .withValues(alpha: (isLight ? 0.08 : 0.18) * g),
                          blurRadius: 12,
                          spreadRadius: 1.5 * g,
                        ),
                      ]
                    : null,
              ),
              alignment: Alignment.center,
              child: child,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _MochiBlurIconSwap extends StatelessWidget {
  final Object swapKey;
  final Widget child;

  const _MochiBlurIconSwap({
    required this.swapKey,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      transitionBuilder: (w, anim) {
        return AnimatedBuilder(
          animation: anim,
          child: w,
          builder: (context, c) {
            final double v = anim.value.clamp(0.0, 1.0);
            final double blur = (1.0 - v) * 4.8;
            final bool blurOn = blur > 0.2;
            return ImageFiltered(
              enabled: blurOn,
              imageFilter: ImageFilter.blur(
                sigmaX: blurOn ? blur : 0.0,
                sigmaY: blurOn ? blur : 0.0,
              ),
              child: Opacity(
                opacity: v,
                child: Transform.scale(
                  scale: 0.84 + 0.16 * v,
                  child: c,
                ),
              ),
            );
          },
        );
      },
      child: KeyedSubtree(
        key: ValueKey<Object>(swapKey),
        child: child,
      ),
    );
  }
}

class _MochiBarGroupIconButton extends StatelessWidget {
  final MochiBrowserGlyphKind glyphKind;
  final double glyphSize;
  final bool enabled;
  final VoidCallback onTap;

  const _MochiBarGroupIconButton({
    required this.glyphKind,
    required this.glyphSize,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Widget slot = SizedBox(
      width: 44,
      height: 46,
      child: Center(
        child: MochiBrowserGlyph(
          kind: glyphKind,
          size: glyphSize,
          color: Colors.white.withValues(alpha: enabled ? 0.98 : 0.38),
          withMicroShadow: enabled,
        ),
      ),
    );
    if (!enabled) return slot;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: slot,
    );
  }
}

// ─────────────────── 1:1 Mochi BrowserGlyphs.kt 原生 Lucide 24×24 矢量图标 ───────────────────

enum MochiBrowserGlyphKind {
  close,
  lock,
  warning,
  globe,
  reload,
  chevronLeft,
  chevronRight,
  share,
  compass,
  ellipsis,
  copy,
  desktop,
  offline,
}

class MochiBrowserGlyph extends StatelessWidget {
  final MochiBrowserGlyphKind kind;
  final double size;
  final Color color;
  final bool withMicroShadow;

  const MochiBrowserGlyph({
    super.key,
    required this.kind,
    required this.size,
    required this.color,
    this.withMicroShadow = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MochiBrowserGlyphPainter(
          kind: kind,
          color: color,
          withMicroShadow: withMicroShadow,
        ),
      ),
    );
  }
}

class _MochiBrowserGlyphPainter extends CustomPainter {
  final MochiBrowserGlyphKind kind;
  final Color color;
  final bool withMicroShadow;

  const _MochiBrowserGlyphPainter({
    required this.kind,
    required this.color,
    required this.withMicroShadow,
  });

  void _drawGlyph(Canvas canvas, Size size, Color paintColor,
      {MaskFilter? blur}) {
    final double w = size.width;
    final double h = size.height;
    Offset pt(double x, double y) => Offset(w * (x / 24.0), h * (y / 24.0));

    final Paint stroke = Paint()
      ..color = paintColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.45, w * (1.72 / 24.0))
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = blur
      ..isAntiAlias = true;

    final Paint fill = Paint()
      ..color = paintColor
      ..style = PaintingStyle.fill
      ..maskFilter = blur
      ..isAntiAlias = true;

    switch (kind) {
      case MochiBrowserGlyphKind.close:
        stroke.strokeWidth = math.max(1.6, w * (2.05 / 24.0));
        canvas.drawLine(pt(5.2, 5.2), pt(18.8, 18.8), stroke);
        canvas.drawLine(pt(18.8, 5.2), pt(5.2, 18.8), stroke);

      case MochiBrowserGlyphKind.lock:
        stroke.strokeWidth = math.max(1.3, w * (2.0 / 24.0));
        final Path shackle = Path()
          ..moveTo(w * (7.0 / 24.0), h * (11.0 / 24.0))
          ..lineTo(w * (7.0 / 24.0), h * (7.0 / 24.0))
          ..arcToPoint(
            pt(17.0, 7.0),
            radius: Radius.elliptical(w * (5.0 / 24.0), h * (5.0 / 24.0)),
          )
          ..lineTo(w * (17.0 / 24.0), h * (11.0 / 24.0));
        canvas.drawPath(shackle, stroke);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              w * (3.0 / 24.0),
              h * (11.0 / 24.0),
              w * (18.0 / 24.0),
              h * (11.0 / 24.0),
            ),
            Radius.circular(w * (2.5 / 24.0)),
          ),
          fill,
        );

      case MochiBrowserGlyphKind.warning:
        final Path tri = Path()
          ..moveTo(w * (12.0 / 24.0), h * (3.5 / 24.0))
          ..lineTo(w * (21.5 / 24.0), h * (19.8 / 24.0))
          ..lineTo(w * (2.5 / 24.0), h * (19.8 / 24.0))
          ..close();
        canvas.drawPath(tri, stroke);
        canvas.drawLine(pt(12, 9.2), pt(12, 13.4), stroke);
        canvas.drawCircle(pt(12, 17.0), stroke.strokeWidth * 0.58, fill);

      case MochiBrowserGlyphKind.globe:
        final double r = math.min(w, h) * (10.0 / 24.0);
        final Offset c = Offset(w * 0.5, h * 0.5);
        canvas.drawCircle(c, r, stroke);
        canvas.drawLine(pt(2, 12), pt(22, 12), stroke);
        canvas.drawOval(
          Rect.fromCenter(center: c, width: r * 1.05, height: r * 2.0),
          stroke,
        );

      case MochiBrowserGlyphKind.reload:
        final Rect arcRect = Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.5),
          width: w * (18.0 / 24.0),
          height: h * (18.0 / 24.0),
        );
        final Path p = Path()
          ..addArc(arcRect, 0.0, math.pi * 1.73)
          ..moveTo(w * (18.74 / 24.0), h * (5.74 / 24.0))
          ..lineTo(w * (21.0 / 24.0), h * (8.0 / 24.0))
          ..moveTo(w * (21.0 / 24.0), h * (3.2 / 24.0))
          ..lineTo(w * (21.0 / 24.0), h * (8.0 / 24.0))
          ..lineTo(w * (16.2 / 24.0), h * (8.0 / 24.0));
        canvas.drawPath(p, stroke);

      case MochiBrowserGlyphKind.chevronLeft:
        stroke.strokeWidth = math.max(1.55, w * (1.85 / 24.0));
        final Path p = Path()
          ..moveTo(w * (15.0 / 24.0), h * (18.0 / 24.0))
          ..lineTo(w * (9.0 / 24.0), h * (12.0 / 24.0))
          ..lineTo(w * (15.0 / 24.0), h * (6.0 / 24.0));
        canvas.drawPath(p, stroke);

      case MochiBrowserGlyphKind.chevronRight:
        stroke.strokeWidth = math.max(1.55, w * (1.85 / 24.0));
        final Path p = Path()
          ..moveTo(w * (9.0 / 24.0), h * (18.0 / 24.0))
          ..lineTo(w * (15.0 / 24.0), h * (12.0 / 24.0))
          ..lineTo(w * (9.0 / 24.0), h * (6.0 / 24.0));
        canvas.drawPath(p, stroke);

      case MochiBrowserGlyphKind.share:
        final double rr = w * (2.2 / 24.0);
        final Path p = Path()
          ..moveTo(w * (12.0 / 24.0), h * (15.0 / 24.0))
          ..lineTo(w * (12.0 / 24.0), h * (3.0 / 24.0))
          ..moveTo(w * (8.0 / 24.0), h * (7.0 / 24.0))
          ..lineTo(w * (12.0 / 24.0), h * (3.0 / 24.0))
          ..lineTo(w * (16.0 / 24.0), h * (7.0 / 24.0))
          ..moveTo(w * (4.0 / 24.0), h * (12.2 / 24.0))
          ..lineTo(w * (4.0 / 24.0), h * (20.0 / 24.0) - rr)
          ..arcToPoint(
            Offset(w * (4.0 / 24.0) + rr, h * (20.0 / 24.0)),
            radius: Radius.circular(rr),
            clockwise: false,
          )
          ..lineTo(w * (20.0 / 24.0) - rr, h * (20.0 / 24.0))
          ..arcToPoint(
            Offset(w * (20.0 / 24.0), h * (20.0 / 24.0) - rr),
            radius: Radius.circular(rr),
            clockwise: false,
          )
          ..lineTo(w * (20.0 / 24.0), h * (12.2 / 24.0));
        canvas.drawPath(p, stroke);

      case MochiBrowserGlyphKind.compass:
        final double r = math.min(w, h) * (10.0 / 24.0);
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), r, stroke);
        final Path needle = Path()
          ..moveTo(w * (16.24 / 24.0), h * (7.76 / 24.0))
          ..lineTo(w * (14.12 / 24.0), h * (14.12 / 24.0))
          ..lineTo(w * (7.76 / 24.0), h * (16.24 / 24.0))
          ..lineTo(w * (9.88 / 24.0), h * (9.88 / 24.0))
          ..close();
        canvas.drawPath(needle, stroke);

      case MochiBrowserGlyphKind.ellipsis:
        final double dotR = math.max(1.35, w * (1.62 / 24.0));
        final double cy = h * 0.5;
        canvas.drawCircle(Offset(w * (5.0 / 24.0), cy), dotR, fill);
        canvas.drawCircle(Offset(w * 0.5, cy), dotR, fill);
        canvas.drawCircle(Offset(w * (19.0 / 24.0), cy), dotR, fill);

      case MochiBrowserGlyphKind.copy:
        final double cr = w * (2.0 / 24.0);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              w * (9.0 / 24.0),
              h * (9.0 / 24.0),
              w * (12.5 / 24.0),
              h * (12.5 / 24.0),
            ),
            Radius.circular(cr),
          ),
          stroke,
        );
        final Path back = Path()
          ..moveTo(w * (5.0 / 24.0), h * (15.5 / 24.0))
          ..lineTo(w * (4.5 / 24.0), h * (15.5 / 24.0))
          ..arcToPoint(
            Offset(w * (2.5 / 24.0), h * (13.5 / 24.0)),
            radius: Radius.circular(cr),
          )
          ..lineTo(w * (2.5 / 24.0), h * (4.5 / 24.0))
          ..arcToPoint(
            Offset(w * (4.5 / 24.0), h * (2.5 / 24.0)),
            radius: Radius.circular(cr),
          )
          ..lineTo(w * (13.5 / 24.0), h * (2.5 / 24.0))
          ..arcToPoint(
            Offset(w * (15.5 / 24.0), h * (4.5 / 24.0)),
            radius: Radius.circular(cr),
          )
          ..lineTo(w * (15.5 / 24.0), h * (5.0 / 24.0));
        canvas.drawPath(back, stroke);

      case MochiBrowserGlyphKind.desktop:
        final double cr = w * (2.0 / 24.0);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              w * (2.5 / 24.0),
              h * (3.2 / 24.0),
              w * (19.0 / 24.0),
              h * (13.5 / 24.0),
            ),
            Radius.circular(cr),
          ),
          stroke,
        );
        canvas.drawLine(pt(8, 21), pt(16, 21), stroke);
        canvas.drawLine(pt(12, 16.8), pt(12, 21), stroke);

      case MochiBrowserGlyphKind.offline:
        stroke.strokeWidth = math.max(1.8, w * (1.55 / 24.0));
        canvas.drawLine(pt(2.5, 2.5), pt(21.5, 21.5), stroke);
        final Path cloud = Path()
          ..moveTo(w * (5.5 / 24.0), h * (18.5 / 24.0))
          ..cubicTo(
            w * (2.5 / 24.0),
            h * (18.5 / 24.0),
            w * (1.8 / 24.0),
            h * (13.2 / 24.0),
            w * (5.4 / 24.0),
            h * (12.2 / 24.0),
          )
          ..moveTo(w * (9.6 / 24.0), h * (6.2 / 24.0))
          ..cubicTo(
            w * (12.8 / 24.0),
            h * (4.5 / 24.0),
            w * (16.8 / 24.0),
            h * (6.8 / 24.0),
            w * (17.2 / 24.0),
            h * (10.5 / 24.0),
          )
          ..cubicTo(
            w * (21.2 / 24.0),
            h * (10.8 / 24.0),
            w * (22.2 / 24.0),
            h * (16.2 / 24.0),
            w * (19.0 / 24.0),
            h * (18.0 / 24.0),
          )
          ..moveTo(w * (5.5 / 24.0), h * (18.5 / 24.0))
          ..lineTo(w * (16.8 / 24.0), h * (18.5 / 24.0));
        canvas.drawPath(cloud, stroke);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    if (withMicroShadow) {
      canvas.save();
      canvas.translate(0, 0.8);
      _drawGlyph(
        canvas,
        size,
        Colors.black.withValues(alpha: 0.36 * color.a),
        blur: const MaskFilter.blur(BlurStyle.normal, 2.6),
      );
      canvas.restore();
    }
    _drawGlyph(canvas, size, color);
  }

  @override
  bool shouldRepaint(covariant _MochiBrowserGlyphPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.color != color ||
        oldDelegate.withMicroShadow != withMicroShadow;
  }
}
