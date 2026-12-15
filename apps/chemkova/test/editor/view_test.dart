// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/view.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void expectPoint(Point2 actual, Point2 expected) {
    expect(actual.x, closeTo(expected.x, 1e-9));
    expect(actual.y, closeTo(expected.y, 1e-9));
  }

  test('starts at twice print size, shown as 100%, at the top left of the '
      'page', () {
    const view = CanvasView();
    expect(view.percent, 100);
    expect(const CanvasView(zoom: 1).percent, 50);
    expect(view.pixelsPerPoint, closeTo(2 * 96 / 72, 1e-12));
    expectPoint(view.toPage(const Point2(0, 0)), const Point2(0, 0));
  });

  test('converts between screen and page both ways', () {
    const view = CanvasView(origin: Point2(10, -5), zoom: 1.5);
    const page = Point2(42, 17);
    expectPoint(view.toPage(view.toScreen(page)), page);
  });

  test('zooming keeps the point under the pointer in place', () {
    const view = CanvasView(origin: Point2(10, 20));
    const pointer = Point2(300, 200);
    final page = view.toPage(pointer);

    final zoomed = view.zoomedTo(3.3, pointer);

    expect(zoomed.zoom, 3.3);
    expectPoint(zoomed.toPage(pointer), page);
  });

  test('zoom stays between its limits', () {
    const view = CanvasView();
    expect(view.zoomedTo(100, const Point2(0, 0)).zoom, CanvasView.maxZoom);
    expect(view.zoomedTo(0.001, const Point2(0, 0)).zoom, CanvasView.minZoom);
  });

  test('− and + step through the zoom steps, from between them too', () {
    const centre = Point2(200, 150);
    var view = const CanvasView();
    view = view.stepped(centre, inwards: true);
    expect(view.zoom, 3.0);
    view = view.stepped(centre, inwards: false).stepped(centre, inwards: false);
    expect(view.zoom, 1.5);

    final between = const CanvasView(zoom: 1.2).stepped(centre, inwards: false);
    expect(between.zoom, 1.0);
    final low = const CanvasView(zoom: 0.5).stepped(centre, inwards: false);
    expect(low.percent, 10);
    final top = const CanvasView(zoom: CanvasView.maxZoom)
        .stepped(centre, inwards: true);
    expect(top.zoom, CanvasView.maxZoom);
  });

  test('handles stay as large on screen when zoomed in, and shrink with '
      'the drawing when zoomed out', () {
    expect(const CanvasView().handleScale, 1);
    expect(const CanvasView(zoom: 4).handleScale, 0.5);
    expect(const CanvasView(zoom: 1).handleScale, 1);
  });

  test('panning moves the page with the pointer', () {
    const view = CanvasView();
    const pointer = Point2(100, 100);
    final page = view.toPage(pointer);

    final panned = view.pannedBy(const Point2(30, -20));

    expectPoint(panned.toPage(pointer + const Point2(30, -20)), page);
  });

  group('showing the drawing', () {
    const screen = Point2(800, 600);

    test('shows a small drawing at the default zoom, a little above centre',
        () {
      final view = CanvasView.showing((
        topLeft: const Point2(1000, 1000),
        bottomRight: const Point2(1050, 1020),
      ), screen);

      expect(view.zoom, CanvasView.defaultZoom);
      final top = view.toScreen(const Point2(1000, 1000));
      final bottom = view.toScreen(const Point2(1050, 1020));
      expect((top.x + bottom.x) / 2, closeTo(screen.x / 2, 1e-9));
      final above = top.y;
      final below = screen.y - bottom.y;
      expect(above, lessThan(below));
      expect(above, greaterThan(below / 2));
    });

    test('centres a drawing that fills the height', () {
      final view = CanvasView.showing((
        topLeft: const Point2(0, 0),
        bottomRight: const Point2(10, 1000),
      ), screen);

      final top = view.toScreen(const Point2(0, 0));
      final bottom = view.toScreen(const Point2(10, 1000));
      expect(top.y, closeTo(screen.y - bottom.y, 1e-9));
    });

    test('zooms out until a large drawing fits', () {
      final view = CanvasView.showing((
        topLeft: const Point2(-500, 0),
        bottomRight: const Point2(1500, 100),
      ), screen);

      expect(view.zoom, lessThan(1));
      final visible = view.visiblePage(screen);
      expect(visible.topLeft.x, lessThan(-500));
      expect(visible.bottomRight.x, greaterThan(1500));
    });

    test('keeps a given zoom where the drawing fits at it', () {
      const drawing = (
        topLeft: Point2(1000, 1000),
        bottomRight: Point2(1050, 1020),
      );
      expect(CanvasView.showing(drawing, screen, upTo: 4).zoom, 4);
      expect(CanvasView.showing(drawing, screen, upTo: 0.5).zoom, 0.5);
      expect(
        CanvasView.showing((
          topLeft: const Point2(-500, 0),
          bottomRight: const Point2(1500, 100),
        ), screen, upTo: 4).zoom,
        lessThan(1),
      );
    });

    test('shows a drawing just below the top, with room for handles', () {
      const drawing = (
        topLeft: Point2(1000, 1000),
        bottomRight: Point2(1050, 1020),
      );
      final view = CanvasView.showing(drawing, screen, handleRoom: 10);
      final top = view.toScreen(drawing.topLeft).y;
      expect(top, greaterThan(10 * view.pixelsPerPoint));
      expect(top, lessThan(10 * view.pixelsPerPoint + 8));

      final zoomedIn = CanvasView.showing(
        drawing,
        screen,
        upTo: 8,
        handleRoom: 10,
      );
      final handles = 10 * zoomedIn.handleScale * zoomedIn.pixelsPerPoint;
      expect(zoomedIn.toScreen(drawing.topLeft).y, greaterThan(handles));
      expect(zoomedIn.toScreen(drawing.topLeft).y, lessThan(handles + 8));
    });

    test('keeps room for handles above a tall drawing', () {
      const drawing = (topLeft: Point2(0, 0), bottomRight: Point2(10, 1000));
      final view = CanvasView.showing(drawing, screen, handleRoom: 10);
      final top = view.toScreen(drawing.topLeft).y;
      expect(top, greaterThan(10 * view.handleScale * view.pixelsPerPoint));
      expect(view.toScreen(drawing.bottomRight).y, lessThan(screen.y));
    });

    test('keeps clear of the sides it is given', () {
      const drawing = (topLeft: Point2(0, 0), bottomRight: Point2(1000, 10));
      final view = CanvasView.showing(drawing, screen, left: 100, right: 40);
      final start = view.toScreen(drawing.topLeft).x;
      final end = view.toScreen(drawing.bottomRight).x;
      expect(start, greaterThanOrEqualTo(100));
      expect(end, lessThanOrEqualTo(screen.x - 40));
      expect((start + end) / 2, closeTo(100 + (screen.x - 140) / 2, 1e-9));
    });

    test('gives the default view for an empty drawing', () {
      final view = CanvasView.showing(null, screen);
      expect(view.zoom, CanvasView.defaultZoom);
      expectPoint(view.origin, const Point2(0, 0));
    });
  });
}
