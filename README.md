# GHN UI

[![pub package](https://img.shields.io/pub/v/ghn_ui.svg)](https://pub.dev/packages/ghn_ui)
[![License: MITNC-1.0-GHN](https://img.shields.io/badge/License-MITNC--1.0%20%2B%20No%20Competition-red.svg)](LICENSE)
[![Download Demo APK](https://img.shields.io/badge/Demo%20APK-v2.0.0%20arm64-30D158.svg)](https://github.com/drgtdrgtgsd/ghn-ui/releases/latest)
![Flutter Impeller 120Hz](https://img.shields.io/badge/Flutter-Impeller%20120Hz-0A84FF.svg)

**GHN UI** 是一整套面向 **Flutter Impeller** 深度优化的 **120Hz 流体玻璃、GLSL 光学色散着色器、水滴融球动效与真 3D 折射组件库**（内置完整可运行演示工程 `example/`）。

**GHN UI** is a production-tuned **120Hz Liquid Glass UI & Custom GLSL Shader Kit for Flutter Impeller**, featuring 2-blob metaball glass morphing, 7-band spectral dispersion controls, zero-stall progressive edge blur, raymarched 3D volumetric crystal emblems, and a Mochi-style adaptive browser sheet.

---

## 实机流体动效演示 Live 120Hz Demo Previews

> 以下 GIF 均直接录制自 Android 120Hz Vulkan Impeller 真机运行 `example/` Demo。

| 融球选择按钮 · 水珠开关 · 水珠滑块 | 单水珠折射 · 双水滴融球 · 7 波段色散底栏 |
| :---: | :---: |
| ![融球选择按钮与水珠开关滑块](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/01_controls_droplets.gif) | ![单水珠折射与双水滴融球底栏](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/02_glass_metaball_dock.gif) |
| **点击胶囊原地 2-Blob 水滴拉丝展开选项；按住开关/滑块膨胀 1.5× 透明折射弯曲底层轨道** | **单水珠实时放大色散、双水滴 `smin` 液态桥融合、底栏 7 波段光谱透镜滑切** |

| 真 3D 折射水晶向导 · 实时 SDF 形变 | 指尖弹射弹簧弹窗 · Mochi 自适应网页抽屉 |
| :---: | :---: |
| ![真3D折射水晶主题向导](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/03_onboarding_3d_crystal.gif) | ![弹簧弹窗与Mochi网页抽屉](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/04_overlays_browser_dialog.gif) |
| **16-bit 欧氏 SDF 光线步进 3D 水晶自由拨转、水滴↔极光星芒形变、手写连笔微震与双手机主题预览** | **指尖原位弹射果冻弹窗 + 高斯聚焦 Toast + 底层 0.93× 退后与网页背景自适应渐进模糊顶栏** |

---

## 核心特性 Highlights

| 模块 Module | 核心组件 / 着色器 | 技术亮点 Key Techniques |
|---|---|---|
| **2-Blob 融球流体玻璃 & 弹出/选择菜单** | `MochiMetaballGlassSurface`<br>`Ios26FluidPopupButton`<br>`shaders/mochi_metaball_glass.frag` | 单通道 3D 球面色散折射 + `smin` 双水滴拉丝融合 + 圆钮/自适应胶囊选择按钮原地变形展开 + 即时满浓度滑选胶囊 + 橡皮筋拖拽 + 单胶囊解析 RRect 镂空外投影 + 同层 `BackdropGroup` 共享背景捕获 |
| **Kyant0 7 波段光谱色散底栏 & 控件** | `OriginLiquidDock`<br>`KyantLiquidToggle` / `KyantLiquidSlider` / `KyantLiquidPill`<br>`shaders/kyant_capsule_lens.frag` | 5 弹簧欠阻尼 `DampedDragAnimation` 果冻物理 + `circleMap` 弯月面 7 波段色散 + 静止态自动旁路 `BackdropFilter` 零整屏拷贝 + 按压 1.5× 液态水珠透明折射 |
| **120Hz 连续双线性顶/底渐进模糊** | `FastTopEdgeBlur`<br>`shaders/top_edge_blur.frag` | 24 对 `stepPx = 1.0` 全像素连续双线性核（彻底消灭黑底白字网格纹）+ 单次 `exp()` 高斯递推 + 原生支持顶边 / 底边 / 任意抽屉纵向偏移，零 `Picture.toImageSync` 卡顿 |
| **真 3D 立体折射水晶图标 & 主题向导** | `MochiThemeOnboardingOverlay`<br>`MochiHandwrittenGreeting` / `MochiBlurText`<br>`shaders/mochi_3d_glass_emblem.frag` | 运行时 O(N) 欧氏距离场烘焙 16-bit SDF + Voronoi 扩边纹理，RGB 斯涅耳定律折射与 360° 惯性拨转 + 逐笔手写连笔问候 + Android 原生 X 轴线性马达微震 |
| **Mochi 内置网页抽屉壳** | `MochiBrowserSheet` | `PopupRoute` 无损挂载 + 底层活动页实时 `0.93x` 圆角退后 + 动态采样网页顶部背景色/壁纸的渐进模糊顶栏 + 上滑收起的双流体玻璃悬浮胶囊 |
| **iOS 26 交互小组件全家桶** | `showIos26ConfirmDialog`<br>`TopGlassToast`<br>`Ios26LiquidPressScale`<br>`ThinkingOrbPill` | 指尖原位弹射飞出弹窗（支持拖拽果冻形变）、顶部高斯聚焦 Toast、200ms 长按果冻放大包装器、零 WebView 的纯 Dart 3D 粒子思考球 |

---

## 安装 Installation

> 需要 **Flutter 3.35+（开启 Impeller 后端，Android Vulkan / iOS Metal 均默认开启）**。

```bash
flutter pub add ghn_ui
```

或在 `pubspec.yaml` 中添加：

```yaml
dependencies:
  ghn_ui: ^2.0.0
```

4 套 GLSL 着色器已随包声明在 `ghn_ui` 的 `pubspec.yaml` 中并通过 `packages/ghn_ui/shaders/...` 自动加载，**无需手动复制 `.frag` 文件**。

---

## 快速集成 Quick Integration

1. 在 `main()` 中并行预加载着色器（消除首次切换时的加载延迟）：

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

2. （可选）按 [doc/android_haptics_setup.kt](doc/android_haptics_setup.kt) 在 Android `MainActivity.kt` 中挂接原生 X 轴线性马达震动通道 `dev.ghn.ui/haptics`（不接也会自动降级为 Flutter 默认 `HapticFeedback`）。

3. 如需把你自己的 App Logo 烘焙成 3D 折射水晶模型，只需在启动时配置（不传则使用内置零资源过程式水滴 / 极光星棱模型）：

```dart
MochiThemeOnboardingOverlay.configure3DIconAssets(
  primaryAsset: 'assets/icons/my_logo_classic.png',
  secondaryAsset: 'assets/icons/my_logo_aurora.png',
);
```

---

## 真机 Demo 下载 & 运行 Example

- **直接安装 Android 真机体验**：前往 **[Releases (v2.0.0)](https://github.com/drgtdrgtgsd/ghn-ui/releases/latest)** 下载 `ghn-ui-demo-v2.0.0-arm64.apk`（`arm64-v8a` Vulkan Impeller 120Hz Release 包）。
- **从源码运行演示工程**：

```bash
git clone https://github.com/drgtdrgtgsd/ghn-ui.git
cd ghn-ui/example
flutter pub get
flutter run --release
```

> 强烈建议使用 `--release` 或 `--profile` 在真机上测试流体玻璃与自定义 GLSL 着色器帧率。

---

## GPU / 120Hz 工程优化经验（实机踩坑总结）

1. **绝不在高频滚动列表中用 `AnimatedSampler` / `Picture.toImageSync` 做边缘模糊**：应改用局部 `ClipRect + BackdropFilter` 绑定自定义双通道分离式 GLSL（[top_edge_blur.frag](shaders/top_edge_blur.frag)）。
2. **硬件双线性高斯核切忌 `stepPx > 1.0`**：坚持 `stepPx = 1.0` 全像素连续覆盖，改用 `q = exp(-invTwoSigmaSq)` 乘法递推把循环内 `exp()` 从 56 次降为 1 次。
3. **静止态旁路 `BackdropFilter`**：[OriginLiquidDock](lib/widgets/origin_liquid_dock.dart) 的 7 波段色散透镜在未按下时折射率为 0，直接降级为像素等价的 `DecoratedBox`，每帧立省一次整屏帧缓冲拷贝。
4. **同层玻璃胶囊共享 `BackdropGroup` + 外投影移出着色器**：将单胶囊镂空外投影交给 Impeller 原生解析 `drawRRect` 阴影绘制，使 `BackdropFilter` 裁切面积直接缩小 5~6 倍。
5. **隐藏 Tab 必须配合 `TickerMode` 与 `OverlayPortal` 生命周期保护**：冻结后台 Tab 动画，并在根浮层弹出菜单监听 `TickerMode` 失活时自动清理 `OverlayPortal`。

---

## 致谢 Credits

- 交互与流体玻璃视觉灵感致敬 [Kyant0/AndroidLiquidGlass](https://github.com/Kyant0/AndroidLiquidGlass)、[feice11/mochi-compose](https://github.com/feice11/mochi-compose) 以及 [liquid_glass_widgets](https://pub.dev/packages/liquid_glass_widgets)。

---

## License & 严正声明

本项目采用 **[MIT + NO CLAUDE + NO COMPETITION License (`MITNC-1.0-GHN`)](LICENSE)**（Source-Available License，`SPDX-License-Identifier: LicenseRef-MITNC-1.0-GHN`）：

- **常规开发学习与产品使用**：对个人开发者、独立团队、企业与除排除方外的正常项目 **等同 MIT 协议**，可免费学习、修改、分发与商用。
- **拒绝 Anthropic 授权（MITNC-1.0）**：明确拒绝向 Anthropic, PBC 及其关联方、爬虫与模型训练/评估管线授予任何权利（保留欧盟 DSM 指令 2019/790 Art. 4(3) 文本与数据挖掘权利）。
- **严禁用于创新创业比赛及各类竞赛/评奖（含水赛）**：未经版权人（`drgtdrgtgsd`）事先书面授权，**严禁将本项目（含全部或部分源码、GLSL 着色器、编译产物、UI 动效）编译、打包、套壳、演示或提交用于任何创新创业大赛、大创、中国国际大学生创新大赛（原互联网+）、挑战杯、三创赛及各类同类学生/商业竞赛与评奖申报**。一经发现，许可立即自动终止，版权人保留直接向大赛组委会/主办方实名申诉投诉（要求取消参赛及获奖资格）并依法起诉追究著作权侵权责任的全部权利。

详见完整双语协议文本：[LICENSE](LICENSE)。
