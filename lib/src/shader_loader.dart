// SPDX-License-Identifier: LicenseRef-MITNC-1.0-GHN

import 'dart:ui' as ui;

/// Loads a GLSL [ui.FragmentProgram] bundled inside `ghn_ui`.
///
/// Prefers the standard Flutter package asset path `packages/ghn_ui/shaders/<name>`
/// (used when consumed via `pub.dev` or path dependency) and falls back to
/// `shaders/<name>` for direct source integration or package unit tests.
Future<ui.FragmentProgram> loadGhnShaderProgram(String fileName) async {
  try {
    return await ui.FragmentProgram.fromAsset(
      'packages/ghn_ui/shaders/$fileName',
    );
  } catch (_) {
    return ui.FragmentProgram.fromAsset('shaders/$fileName');
  }
}
