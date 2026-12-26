import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

enum ThinkingOrbMode { thinking, searching, solving }

/// 1:1 native Dart port of libraries.dev/orbs (ribbon / globe / web)
/// Zero WebView / PlatformView overhead -> locked 120fps with zero scroll/mount jank.
class ThinkingOrbPill extends StatefulWidget {
  final ThinkingOrbMode mode;
  final String label;
  final double orbSize;
  final bool autoCycle;
  final String assistantName;
  final bool webSearchEnabled;

  const ThinkingOrbPill({
    super.key,
    required this.mode,
    required this.label,
    this.orbSize = 32,
    this.autoCycle = true,
    this.assistantName = 'Assistant',
    this.webSearchEnabled = false,
  });

  @override
  State<ThinkingOrbPill> createState() => _ThinkingOrbPillState();
}

class _ThinkingOrbPillState extends State<ThinkingOrbPill>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _timeSec = ValueNotifier<double>(0.0);
  int _phase = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final sec = elapsed.inMicroseconds / 1000000.0;
      _timeSec.value = sec;
      if (widget.autoCycle) {
        final nextPhase = (sec ~/ 1.6) % 3;
        if (nextPhase != _phase && mounted) {
          setState(() => _phase = nextPhase);
        }
      }
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _timeSec.dispose();
    super.dispose();
  }

  ThinkingOrbMode get _activeMode {
    if (!widget.autoCycle) return widget.mode;
    switch (_phase) {
      case 0:
        return ThinkingOrbMode.thinking;
      case 1:
        return ThinkingOrbMode.searching;
      default:
        return ThinkingOrbMode.solving;
    }
  }

  String get _activeLabel {
    if (!widget.autoCycle) return widget.label;
    final name = widget.assistantName;
    switch (_phase) {
      case 0:
        return '$name 思考中...';
      case 1:
        return widget.webSearchEnabled ? '$name 联网搜索中...' : '$name 检索数据中...';
      default:
        return '$name 推理整理中...';
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeMode = _activeMode;
    final activeLabel = _activeLabel;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141416).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            child: SizedBox(
              width: widget.orbSize,
              height: widget.orbSize,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.86, end: 1.0).animate(anim),
                    child: child,
                  ),
                ),
                child: CustomPaint(
                  key: ValueKey(activeMode),
                  size: Size.square(widget.orbSize),
                  painter: _LibrariesOrbPainter(
                    mode: activeMode,
                    timeSec: _timeSec,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.28),
                  end: Offset.zero,
                ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
                child: child,
              ),
            ),
            child: Text(
              activeLabel,
              key: ValueKey(activeLabel),
              style: const TextStyle(
                color: Color(0xFFD4D4D8),
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrbDot {
  final double x;
  final double y;
  final double z;
  final double r;
  final double white;
  final double a;
  const _OrbDot(this.x, this.y, this.z, this.r, this.white, this.a);
}

class _OrbLine {
  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final double white;
  final double a;
  final double w;
  const _OrbLine(this.x1, this.y1, this.x2, this.y2, this.white, this.a, this.w);
}

class _LibrariesOrbPainter extends CustomPainter {
  final ThinkingOrbMode mode;
  final ValueNotifier<double> timeSec;

  _LibrariesOrbPainter({required this.mode, required this.timeSec})
      : super(repaint: timeSec);

  static double _frac(double x) => x - x.floorToDouble();

  static double _hashD(double a, double b) {
    final h = math.sin(a * 12.9898 + b * 78.233) * 43758.5453;
    return h - h.floorToDouble();
  }

  static double _vnoise(double x, double y) {
    final xi = x.floorToDouble();
    final yi = y.floorToDouble();
    var fx = x - xi;
    var fy = y - yi;
    fx = fx * fx * (3 - 2 * fx);
    fy = fy * fy * (3 - 2 * fy);
    final a = _hashD(xi, yi);
    final b = _hashD(xi + 1, yi);
    final c = _hashD(xi, yi + 1);
    final d = _hashD(xi + 1, yi + 1);
    return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy;
  }

  static List<double> _fibDir(int i, int n) {
    final golden = math.pi * (3 - math.sqrt(5));
    final y = 1 - 2 * (i + 0.5) / n;
    final rad = math.sqrt(math.max(0.0, 1 - y * y));
    final a = i * golden;
    return [rad * math.cos(a), y, rad * math.sin(a)];
  }

  static double _angleDelta(double a, double b) =>
      math.atan2(math.sin(a - b), math.cos(a - b));

  static double _radiusScale(double size, double pow) =>
      math.pow(size / 300.0, pow).toDouble();

  static Color _inkDark(double w, double alpha) {
    final clampedW = w.clamp(0.0, 1.0);
    final g = ((1.0 - clampedW) * 255.0).round().clamp(0, 255);
    return Color.fromRGBO(g, g, g, alpha.clamp(0.0, 1.0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final tBase = timeSec.value;
    final dots = <_OrbDot>[];
    final lines = <_OrbLine>[];

    switch (mode) {
      case ThinkingOrbMode.thinking:
        _buildRibbon(s, tBase * 2.34, dots);
        break;
      case ThinkingOrbMode.searching:
        _buildGlobe(s, tBase * 2.015, dots);
        break;
      case ThinkingOrbMode.solving:
        _buildWeb(s, tBase * 3.315, dots, lines);
        break;
    }

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    for (final l in lines) {
      if (l.a < 0.02) continue;
      linePaint
        ..color = _inkDark(l.white, l.a)
        ..strokeWidth = l.w;
      canvas.drawLine(Offset(l.x1, l.y1), Offset(l.x2, l.y2), linePaint);
    }

    dots.sort((a, b) => a.z.compareTo(b.z));
    final dotPaint = Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    for (final d in dots) {
      if (d.a < 0.02) continue;
      dotPaint.color = _inkDark(d.white, d.a);
      canvas.drawCircle(Offset(d.x, d.y), math.max(0.3, d.r), dotPaint);
    }
  }

  /// Exact libraries.dev/orbs `ribbon` (32px preset)
  void _buildRibbon(double size, double t, List<_OrbDot> dots) {
    final cx = size / 2;
    final cy = size / 2;
    final R = size / 2 * 0.78;
    const spin = 0.0;
    const camTilt = 0.3;
    final st = math.sin(camTilt);
    final ct = math.cos(camTilt);
    final sy = math.sin(t * 0.1 * spin);
    final cyw = math.cos(t * 0.1 * spin);
    final rs = _radiusScale(size, 0.6);

    List<double> proj(double x, double y, double z) {
      final x1 = x * cyw + z * sy;
      final z1 = -x * sy + z * cyw;
      final y1 = y * ct - z1 * st;
      final z2 = y * st + z1 * ct;
      return [cx + x1, cy - y1, z2];
    }

    const ghostN = 38;
    for (var i = 0; i < ghostN; i++) {
      final d = _fibDir(i, ghostN);
      final p = proj(d[0] * R, d[1] * R, d[2] * R);
      final depth = (p[2] / R + 1) / 2;
      dots.add(_OrbDot(p[0], p[1], p[2], 0.8 * rs, 0.78, 0.1 + 0.22 * depth));
    }

    const ya = 0.0;
    const ta = 0.55;
    final ux = math.cos(ya);
    const uy = 0.0;
    final uz = math.sin(ya);
    final vx = -uz * math.sin(ta);
    final vy = math.cos(ta);
    final vz = ux * math.sin(ta);
    final nx = uy * vz - uz * vy;
    final ny = uz * vx - ux * vz;
    final nz = ux * vy - uy * vx;

    const lanes = 12;
    const segs = 44;
    const rBase = 1.1 * 0.85;
    const rDepth = 1.7 * 0.85;

    for (var w = 0; w < lanes; w++) {
      final laneOff = (w - (lanes - 1) / 2) * 0.075;
      final edge = (w - (lanes - 1) / 2).abs() / math.max(1.0, (lanes - 1) / 2);
      for (var k = 0; k < segs; k++) {
        final a = k / segs * 2 * math.pi;
        final wob = 0.16 * math.sin(a * 3 - t * 1.7 + w * 0.22) +
            0.07 * math.sin(a * 5 + t * 1.1);
        final off = laneOff + wob;
        final x = ux * math.cos(a) + vx * math.sin(a) + nx * off;
        final y = uy * math.cos(a) + vy * math.sin(a) + ny * off;
        final z = uz * math.cos(a) + vz * math.sin(a) + nz * off;
        final l = math.sqrt(x * x + y * y + z * z);
        final p = proj(x / l * R, y / l * R, z / l * R);
        final depth = (p[2] / R + 1) / 2;
        dots.add(_OrbDot(
          p[0],
          p[1],
          p[2],
          (rBase + rDepth * depth) * (1 - 0.25 * edge) * rs,
          0.52 - 0.44 * depth + 0.18 * edge,
          0.4 + 0.6 * depth,
        ));
      }
    }
  }

  /// Exact libraries.dev/orbs `globe` (32px preset)
  void _buildGlobe(double size, double t, List<_OrbDot> dots) {
    const spin = 0.5;
    final cx = size / 2;
    final cy = size / 2;
    final radius = size / 2 * 0.82;
    final tilt = 0.4 + 0.06 * math.sin(t * 0.35);
    final st = math.sin(tilt);
    final ct = math.cos(tilt);
    final sy = math.sin(t * spin);
    final cyw = math.cos(t * spin);
    final scan = t * (spin + (1.7 - spin) * 4.08);
    final rs = _radiusScale(size, 0.6);
    const dimBase = 0.45;
    const latRings = 11;
    const lonDensity = 29;
    const rBase = 0.6 * 1.15;
    const rDepth = 1.7 * 1.15;
    const rBoost = 1.0 * 1.15;

    for (var li = 0; li <= latRings; li++) {
      final lat = -math.pi / 2 + li / latRings * math.pi;
      final cosLat = math.cos(lat);
      final sinLat = math.sin(lat);
      final lonCount = math.max(1, (cosLat.abs() * lonDensity).round());
      for (var lj = 0; lj < lonCount; lj++) {
        final lon = lj / lonCount * 2 * math.pi;
        final x = cosLat * math.cos(lon);
        final y = sinLat;
        final z0 = cosLat * math.sin(lon);
        final x1 = x * cyw + z0 * sy;
        final z1 = -x * sy + z0 * cyw;
        final y1 = y * ct - z1 * st;
        final z = y * st + z1 * ct;
        final px = cx + x1 * radius;
        final py = cy - y1 * radius;
        final depth = (z + 1) / 2;
        final d = _angleDelta(lon + t * spin, scan);
        final boost = math.exp(-(d * d) / 0.18) * math.max(0.0, z);
        dots.add(_OrbDot(
          px,
          py,
          z,
          (rBase + rDepth * depth + rBoost * boost) * rs,
          0.62 - 0.54 * depth,
          dimBase + (1 - dimBase) * math.min(1.0, boost),
        ));
      }
    }
  }

  /// Exact libraries.dev/orbs `web` (32px preset)
  void _buildWeb(double size, double t, List<_OrbDot> dots, List<_OrbLine> lines) {
    final cx = size / 2;
    final cy = size / 2;
    final R = size / 2 * 0.8;
    final st = math.sin(0.32);
    final ct = math.cos(0.32);
    final sy = math.sin(t * 0.12);
    final cyw = math.cos(t * 0.12);
    final rs = _radiusScale(size, 0.6);

    List<double> proj(double x, double y, double z) {
      final x1 = x * cyw + z * sy;
      final z1 = -x * sy + z * cyw;
      final y1 = y * ct - z1 * st;
      final z2 = y * st + z1 * ct;
      return [cx + x1 * R, cy - y1 * R, z2];
    }

    const nodeN = 28;
    const thr = 0.72;
    const nodeR = 1.4 * 0.95;
    const nodeRDepth = 1.8 * 0.95;
    const lineW = 0.8 * 0.95;

    final nodes = <List<double>>[];
    for (var i = 0; i < nodeN; i++) {
      final d = _fibDir(i, nodeN);
      final x = d[0] + 0.3 * (_vnoise(i * 0.31 + 9, t * 0.24) - 0.5) * 2;
      final y = d[1] + 0.3 * (_vnoise(i * 0.53 + 27, t * 0.21) - 0.5) * 2;
      final z = d[2] + 0.3 * (_vnoise(i * 0.77 + 55, t * 0.27) - 0.5) * 2;
      final l = math.sqrt(x * x + y * y + z * z);
      nodes.add([x / l, y / l, z / l]);
    }

    for (var i = 0; i < nodeN; i++) {
      for (var j = i + 1; j < nodeN; j++) {
        final dx = nodes[i][0] - nodes[j][0];
        final dy = nodes[i][1] - nodes[j][1];
        final dz = nodes[i][2] - nodes[j][2];
        final dist = math.sqrt(dx * dx + dy * dy + dz * dz);
        if (dist >= thr) continue;
        final p1 = proj(nodes[i][0], nodes[i][1], nodes[i][2]);
        final p2 = proj(nodes[j][0], nodes[j][1], nodes[j][2]);
        final depth = ((p1[2] + p2[2]) / 2 + 1) / 2;
        lines.add(_OrbLine(
          p1[0],
          p1[1],
          p2[0],
          p2[1],
          0.42,
          (1 - dist / thr) * (0.3 + 0.55 * depth),
          math.max(0.6, lineW * rs),
        ));
      }
    }

    for (var i = 0; i < nodeN; i++) {
      final p = proj(nodes[i][0], nodes[i][1], nodes[i][2]);
      final depth = (p[2] + 1) / 2;
      final pulse = 1 + 0.25 * math.sin(t * 1.4 + i * 2.7);
      dots.add(_OrbDot(
        p[0],
        p[1],
        p[2],
        (nodeR + nodeRDepth * depth) * pulse * rs,
        0.55 - 0.45 * depth,
        1.0,
      ));
    }

    const signals = 2;
    for (var s = 0; s < signals; s++) {
      final seg = (t * 0.55 + s * 7.31).floorToDouble();
      final a = (_hashD(seg, s * 3.1 + 1.7) * nodeN).floor().clamp(0, nodeN - 1);
      final b = (_hashD(seg, s * 5.7 + 4.2) * nodeN).floor().clamp(0, nodeN - 1);
      if (a == b) continue;
      final f = _frac(t * 0.55 + s * 7.31);
      final x = nodes[a][0] + (nodes[b][0] - nodes[a][0]) * f;
      final y = nodes[a][1] + (nodes[b][1] - nodes[a][1]) * f;
      final z = nodes[a][2] + (nodes[b][2] - nodes[a][2]) * f;
      final l = math.max(1e-6, math.sqrt(x * x + y * y + z * z));
      final p = proj(x / l, y / l, z / l);
      final depth = (p[2] + 1) / 2;
      dots.add(_OrbDot(
        p[0],
        p[1],
        p[2],
        (nodeR * 1.5 + nodeRDepth * depth) * rs,
        0.05,
        0.5 + 0.5 * depth,
      ));
    }
  }

  @override
  bool shouldRepaint(covariant _LibrariesOrbPainter oldDelegate) =>
      oldDelegate.mode != mode;
}

class ToolCallTraceItem {
  final String name;
  final String summary;
  final String duration;
  final String? resultJson;

  const ToolCallTraceItem({
    required this.name,
    required this.summary,
    required this.duration,
    this.resultJson,
  });
}

/// Expandable "已调用 N 项数据工具 · X.Xs" pill + expandable Result JSON panel (1:1 affectUI)
class ToolCallGroupPill extends StatefulWidget {
  final List<ToolCallTraceItem> tools;
  final String totalDuration;

  const ToolCallGroupPill({
    super.key,
    required this.tools,
    required this.totalDuration,
  });

  @override
  State<ToolCallGroupPill> createState() => _ToolCallGroupPillState();
}

class _ToolCallGroupPillState extends State<ToolCallGroupPill> {
  bool _groupExpanded = false;
  final Set<int> _expandedTools = {};

  @override
  Widget build(BuildContext context) {
    if (widget.tools.isEmpty) return const SizedBox.shrink();
    final count = widget.tools.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => setState(() => _groupExpanded = !_groupExpanded),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 24.0 + (count - 1) * 14.0,
                  height: 24,
                  child: Stack(
                    children: List.generate(count, (i) {
                      return Positioned(
                        left: i * 14.0,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A1B1E),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                              width: 0.9,
                            ),
                          ),
                          child: const Icon(
                            Icons.build_rounded,
                            size: 12,
                            color: Color(0xFFD1D5DB),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '已调用 $count 项数据工具 · ${widget.totalDuration}',
                  style: const TextStyle(
                    color: Color(0xFF9CA3AF),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 4),
                AnimatedRotation(
                  turns: _groupExpanded ? 0.5 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
              ],
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Container(
              margin: const EdgeInsets.only(top: 8),
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.85,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF111215),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
              ),
              child: Column(
                children: List.generate(widget.tools.length, (idx) {
                  final t = widget.tools[idx];
                  final isOpen = _expandedTools.contains(idx);
                  final hasResult = (t.resultJson ?? '').trim().isNotEmpty;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: hasResult
                            ? () => setState(() {
                                  if (isOpen) {
                                    _expandedTools.remove(idx);
                                  } else {
                                    _expandedTools.add(idx);
                                  }
                                })
                            : null,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: isOpen
                                    ? const Color(0xFF3B82F6).withValues(alpha: 0.65)
                                    : Colors.white.withValues(alpha: 0.06),
                                width: isOpen ? 1.0 : 0.5,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1D1E22),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: const Icon(
                                  Icons.build_rounded,
                                  size: 11,
                                  color: Color(0xFFD1D5DB),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '${t.name}  ',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      TextSpan(
                                        text: t.summary,
                                        style: const TextStyle(
                                          color: Color(0xFF9CA3AF),
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.check_rounded,
                                size: 14,
                                color: Colors.white70,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                t.duration,
                                style: const TextStyle(
                                  color: Color(0xFF9CA3AF),
                                  fontSize: 10.5,
                                  fontFamily: 'monospace',
                                ),
                              ),
                              if (hasResult) ...[
                                const SizedBox(width: 2),
                                AnimatedRotation(
                                  turns: isOpen ? 0.5 : 0.0,
                                  duration: const Duration(milliseconds: 200),
                                  child: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 15,
                                    color: Color(0xFF9CA3AF),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (hasResult && isOpen)
                        Container(
                          padding: const EdgeInsets.all(12),
                          color: const Color(0xFF0B0C0E),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Result',
                                    style: TextStyle(
                                      color: Color(0xFF9CA3AF),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      Clipboard.setData(
                                        ClipboardData(text: t.resultJson!),
                                      );
                                    },
                                    child: const Icon(
                                      Icons.copy_rounded,
                                      size: 14,
                                      color: Color(0xFF9CA3AF),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF16171B),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                                child: SelectableText(
                                  t.resultJson!,
                                  style: const TextStyle(
                                    color: Color(0xFF4ADE80),
                                    fontSize: 11,
                                    fontFamily: 'monospace',
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                }),
              ),
            ),
            crossFadeState:
                _groupExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 220),
          ),
        ],
      ),
    );
  }
}
