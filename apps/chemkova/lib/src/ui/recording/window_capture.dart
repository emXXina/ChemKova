// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show OffsetLayer, RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';

final _windowCaptureKey = GlobalKey(debugLabel: 'window capture');

/// The boundary around everything the window shows, menus, dialogs and
/// tooltips included, as they draw in the navigator's overlay inside it.
/// Wraps what `MaterialApp.builder` gets.
class WindowCapture extends StatelessWidget {
  const WindowCapture({super.key, required this.child});

  final Widget child;

  static RenderWindowCapture? get boundary =>
      _windowCaptureKey.currentContext?.findRenderObject()
          as RenderWindowCapture?;

  @override
  Widget build(BuildContext context) =>
      _WindowCaptureBoundary(key: _windowCaptureKey, child: child);
}

class _WindowCaptureBoundary extends SingleChildRenderObjectWidget {
  const _WindowCaptureBoundary({super.key, super.child});

  @override
  RenderWindowCapture createRenderObject(BuildContext context) =>
      RenderWindowCapture();
}

/// The window's layer, which counts how often a frame changed what it
/// holds: a frame adds it to its scene anew only then, and otherwise keeps
/// what it added before.
class CaptureLayer extends OffsetLayer {
  var changes = 0;
  var _capturing = false;

  @override
  void addToScene(ui.SceneBuilder builder) {
    if (!_capturing) changes++;
    super.addToScene(builder);
  }
}

class RenderWindowCapture extends RenderRepaintBoundary {
  @override
  OffsetLayer updateCompositedLayer({
    required covariant CaptureLayer? oldLayer,
  }) => oldLayer ?? CaptureLayer();

  /// How many frames changed what the window shows, as only some do: the
  /// record button's clock, drawn above the window, also draws a frame.
  int get changes => (layer as CaptureLayer?)?.changes ?? 0;

  /// What the window shows now, as drawing instructions scaled by
  /// [pixelRatio], which cost little to keep and can be turned into a
  /// picture later, with `Scene.toImage`. Only after a frame was painted,
  /// as for `toImage`.
  ui.Scene buildScene(double pixelRatio) {
    final offsetLayer = layer! as CaptureLayer;
    final offset = offsetLayer.offset;
    final builder = ui.SceneBuilder()
      ..pushTransform(
        Float64List.fromList([
          pixelRatio, 0, 0, 0,
          0, pixelRatio, 0, 0,
          0, 0, 1, 0,
          -offset.dx * pixelRatio, -offset.dy * pixelRatio, 0, 1,
        ]),
      );
    offsetLayer._capturing = true;
    try {
      return offsetLayer.buildScene(builder);
    } finally {
      offsetLayer._capturing = false;
    }
  }
}
