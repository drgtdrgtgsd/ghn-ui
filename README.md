# GHN UI

[![License: MITNC-1.0-GHN](https://img.shields.io/badge/License-MITNC--1.0%20%2B%20No%20Competition-red.svg)](LICENSE)
[![Download Demo APK](https://img.shields.io/badge/Demo%20APK-v2.0.0%20arm64-30D158.svg)](https://github.com/drgtdrgtgsd/ghn-ui/releases/latest)
![Flutter Impeller 120Hz](https://img.shields.io/badge/Flutter-Impeller%20120Hz-0A84FF.svg)

**GHN UI** 是一整套面向 **Flutter Impeller** 深度优化的 **120Hz 流体玻璃、GLSL 光学色散着色器、水滴融球动效与真 3D 折射组件库**（附开箱即运行的 4 Tab 交互 Showcase App）。

**GHN UI** is a production-tuned **120Hz Liquid Glass UI & Custom GLSL Shader Kit for Flutter Impeller**, featuring 2-blob metaball glass morphing, 7-band spectral dispersion controls, zero-stall progressive edge blur, raymarched 3D volumetric crystal emblems, and a Mochi-style adaptive browser sheet.

---

## 核心特性 Highlights

| 模块 Module | 核心文件 Files | 技术亮点 Key Techniques |
|---|---|---|
| **2-Blob 融球流体玻璃 & 弹出/选择菜单** | `shaders/mochi_metaball_glass.frag`<br>`lib/widgets/mochi_metaball_glass.dart`<br>`lib/widgets/glass_blur_popup_menu.dart` | 单通道 3D 球面色散折射 + `smin` 双水滴拉丝融合 + 圆钮/自适应胶囊选择按钮原地变形展开 + 即时满浓度滑选胶囊 + 橡皮筋拖拽 + 单胶囊解析 RRect 镂空外投影 + 同层 `BackdropGroup` 共享背景捕获 |
| **Kyant0 7 波段光谱色散底栏 & 控件** | `shaders/kyant_capsule_lens.frag`<br>`lib/widgets/origin_liquid_dock.dart`<br>`lib/widgets/kyant_liquid_controls.dart` | 5 弹簧欠阻尼 `DampedDragAnimation` 果冻物理 + `circleMap` 弯月面 7 波段色散 + 静止态自动旁路 `BackdropFilter` 零整屏拷贝；内置 `KyantLiquidToggle` / `KyantLiquidSlider` / `KyantLiquidPill` |
| **120Hz 连续双线性顶/底渐进模糊** | `shaders/top_edge_blur.frag`<br>`lib/widgets/fast_top_edge_blur.dart` | 24 对 `stepPx = 1.0` 全像素连续双线性核（彻底消灭黑底白字网格纹）+ 单次 `exp()` 高斯递推 + 原生支持顶边 / 底边 / 任意抽屉纵向偏移，零 `Picture.toImageSync` 卡顿 |
| **真 3D 立体折射水晶图标 & 主题向导** | `shaders/mochi_3d_glass_emblem.frag`<br>`lib/widgets/mochi_theme_onboarding.dart` | 运行时 O(N) 欧氏距离场烘焙 16-bit SDF + Voronoi 扩边纹理，RGB 斯涅耳定律折射与 360° 惯性拨转 + 逐笔手写连笔问候 + Android 原生 X 轴线性马达微震 |
| **Mochi 内置网页抽屉壳** | `lib/widgets/mochi_browser_sheet.dart` | `PopupRoute` 无损挂载 + 底层活动页实时 `0.93x` 圆角退后 + 动态采样网页顶部背景色/壁纸的渐进模糊顶栏 + 上滑收起的双流体玻璃悬浮胶囊 |
| **iOS 26 交互小组件全家桶** | `lib/widgets/ios26_glass_dialog.dart`<br>`lib/widgets/top_glass_toast.dart`<br>`lib/widgets/ios26_liquid_press_button.dart`<br>`lib/widgets/thinking_orb_pill.dart` | 指尖原位弹射飞出弹窗（支持拖拽果冻形变）、顶部高斯聚焦 Toast、200ms 长按果冻放大包装器、零 WebView 的纯 Dart 3D 粒子思考球 |

---

## 真机 Demo 下载 Download Demo APK

不想配置环境？直接前往 **[Releases (v2.0.0)](https://github.com/drgtdrgtgsd/ghn-ui/releases/latest)** 下载 `ghn-ui-demo-v2.0.0-arm64.apk` 安装到 Android 真机（`arm64-v8a`，Vulkan Impeller 120Hz Release 包），首次打开即进入 3D 水晶主题向导，包含「控件 / 玻璃 / 浮层 / 外观」4 个完整交互演示页。

---

## 快速运行 Quick Start

> 需要 **Flutter 3.29+ / 3.38+（开启 Impeller 后端，Android Vulkan / iOS Metal 均默认开启）**。

```bash
git clone https://github.com/drgtdrgtgsd/ghn-ui.git
cd ghn-ui
flutter pub get
flutter run --release
```

> 强烈建议使用 `--release` 或 `--profile` 在真机上测试流体玻璃与自定义 GLSL 着色器帧率（Debug 模式下 Flutter JIT 会放大 CPU 耗时，不能代表真实 120Hz 表现）。

---

## 集成到你的项目 Integration

1. 将 `shaders/` 下的 `.frag` 文件复制到你的项目，并在 `pubspec.yaml` 中注册：

```yaml
flutter:
  shaders:
    - shaders/top_edge_blur.frag
    - shaders/kyant_capsule_lens.frag
    - shaders/mochi_3d_glass_emblem.frag
    - shaders/mochi_metaball_glass.frag
```

2. 在 `main()` 中并行预加载着色器（消除首次切换时的加载延迟）：

```dart
import 'package:ghn_ui/ghn_ui.dart';

await Future.wait<void>([
  LiquidGlassWidgets.initialize(enablePerformanceMonitor: false),
  FastTopEdgeBlur.precache(),
  MochiMetaballShaderCache.ensureLoaded().then((_) {}),
  OriginLiquidDock.precache(),
  KyantLiquidControls.precache().then((_) {}),
  precacheMochi3DGlassShader(),
]);
```

3. （可选）按 [docs/android_haptics_setup.kt](docs/android_haptics_setup.kt) 在 Android `MainActivity.kt` 中挂接原生 X 轴线性马达震动通道 `dev.ghn.ui/haptics`（不接也会自动降级为 Flutter 默认 `HapticFeedback`）。

4. 如需把你自己的 App Logo 烘焙成 3D 折射水晶模型，只需在启动时配置（不传则使用内置零资源过程式水滴 / 极光星棱模型）：

```dart
MochiThemeOnboardingOverlay.configure3DIconAssets(
  primaryAsset: 'assets/icons/my_logo_classic.png',
  secondaryAsset: 'assets/icons/my_logo_aurora.png',
);
```

---

## GPU / 120Hz 工程优化经验（实机踩坑总结）

GHN UI 在 120Hz 高刷 Vulkan Impeller 真机上完成了多轮 GPU 压榨优化，供同架构 Flutter 开发者参考：

1. **绝不在高频滚动列表中用 `AnimatedSampler` / `Picture.toImageSync` 做边缘模糊**：每帧同步截整屏纹理极易掉帧，应改用局部 `ClipRect + BackdropFilter` 绑定自定义双通道分离式 GLSL（[top_edge_blur.frag](shaders/top_edge_blur.frag)）。
2. **硬件双线性高斯核切忌 `stepPx > 1.0`**：跳像素采样在黑底白字上会织出交叉网格；坚持 `stepPx = 1.0` 全像素连续覆盖，改用 `q = exp(-invTwoSigmaSq)` 乘法递推把循环内 `exp()` 从 56 次降为 1 次。
3. **静止态旁路 `BackdropFilter`**：例如 [OriginLiquidDock](lib/widgets/origin_liquid_dock.dart) 的 7 波段色散透镜在未按下时折射率为 0，直接降级为像素等价的 `DecoratedBox`，每帧立省一次整屏帧缓冲拷贝。
4. **同层玻璃胶囊共享 `BackdropGroup` + 外投影移出着色器**：将单胶囊镂空外投影交给 Impeller 原生解析 `drawRRect` 阴影绘制，使 `BackdropFilter` 裁切面积直接缩小 5~6 倍。
5. **隐藏 Tab 必须配合 `TickerMode` 与 `OverlayPortal` 生命周期保护**：`IndexedStack` 内的隐藏页包一层 `TickerMode(enabled: active)` 冻结后台动画，并在根浮层弹出菜单监听 `TickerMode` 失活时自动清理 `OverlayPortal`，杜绝跨 Tab 残留叠影。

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
