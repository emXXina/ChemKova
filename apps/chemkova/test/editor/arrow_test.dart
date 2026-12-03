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

/// A reaction arrow at [page], bent up by its middle handle.
int bentArrow(Editor editor) {
  final id = editor.addArrow(ArrowKind.reaction, at: page);
  drag(editor, page, page - const Point2(0, 10));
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
    final arch = Arrow(
      pageToModel(page - half),
      pageToModel(page + half),
      bend: -math.pi,
    );

    test('a bent arrow is an arc of a circle between its ends', () {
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
        Arrow(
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

    test('every kind can bend, its lines following the curve', () {
      for (final kind in ArrowKind.values) {
        final ops = arrowOps(
          Arrow(arch.tail, arch.head, kind: kind, bend: arch.bend),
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
    test('the pointer finds an arrow and shows handles on its ends and '
        'middle', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      const beside = Point2(10, 0);

      expect(editor.arrowAt(page), id);
      expect(editor.arrowAt(page + const Point2(0, 10)), isNull);
      editor.hover(page + beside);
      expect(editor.drawing.whereType<ArrowHandleOp>(), hasLength(3));
      expect(editor.drawing.whereType<BondHighlightOp>(), hasLength(1));
      expect(editor.isOverMovable, isTrue);
      editor.hover(page + half);
      expect(editor.isOverArrowEnd, isTrue);
      editor.hover(page);
      expect(editor.isOverArrowEnd, isTrue);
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

      // Beside the middle, whose handle bends it.
      const beside = Point2(10, 0);
      drag(editor, page + beside, page + beside + const Point2(20, 30));

      expectPage(tailOf(editor, id), page - half + const Point2(20, 30));
      expect(editor.document.arrows[id]!.bend, 0);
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

  group('bending', () {
    test('the middle handle bends it so its curve follows, ends staying', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      // Out half the line between the ends: a half circle, bulging up.
      drag(editor, page, page - const Point2(0, 1) * half.x);

      expectPage(tailOf(editor, id), page - half);
      expectPage(headOf(editor, id), page + half);
      final arrow = editor.document.arrows[id]!;
      expect(arrow.bend, closeTo(-math.pi, 1e-9));
      expectPage(ArrowPath(arrow).middle, page - const Point2(0, 1) * half.x);
      editor.undo();
      expect(editor.document.arrows[id]!.bend, 0);
    });

    test('dragged back near the line, it is straight again', () {
      final editor = Editor();
      final id = bentArrow(editor);
      final middle = ArrowPath(editor.document.arrows[id]!).middle;
      final nearLine = page - const Point2(0, 1);

      drag(editor, middle, nearLine);
      expect(editor.document.arrows[id]!.bend, 0);

      editor
        ..undo()
        ..snaps = false;
      drag(editor, middle, nearLine);
      expect(editor.document.arrows[id]!.bend, isNot(0));
    });

    test('bends no further than the longest bend', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);

      drag(editor, page, page + const Point2(0, 500));

      expect(editor.document.arrows[id]!.bend, closeTo(maxArrowBend, 1e-9));
    });

    test('a short arrow has no middle handle, so it can still be moved', () {
      final editor = Editor();
      final id = editor.addArrow(ArrowKind.reaction, at: page);
      drag(editor, page + half, page - half);
      final middle = (tailOf(editor, id) + headOf(editor, id)) * 0.5;

      editor.hover(middle);
      expect(editor.drawing.whereType<ArrowHandleOp>(), hasLength(2));
      expect(editor.isOverMovable, isTrue);
    });

    test('it keeps its curve while an end is stretched', () {
      final editor = Editor();
      final id = bentArrow(editor);
      final arrow = editor.document.arrows[id]!;
      expect(arrow.bend, isNot(0));
      expect(ArrowPath(arrow).middle.y, lessThan(page.y));

      final head = headOf(editor, id);
      drag(editor, head, head + const Point2(20, 0));
      expect(editor.document.arrows[id]!.bend, arrow.bend);
    });

    test('mirroring flips its bend', () {
      final editor = Editor();
      final id = bentArrow(editor);
      final bend = editor.document.arrows[id]!.bend;
      editor
        ..selectAll()
        ..reflectSelection();
      expect(editor.document.arrows[id]!.bend, closeTo(-bend, 1e-9));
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
