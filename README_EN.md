# GHN UI

[简体中文](https://github.com/drgtdrgtgsd/ghn-ui/blob/main/README.md) | **English**

[![pub package](https://img.shields.io/pub/v/ghn_ui.svg)](https://pub.dev/packages/ghn_ui)
[![License: MITNC-1.0-GHN](https://img.shields.io/badge/License-MITNC--1.0%20%2B%20No%20Competition-red.svg)](https://github.com/drgtdrgtgsd/ghn-ui/blob/main/LICENSE)
[![Demo APK](https://img.shields.io/badge/Demo%20APK-v2.0.0-30D158.svg)](https://github.com/drgtdrgtgsd/ghn-ui/releases/latest)

A 120Hz Liquid Glass UI and custom GLSL shader kit for Flutter Impeller.

---

## Live Previews

Captured directly from `example/` running on a 120Hz Android device with Vulkan Impeller.

| Metaball Selectors · Droplet Toggles · Sliders | Single Lens · 2-Blob Metaball · 7-Band Dock |
| :---: | :---: |
| ![Fluid selectors and droplet controls](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/01_controls_droplets.gif) | ![Metaball glass sandbox and spectral dock](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/02_glass_metaball_dock.gif) |

| Raymarched 3D Crystal Onboarding | Spring Dialog · Toast · Adaptive Browser Sheet |
| :---: | :---: |
| ![3D crystal onboarding wizard](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/03_onboarding_3d_crystal.gif) | ![Spring dialog and Mochi browser sheet](https://raw.githubusercontent.com/drgtdrgtgsd/ghn-ui/main/doc/media/04_overlays_browser_dialog.gif) |

---

## Components

| Widget | Description |
|---|---|
| `MochiMetaballGlassSurface` | Single-pass 3D refractive glass with 2-blob `smin` liquid merging |
| `Ios26FluidPopupButton` | Circular or auto-width capsule button that morphs in place into an option menu |
| `OriginLiquidDock` | 7-band spectral dispersion navigation bar with zero-copy resting bypass |
| `KyantLiquidToggle` / `KyantLiquidSlider` / `KyantLiquidPill` | 1.5x swollen refractive droplet toggle, slider, and persistent glass pill |
| `FastTopEdgeBlur` | Contiguous bilinear progressive top/bottom edge blur without grid artifacts |
| `MochiThemeOnboardingOverlay` | 16-bit Euclidean SDF raymarched 3D crystal onboarding with stroke greeting and linear haptics |
| `MochiBrowserSheet` | In-app browser sheet with 0.93x rounded backdrop scaling and page-adaptive top blur |
| `showIos26ConfirmDialog` / `TopGlassToast` | Fingertip-launched jelly confirm dialog and Gaussian focus top toast |
| `Ios26LiquidPressScale` / `ThinkingOrbPill` / `MochiBlurText` | Long-press jelly scale wrapper, pure-Dart 3D particle orb, and blur text transition |

---

## Installation

Requires Flutter 3.35+ with Impeller enabled.

```bash
flutter pub add ghn_ui
```

All 4 GLSL shaders are bundled inside the package and loaded automatically—no manual `.frag` copying required.

---

## Quick Start

Precache shaders in parallel before the first frame:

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

Optional setup:
- **Android linear-motor haptics**: Register the `dev.ghn.ui/haptics` channel in `MainActivity.kt` using [doc/android_haptics_setup.kt](https://github.com/drgtdrgtgsd/ghn-ui/blob/main/doc/android_haptics_setup.kt) (falls back automatically if omitted).
- **Custom 3D crystal emblems**: Call `MochiThemeOnboardingOverlay.configure3DIconAssets(primaryAsset: '...', secondaryAsset: '...')` to bake your own transparent PNG/WebP icons.

---

## Try the Demo

- **Android APK**: Download `ghn-ui-demo-v2.0.0-arm64.apk` from [Releases](https://github.com/drgtdrgtgsd/ghn-ui/releases/latest).
- **Run from source**:

```bash
git clone https://github.com/drgtdrgtgsd/ghn-ui.git
cd ghn-ui/example
flutter pub get
flutter run --release
```

---

## Credits

Inspired by [Kyant0/AndroidLiquidGlass](https://github.com/Kyant0/AndroidLiquidGlass), [feice11/mochi-compose](https://github.com/feice11/mochi-compose), and [liquid_glass_widgets](https://pub.dev/packages/liquid_glass_widgets).

---

## License

Licensed under the **[MIT + NO CLAUDE + NO COMPETITION License (`MITNC-1.0-GHN`)](https://github.com/drgtdrgtgsd/ghn-ui/blob/main/LICENSE)**:

- Permissive MIT-style rights for regular personal, educational, and commercial software.
- Explicitly excludes Anthropic, PBC, its affiliates, crawlers, and training/evaluation pipelines.
- **Strictly prohibits compiling, packaging, modifying, or submitting any part of this Work for innovation/entrepreneurship contests, student challenge cups, hackathons, or award evaluations without prior written consent from the copyright holder.** Violations automatically terminate all license rights and are subject to committee disqualification complaints and legal action.
