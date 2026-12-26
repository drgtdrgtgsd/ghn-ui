# GHN UI

**简体中文** | [English](https://github.com/drgtdrgtgsd/ghn-ui/blob/main/README_EN.md)

[![pub package](https://img.shields.io/pub/v/ghn_ui.svg)](https://pub.dev/packages/ghn_ui)
[![License: MITNC-1.0-GHN](https://img.shields.io/badge/License-MITNC--1.0%20%2B%20No%20Competition-red.svg)](https://github.com/drgtdrgtgsd/ghn-ui/blob/main/LICENSE)
[![Demo APK](https://img.shields.io/badge/Demo%20APK-v2.0.0-30D158.svg)](https://github.com/drgtdrgtgsd/ghn-ui/releases/latest)

面向 Flutter Impeller 引擎的 120Hz 流体玻璃与光学着色器组件库。

---

## 效果演示

以下均录制自 Android 120Hz 真机运行 `example/` 演示工程。

| 融球选择按钮 · 水珠开关 · 水珠滑块 | 单水珠折射 · 双水滴融球 · 底栏色散 |
| :---: | :---: |
| ![融球选择按钮与水珠开关滑块](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/01_controls_droplets.gif) | ![单水珠折射与双水滴融球底栏](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/02_glass_metaball_dock.gif) |

| 真 3D 折射水晶向导 · 形态切换 | 弹簧弹窗 · 提示条 · 网页抽屉 |
| :---: | :---: |
| ![真3D折射水晶主题向导](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/03_onboarding_3d_crystal.gif) | ![弹簧弹窗与网页抽屉](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/04_overlays_browser_dialog.gif) |

---

## 组件一览

| 组件 | 说明 |
|---|---|
| `MochiMetaballGlassSurface` | 单通道 3D 球面色散折射玻璃，支持双水滴拉丝融合 |
| `Ios26FluidPopupButton` | 圆钮或自适应胶囊选择按钮，点击原地融球展开选项 |
| `OriginLiquidDock` | 7 波段光谱色散底部导航栏，静止态自动零拷贝旁路 |
| `KyantLiquidToggle` / `KyantLiquidSlider` / `KyantLiquidPill` | 按压膨胀 1.5 倍透明折射水珠开关、滑块与常驻折射胶囊 |
| `FastTopEdgeBlur` | 顶边与底边连续双线性渐进高斯模糊，无网格纹与掉帧 |
| `MochiThemeOnboardingOverlay` | 16 位距离场光线步进真 3D 折射水晶向导、手写问候与线性马达微震 |
| `MochiBrowserSheet` | 底层 0.93 倍圆角退后、顶栏随网页色彩自适应渐进模糊的网页抽屉 |
| `showIos26ConfirmDialog` / `TopGlassToast` | 指尖原位弹射果冻弹窗与顶部高斯聚焦提示条 |
| `Ios26LiquidPressScale` / `ThinkingOrbPill` / `MochiBlurText` | 长按果冻缩放、纯 Dart 三维粒子球与文字模糊聚焦切换 |

---

## 安装

要求 Flutter 3.35 及以上版本（开启 Impeller 后端）。

```bash
flutter pub add ghn_ui
```

包内自带全部 4 套 GLSL 着色器并自动加载，无需手动拷贝 `.frag` 文件。

---

## 快速使用

在应用启动时并行预加载着色器：

```dart
import 'package:flutter/material.dart';
import 'package:ghn_ui/ghn_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Future.wait<void>([
    LiquidGlassWidgets.initialize(enablePerformanceMonitor: false),
    FastTopEdgeBlur.precache(),
    MochiMetaballShaderCache.ensureLoaded().then((_) {}),
    OriginLiquidDock.precache(),
    KyantLiquidControls.precache().then((_) {}),
    precacheMochi3DGlassShader(),
  ]);

  runApp(
    LiquidGlassWidgets.wrap(
      respectSystemAccessibility: false,
      child: const MyApp(),
    ),
  );
}
```

可选配置：
- **原生线性马达震动**：参考 [doc/android_haptics_setup.kt](https://github.com/drgtdrgtgsd/ghn-ui/blob/main/doc/android_haptics_setup.kt) 在 Android `MainActivity.kt` 中接入 `dev.ghn.ui/haptics`（未接入会自动回退为系统默认震动）。
- **自定义 3D 水晶图标**：调用 `MochiThemeOnboardingOverlay.configure3DIconAssets(primaryAsset: '...', secondaryAsset: '...')` 替换内置水滴与星芒模型。

---

## 真机体验

- **直接安装体验包**：前往 [Releases](https://github.com/drgtdrgtgsd/ghn-ui/releases/latest) 下载 `ghn-ui-demo-v2.0.0-arm64.apk`。
- **本地运行演示工程**：

```bash
git clone https://github.com/drgtdrgtgsd/ghn-ui.git
cd ghn-ui/example
flutter pub get
flutter run --release
```

---

## 致谢

视觉与交互灵感致敬 [Kyant0/AndroidLiquidGlass](https://github.com/Kyant0/AndroidLiquidGlass)、[feice11/mochi-compose](https://github.com/feice11/mochi-compose) 与 [liquid_glass_widgets](https://pub.dev/packages/liquid_glass_widgets)。

---

## 许可协议

本项目采用 **[MIT + NO CLAUDE + NO COMPETITION 协议（MITNC-1.0-GHN）](https://github.com/drgtdrgtgsd/ghn-ui/blob/main/LICENSE)**：

- 正常学习、个人与商业项目等同 MIT 协议自由使用。
- 明确拒绝向 Anthropic, PBC 及其关联方、爬虫与模型训练管线授权。
- **严禁未经书面授权将本项目（含源码、着色器或编译产物）用于任何创新创业大赛、大创、中国国际大学生创新大赛（互联网+）、挑战杯、三创赛及各类同类竞赛、水赛与评奖申报**。违者许可自动终止，版权方保留向组委会实名申诉并依法起诉维权的全部权利。
