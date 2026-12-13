// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/src/editor/arrow_layout.dart';
import 'package:chemkova/src/editor/attached_texts.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/joined_arrows.dart';
import 'package:chemkova/src/editor/joined_items.dart';
import 'package:chemkova/src/editor/reaction_cycles.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');

/// Ethanes starting at [starts] on the page, their first atoms 0, 2, 4…
Molecule ethanes(List<Point2> starts) {
  var molecule = Molecule();
  for (final start in starts) {
    final int a;
    final int b;
    (molecule, a) = molecule.addAtom(
      Atom(carbon, position: pageToModel(start)),
    );
    (molecule, b) = molecule.addAtom(
      Atom(carbon, position: pageToModel(start + const Point2(14.4, 0))),
    );
    (molecule, _) = molecule.addBond(Bond(a, b));
  }
  return molecule;
}

Arrow joining(
  int from,
  int to, {
  ArrowKind kind = ArrowKind.reaction,
}) => Arrow(
  pageToModel(const Point2(0, 0)),
  pageToModel(const Point2(30, 0)),
  kind: kind,
  fromItems: [ItemRef.atom(from)],
  toItems: [ItemRef.atom(to)],
);

/// Three ethanes in a lopsided triangle, joined round by arrows 0, 1 and 2
/// from the first to the second, the third and back.
Document triangle({List<Arrow>? arrows}) => Document(
  molecule: ethanes(const [Point2(0, 0), Point2(120, 10), Point2(40, 90)]),
  arrows: {
    for (final (i, arrow)
        in (arrows ?? [joining(0, 2), joining(2, 4), joining(4, 0)]).indexed)
      i: arrow,
  },
);

Editor editorWith(Document document) => Editor()..load(document);

List<Point2> middlesOf(Editor editor, ReactionCycle cycle) => [
  for (final ref in cycle.members)
    joinedItem(editor.document, ref, editor.metrics)!.middle,
];

