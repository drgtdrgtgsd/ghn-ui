import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';

/// 全局顶部悬浮毛玻璃纯文字通知：
/// - 无多余图标，仅极简纯文字胶囊
/// - 高斯模糊聚焦（blur 10 -> 0）+ 柔和下滑淡入动画
class TopGlassToast {
  static OverlayEntry? _currentEntry;
  static Timer? _dismissTimer;

  /// 兼容全站所有旧 SnackBar 调用：自动提取文字并转为顶部高斯模糊纯文字毛玻璃胶囊
  static void showFromSnackBar(BuildContext context, SnackBar snackBar) {
    String message = '';
    final content = snackBar.content;
    if (content is Text) {
      message = content.data ?? content.textSpan?.toPlainText() ?? '';
    } else {
      message = content.toString();
    }
    if (message.trim().isEmpty) return;
    show(context, message.trim());
  }

  static void show(
    BuildContext context,
    String message, {
    IconData? icon,
    Color? iconColor,
    Duration duration = const Duration(milliseconds: 2200),
  }) {
    _dismissTimer?.cancel();
    _currentEntry?.remove();
    _currentEntry = null;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    late OverlayEntry entry;
    final key = GlobalKey<_TopGlassToastWidgetState>();

    entry = OverlayEntry(
      builder: (_) => _TopGlassToastWidget(
        key: key,
        message: message,
      ),
    );

    _currentEntry = entry;
    overlay.insert(entry);

    _dismissTimer = Timer(duration, () async {
      await key.currentState?.dismiss();
      if (_currentEntry == entry) {
        entry.remove();
        _currentEntry = null;
      }
    });
  }
}

class _TopGlassToastWidget extends StatefulWidget {
  final String message;

  const _TopGlassToastWidget({
    super.key,
    required this.message,
  });

  @override
  State<_TopGlassToastWidget> createState() => _TopGlassToastWidgetState();
}

class _TopGlassToastWidgetState extends State<_TopGlassToastWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
      reverseDuration: const Duration(milliseconds: 320),
    );
    _progress = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _ctrl.forward();
  }

  Future<void> dismiss() async {
    if (!mounted) return;
    await _ctrl.reverse();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    return Positioned(
      top: topPad + 10,
      left: 20,
      right: 20,
      child: IgnorePointer(
        child: Center(
          child: AnimatedBuilder(
            animation: _progress,
            builder: (context, child) {
              final t = _progress.value.clamp(0.0, 1.0);
              final double blurSigma = (1.0 - t) * 10.0;
              final double dy = (1.0 - t) * -22.0;
              final double scale = 0.92 + 0.08 * t;

              Widget content = child!;
              if (blurSigma > 0.2) {
                content = ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: blurSigma,
                    sigmaY: blurSigma,
                  ),
                  child: content,
                );
              }

              return Transform.translate(
                offset: Offset(0, dy),
                child: Transform.scale(
                  scale: scale,
                  child: Opacity(
                    opacity: t,
                    child: content,
                  ),
                ),
              );
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xCC181A24),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.16),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Text(
                    widget.message,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
