## 2.0.3

- Trimmed redundant phrasing in `README.md`, `README_EN.md`, and package metadata.

## 2.0.2

- Refactored documentation into clean standalone Chinese (`README.md`, default) and English (`README_EN.md`) editions without mixed bilingual headings.

## 2.0.1

- Added 4 real-device 120Hz Impeller animated GIF showcases to `README.md` (fluid droplet controls & morphing menus, 2-blob metaball glass & 7-band dock, raymarched 3D crystal onboarding, and fingertip spring dialog + adaptive Mochi browser sheet).

## 2.0.0

- Initial public release of **GHN UI** for Flutter Impeller (120Hz).
- Added 4 custom GLSL shaders (`top_edge_blur.frag`, `mochi_metaball_glass.frag`, `kyant_capsule_lens.frag`, `mochi_3d_glass_emblem.frag`) with automatic `packages/ghn_ui/shaders/...` package asset resolution.
- Added 2-blob `smin` metaball glass surface (`MochiMetaballGlassSurface`) and circular/capsule morphing dropdown button (`Ios26FluidPopupButton`).
- Added Kyant0-inspired 7-band spectral dispersion navigation dock (`OriginLiquidDock`), refractive water-droplet toggle (`KyantLiquidToggle`), slider (`KyantLiquidSlider`), and pill (`KyantLiquidPill`).
- Added zero-stall contiguous bilinear progressive top/bottom edge blur (`FastTopEdgeBlur`).
- Added raymarched 16-bit Euclidean SDF 3D crystal icon onboarding (`MochiThemeOnboardingOverlay`) with handwritten stroke greeting (`MochiHandwrittenGreeting`), blur text morph (`MochiBlurText`), and Android linear motor haptics (`MochiFineHaptics`).
- Added adaptive Mochi browser sheet (`MochiBrowserSheet`), fingertip-launched spring dialog (`showIos26ConfirmDialog`), Gaussian focus toast (`TopGlassToast`), long-press jelly wrapper (`Ios26LiquidPressScale`), and pure-Dart 3D particle orb (`ThinkingOrbPill`).
- Included full runnable 4-tab showcase app under `example/`.
