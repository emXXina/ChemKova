// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/arrow_layout.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/svg_export.dart';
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

/// Drags arrow [id]'s shaping handle at [end], as with its popup open, to
/// [to] on the page.
void shape(Editor editor, int id, ArrowEnd end, Point2 to) {
  final handle = editor
      .highlighting(arrowId: id, shapesArrow: true)
      .whereType<ArrowShapeHandleOp>()
      .elementAt(end.index)
      .centre;
  expect(editor.arrowShapeHandleAt(id, handle), end);
  editor
    ..startShapingArrow(id, end, handle)
    ..shapeArrow(to)
    ..finishShapingArrow();
}

/// A reaction arrow at [page] arched up in one arc by its shaping handles,
/// leaving its tail and arriving at its head 45° off its line.
int archedArrow(Editor editor) {
  final id = editor.addArrow(ArrowKind.reaction, at: page);
  editor.clearSelection();
  shape(editor, id, ArrowEnd.tail, page - half + const Point2(10, -10));
  shape(editor, id, ArrowEnd.head, page + half + const Point2(-10, -10));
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

    test('equal and opposite angles make one arc of a circle', () {
      final path = ArrowPath(arch);
      expectPage(path.at(0), page - half);
      expectPage(path.at(path.length), page + half);
      expectPage(path.middle, page - const Point2(0, 1) * half.x);
      expect(path.length, closeTo(math.pi * half.x, 1e-9));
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

    test('uneven angles make two arcs that meet smoothly, leaving and '
        'arriving as given', () {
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

    test('a loop round an atom is one round arc', () {
      final loop = ArrowPath(
        Arrow.arc(
          pageToModel(page - half),
          pageToModel(page + half),
          bend: 2 * maxArrowAngle,
        ),
      );
      final points = loop.points(0, loop.length);
      final turns = [
        for (var i = 0; i + 2 < points.length; i++)
          math.atan2(
            (points[i + 1] - points[i]).cross(points[i + 2] - points[i + 1]),
            (points[i + 1] - points[i]).dot(points[i + 2] - points[i + 1]),
          ),
      ];
      for (final turn in turns) {
        expect(turn, closeTo(turns.first, 1e-6));
      }
      final total = turns.fold(0.0, (sum, turn) => sum + turn) + turns.first;
      expect(total.abs(), closeTo(2 * maxArrowAngle, 1e-6));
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

    test('a placed arrow is selected, and a click on it clears that', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      expect(editor.selectedArrowIds, {id});
      final placed = editor.document;

      editor
        ..press(page)
        ..release(page);

      expect(editor.hasSelection, isFalse);
      expect(identical(editor.document, placed), isTrue);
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
      final before = editor.document;
      editor.setArrowKind(id, ArrowKind.retrosynthesis);
      expect(editor.document, same(before));

      editor.hover(page);
      expect(editor.deleteHovered(), isTrue);
      expect(editor.document.arrows, isEmpty);
      editor.undo();
      expect(editor.document.arrows, hasLength(1));
    });
  });

  group('shaping', () {
    test('with its popup open, each end has a shaping handle out along its '
        'direction', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      final handles = editor
          .highlighting(arrowId: id, shapesArrow: true)
          .whereType<ArrowShapeHandleOp>()
          .toList();

      expect(handles, hasLength(2));
      const reach = Point2(ArrowLayout.shapeHandleReach, 0);
      expectPage(handles.first.end, page - half);
      expectPage(handles.first.centre, page - half + reach);
      expectPage(handles.last.end, page + half);
      expectPage(handles.last.centre, page + half - reach);
    });

    test('a shaping handle turns the way the curve leaves its end, the ends '
        'staying, in one undo step', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      shape(editor, id, ArrowEnd.tail, page - half + const Point2(10, -10));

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
      shape(editor, id, ArrowEnd.head, page + half + const Point2(-10, 10));

      final path = ArrowPath(editor.document.arrows[id]!);
      final arriving = path.directionAt(path.length);
      expect(arriving.x, closeTo(math.sqrt1_2, 1e-9));
      expect(arriving.y, closeTo(-math.sqrt1_2, 1e-9));
    });

    test('mirrored angles snap into one arc', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      shape(editor, id, ArrowEnd.tail, page - half + const Point2(10, -10));

      shape(editor, id, ArrowEnd.head, page + half + const Point2(-10, -9));

      final arrow = editor.document.arrows[id]!;
      expect(arrow.headAngle, -arrow.tailAngle);
      expect(ArrowPath(arrow).middle.x, closeTo(page.x, 1e-9));
    });

    test('dragged back near the line, its end is straight again', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      shape(editor, id, ArrowEnd.tail, page - half + const Point2(10, -10));
      final nearLine = page - half + const Point2(10, -1);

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
      shape(editor, id, ArrowEnd.tail, page - half + const Point2(-10, -0.1));

      expect(
        editor.document.arrows[id]!.tailAngle,
        closeTo(maxArrowAngle, 1e-9),
      );
    });

    test("a short arrow's shaping handles stay apart", () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      drag(editor, page + half, page - half);

      final handles = editor
          .highlighting(arrowId: id, shapesArrow: true)
          .whereType<ArrowShapeHandleOp>()
          .toList();

      expect(
        handles.first.centre.distanceTo(handles.last.centre),
        greaterThan(2 * ArrowHandleOp.radius),
      );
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
}
