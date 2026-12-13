// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/arrow_layout.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/joined_arrows.dart';
import 'package:chemkova/src/editor/svg_export.dart';
import 'package:chemkova/src/editor/view.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

const page = Point2(100, 100);

/// Turns the selection by [degrees], anticlockwise, by dragging its
/// rotation handle around [centre], on the page.
void turnByHandle(Editor editor, Point2 centre, double degrees) {
  final handle = editor.drawing.whereType<RotationHandleOp>().single.centre;
  final from = pageToModel(handle) - pageToModel(centre);
  final angle = degrees * math.pi / 180;
  final to = Point2(
    from.x * math.cos(angle) - from.y * math.sin(angle),
    from.x * math.sin(angle) + from.y * math.cos(angle),
  );
  final target = modelToPage(pageToModel(centre) + to);
  editor
    ..press(handle)
    ..move(target)
    ..release(target);
}
const half = Point2(ArrowLayout.defaultLength / 2, 0);

Point2 tailOf(Editor editor, int id) =>
    modelToPage(editor.document.arrows[id]!.tail);

Point2 headOf(Editor editor, int id) =>
    modelToPage(editor.document.arrows[id]!.head);

void expectPage(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-9));
  expect(actual.y, closeTo(expected.y, 1e-9));
}

void drag(Editor editor, Point2 from, Point2 to) {
  editor
    ..press(from)
    ..move(to)
    ..release(to);
}

/// Drags the tangent handle at arrow [id]'s [end], as with its popup open,
/// so the curve leaves its tail or arrives at its head [pointing] that
/// way, its tangent as long as it was.
void shape(Editor editor, int id, ArrowEnd end, Point2 pointing) {
  final op = editor
      .highlighting(arrowId: id, shapesArrow: true)
      .whereType<ArrowShapeHandleOp>()
      .elementAt(end.index);
  final handle = (
    part: end == ArrowEnd.tail ? ArrowShapePart.tail : ArrowShapePart.head,
    index: 0,
  );
  expect(editor.arrowShapeHandleAt(id, op.centre), handle);
  final reach = op.centre.distanceTo(op.end);
  final u = pointing.unit;
  editor
    ..startShapingArrow(id, handle, op.centre)
    ..shapeArrow(
      end == ArrowEnd.tail ? op.end + u * reach : op.end - u * reach,
    )
    ..finishShapingArrow();
}

/// A reaction arrow at [page] arched up in one arc by its shaping handles,
/// leaving its tail and arriving at its head 45° off its line.
int archedArrow(Editor editor) {
  final id = editor.addArrow(ArrowKind.reaction, at: page);
  editor.clearSelection();
  shape(editor, id, ArrowEnd.tail, const Point2(10, -10));
  shape(editor, id, ArrowEnd.head, const Point2(10, 10));
  return id;
}

