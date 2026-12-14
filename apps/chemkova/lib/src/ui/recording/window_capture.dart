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
  /// picture later, with `Scene.toImage`, whose top left corner is [origin]
  /// in the window, as for a frame on the canvas. Given [shown], only what's
  /// inside it and outside [hidden] is shown, over [below], a picture in
  /// window coordinates, or white. Only after a frame was painted, as for
  /// `toImage`.
  ui.Scene buildScene(
    double pixelRatio,
    Offset origin, {
    Rect? shown,
    Rect? hidden,
    ui.Picture? below,
  }) {
    final offsetLayer = layer! as CaptureLayer;
    final offset = offsetLayer.offset + origin;
    final builder = ui.SceneBuilder()
      ..pushTransform(
        Float64List.fromList([
          pixelRatio, 0, 0, 0,
          0, pixelRatio, 0, 0,
          0, 0, 1, 0,
          -offset.dx * pixelRatio, -offset.dy * pixelRatio, 0, 1,
        ]),
      );
    if (shown != null) {
      final ui.Picture backdrop;
      if (below != null) {
        backdrop = below;
      } else {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawRect(
          const Rect.fromLTRB(-1e5, -1e5, 1e5, 1e5),
          Paint()..color = const Color(0xFFFFFFFF),
        );
        backdrop = recorder.endRecording();
      }
      builder.addPicture(
        offsetLayer.offset - localToGlobal(Offset.zero),
        backdrop,
      );
      final layerShown = shown.shift(offsetLayer.offset);
      if (hidden == null || !hidden.overlaps(shown)) {
        builder.pushClipRect(layerShown);
      } else {
        builder.pushClipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(layerShown)
            ..addRect(hidden.shift(offsetLayer.offset).intersect(layerShown)),
        );
      }
    }
    offsetLayer._capturing = true;
    try {
      return offsetLayer.buildScene(builder);
    } finally {
      offsetLayer._capturing = false;
    }
  }
}