void main() {
  test('arrows leading round and back to the first item make a cycle', () {
    final cycles = reactionCycles(triangle());

    expect(cycles, hasLength(1));
    expect(cycles.single.arrows, [0, 1, 2]);
    expect(cycles.single.members, const [
      ItemRef.atom(0),
      ItemRef.atom(2),
      ItemRef.atom(4),
    ]);
  });

  test('an arrow pointing the other way round breaks it', () {
    final document = triangle(
      arrows: [joining(0, 2), joining(4, 2), joining(4, 0)],
    );

    expect(reactionCycles(document), isEmpty);
  });

  test('an equilibrium arrow counts either way round', () {
    final document = triangle(
      arrows: [
        joining(0, 2),
        joining(4, 2, kind: ArrowKind.equilibrium),
        joining(4, 0),
      ],
    );

    expect(reactionCycles(document).single.arrows, [0, 1, 2]);
  });

  test('resonance and free arrows lead nowhere', () {
    final document = triangle(
      arrows: [
        joining(0, 2),
        joining(2, 4, kind: ArrowKind.resonance),
        joining(4, 0),
      ],
    );

    expect(reactionCycles(document), isEmpty);
  });

  group('cycles joined by a branched arrow', () {
    /// The triangle's cycle, with a second one through arrow 0's branches:
    /// from the ethane at 6 coming in to the one at 8 going out, then by
    /// arrows 3 and 4 by the one at 10 back.
    Document joined() {
      final arrow = joining(0, 2);
      return Document(
        molecule: ethanes(const [
          Point2(0, 0),
          Point2(120, 10),
          Point2(40, 90),
          Point2(-20, -90),
          Point2(130, -70),
          Point2(60, -160),
        ]),
        arrows: {
          0: arrow.copyWith(
            branchIn: () => newArrowBranch(
              arrow,
              out: false,
            ).joining(const ItemRef.atom(6)),
            branchOut: () => newArrowBranch(
              arrow,
              out: true,
            ).joining(const ItemRef.atom(8)),
          ),
          1: joining(2, 4),
          2: joining(4, 0),
          3: joining(8, 10),
          4: joining(10, 6),
        },
      );
    }

    ReactionCycle second(Editor editor) => reactionCycles(
      editor.document,
    ).singleWhere((cycle) => cycle.arrows.contains(3));

    test('are both found', () {
      final cycles = reactionCycles(joined());

      expect(cycles, hasLength(2));
      final second = cycles.singleWhere((cycle) => cycle.arrows.contains(3));
      expect(second.arrows, [0, 3, 4]);
      expect(second.members, const [
        ItemRef.atom(6),
        ItemRef.atom(8),
        ItemRef.atom(10),
      ]);
      expect(second.steps, [
        CycleStep.inToOut,
        CycleStep.tailToHead,
        CycleStep.tailToHead,
      ]);
    });

    test('the one through the branches is made round', () {
      // Laid out first, as every change leaves a drawing, so arrow 0's
      // junction stays where Make Round finds it.
      final editor = editorWith(joined());
      editor.load(laidOutAttachedTexts(editor.document, editor.metrics));

      expect(editor.canMakeRound(second(editor)), isTrue);
      expect(editor.makeRound(second(editor)), isTrue);

      final cycle = second(editor);
      final middles = middlesOf(editor, cycle);
      for (var i = 0; i < 3; i++) {
        expect(
          middles[i].distanceTo(middles[(i + 1) % 3]),
          closeTo(middles[0].distanceTo(middles[1]), 1e-6),
        );
      }
      final arrow = editor.document.arrows[0]!;
      for (final (out, member) in [(false, 0), (true, 1)]) {
        expect(
          branchEnd(arrow, out: out)!.end.distanceTo(middles[member]),
          lessThan(2 * 14.4),
        );
      }
      final centre = middles.reduce((a, b) => a + b) * (1 / 3);
      final frame = branchFrame(ArrowPath(arrow), arrow.branchIn!);
      expect(
        frame.junction.distanceTo(centre),
        closeTo(middles[0].distanceTo(centre), 1e-6),
      );
      expect((frame.junction - centre).dot(frame.direction), closeTo(0, 1e-6));
      for (final out in [false, true]) {
        expect(
          branchEnd(arrow, out: out)!.end.distanceTo(centre),
          closeTo(middles[0].distanceTo(centre), 1e-6),
        );
      }
      expect(arrow.branchIn!.reach, isNull);
      expect(arrow.branchOut!.reach, isNull);
      expect(editor.canMakeRound(cycle), isFalse);
      expect(editor.cycleRadiusHandle(cycle, near: middles[0]), isNotNull);
      expect(reactionCycles(editor.document), hasLength(2));
    });

    test('the other made round carries this one along', () {
      final editor = editorWith(joined());
      editor.load(laidOutAttachedTexts(editor.document, editor.metrics));
      List<double> fromJunction() {
        final arrow = editor.document.arrows[0]!;
        final junction = branchFrame(
          ArrowPath(arrow),
          arrow.branchIn!,
        ).junction;
        return [
          for (final atom in [6, 8, 10])
            joinedItem(
              editor.document,
              ItemRef.atom(atom),
              editor.metrics,
            )!.middle.distanceTo(junction),
        ];
      }

      final before = fromJunction();
      final first = reactionCycles(
        editor.document,
      ).singleWhere((cycle) => !cycle.arrows.contains(3));

      expect(editor.makeRound(first), isTrue);

      final arrow = editor.document.arrows[0]!;
      expect(arrow.branchIn!.joins, const ItemRef.atom(6));
      expect(arrow.branchOut!.joins, const ItemRef.atom(8));
      for (final (i, distance) in fromJunction().indexed) {
        expect(distance, closeTo(before[i], 1e-6));
      }
    });
  });

  group('Make Round', () {
    test('spaces the members evenly on one circle, in their order', () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;

      expect(editor.makeRound(cycle), isTrue);

      final middles = middlesOf(editor, cycle);
      final centre = middles.reduce((a, b) => a + b) * (1 / 3);
      final radii = [for (final m in middles) m.distanceTo(centre)];
      for (final radius in radii) {
        expect(radius, closeTo(radii.first, 1e-6));
      }
      for (var i = 0; i < 3; i++) {
        expect(
          middles[i].distanceTo(middles[(i + 1) % 3]),
          closeTo(radii.first * math.sqrt(3), 1e-6),
        );
      }
    });

    test('makes the arrows arcs with their ends on that circle', () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;
      editor.makeRound(cycle);

      final middles = middlesOf(editor, cycle);
      final centre = middles.reduce((a, b) => a + b) * (1 / 3);
      final radius = middles.first.distanceTo(centre);
      for (final id in cycle.arrows) {
        final arrow = editor.document.arrows[id]!;
        expect(arrow.isStraight, isFalse);
        expect(arrow.tailAngle, closeTo(-arrow.headAngle, 1e-9));
        for (final end in [arrow.tail, arrow.head]) {
          expect(
            modelToPage(end).distanceTo(centre),
            closeTo(radius, 1e-6),
          );
        }
        final path = ArrowPath(arrow);
        // An arc bulging outward, its middle on the circle too.
        expect(path.middle.distanceTo(centre), closeTo(radius, 0.05));
      }
    });

    test('is done in one go with a caption under a member', () {
      final document = triangle();
      final editor = editorWith(
        Document(
          molecule: document.molecule,
          arrows: document.arrows,
          texts: {
            0: TextItem(
              [TextRun('C2H6')],
              position: pageToModel(const Point2(0, 20)),
              captionOf: 0,
            ),
          },
        ),
      );
      final cycle = reactionCycles(editor.document).single;

      editor.makeRound(cycle);

      expect(editor.canMakeRound(cycle), isFalse);
    });

    test('keeps the way the members run round', () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;
      double turn(List<Point2> m) => (m[1] - m[0]).cross(m[2] - m[0]);
      final before = turn(middlesOf(editor, cycle));

      editor.makeRound(cycle);

      expect(turn(middlesOf(editor, cycle)).sign, before.sign);
    });

    test('is one undo step, and greyed out once round', () {
      final editor = editorWith(triangle());
      final original = editor.document;
      final cycle = reactionCycles(original).single;

      expect(editor.canMakeRound(cycle), isTrue);
      editor.makeRound(cycle);
      expect(editor.canMakeRound(cycle), isFalse);
      expect(editor.makeRound(cycle), isFalse);

      editor.undo();
      expect(identical(editor.document, original), isTrue);
    });

    test('keeps an arc on the circle through what it joins as one moves', () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;
      editor.makeRound(cycle);
      final bend = editor.document.arrows[0]!.headAngle;

      // Drag the second ethane further out by its bond.
      final atoms = editor.document.molecule.atoms;
      final from =
          (modelToPage(atoms[2]!.position) +
              modelToPage(atoms[3]!.position)) *
          0.5;
      editor
        ..press(from)
        ..move(from + const Point2(20, 0))
        ..release(from + const Point2(20, 0));

      final arrow = editor.document.arrows[0]!;
      expect(arrow.headAngle, closeTo(bend, 1e-9));
      final [a, b, _] = middlesOf(editor, cycle);
      // On one circle through both middles: the tail, the head and both
      // middles are on a circle when the angles between them match.
      final tail = modelToPage(arrow.tail);
      final head = modelToPage(arrow.head);
      double angle(Point2 at, Point2 p, Point2 q) =>
          math.atan2((p - at).cross(q - at), (p - at).dot(q - at));
      expect(angle(tail, a, b), closeTo(angle(head, a, b), 1e-6));
    });
  });

  group('the radius handle', () {
    (Point2, double) circleOf(Editor editor, ReactionCycle cycle) {
      final middles = middlesOf(editor, cycle);
      final centre = middles.reduce((a, b) => a + b) * (1 / 3);
      return (centre, middles.first.distanceTo(centre));
    }

    /// Where a popup opened in the band would be: just inside the middle
    /// of arrow 0's arc.
    Point2 openedAt(Editor editor, ReactionCycle cycle) {
      final (centre, _) = circleOf(editor, cycle);
      final middle = ArrowPath(editor.document.arrows[0]!).middle;
      return middle + (centre - middle).unit * 8;
    }

    test('is there only once the cycle is round', () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;
      expect(
        editor.cycleRadiusHandle(cycle, near: const Point2(0, 0)),
        isNull,
      );

      editor.makeRound(cycle);

      final handle = editor.cycleRadiusHandle(
        cycle,
        near: openedAt(editor, cycle),
      )!;
      final (centre, radius) = circleOf(editor, cycle);
      expect(handle.distanceTo(centre), closeTo(radius, 1e-6));
      // Beside where the popup opened, on the arc there.
      final middle = ArrowPath(editor.document.arrows[0]!).middle;
      expect(handle.distanceTo(middle), lessThan(0.05));
    });

    test('dragged out, grows the circle evenly, in one undo step', () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;
      editor.makeRound(cycle);
      final round = editor.document;
      final (centre, radius) = circleOf(editor, cycle);
      final near = openedAt(editor, cycle);
      final handle = editor.cycleRadiusHandle(cycle, near: near)!;
      final out = (handle - centre).unit * 30;

      editor
        ..startResizingCycle(cycle, near, handle)
        ..resizeCycle(handle + out * 0.5)
        ..resizeCycle(handle + out)
        ..finishResizingCycle();

      final (newCentre, newRadius) = circleOf(editor, cycle);
      expect(newRadius, closeTo(radius + 30, 0.05));
      expect(newCentre.distanceTo(centre), lessThan(1e-6));
      final middles = middlesOf(editor, cycle);
      for (var i = 0; i < 3; i++) {
        expect(
          middles[i].distanceTo(middles[(i + 1) % 3]),
          closeTo(newRadius * math.sqrt(3), 1e-6),
        );
      }
      expect(editor.canMakeRound(cycle), isFalse);

      editor.undo();
      expect(identical(editor.document, round), isTrue);
    });

    test('dragged in, stops where the arcs would get too short', () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;
      editor.makeRound(cycle);
      final (centre, _) = circleOf(editor, cycle);
      final near = openedAt(editor, cycle);
      final handle = editor.cycleRadiusHandle(cycle, near: near)!;

      double radiusDraggedTo(Point2 to) {
        editor
          ..startResizingCycle(cycle, near, handle)
          ..resizeCycle(to);
        final (_, radius) = circleOf(editor, cycle);
        editor.cancelResizingCycle();
        return radius;
      }

      // Dragged further in than it can go, it stops at one size.
      final smallest = radiusDraggedTo(centre);
      expect(smallest, greaterThan(0));
      expect(
        radiusDraggedTo(centre + (handle - centre).unit * 5),
        closeTo(smallest, 1e-6),
      );

      editor
        ..startResizingCycle(cycle, near, handle)
        ..resizeCycle(centre)
        ..finishResizingCycle();
      for (final id in cycle.arrows) {
        final arrow = editor.document.arrows[id]!;
        expect(arrow.isStraight, isFalse);
        expect(
          ArrowPath(arrow).length,
          greaterThanOrEqualTo(ArrowLayout.minLength),
        );
      }
    });
  });

  group('keeping it round', () {
    (Point2, double) circleOf(Editor editor, ReactionCycle cycle) {
      final middles = middlesOf(editor, cycle);
      final centre = middles.reduce((a, b) => a + b) * (1 / 3);
      return (centre, middles.first.distanceTo(centre));
    }

    /// Drags the second ethane by its bond, by [offset] on the page.
    void dragSecond(Editor editor, Point2 offset) {
      final atoms = editor.document.molecule.atoms;
      final from =
          (modelToPage(atoms[2]!.position) +
              modelToPage(atoms[3]!.position)) *
          0.5;
      editor
        ..press(from)
        ..move(from + offset)
        ..release(from + offset);
    }

    test('a member dragged near its place snaps back into it', () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;
      editor.makeRound(cycle);
      final placed = middlesOf(editor, cycle);

      dragSecond(editor, const Point2(3, -2));

      final middles = middlesOf(editor, cycle);
      for (var i = 0; i < 3; i++) {
        expect(middles[i].distanceTo(placed[i]), lessThan(1e-6));
      }
      expect(editor.canMakeRound(cycle), isFalse);
    });

    test('a member dragged along the circle stays on it', () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;
      editor.makeRound(cycle);
      final (centre, radius) = circleOf(editor, cycle);
      final second = middlesOf(editor, cycle)[1];
      final along = (second - centre).unit.perpendicular * 20;

      dragSecond(editor, along);

      final moved = middlesOf(editor, cycle)[1];
      expect(moved.distanceTo(centre), closeTo(radius, 1e-6));
      expect(moved.distanceTo(second), greaterThan(15));
    });

    test('Shift turns it off', () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;
      editor.makeRound(cycle);
      final second = middlesOf(editor, cycle)[1];

      editor.snaps = false;
      dragSecond(editor, const Point2(3, -2));
      editor.snaps = true;

      final moved = middlesOf(editor, cycle)[1];
      expect(moved.distanceTo(second + const Point2(3, -2)), lessThan(1e-6));
    });

    test("a cycle that isn't round keeps no circle", () {
      final editor = editorWith(triangle());
      final cycle = reactionCycles(editor.document).single;

      dragSecond(editor, const Point2(3, -2));

      expect(editor.canMakeRound(cycle), isTrue);
    });

    test('a fourth member snaps into the place left for it', () {
      // Four ethanes round a square, the last pulled out of place.
      final editor = editorWith(
        Document(
          molecule: ethanes(const [
            Point2(0, 0),
            Point2(100, 0),
            Point2(100, 100),
            Point2(0, 100),
          ]),
          arrows: {
            0: joining(0, 2),
            1: joining(2, 4),
            2: joining(4, 6),
            3: joining(6, 0),
          },
        ),
      );
      final cycle = reactionCycles(editor.document).single;
      editor.makeRound(cycle);
      final placed = middlesOf(editor, cycle);

      final atoms = editor.document.molecule.atoms;
      final from =
          (modelToPage(atoms[6]!.position) +
              modelToPage(atoms[7]!.position)) *
          0.5;
      editor
        ..press(from)
        ..move(from + const Point2(-30, 10))
        ..release(from + const Point2(-30, 10));
      expect(
        middlesOf(editor, cycle)[3].distanceTo(placed[3]),
        greaterThan(20),
      );

      final pulled = middlesOf(editor, cycle)[3];
      final back = placed[3] - pulled + const Point2(2, 3);
      final at =
          (modelToPage(editor.document.molecule.atoms[6]!.position) +
              modelToPage(editor.document.molecule.atoms[7]!.position)) *
          0.5;
      editor
        ..press(at)
        ..move(at + back)
        ..release(at + back);

      expect(
        middlesOf(editor, cycle)[3].distanceTo(placed[3]),
        lessThan(1e-6),
      );
    });
  });

  group('the band', () {
    Editor round() {
      final editor = editorWith(triangle());
      editor.makeRound(reactionCycles(editor.document).single);
      return editor;
    }

    /// The middle of arrow 0's arc, [inward] towards the cycle's middle.
    Point2 alongArc(Editor editor, double inward) {
      final cycle = reactionCycles(editor.document).single;
      final middles = middlesOf(editor, cycle);
      final centre = middles.reduce((a, b) => a + b) * (1 / 3);
      final middle = ArrowPath(editor.document.arrows[0]!).middle;
      return middle + (centre - middle).unit * inward;
    }

    test('along the inside of its arrows opens its popup', () {
      final editor = round();

      expect(editor.cycleBandAt(alongArc(editor, 8)), isNotNull);
    });

    test('its middle and outside stay empty canvas', () {
      final editor = round();
      final cycle = reactionCycles(editor.document).single;
      final middles = middlesOf(editor, cycle);
      final centre = middles.reduce((a, b) => a + b) * (1 / 3);

      expect(editor.cycleBandAt(centre), isNull);
      expect(editor.cycleBandAt(alongArc(editor, -8)), isNull);
    });

    test('hovering there highlights the cycle', () {
      final editor = round();
      int highlights() => editor.drawing.whereType<BondHighlightOp>().length;
      final plain = highlights();

      editor.hover(alongArc(editor, 8));

      expect(highlights(), greaterThan(plain));
    });

    test('a click there places no atom', () {
      final editor = round();
      final atoms = editor.document.molecule.atoms.length;
      final at = alongArc(editor, 8);

      editor
        ..press(at)
        ..release(at);

      expect(editor.document.molecule.atoms, hasLength(atoms));
    });
  });
}
