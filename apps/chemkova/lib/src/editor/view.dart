// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'geometry.dart';

typedef PageBox = ({Point2 topLeft, Point2 bottomRight});

/// The smallest box holding both [a] and [b].
PageBox boxAround(PageBox a, PageBox b) => (
  topLeft: Point2(
    math.min(a.topLeft.x, b.topLeft.x),
    math.min(a.topLeft.y, b.topLeft.y),
  ),
  bottomRight: Point2(
    math.max(a.bottomRight.x, b.bottomRight.x),
    math.max(a.bottomRight.y, b.bottomRight.y),
  ),
);

/// Which part of the page the canvas shows, and how large. Not part of the
/// drawing, so undo leaves it alone, but the session keeps it.
final class CanvasView {
  const CanvasView({this.origin = const Point2(0, 0), this.zoom = defaultZoom});

  /// The page point at the canvas's top left corner, in points.
  final Point2 origin;

  /// Relative to print size: at 1, structures are as large on screen as in
  /// documents, at 96 pixels per inch. ACS sizes are small for drawing, so
  /// ChemKova starts at twice that, and shows that as 100% ([percent]).
  /// Kept relative to print size so sessions saved before keep their view.
  final double zoom;

  static const defaultZoom = 2.0;
  static const minZoom = 0.1;
  static const maxZoom = 8.0;

  /// Where the − and + buttons stop, in order.
  static const steps = [
    0.1,
    0.2,
    0.5,
    1.0,
    1.5,
    2.0,
    3.0,
    4.0,
    6.0,
    8.0,
  ];

  /// 96 logical pixels per inch, 72 points per inch.
  static const pixelsPerPointAtPrintSize = 96 / 72;

  /// The room left around the drawing by [showing].
  static const _margin = 24.0;

  /// How much of the room left over around a shown drawing goes above it.
  static const _shareAbove = 0.4;

  /// Pixels between the canvas's top and handles above a drawing shown
  /// with room for them.
  static const _handleGap = 4.0;

  double get pixelsPerPoint => zoom * pixelsPerPointAtPrintSize;

  /// How large handles, such as an arrow's or the rotation handle, are
  /// drawn and grabbed, as a fraction of their size in points. Zoomed in,
  /// they stay as large on screen as at 100%, as popups do, so they don't
  /// cover a curve looked at closely; zoomed out, they shrink with the
  /// drawing, so they don't swamp it.
  double get handleScale => handleScaleAt(zoom);

  /// [handleScale] at [zoom].
  static double handleScaleAt(double zoom) => math.min(1, defaultZoom / zoom);

  /// The zoom as the scale in the corner shows it, relative to the
  /// default, so 100% is the size people draw at and print size is 50%.
  int get percent => (zoom / defaultZoom * 100).round();

  /// The [zoom] that [percent] shows as [shown].
  static double zoomForPercent(double shown) => shown / 100 * defaultZoom;

  Point2 toPage(Point2 screen) => origin + screen * (1 / pixelsPerPoint);

  Point2 toScreen(Point2 page) => (page - origin) * pixelsPerPoint;

  /// The page a canvas of [screenSize] logical pixels shows.
  PageBox visiblePage(Point2 screenSize) =>
      (topLeft: origin, bottomRight: toPage(screenSize));

  /// Moved so the page under the pointer follows it by [screenDelta].
  CanvasView pannedBy(Point2 screenDelta) => CanvasView(
    origin: origin - screenDelta * (1 / pixelsPerPoint),
    zoom: zoom,
  );

  /// At [newZoom], within the limits, keeping the page point at [screen]
  /// where it is, such as the one under the pointer.
  CanvasView zoomedTo(double newZoom, Point2 screen) {
    final clamped = newZoom.clamp(minZoom, maxZoom).toDouble();
    final fixed = toPage(screen);
    return CanvasView(
      origin: fixed - screen * (1 / (clamped * pixelsPerPointAtPrintSize)),
      zoom: clamped,
    );
  }

  /// The next of [steps] above the zoom, or below it for [inwards] false,
  /// keeping [screen] in place.
  CanvasView stepped(Point2 screen, {required bool inwards}) {
    // Rounding noise from wheel zooming mustn't skip or repeat a step.
    const slack = 1e-6;
    final next = inwards
        ? steps.firstWhere((step) => step > zoom + slack, orElse: () => maxZoom)
        : steps.lastWhere((step) => step < zoom - slack, orElse: () => minZoom);
    return zoomedTo(next, screen);
  }

  /// [drawing] in the middle of a canvas of [screenSize] logical pixels,
  /// a little above centre where there's room, zoomed so all of it fits but
  /// no further than [upTo], so a lone ring isn't blown up. The default view
  /// for an empty drawing.
  ///
  /// With [handleRoom], the room in points that handles above the drawing
  /// need, such as the rotation handle, the drawing goes just below the top
  /// instead, that far down at the zoom's handle size, as in Shorts, where
  /// the top of the canvas is just below the caption. [left] and [right]
  /// are pixels kept clear at the sides besides the margin, as Shorts keep
  /// their sides clear, and the drawing is centred between them.
  static CanvasView showing(
    PageBox? drawing,
    Point2 screenSize, {
    double upTo = defaultZoom,
    double? handleRoom,
    double left = 0,
    double right = 0,
  }) {
    if (drawing == null) return const CanvasView();
    final width = drawing.bottomRight.x - drawing.topLeft.x;
    final height = drawing.bottomRight.y - drawing.topLeft.y;
    // Handles are never larger on screen than at the default zoom.
    final mostAbove = handleRoom == null
        ? _margin
        : handleRoom * defaultZoom * pixelsPerPointAtPrintSize + _handleGap;
    final room = Point2(
      math.max(1, screenSize.x - 2 * _margin - left - right),
      math.max(1, screenSize.y - _margin - mostAbove),
    );
    var zoom = upTo;
    if (width > 0) {
      zoom = math.min(zoom, room.x / (width * pixelsPerPointAtPrintSize));
    }
    if (height > 0) {
      zoom = math.min(zoom, room.y / (height * pixelsPerPointAtPrintSize));
    }
    zoom = zoom.clamp(minZoom, maxZoom).toDouble();
    final pixelsPerPoint = zoom * pixelsPerPointAtPrintSize;
    final spare = screenSize.y - height * pixelsPerPoint;
    // Exactly centred looks low, as the eye takes the middle to be higher.
    final above = handleRoom != null
        ? handleRoom * handleScaleAt(zoom) * pixelsPerPoint + _handleGap
        : spare > 2 * _margin
        ? _margin + (spare - 2 * _margin) * _shareAbove
        : spare / 2;
    return CanvasView(
      origin: Point2(
        (drawing.topLeft.x + drawing.bottomRight.x) / 2 -
            (left + (screenSize.x - left - right) / 2) / pixelsPerPoint,
        drawing.topLeft.y - above / pixelsPerPoint,
      ),
      zoom: zoom,
    );
  }

  Map<String, Object?> toJson() => {'x': origin.x, 'y': origin.y, 'zoom': zoom};

  /// The default view for anything that isn't a view, so a damaged one
  /// doesn't stop a session from reopening.
  static CanvasView fromJson(Object? json) {
    if (json case {'x': final num x, 'y': final num y, 'zoom': final num zoom}
        when zoom > 0 && x.isFinite && y.isFinite) {
      return CanvasView(
        origin: Point2(x.toDouble(), y.toDouble()),
        zoom: zoom.toDouble().clamp(minZoom, maxZoom),
      );
    }
    return const CanvasView();
  }
}
