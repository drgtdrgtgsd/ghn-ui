// SPDX-License-Identifier: LicenseRef-MITNC-1.0-GHN

import 'dart:io';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ghn_ui/ghn_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'showcase_home_page.dart';

/// 轻量级持久化首次向导状态与所选主题（零额外重量依赖）
class GhnDemoPrefs {
  GhnDemoPrefs._();

  static Future<File?> _file() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      return File('${dir.path}${Platform.pathSeparator}ghn_ui_demo_prefs.txt');
    } catch (_) {
      return null;
    }
  }

  static Future<({bool seenOnboarding, String themeId})> load() async {
    try {
      final f = await _file();
      if (f != null && await f.exists()) {
        final lines = await f.readAsLines();
        final seen = lines.isNotEmpty && lines[0].trim() == '1';
        final theme =
            (lines.length > 1 && lines[1].trim() == 'aurora') ? 'aurora' : 'default';
        return (seenOnboarding: seen, themeId: theme);
      }
    } catch (_) {}
    return (seenOnboarding: false, themeId: 'default');
  }

  static Future<void> save({
    required bool seenOnboarding,
    required String themeId,
  }) async {
    try {
      final f = await _file();
      if (f != null) {
        await f.writeAsString('${seenOnboarding ? 1 : 0}\n$themeId\n');
      }
    } catch (_) {}
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 首帧前并行预加载全部 GLSL 着色器 + 3D SDF 纹理 + 首次引导状态
  ({bool seenOnboarding, String themeId}) prefs =
      (seenOnboarding: false, themeId: 'default');
  await Future.wait<void>([
    LiquidGlassWidgets.initialize(enablePerformanceMonitor: false)
        .timeout(const Duration(seconds: 2))
        .catchError((_) {}),
    FastTopEdgeBlur.precache().catchError((_) {}),
    MochiMetaballShaderCache.ensureLoaded().then((_) {}).catchError((_) {}),
    OriginLiquidDock.precache().catchError((_) {}),
    KyantLiquidControls.precache().then((_) {}).catchError((_) {}),
    precacheMochi3DGlassShader().catchError((_) {}),
    GhnDemoPrefs.load().then((v) {
      prefs = v;
    }).catchError((_) {}),
  ]);

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  runApp(
    LiquidGlassWidgets.wrap(
      respectSystemAccessibility: false,
      child: GhnUiShowcaseApp(
        initialShowOnboarding: !prefs.seenOnboarding,
        initialThemeId: prefs.themeId,
      ),
    ),
  );
}

class GhnUiShowcaseApp extends StatelessWidget {
  const GhnUiShowcaseApp({
    super.key,
    this.initialShowOnboarding = false,
    this.initialThemeId = 'default',
  });

  final bool initialShowOnboarding;
  final String initialThemeId;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GHN UI',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      ),
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF0A84FF),
          surface: Color(0xFF1C1C1E),
        ),
        useMaterial3: true,
      ),
      home: ShowcaseHomePage(
        initialShowOnboarding: initialShowOnboarding,
        initialThemeId: initialThemeId,
      ),
    );
  }
}