void main() {
  group('drawing', () {
    Arrow arrow(ArrowKind kind) =>
        Arrow(pageToModel(page - half), pageToModel(page + half), kind: kind);

    test('a reaction arrow is a line and a filled head at its tip', () {
      final ops = arrowOps(arrow(ArrowKind.reaction));
      expect(ops.whereType<LineOp>(), hasLength(1));
      final head = ops.whereType<PolygonOp>().single;
      expectPage(head.points.first, page + half);
      // The line ends inside the head, so it doesn't poke out of its tip.
      expect(ops.whereType<LineOp>().single.to.x, lessThan(page.x + half.x));
    });

    test('an arrow anchored to parts of structures has a head two thirds '
        'the size, and stays clear of them as before', () {
      final free = arrow(ArrowKind.reaction);
      final anchored = free.anchoring(ArrowPart.atom(0), ArrowPart.bond(0));
      double headSize(Arrow arrow) {
        final head = arrowOps(arrow).whereType<PolygonOp>().single;
        return head.points.first.distanceTo(head.points[1]);
      }

      expect(
        headSize(anchored),
        closeTo(headSize(free) * ArrowLayout.mechanismHeadScale, 1e-9),
      );
      expect(ArrowPath(anchored).headLength, closeTo(4, 1e-9));
      expect(ArrowPath(free).headLength, 6);
    });

    test('resonance arrows have a head at both ends', () {
      final heads = arrowOps(arrow(ArrowKind.resonance))
          .whereType<PolygonOp>()
          .toList();
      expect(heads, hasLength(2));
      expectPage(heads[0].points.first, page + half);
      expectPage(heads[1].points.first, page - half);
    });

    test('equilibrium arrows are two lines with a barb on the outside', () {
      final ops = arrowOps(arrow(ArrowKind.equilibrium));
      final lines = ops.whereType<LineOp>().toList();
      expect(lines, hasLength(2));
      // The upper one points right and the lower one left, on the page.
      expect(lines[0].from.y, lessThan(page.y));
      expect(lines[0].to.x, greaterThan(lines[0].from.x));
      expect(lines[1].from.y, greaterThan(page.y));
      expect(lines[1].to.x, lessThan(lines[1].from.x));
      final barbs = ops.whereType<PolygonOp>().toList();
      expect(barbs, hasLength(2));
      expect(barbs[0].points[1].y, lessThan(lines[0].from.y));
      expect(barbs[1].points[1].y, greaterThan(lines[1].from.y));
    });

    test('retrosynthesis arrows are open, two lines and a chevron', () {
      final ops = arrowOps(arrow(ArrowKind.retrosynthesis));
      expect(ops.whereType<PolygonOp>(), isEmpty);
      expect(ops.whereType<LineOp>(), hasLength(4));
      final arms = ops.whereType<LineOp>().where(
        (line) => line.from.x == page.x + half.x,
      );
      expect(arms, hasLength(2));
    });

    test('exports draw arrows with the drawing', () {
      final editor = Editor()..addArrow(ArrowKind.reaction, at: page);
      final svg = writeSvg(editor.exportDrawing, estimateSpanWidth);
      expect(svg, contains('<line'));
      expect(svg, contains('<polygon'));
    });
  });

  group('curves', () {
    // From left to right on the page, arched up in a half circle.
    final arch = Arrow.arc(
      pageToModel(page - half),
      pageToModel(page + half),
      bend: -math.pi,
    );

    test('equal and opposite angles make a curve as close to an arc as a '
        'Bézier piece comes', () {
      final path = ArrowPath(arch);
      expectPage(path.at(0), page - half);
      expectPage(path.at(path.length), page + half);
      expectPage(path.middle, page - const Point2(0, 1) * half.x);
      expect(path.length, closeTo(math.pi * half.x, 0.02 * math.pi * half.x));
      expect(path.bulge, closeTo(half.x, 1e-9));
      final (topLeft, bottomRight) = arrowBounds(arch);
      expect(topLeft.y, closeTo(page.y - half.x - 2, 1e-9));
      expect(bottomRight.y, closeTo(page.y + 2, 1e-9));
    });

    test('its line is short pieces, and its head points along the curve', () {
      final ops = arrowOps(arch);
      expect(ops.whereType<LineOp>().length, greaterThan(10));
      final head = ops.whereType<PolygonOp>().single;
      expectPage(head.points.first, page + half);
      // Coming down onto the tip, which is straight down at the end of a
      // half circle, a little in from it along the head's length.
      final back = head.points[2];
      expect(back.y, lessThan(page.y));
      expect(back.x, lessThan(page.x + half.x));
      expect(back.x, greaterThan(page.x + half.x - 1.5));
    });

    test('a fishhook has one barb, outside its curve', () {
      final straight = arrowOps(
        Arrow(
          pageToModel(page - half),
          pageToModel(page + half),
          kind: ArrowKind.fishhook,
        ),
      );
      final barb = straight.whereType<PolygonOp>().single;
      expect(barb.points, hasLength(3));
      expect(barb.points[1].y, lessThan(page.y));

      final down = arrowOps(
        Arrow.arc(
          pageToModel(page - half),
          pageToModel(page + half),
          kind: ArrowKind.fishhook,
          bend: math.pi / 2,
        ),
      );
      // Sagging below its ends, it points up into its head, its barb
      // outside, right of the tip.
      final hook = down.whereType<PolygonOp>().single;
      expect(hook.points[1].x, greaterThan(hook.points[2].x));
    });

    test('Other Barb puts a fishhook\'s barb on the other side, and only '
        'a fishhook has one', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.fishhook, at: page);
      Point2 barbTip() => arrowOps(
        editor.document.arrows[id]!,
      ).whereType<PolygonOp>().single.points[1];
      expect(barbTip().y, lessThan(page.y));
      expect(editor.canTurnArrowBarb(id), isTrue);

      editor.turnArrowBarb(id);
      expect(editor.document.arrows[id]!.otherBarb, isTrue);
      expect(barbTip().y, greaterThan(page.y));

      editor.setArrowKind(id, ArrowKind.reaction);
      expect(editor.canTurnArrowBarb(id), isFalse);
      editor.setArrowKind(id, ArrowKind.fishhook);
      expect(editor.document.arrows[id]!.otherBarb, isFalse);

      editor.turnArrowBarb(id);
      editor.undo();
      expect(editor.document.arrows[id]!.otherBarb, isFalse);
    });

    test('a reflection moves a straight fishhook\'s barb, not a curved '
        'one\'s', () {
      const straight = Arrow(
        Point2(0, 0),
        Point2(1, 0),
        kind: ArrowKind.fishhook,
      );
      expect(straight.reflectedShape.otherBarb, isTrue);
      final curved = Arrow.arc(
        const Point2(0, 0),
        const Point2(1, 0),
        kind: ArrowKind.fishhook,
        bend: 1,
      );
      expect(curved.reflectedShape.otherBarb, isFalse);
    });

    test('uneven angles leave and arrive as given, smoothly', () {
      // Leaving 60° up from its line on the page, arriving level.
      final path = ArrowPath(
        Arrow(
          pageToModel(page - half),
          pageToModel(page + half),
          tailAngle: math.pi / 3,
        ),
      );
      final leaving = path.directionAt(0);
      expect(leaving.x, closeTo(0.5, 1e-9));
      expect(leaving.y, closeTo(-math.sqrt(3) / 2, 1e-9));
      final arriving = path.directionAt(path.length);
      expect(arriving.x, closeTo(1, 1e-9));
      expect(arriving.y, closeTo(0, 1e-9));
      expectPage(path.at(path.length), page + half);
      final points = path.points(0, path.length);
      for (var i = 0; i + 2 < points.length; i++) {
        final a = points[i + 1] - points[i];
        final b = points[i + 2] - points[i + 1];
        final turn = math.atan2(a.cross(b), a.dot(b)).abs();
        expect(turn, lessThan(math.pi / 36 + 1e-9));
      }
    });

    test('a longer tangent pulls the curve further along it', () {
      Arrow leaving(double? reach) => Arrow(
        pageToModel(page - half),
        pageToModel(page + half),
        tailAngle: math.pi / 2,
        headAngle: -math.pi / 2,
        tailReach: reach,
        headReach: reach,
      );
      final short = ArrowPath(leaving(null)).bulge.abs();
      final long = ArrowPath(leaving(1.2)).bulge.abs();
      expect(long, greaterThan(short + 5));
    });

    test('a point on the curve passes it through the point, smoothly along '
        'its tangent', () {
      const point = ArrowPoint(
        along: 0.5,
        across: 0.25,
        angle: 0,
        backReach: 0.2,
        forwardReach: 0.4,
      );
      final arrow = Arrow(
        pageToModel(page - half),
        pageToModel(page + half),
        points: const [point],
      );
      final path = ArrowPath(arrow);
      expect(path.isStraight, isFalse);
      // A quarter of the line to the left of it, which is up on the page.
      final through = page - Point2(0, 0.25 * 2 * half.x);
      final nearest = path
          .points(0, path.length)
          .map((p) => p.distanceTo(through))
          .reduce(math.min);
      expect(nearest, lessThan(0.5));
      expect(path.controls, hasLength(7));
      expectPage(path.controls[3], through);
    });

    test('every kind can curve, its lines following the curve', () {
      for (final kind in ArrowKind.values) {
        final ops = arrowOps(
          Arrow(
            arch.tail,
            arch.head,
            kind: kind,
            tailAngle: arch.tailAngle,
            headAngle: arch.headAngle,
          ),
        );
        final lines = ops.whereType<LineOp>();
        expect(lines.length, greaterThan(10), reason: kind.name);
        final top = lines.map((line) => line.from.y).reduce(math.min);
        expect(top, lessThan(page.y - half.x + 3), reason: kind.name);
      }
    });
  });

  group('placing', () {
    test('adds a horizontal arrow centred where it goes, in one step', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.equilibrium, at: page);

      expectPage(tailOf(editor, id), page - half);
      expectPage(headOf(editor, id), page + half);
      expect(editor.document.arrows[id]!.kind, ArrowKind.equilibrium);
      editor.undo();
      expect(editor.document.arrows, isEmpty);
    });

    test('a placed arrow isn\'t selected, as a placed plus isn\'t', () {
      final editor = Editor()..addArrow(ArrowKind.reaction, at: page);
      expect(editor.document.arrows, hasLength(1));
      expect(editor.hasSelection, isFalse);
    });

    test('stays on the page in view', () {
      final editor = Editor()
        ..visiblePage = (
          topLeft: const Point2(0, 0),
          bottomRight: const Point2(300, 300),
        );
      final id = editor.addArrow(ArrowKind.reaction, at: const Point2(5, 50));
      expect(tailOf(editor, id).x, greaterThanOrEqualTo(0));
    });
  });

  group('editing', () {
    test('the pointer finds an arrow and shows handles on its ends', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      const beside = Point2(10, 0);

      expect(editor.arrowAt(page), id);
      expect(editor.arrowAt(page + const Point2(0, 10)), isNull);
      editor.hover(page + beside);
      expect(editor.drawing.whereType<ArrowHandleOp>(), hasLength(2));
      expect(editor.drawing.whereType<ArrowShapeHandleOp>(), isEmpty);
      expect(editor.drawing.whereType<BondHighlightOp>(), hasLength(1));
      expect(editor.isOverMovable, isTrue);
      editor.hover(page + half);
      expect(editor.isOverArrowEnd, isTrue);
      editor.hover(page);
      expect(editor.isOverArrowEnd, isFalse);
      expect(editor.isOverMovable, isTrue);
    });

    test('zoomed in, its end handles are grabbed as near as they look', () {
      final editor = Editor();
      editor.addArrow(ArrowKind.reaction, at: page);
      final nearEnd = page + half + const Point2(0, 3.5);

      editor.hover(nearEnd);
      expect(editor.isOverArrowEnd, isTrue);
      editor.view = const CanvasView(zoom: 2 * CanvasView.defaultZoom);
      editor.hover(nearEnd);
      expect(editor.isOverArrowEnd, isFalse);
    });

    test('a click on an arrow is pressed for its popup, not drawn on', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      editor.press(page);
      expect(editor.pressedArrowId, id);
      editor.release(page);
      expect(editor.molecule.atoms, isEmpty);
    });

    test('dragging an arrow moves it, in one undo step', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      drag(editor, page, page + const Point2(20, 30));

      expectPage(tailOf(editor, id), page - half + const Point2(20, 30));
      expect(editor.document.arrows[id]!.isStraight, isTrue);
      editor.undo();
      expectPage(tailOf(editor, id), page - half);
    });

    test('dragging an end stretches and turns it in 15° steps', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      final tail = page - half;

      drag(editor, page + half, tail + const Point2(30, 32));

      final pointing = headOf(editor, id) - tail;
      expectPage(tailOf(editor, id), tail);
      // About 47° on the page snaps to 45°.
      expect(pointing.angle, closeTo(math.pi / 4, 1e-9));
    });

    test('without snapping, an end goes where it is dropped', () {
      final editor = Editor()..snaps = false;
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      final tail = page - half;

      drag(editor, page + half, tail + const Point2(30, 32));

      expectPage(headOf(editor, id), tail + const Point2(30, 32));
    });

    test('an end dragged onto the other stops at the shortest length', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      drag(editor, page + half, page - half);

      expect(
        headOf(editor, id).distanceTo(tailOf(editor, id)),
        closeTo(ArrowLayout.minLength, 1e-9),
      );
    });

    test('changes kind and deletes, each one undo step', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      editor.setArrowKind(id, ArrowKind.retrosynthesis);
      expect(editor.document.arrows[id]!.kind, ArrowKind.retrosynthesis);
      // The kind it has chosen again points it the other way, one step.
      final before = editor.document;
      final tail = tailOf(editor, id);
      editor.setArrowKind(id, ArrowKind.retrosynthesis);
      expectPage(headOf(editor, id), tail);
      editor.undo();
      expect(editor.document, same(before));

      editor.hover(page);
      expect(editor.deleteHovered(), isTrue);
      expect(editor.document.arrows, isEmpty);
      editor.undo();
      expect(editor.document.arrows, hasLength(1));
    });
  });

  group('shaping', () {
    test('with its popup open, each end has a tangent handle where its '
        'curve is pulled', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      final handles = editor
          .highlighting(arrowId: id, shapesArrow: true)
          .whereType<ArrowShapeHandleOp>()
          .toList();

      expect(handles, hasLength(2));
      // A third of the way along a straight arrow from each end.
      final third = Point2(2 * half.x / 3, 0);
      expectPage(handles.first.end, page - half);
      expectPage(handles.first.centre, page - half + third);
      expectPage(handles.last.end, page + half);
      expectPage(handles.last.centre, page + half - third);
    });

    test('a shaping handle turns the way the curve leaves its end, the ends '
        'staying, in one undo step', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      shape(editor, id, ArrowEnd.tail, const Point2(10, -10));

      expectPage(tailOf(editor, id), page - half);
      expectPage(headOf(editor, id), page + half);
      final arrow = editor.document.arrows[id]!;
      expect(arrow.tailAngle, closeTo(math.pi / 4, 1e-9));
      expect(arrow.headAngle, 0);
      final leaving = ArrowPath(arrow).directionAt(0);
      expect(leaving.x, closeTo(math.sqrt1_2, 1e-9));
      expect(leaving.y, closeTo(-math.sqrt1_2, 1e-9));
      editor.undo();
      expect(editor.document.arrows[id]!.isStraight, isTrue);
    });

    test('the head handle turns the way it arrives', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      // Behind the head and below its line, so it comes up into it.
      shape(editor, id, ArrowEnd.head, const Point2(10, -10));

      final path = ArrowPath(editor.document.arrows[id]!);
      final arriving = path.directionAt(path.length);
      expect(arriving.x, closeTo(math.sqrt1_2, 1e-9));
      expect(arriving.y, closeTo(-math.sqrt1_2, 1e-9));
    });

    test('mirrored angles snap into one arc', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      shape(editor, id, ArrowEnd.tail, const Point2(10, -10));

      shape(editor, id, ArrowEnd.head, const Point2(10, 9));

      final arrow = editor.document.arrows[id]!;
      expect(arrow.headAngle, -arrow.tailAngle);
      expect(ArrowPath(arrow).middle.x, closeTo(page.x, 1e-9));
    });

    test('dragged back near the line, its end is straight again', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      shape(editor, id, ArrowEnd.tail, const Point2(10, -10));
      const nearLine = Point2(10, -1);

      shape(editor, id, ArrowEnd.tail, nearLine);
      expect(editor.document.arrows[id]!.isStraight, isTrue);

      editor
        ..undo()
        ..snaps = false;
      shape(editor, id, ArrowEnd.tail, nearLine);
      expect(editor.document.arrows[id]!.isStraight, isFalse);
    });

    test('turns no further than the largest angle', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      // Behind the tail, just above its line.
      shape(editor, id, ArrowEnd.tail, const Point2(-10, -0.1));

      expect(
        editor.document.arrows[id]!.tailAngle,
        closeTo(maxArrowAngle, 1e-9),
      );
    });

    test('a tangent handle dragged further out pulls the curve further', () {
      final editor = Editor();
      final id = archedArrow(editor);
      final before = ArrowPath(editor.document.arrows[id]!).bulge.abs();
      final op = editor
          .highlighting(arrowId: id, shapesArrow: true)
          .whereType<ArrowShapeHandleOp>()
          .first;

      const handle = (part: ArrowShapePart.tail, index: 0);
      editor
        ..startShapingArrow(id, handle, op.centre)
        ..shapeArrow(op.end + (op.centre - op.end) * 2)
        ..finishShapingArrow();

      final arrow = editor.document.arrows[id]!;
      expect(arrow.tailReach, isNotNull);
      expect(ArrowPath(arrow).bulge.abs(), greaterThan(before));
    });

    test('Add Point splits the curve without changing it, and the point '
        'then shapes it and can be taken off, each one undo step', () {
      final editor = Editor();
      final id = archedArrow(editor);
      final before = ArrowPath(editor.document.arrows[id]!);

      editor.addArrowPoint(id);

      final arrow = editor.document.arrows[id]!;
      expect(arrow.points, hasLength(1));
      // The old curve's middle still lies on it.
      final after = ArrowPath(arrow);
      final points = after.points(0, after.length);
      final off = [
        for (var i = 0; i + 1 < points.length; i++)
          distanceToSegment(before.middle, points[i], points[i + 1]),
      ].reduce(math.min);
      expect(off, lessThan(0.05));
      final marker = editor
          .highlighting(arrowId: id, shapesArrow: true)
          .whereType<ArrowPointHandleOp>()
          .single
          .centre;
      expect(editor.arrowShapeHandleAt(id, marker), (
        part: ArrowShapePart.point,
        index: 0,
      ));

      editor
        ..startShapingArrow(id, (part: ArrowShapePart.point, index: 0), marker)
        ..shapeArrow(marker - const Point2(0, 10))
        ..finishShapingArrow();
      expectPage(editor.arrowPointAt(id, 0)!, marker - const Point2(0, 10));

      editor.deleteArrowPoint(id, 0);
      expect(editor.document.arrows[id]!.points, isEmpty);
      editor.undo();
      expect(editor.document.arrows[id]!.points, hasLength(1));
    });

    test('a point dragged near the curve slides along it, keeping its '
        'shape', () {
      final editor = Editor();
      final id = archedArrow(editor);
      editor.addArrowPoint(id);
      final before = ArrowPath(editor.document.arrows[id]!);
      final marker = editor.arrowPointAt(id, 0)!;
      final points = before.points(0, before.length);
      double offCurve(Point2 p) => [
        for (var i = 0; i + 1 < points.length; i++)
          distanceToSegment(p, points[i], points[i + 1]),
      ].reduce(math.min);
      // Towards the head and a little off the curve.
      final target = before.at(before.length * 0.7) + const Point2(0, 2);

      editor
        ..startShapingArrow(id, (part: ArrowShapePart.point, index: 0), marker)
        ..shapeArrow(target)
        ..finishShapingArrow();

      final moved = editor.arrowPointAt(id, 0)!;
      expect(offCurve(moved), lessThan(0.05));
      expect(moved.distanceTo(marker), greaterThan(5));
      final after = ArrowPath(editor.document.arrows[id]!);
      expect(after.middle.distanceTo(before.middle), lessThan(1.5));
    });

    test("a point's tangent snaps to as long as its other side", () {
      final editor = Editor();
      final id = archedArrow(editor);
      editor.addArrowPoint(id);
      final point = editor.document.arrows[id]!.points.single;
      final op = editor
          .highlighting(arrowId: id, shapesArrow: true)
          .whereType<ArrowShapeHandleOp>()
          .toList()[3];
      final arm = op.centre - op.end;
      final ratio = point.backReach / point.forwardReach;
      final longer = op.end + arm * (ratio * 1.05);
      const forward = (part: ArrowShapePart.forward, index: 0);

      editor
        ..startShapingArrow(id, forward, op.centre)
        ..shapeArrow(longer)
        ..finishShapingArrow();

      final shaped = editor.document.arrows[id]!.points.single;
      expect(shaped.forwardReach, shaped.backReach);
    });

    test('dragging a curved arrow moves it, keeping its curve', () {
      final editor = Editor();
      final id = archedArrow(editor);
      final arrow = editor.document.arrows[id]!;
      final middle = ArrowPath(arrow).middle;

      drag(editor, middle, middle + const Point2(20, 30));

      expectPage(tailOf(editor, id), page - half + const Point2(20, 30));
      expect(editor.document.arrows[id]!.tailAngle, arrow.tailAngle);
      expect(editor.document.arrows[id]!.headAngle, arrow.headAngle);
    });

    test('it keeps its curve while an end is stretched', () {
      final editor = Editor();
      final id = archedArrow(editor);
      final arrow = editor.document.arrows[id]!;
      expect(ArrowPath(arrow).middle.y, lessThan(page.y));

      final head = headOf(editor, id);
      drag(editor, head, head + const Point2(20, 0));
      expect(editor.document.arrows[id]!.tailAngle, arrow.tailAngle);
      expect(editor.document.arrows[id]!.headAngle, arrow.headAngle);
    });

    test('mirroring flips its angles', () {
      final editor = Editor();
      final id = archedArrow(editor);
      final arrow = editor.document.arrows[id]!;
      editor
        ..selectAll()
        ..reflectSelection();
      final mirrored = editor.document.arrows[id]!;
      expect(mirrored.tailAngle, closeTo(-arrow.tailAngle, 1e-9));
      expect(mirrored.headAngle, closeTo(-arrow.headAngle, 1e-9));
    });
  });

  group('branches', () {
    void expectNear(Point2 actual, Point2 expected) {
      expect(actual.x, closeTo(expected.x, 1e-6));
      expect(actual.y, closeTo(expected.y, 1e-6));
    }

    double pageAngle(Point2 from, Point2 to) =>
        math.atan2(from.cross(to), from.dot(to));

    Point2 turnedBy(Point2 v, double angle) => Point2(
      v.x * math.cos(angle) - v.y * math.sin(angle),
      v.x * math.sin(angle) + v.y * math.cos(angle),
    );

    /// A reaction arrow at [page] with the branches given, its popup's
    /// handles shown, and nothing selected.
    int branched(Editor editor, {bool out = true, bool into = false}) {
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      editor
        ..clearSelection()
        ..setArrowBranches(id, out: out, into: into);
      return id;
    }

    // A new branch sweeps 60° off the middle of the arrow, ending 30° off
    // its line, 1.25 bond lengths away.
    final reach = Point2(
      ArrowLayout.branchLength * math.cos(math.pi / 6),
      -ArrowLayout.branchLength * math.sin(math.pi / 6),
    );

    test('the popup adds a branch out at the middle, sweeping up to a '
        'head, and one in, each in one undo step', () {
      final editor = Editor();
      final id = branched(editor);
      final arrow = editor.document.arrows[id]!;

      final [(:out, branch: _, :path)] = arrowBranches(arrow);
      expect(out, isTrue);
      expectNear(path.tail, page);
      expectNear(path.head, page + reach);
      // Along the arrow at the junction, and an arc.
      expect(path.directionAt(0).x, closeTo(1, 1e-6));
      expect(
        pageAngle(path.head - path.tail, path.directionAt(path.length)),
        closeTo(-math.pi / 6, 1e-3),
      );
      expect(arrowOps(arrow).whereType<PolygonOp>(), hasLength(2));

      editor.setArrowBranches(id, out: true, into: true);
      final both = editor.document.arrows[id]!;
      final into = arrowBranches(both).last.path;
      expectNear(into.head, page);
      expectNear(into.tail, page + Point2(-reach.x, reach.y));
      expect(both.branchOut, arrow.branchOut);
      // Coming in, it has no head of its own.
      expect(arrowOps(both).whereType<PolygonOp>(), hasLength(2));

      editor.setArrowBranches(id, out: false, into: false);
      expect(editor.document.arrows[id]!.isBranched, isFalse);
      editor.undo();
      expect(editor.document.arrows[id]!.branchIn, isNotNull);
      editor.undo();
      expect(editor.document.arrows[id]!.branchIn, isNull);
      expect(editor.document.arrows[id]!.branchOut, isNotNull);
    });

    test('only reaction arrows have them, and another kind drops them', () {
      final editor = Editor();
      final id = branched(editor);

      editor.setArrowKind(id, ArrowKind.equilibrium);
      expect(editor.document.arrows[id]!.isBranched, isFalse);
      expect(editor.canBranchArrow(id), isFalse);
      final before = editor.document;
      editor.setArrowBranches(id, out: true, into: false);
      expect(editor.document, same(before));
    });

    test('a branch is part of the arrow under the pointer, with a handle '
        'on its free end', () {
      final editor = Editor();
      final id = branched(editor);
      final path = arrowBranches(editor.document.arrows[id]!).single.path;

      expect(editor.arrowAt(path.middle), id);
      editor.hover(path.middle);
      expect(editor.drawing.whereType<ArrowHandleOp>(), hasLength(3));
      editor.hover(path.head);
      expect(editor.isOverArrowEnd, isTrue);
    });

    test('dragging its free end moves it in 15° steps from the junction, '
        'keeping it an arc', () {
      final editor = Editor();
      final id = branched(editor);
      final end = page + reach;

      drag(editor, end, end + const Point2(0, -10));

      final path = arrowBranches(editor.document.arrows[id]!).single.path;
      final pointing = path.head - page;
      expect(pointing.angle, closeTo(-math.pi / 4, 1e-9));
      expectNear(path.tail, page);
      final chord = path.head - path.tail;
      expect(
        pageAngle(chord, path.directionAt(path.length)),
        closeTo(-pageAngle(chord, path.directionAt(0)), 1e-3),
      );
      expectPage(tailOf(editor, id), page - half);
    });

    test('the junction handle slides it along the arrow, snapping to the '
        'middle and staying clear of the head', () {
      final editor = Editor();
      final id = branched(editor);
      const handle = (part: ArrowShapePart.junction, index: 0);
      double junction() => editor.document.arrows[id]!.branchOut!.junction;
      Point2 marker() => editor
          .highlighting(arrowId: id, shapesArrow: true)
          .whereType<ArrowJunctionHandleOp>()
          .single
          .centre;
      expect(editor.arrowShapeHandleAt(id, marker()), handle);

      void slide(Point2 by) {
        final at = marker();
        editor
          ..startShapingArrow(id, handle, at)
          ..shapeArrow(at + by)
          ..finishShapingArrow();
      }

      slide(const Point2(8, 0));
      expect(junction(), closeTo(29.6 / 43.2, 1e-6));
      slide(const Point2(-6.5, 0));
      expect(junction(), 0.5);
      slide(const Point2(100, 0));
      const length = ArrowLayout.defaultLength;
      expect(
        junction(),
        closeTo((length - 2 * ArrowLayout.headLength) / length, 1e-6),
      );
      editor.undo();
      expect(junction(), 0.5);
    });

    test('its tangent handle at the free end shapes it as the ends do, '
        'snapping back into an arc', () {
      final editor = Editor();
      final id = branched(editor);
      ArrowShapeHandleOp op() => editor
          .highlighting(arrowId: id, shapesArrow: true)
          .whereType<ArrowShapeHandleOp>()
          .elementAt(2);
      const handle = (part: ArrowShapePart.branchEnd, index: 0);
      final first = op();
      expect(editor.arrowShapeHandleAt(id, first.centre), handle);
      final before = editor.document.arrows[id]!.branchOut!;

      editor
        ..startShapingArrow(id, handle, first.centre)
        ..shapeArrow(first.end + (first.centre - first.end) * 2)
        ..finishShapingArrow();
      final longer = editor.document.arrows[id]!.branchOut!;
      expect(longer.angle, closeTo(before.angle, 1e-9));
      expect(longer.reach, closeTo(2 * defaultArrowReach(math.pi / 6), 1e-6));

      final second = op();
      final turned =
          second.end + turnedBy(second.centre - second.end, 0.05) * 0.5;
      editor
        ..startShapingArrow(id, handle, second.centre)
        ..shapeArrow(turned)
        ..finishShapingArrow();
      final back = editor.document.arrows[id]!.branchOut!;
      expect(back.angle, closeTo(before.angle, 1e-9));
      expect(back.reach, isNull);
    });

    test('Other Side mirrors them on a straight arrow, as does mirroring', () {
      final editor = Editor();
      final id = branched(editor);
      expect(editor.canTurnArrowOver(id), isTrue);

      editor.turnArrowOver(id);
      final path = arrowBranches(editor.document.arrows[id]!).single.path;
      expectNear(path.head, page + Point2(reach.x, -reach.y));

      editor
        ..selectAll()
        ..reflectSelection();
      expect(editor.document.arrows[id]!.branchOut!.across, greaterThan(0));
    });

    test('they move with the arrow', () {
      final editor = Editor();
      final id = branched(editor);

      drag(editor, page - const Point2(10, 0), page + const Point2(10, 30));

      final path = arrowBranches(editor.document.arrows[id]!).single.path;
      expectNear(path.head, page + reach + const Point2(20, 30));
    });

    /// The nearest [line] comes to [point].
    double offLine(ArrowPath line, Point2 point) {
      final points = line.points(0, line.length);
      return [
        for (var i = 0; i + 1 < points.length; i++)
          distanceToSegment(point, points[i], points[i + 1]),
      ].reduce(math.min);
    }

    /// Drags point [index] of arrow [id] by its square to [target].
    void dragPoint(Editor editor, int id, int index, Point2 target) {
      final handle = (part: ArrowShapePart.point, index: index);
      editor
        ..startShapingArrow(id, handle, editor.arrowPointAt(id, index)!)
        ..shapeArrow(target)
        ..finishShapingArrow();
    }

    test('a point slid past the junction moves onto the branch nearest the '
        'pointer, keeping both shapes, and back', () {
      final editor = Editor();
      final id = branched(editor);
      editor.addArrowPoint(id);
      final before = arrowBranches(editor.document.arrows[id]!).single.path;
      final target = before.at(before.length * 0.6);

      dragPoint(editor, id, 0, target);

      var arrow = editor.document.arrows[id]!;
      expect(arrow.points, isEmpty);
      expect(arrow.branchOut!.points, hasLength(1));
      expect(ArrowPath(arrow).isStraight, isTrue);
      expect(arrow.branchOut!.junction, closeTo(0.5, 1e-3));
      expect(editor.arrowPointAt(id, 0)!.distanceTo(target), lessThan(0.05));
      var path = arrowBranches(arrow).single.path;
      expect(offLine(path, before.at(before.length * 0.3)), lessThan(0.05));
      expect(offLine(path, before.at(before.length * 0.8)), lessThan(0.05));
      expect(
        editor.arrowShapeHandleAt(id, editor.arrowPointAt(id, 0)!),
        (part: ArrowShapePart.point, index: 0),
      );

      final back = page - const Point2(8, 0);
      dragPoint(editor, id, 0, back);

      arrow = editor.document.arrows[id]!;
      expect(arrow.points, hasLength(1));
      expect(arrow.branchOut!.points, isEmpty);
      expect(editor.arrowPointAt(id, 0)!.distanceTo(back), lessThan(0.05));
      path = arrowBranches(arrow).single.path;
      expectNear(path.head, page + reach);
      expect(path.tail.distanceTo(page), lessThan(0.05));
      expect(offLine(path, before.middle), lessThan(0.5));
      editor.undo();
      expect(editor.document.arrows[id]!.branchOut!.points, hasLength(1));
    });

    test('a point stays on the branch while the pointer is nearer it than '
        'the arrow, however far off it', () {
      final editor = Editor();
      final id = branched(editor);
      editor.addArrowPoint(id);
      final branch = arrowBranches(editor.document.arrows[id]!).single.path;
      final along = branch.length * 0.7;
      // Well off the branch, on the side away from the arrow.
      final target = branch.at(along) + branch.leftAt(along) * 8;

      dragPoint(editor, id, 0, target);

      final arrow = editor.document.arrows[id]!;
      expect(arrow.points, isEmpty);
      expect(arrow.branchOut!.points, hasLength(1));
      expect(editor.arrowPointAt(id, 0)!.distanceTo(target), lessThan(1e-6));
      expect(ArrowPath(arrow).isStraight, isTrue);
    });

    test("a point on a branch is numbered after the curve's, reshapes the "
        'branch, mirrors with it and is taken off', () {
      final editor = Editor();
      final id = branched(editor);
      editor.addArrowPoint(id);
      final branch = arrowBranches(editor.document.arrows[id]!).single.path;
      dragPoint(editor, id, 0, branch.at(branch.length * 0.5));
      editor.addArrowPoint(id);
      expect(
        editor
            .highlighting(arrowId: id, shapesArrow: true)
            .whereType<ArrowPointHandleOp>(),
        hasLength(2),
      );
      final onBranch = editor.arrowPointAt(id, 1)!;
      expect(offLine(branch, onBranch), lessThan(0.05));

      final pulled = onBranch + const Point2(-3, -6);
      dragPoint(editor, id, 1, pulled);
      var path = arrowBranches(editor.document.arrows[id]!).single.path;
      expect(offLine(path, pulled), lessThan(0.05));
      expectNear(path.head, page + reach);

      editor.turnArrowOver(id);
      final mirrored = editor.arrowPointAt(id, 1)!;
      expect(mirrored.x, closeTo(pulled.x, 1e-6));
      expect(mirrored.y, closeTo(2 * page.y - pulled.y, 1e-6));

      editor.deleteArrowPoint(id, 1);
      final arrow = editor.document.arrows[id]!;
      expect(arrow.branchOut!.points, isEmpty);
      expect(arrow.points, hasLength(1));
      editor.undo();
      expect(editor.document.arrows[id]!.branchOut!.points, hasLength(1));
    });

    test("a point's tangent on a branch turns it and snaps to as long as "
        'its other side', () {
      final editor = Editor();
      final id = branched(editor);
      editor.addArrowPoint(id);
      final branch = arrowBranches(editor.document.arrows[id]!).single.path;
      dragPoint(editor, id, 0, branch.at(branch.length * 0.5));
      final controls = arrowBranches(
        editor.document.arrows[id]!,
      ).single.path.controls;
      final (at, back, forward) = (controls[3], controls[2], controls[4]);
      const handle = (part: ArrowShapePart.forward, index: 0);
      expect(editor.arrowShapeHandleAt(id, forward), handle);
      final longer =
          at + (forward - at).unit * (back.distanceTo(at) * 1.05);

      editor
        ..startShapingArrow(id, handle, forward)
        ..shapeArrow(longer)
        ..finishShapingArrow();

      final shaped = arrowBranches(
        editor.document.arrows[id]!,
      ).single.path.controls;
      expect(
        shaped[4].distanceTo(shaped[3]),
        closeTo(shaped[2].distanceTo(shaped[3]), 1e-6),
      );
    });
  });

  group('selection', () {
    test('a rectangle selects arrows whose middle it encloses', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      editor.addArrow(ArrowKind.reaction, at: const Point2(300, 300));

      drag(editor, const Point2(80, 80), const Point2(120, 120));

      expect(editor.selectedArrowIds, {id});
      expect(editor.drawing.whereType<SelectedBondOp>(), hasLength(1));
      expect(editor.drawing.whereType<RotationHandleOp>(), hasLength(1));
    });

    test('moves and turns arrows with the rest', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      editor.selectAll();

      editor.nudgeSelection(const Point2(0, 1));
      expectPage(tailOf(editor, id), page - half + const Point2(0, 1));

      turnByHandle(editor, page, 90);
      final pointing = headOf(editor, id) - tailOf(editor, id);
      expect(pointing.x, closeTo(0, 1e-9));
    });

    test('an end of a selected arrow still stretches it', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      editor.selectAll();

      drag(editor, page + half, page + half + const Point2(20, 0));

      expectPage(tailOf(editor, id), page - half);
      expectPage(headOf(editor, id), page + half + const Point2(20, 0));
    });

    test('copies, pastes and deletes arrows with the rest', () {
      final editor = Editor();
      editor.addArrow(ArrowKind.resonance, at: page);
      editor.selectAll();

      final part = editor.selectedPart!;
      expect(part.arrows, hasLength(1));
      editor.paste(part, at: const Point2(300, 100));
      expect(editor.document.arrows, hasLength(2));
      expect(editor.selectedArrowIds, hasLength(1));

      editor.selectAll();
      editor.deleteSelection();
      expect(editor.document.isEmpty, isTrue);
    });
  });

  group('Reverse', () {
    const point = ArrowPoint(
      along: 0.3,
      across: 0.2,
      angle: 0.4,
      backReach: 0.1,
      forwardReach: 0.25,
    );
    final curved = Arrow(
      pageToModel(const Point2(0, 0)),
      pageToModel(const Point2(60, 10)),
      tailAngle: 0.7,
      headAngle: -0.2,
      tailReach: 0.4,
      points: const [point],
    );

    test('runs the same curve the other way', () {
      final path = ArrowPath(curved);
      final back = ArrowPath(reversedArrow(curved));

      expect(back.length, closeTo(path.length, 1e-6));
      for (var i = 0; i <= 10; i++) {
        final s = path.length * i / 10;
        expect(back.at(path.length - s).distanceTo(path.at(s)), lessThan(1e-6));
      }
    });

    test('twice gives the arrow back', () {
      final twice = reversedArrow(reversedArrow(curved));

      expectPage(modelToPage(twice.tail), modelToPage(curved.tail));
      expectPage(modelToPage(twice.head), modelToPage(curved.head));
      expect(twice.tailAngle, curved.tailAngle);
      expect(twice.headAngle, curved.headAngle);
      expect(twice.tailReach, curved.tailReach);
      expect(twice.headReach, curved.headReach);
      final back = twice.points.single;
      expect(back.along, closeTo(point.along, 1e-12));
      expect(back.across, point.across);
      expect(back.angle, point.angle);
      expect(back.backReach, point.backReach);
      expect(back.forwardReach, point.forwardReach);
    });

    test('a branch going out comes in, its free end where it was', () {
      final branched = Arrow(
        pageToModel(const Point2(0, 0)),
        pageToModel(const Point2(60, 0)),
        tailAngle: -0.5,
        headAngle: 0.5,
        branchOut: const ArrowBranch(
          junction: 0.3,
          along: 0.4,
          across: 0.9,
          angle: 0.6,
          joins: ItemRef.text(7),
        ),
      );
      final reversed = reversedArrow(branched);

      expect(reversed.branchOut, isNull);
      expect(reversed.branchIn!.joins, const ItemRef.text(7));
      final before = branchEnd(branched, out: true)!;
      final after = branchEnd(reversed, out: false)!;
      expect(after.end.distanceTo(before.end), lessThan(1e-6));
      expect(after.junction.distanceTo(before.junction), lessThan(1e-6));
      final out = branchPath(
        ArrowPath(branched),
        branched.branchOut!,
        out: true,
      );
      final into = branchPath(
        ArrowPath(reversed),
        reversed.branchIn!,
        out: false,
      );
      for (var i = 0; i <= 10; i++) {
        final s = out.length * i / 10;
        expect(into.at(out.length - s).distanceTo(out.at(s)), lessThan(1e-6));
      }
    });

    test('swaps what its ends join or are anchored to, a head where a bond '
        'forms becoming the tail at its atom', () {
      final joined = reversedArrow(
        Arrow(
          curved.tail,
          curved.head,
          fromItems: const [ItemRef.atom(1)],
          toItems: const [ItemRef.text(2)],
        ),
      );
      expect(joined.from, const ItemRef.text(2));
      expect(joined.to, const ItemRef.atom(1));

      final anchored = reversedArrow(
        curved.anchoring(
          const ArrowPart.electron(3, 0),
          const ArrowPart.newBond(3, 4),
        ),
      );
      expect(anchored.tailPart, const ArrowPart.atom(3));
      expect(anchored.headPart, const ArrowPart.electron(3, 0));
    });

    test('in the editor, one undo step, greyed out for resonance', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      final (tail, head) = (tailOf(editor, id), headOf(editor, id));

      editor.reverseArrow(id);
      expectPage(tailOf(editor, id), head);
      expectPage(headOf(editor, id), tail);
      editor.undo();
      expectPage(tailOf(editor, id), tail);

      final resonance = editor.addArrow(ArrowKind.resonance, at: page * 2);
      expect(editor.canReverseArrow(resonance), isFalse);
      expect(editor.canReverseArrow(id), isTrue);

      // Its own kind chosen again reverses it, as the popup has no other
      // button for that; a resonance arrow stays.
      editor.setArrowKind(id, ArrowKind.reaction);
      expectPage(tailOf(editor, id), head);
      editor.undo();
      final resonanceTail = tailOf(editor, resonance);
      editor.setArrowKind(resonance, ArrowKind.resonance);
      expectPage(tailOf(editor, resonance), resonanceTail);

      // Nor one whose head sits where a bond forms, as no tail leaves there.
      final forming = editor.addArrow(ArrowKind.reaction, at: page * 3);
      editor.load(
        editor.document.replaceArrow(
          forming,
          editor.document.arrows[forming]!.anchoring(
            null,
            const ArrowPart.newBond(0, 1),
          ),
        ),
      );
      expect(editor.canReverseArrow(forming), isFalse);
    });
  });
}
