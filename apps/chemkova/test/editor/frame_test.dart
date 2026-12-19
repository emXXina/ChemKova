// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/export_layout.dart';
import 'package:chemkova/src/editor/frames.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

final carbon = ChemicalElement.parse('C');

/// Ethane with its first atom at [at] on the page.
Molecule ethane(Point2 at) {
  var molecule = Molecule();
  final ids = <int>[];
  for (final x in [0.0, 14.4]) {
    final int id;
    (molecule, id) = molecule.addAtom(
      Atom(carbon, position: pageToModel(at + Point2(x, 0))),
    );
    ids.add(id);
  }
  (molecule, _) = molecule.addBond(Bond(ids[0], ids[1]));
  return molecule;
}

/// The A4 in Word frame centred on (300, 400), so its page runs from
/// (2.36, −20.945) to (597.64, 820.945), with ethane inside its text area
/// and a lone text outside the page.
Editor framedEthane() => Editor()
  ..load(
    Document(
      molecule: ethane(const Point2(200, 300)),
      texts: {
        0: TextItem(
          const [TextRun('outside')],
          position: pageToModel(const Point2(700, 300)),
        ),
      },
      frames: {
        0: FramePresets.placed(FramePresets.a4InWord, const Point2(300, 400)),
      },
    ),
  );

void expectPage(Point2 actual, Point2 expected) {
  expect(actual.x, closeTo(expected.x, 1e-6));
  expect(actual.y, closeTo(expected.y, 1e-6));
}

Frame frameOf(Editor editor) => editor.document.frames.values.single;

Point2 atomAt(Editor editor, int id) =>
    modelToPage(editor.molecule.atoms[id]!.position);

/// The middle of the frame's top edge.
const topEdgeY = 400 - 841.89 / 2;
const topEdge = Point2(300, topEdgeY);

void main() {
  group('geometry', () {
    test('a preset is placed centred, with its text area inside', () {
      final frame = FramePresets.placed(
        FramePresets.a4InWord,
        const Point2(300, 400),
      );
      final page = framePageBox(frame);
      expectPage(page.topLeft, const Point2(300 - 595.28 / 2, topEdgeY));
      expectPage(page.bottomRight, const Point2(300 + 595.28 / 2, 820.945));
      final text = frameTextBox(frame);
      expectPage(text.topLeft, const Point2(300 - 595.28 / 2 + 72, 51.055));
      expectPage(frameCutBox(frame).topLeft, text.topLeft);
      expectPage(frameCutBox(frame).bottomRight, text.bottomRight);
      expect(frame.name, 'A4 in Word');
      expect(frame.cutAtTextArea, isTrue);
      final bare = FramePresets.placed(FramePresets.a4Page, const Point2(0, 0));
      expectPage(frameCutBox(bare).topLeft, framePageBox(bare).topLeft);
    });

    test('names the standard sizes, portrait and landscape', () {
      expect(PageSizes.nameOf(595.28, 841.89), 'A4');
      expect(PageSizes.nameOf(841.89, 595.28), 'A4 landscape');
      expect(PageSizes.nameOf(612, 792), 'Letter');
      expect(PageSizes.nameOf(147.4, 209.76), 'A8');
      expect(PageSizes.nameOf(2383.94, 1683.78), 'A1 landscape');
      expect(PageSizes.nameOf(500, 500), isNull);
    });

    test('finds a frame by either edge, the last drawn first', () {
      final document = Document(
        frames: {
          0: FramePresets.placed(FramePresets.a4InWord, const Point2(300, 400)),
        },
      );
      expect(frameUnder(document, topEdge), 0);
      expect(frameUnder(document, const Point2(300, 51.055)), 0);
      expect(frameUnder(document, const Point2(300, 400)), isNull);
      expect(frameUnder(document, const Point2(300, 30)), isNull);
      final (two, id) = document.addFrame(
        FramePresets.placed(FramePresets.a4Page, const Point2(300, 400)),
      );
      expect(frameUnder(two, topEdge), id);
    });

    test('resizing follows the handle, snaps to named sizes and names', () {
      final frame = FramePresets.placed(
        FramePresets.custom,
        const Point2(300, 400),
      );
      final page = framePageBox(frame);
      final right = FrameHandle.right.on(page);
      final widened = frameResized(
        frame,
        FrameHandle.right,
        right + const Point2(100, 0),
        snapDistance: 4,
      );
      expectPage(framePageBox(widened).topLeft, page.topLeft);
      expect(widened.width, closeTo(frame.width + 100, 1e-6));
      expect(widened.height, closeTo(frame.height, 1e-6));
      expect(widened.name, isNull);

      // 3 pt short of A4's width snaps to it, whatever the height; the
      // name needs both.
      final wide = frameResized(
        frame,
        FrameHandle.right,
        right + Point2(595.28 - frame.width - 3, 0),
        snapDistance: 4,
      );
      expect(wide.width, closeTo(595.28, 1e-6));
      expect(wide.name, isNull);
      final tall = frame.copyWith(height: 841.89);
      final nearRight =
          FrameHandle.right.on(framePageBox(tall)) +
          Point2(595.28 - tall.width - 3, 0);
      final nearA4 = frameResized(
        tall,
        FrameHandle.right,
        nearRight,
        snapDistance: 4,
      );
      expect(nearA4.width, closeTo(595.28, 1e-6));
      expect(nearA4.name, 'A4');
      final unsnapped = frameResized(tall, FrameHandle.right, nearRight);
      expect(unsnapped.width, closeTo(592.28, 1e-6));
      expect(unsnapped.name, isNull);
    });

    test('a corner handle moves two sides, and the text area keeps room', () {
      final frame = FramePresets.placed(
        FramePresets.a4InWord,
        const Point2(300, 400),
      );
      final page = framePageBox(frame);
      final squashed = frameResized(
        frame,
        FrameHandle.topLeft,
        page.bottomRight,
      );
      expect(squashed.width, closeTo(144 + FrameLayout.minTextSize, 1e-6));
      expect(squashed.height, closeTo(144 + FrameLayout.minTextSize, 1e-6));
      expectPage(framePageBox(squashed).bottomRight, page.bottomRight);
    });

    test('turning swaps the sides and turns the margins along', () {
      final frame = Frame(
        topLeft: const Point2(0, 0),
        width: 500,
        height: 700,
        margins: const FrameMargins(left: 10, top: 20, right: 30, bottom: 40),
        name: 'A4 in Word',
      );
      final turned = frameTurned(frame);
      expect(turned.width, 700);
      expect(turned.height, 500);
      expect(
        turned.margins,
        const FrameMargins(left: 20, top: 30, right: 40, bottom: 10),
      );
    });

    test('a margin line is found inside the page edge, which wins', () {
      final frame = FramePresets.placed(
        FramePresets.a4InWord,
        const Point2(300, 400),
      );
      // The text area's left line, x = 74.36, halfway down.
      expect(frameMarginAt(frame, const Point2(74.36, 400)), FrameSide.left);
      expect(frameMarginAt(frame, const Point2(300, 51.055)), FrameSide.top);
      expect(frameMarginAt(frame, const Point2(525.64, 400)), FrameSide.right);
      expect(frameMarginAt(frame, const Point2(300, 748.9)), FrameSide.bottom);
      expect(frameMarginAt(frame, const Point2(300, 400)), isNull);
      expect(frameMarginAt(frame, topEdge), isNull);
      final bare = FramePresets.placed(FramePresets.a4Page, const Point2(0, 0));
      expect(frameMarginAt(bare, const Point2(0, 100)), isNull);
    });

    test('a dragged margin follows the pointer and snaps to common ones', () {
      final frame = FramePresets.placed(
        FramePresets.a4InWord,
        const Point2(300, 400),
      );
      final page = framePageBox(frame);
      final free = frameWithMarginDragged(
        frame,
        FrameSide.left,
        Point2(page.topLeft.x + 100, 400),
      );
      expect(free.margins.left, closeTo(100, 1e-6));
      expect(free.margins.right, 72);
      // 3 pt off Word's Narrow snaps to it; the opposite margin counts too.
      final narrow = frameWithMarginDragged(
        frame,
        FrameSide.left,
        Point2(page.topLeft.x + 39, 400),
        snapDistance: 4,
      );
      expect(narrow.margins.left, 36);
      final matched = frameWithMarginDragged(
        free,
        FrameSide.left,
        Point2(page.topLeft.x + 70, 400),
        snapDistance: 4,
      );
      expect(matched.margins.left, 72);
      // Never past the opposite margin's room, nor below nothing.
      final squeezed = frameWithMarginDragged(
        frame,
        FrameSide.left,
        Point2(page.bottomRight.x, 400),
      );
      expect(
        squeezed.margins.left,
        closeTo(595.28 - 72 - FrameLayout.minTextSize, 1e-6),
      );
      final none = frameWithMarginDragged(
        frame,
        FrameSide.top,
        Point2(300, page.topLeft.y - 50),
      );
      expect(none.margins.top, 0);
    });

    test('readouts show the size and margins in the frame\'s unit', () {
      final frame = FramePresets.placed(
        FramePresets.a4InWord,
        const Point2(300, 400),
      );
      // A named size names both readouts whole.
      expect(widthReadout(frame), '210 mm · A4');
      expect(heightReadout(frame), '297 mm · A4');
      expect(widthReadout(frameTurned(frame)), '297 mm · A4 landscape');
      expect(marginReadout(frame, FrameSide.left), 'Left 25.4 mm · Normal');
      final inches = frame.copyWith(
        unit: FrameUnit.inch,
        width: 500,
        margins: const FrameMargins.all(54),
      );
      expect(widthReadout(inches), '6.94 in');
      // A height of 297 mm is A4's and A3's width.
      expect(heightReadout(inches), '11.69 in · A4 / A3 landscape');
      expect(marginReadout(inches, FrameSide.top), 'Top 0.75 in · Moderate');
      // A width of 148 mm is A5's and A6's height; a height of 8.5 inches
      // is only Letter's width.
      expect(
        widthReadout(frame.copyWith(width: 419.53, height: 500)),
        '148 mm · A5 / A6 landscape',
      );
      expect(
        heightReadout(frame.copyWith(height: 612)),
        '215.9 mm · Letter landscape',
      );
      // The width reads along a horizontal edge, the height beside a
      // vertical one: a corner shows both at its own edges, a side handle
      // only what it changes, at the bottom or right.
      final both = resizeReadouts(frame, FrameHandle.topLeft);
      expect(both.map((op) => op.side), [ReadoutSide.top, ReadoutSide.left]);
      expectPage(both.first.at, const Point2(300, topEdgeY));
      final right = resizeReadouts(frame, FrameHandle.right).single;
      expect(right.text, '210 mm · A4');
      expect(right.side, ReadoutSide.bottom);
      final top = resizeReadouts(frame, FrameHandle.top).single;
      expect(top.text, '297 mm · A4');
      expect(top.side, ReadoutSide.right);
      final margin = marginReadoutOp(frame, FrameSide.left);
      expect(margin.side, ReadoutSide.left);
      expectPage(margin.at, const Point2(74.36, 400));
    });

    test('exports leave frames out', () {
      final editor = framedEthane();
      expect(editor.drawing.whereType<FrameOp>(), hasLength(1));
      expect(editor.exportDrawing.whereType<FrameOp>(), isEmpty);
      final layout = ExportLayout(
        editor.drawing.whereType<FrameOp>().toList(),
        estimateSpanWidth,
      );
      expect(layout.ops, isEmpty);
    });

    test('cut at a frame, exports take its cutting edge as their box', () {
      final editor = framedEthane();
      final layout = ExportLayout(
        editor.exportDrawing,
        estimateSpanWidth,
        cutAt: frameCutBox(frameOf(editor)),
      );

      // The text area of A4 in Word, without the usual margin around it.
      expect(layout.left, closeTo(2.36 + 72, 1e-6));
      expect(layout.top, closeTo(-20.945 + 72, 1e-6));
      expect(layout.width, closeTo(595.28 - 144, 1e-6));
      expect(layout.height, closeTo(841.89 - 144, 1e-6));
      expect(layout.cut, isNotNull);
      // The bond inside stays, the text outside the page goes.
      expect(layout.ops.whereType<LineOp>(), hasLength(1));
      expect(layout.ops.whereType<LabelOp>(), isEmpty);
    });

    test('frames come in reading order, a row at a time', () {
      Frame at(double x, double y, String name) => Frame(
        topLeft: pageToModel(Point2(x, y)),
        width: 100,
        height: 100,
        name: name,
      );
      // Added out of order: B starts lower than A but overlaps it in
      // height, so they make a row; C is below both.
      final document = Document(
        molecule: Molecule(),
        frames: {0: at(0, 200, 'C'), 1: at(150, 10, 'B'), 2: at(0, 0, 'A')},
      );

      expect(framesInReadingOrder(document).map((f) => f.name), [
        'A',
        'B',
        'C',
      ]);
      final cuts = frameCutBoxes(document);
      expect(cuts, hasLength(3));
      expectPage(cuts[1].topLeft, const Point2(150, 10));
    });
  });

  group('adding', () {
    test('goes around the drawing, its text area at its corner', () {
      final editor = Editor()
        ..load(Document(molecule: ethane(const Point2(200, 300))))
        ..selectAll();
      final drawing = editor.selectionBounds!;
      editor.clearSelection();
      final id = editor.addFrame(FramePresets.a4InWord);
      final frame = editor.document.frames[id]!;
      expectPage(frameTextBox(frame).topLeft, drawing.topLeft);
      expect(frame.width, 595.28);
      expect(frame.name, 'A4 in Word');
      expect(editor.hasSelection, isFalse);
      editor.undo();
      expect(editor.document.frames, isEmpty);
    });

    test('goes around the selection when there is one', () {
      final editor = Editor()
        ..load(Document(molecule: ethane(const Point2(200, 300))))
        ..select(atoms: {1});
      final atom = editor.selectionBounds!;
      final id = editor.addFrame(FramePresets.a4Page);
      final page = framePageBox(editor.document.frames[id]!);
      expectPage(page.topLeft, atom.topLeft);
    });

    test('goes beside the last frame once everything is framed', () {
      final editor = framedEthane()
        ..deleteText(0);
      final id = editor.addFrame(FramePresets.custom);
      final page = framePageBox(editor.document.frames[id]!);
      expectPage(
        page.topLeft,
        Point2(300 + 595.28 / 2 + FrameLayout.gap, topEdgeY),
      );
    });

    test('an empty drawing gets it at the page\'s origin out of a view', () {
      final editor = Editor()..load(Document());
      final id = editor.addFrame(FramePresets.a4Page);
      expectPage(
        framePageBox(editor.document.frames[id]!).topLeft,
        const Point2(0, 0),
      );
    });
  });

  group('editing', () {
    test('dragging an edge moves the frame alone', () {
      final editor = framedEthane();
      editor
        ..press(topEdge)
        ..move(topEdge + const Point2(20, 20))
        ..release(topEdge + const Point2(20, 20));
      expectPage(
        framePageBox(frameOf(editor)).topLeft,
        const Point2(300 - 595.28 / 2 + 20, topEdgeY + 20),
      );
      expectPage(atomAt(editor, 0), const Point2(200, 300));
      expect(editor.hasSelection, isFalse);
      editor.undo();
      expectPage(
        framePageBox(frameOf(editor)).topLeft,
        const Point2(300 - 595.28 / 2, topEdgeY),
      );
    });

    test('selected with its contents, it drags them along', () {
      final editor = framedEthane()..selectFrameWithContents(0);
      editor
        ..press(topEdge)
        ..move(topEdge + const Point2(20, 20))
        ..release(topEdge + const Point2(20, 20));
      expectPage(
        framePageBox(frameOf(editor)).topLeft,
        const Point2(300 - 595.28 / 2 + 20, topEdgeY + 20),
      );
      expectPage(atomAt(editor, 0), const Point2(220, 320));
      // The text outside the page stays.
      expectPage(
        modelToPage(editor.document.texts[0]!.position),
        const Point2(700, 300),
      );
      expect(editor.selectedFrameIds, {0});
    });

    test('Select takes the frame with its contents, Delete leaves them', () {
      final editor = framedEthane()..selectFrameWithContents(0);
      expect(editor.selectedFrameIds, {0});
      expect(editor.selectedAtomIds, {0, 1});
      expect(editor.selectedTextIds, isEmpty);
      final bounds = editor.selectionBounds!;
      expectPage(bounds.topLeft, const Point2(300 - 595.28 / 2, topEdgeY));

      editor
        ..clearSelection()
        ..deleteFrame(0);
      expect(editor.document.frames, isEmpty);
      expect(editor.molecule.atoms, hasLength(2));
    });

    test('a rectangle around a frame selects it, Shift+click toggles it', () {
      final editor = framedEthane();
      editor
        ..press(const Point2(-50, -50))
        ..move(const Point2(650, 900))
        ..release(const Point2(650, 900));
      expect(editor.selectedFrameIds, {0});
      expect(editor.selectedAtomIds, {0, 1});

      editor
        ..clearSelection()
        ..extendsSelection = true
        ..press(topEdge)
        ..release(topEdge);
      expect(editor.selectedFrameIds, {0});
      expect(editor.hasSelection, isTrue);
      editor
        ..press(topEdge)
        ..release(topEdge);
      expect(editor.selectedFrameIds, isEmpty);
      expect(editor.hasSelection, isFalse);
    });

    test('the selection moves its frames, nudged or dragged', () {
      final editor = framedEthane()..selectFrameWithContents(0);
      editor.nudgeSelection(const Point2(10, 0));
      expectPage(
        framePageBox(frameOf(editor)).topLeft,
        const Point2(300 - 595.28 / 2 + 10, topEdgeY),
      );
      expectPage(atomAt(editor, 0), const Point2(210, 300));
      editor.deleteSelection();
      expect(editor.document.frames, isEmpty);
      expect(editor.molecule.atoms, isEmpty);
    });

    test('copying takes frames along, and pasting places them', () {
      final editor = framedEthane()..selectFrameWithContents(0);
      final copied = editor.selectedPart!;
      expect(copied.frames, hasLength(1));
      expect(copied.molecule.atoms, hasLength(2));

      final onto = Editor()..load(Document());
      expect(onto.paste(copied, at: const Point2(300, 400)), isTrue);
      expect(onto.document.frames, hasLength(1));
      expect(onto.selectedFrameIds, hasLength(1));
      expect(onto.molecule.atoms, hasLength(2));
      final page = framePageBox(onto.document.frames.values.single);
      expect(page.bottomRight.x - page.topLeft.x, closeTo(595.28, 1e-6));
    });

    test('dragging a margin and editing in the dialog are one undo step each',
        () {
      final editor = framedEthane();
      expect(
        editor.frameMarginUnder(const Point2(74.36, 400)),
        (frameId: 0, side: FrameSide.left),
      );
      editor
        ..startDraggingMargin(0, FrameSide.left)
        ..dragMargin(const Point2(2.36 + 100, 400));
      expect(frameOf(editor).margins.left, closeTo(100, 1e-6));
      expect(editor.drawing.whereType<ReadoutOp>().single.text,
          'Left 35.3 mm');
      editor.finishPreview();
      expect(editor.drawing.whereType<ReadoutOp>(), isEmpty);
      editor.undo();
      expect(frameOf(editor).margins.left, 72);

      editor
        ..startEditingFrame(0)
        ..previewFrame(frameOf(editor).copyWith(width: 500))
        ..previewFrame(frameOf(editor).copyWith(width: 400));
      expect(frameOf(editor).width, 400);
      editor.finishPreview();
      editor.undo();
      expect(frameOf(editor).width, closeTo(595.28, 1e-6));
      editor
        ..startEditingFrame(0)
        ..previewFrame(frameOf(editor).copyWith(width: 300))
        ..cancelPreview();
      expect(frameOf(editor).width, closeTo(595.28, 1e-6));
    });

    test('resizing by a handle is one undo step', () {
      final editor = framedEthane();
      final handle = editor.frameHandleOf(0, topEdge);
      expect(handle, FrameHandle.top);
      expect(editor.frameHandleOf(0, const Point2(300, 400)), isNull);
      editor
        ..startResizingFrame(0, FrameHandle.top)
        ..resizeFrame(topEdge + const Point2(0, -100))
        ..finishPreview();
      expect(frameOf(editor).height, closeTo(941.89, 1e-6));
      expect(frameOf(editor).name, isNull);
      // A4 to A5 landscape by the bottom edge alone, within 10 px.
      final top = framePageBox(frameOf(editor)).topLeft.y;
      editor
        ..startResizingFrame(0, FrameHandle.bottom)
        ..resizeFrame(Point2(300, top + 419.53 + 3))
        ..finishPreview();
      expect(frameOf(editor).height, closeTo(419.53, 1e-6));
      expect(frameOf(editor).name, 'A5 landscape');
      editor.undo();
      expect(frameOf(editor).height, closeTo(941.89, 1e-6));
      editor.undo();
      expect(frameOf(editor).height, closeTo(841.89, 1e-6));
    });

    test('a template of a frame alone is dragged in by its page, and one '
        'with a structure takes its frame along', () {
      final frame = FramePresets.placed(
        FramePresets.a4InWord,
        const Point2(300, 400),
      );
      final editor = Editor()
        ..dragTemplate(Document(frames: {0: frame}), const Point2(200, 200))
        ..dragTemplate(Document(frames: {0: frame}), const Point2(260, 230));
      expect(editor.dropTemplate(), isTrue);
      final page = framePageBox(frameOf(editor));
      final middle = (page.topLeft + page.bottomRight) * 0.5;
      expect(middle.x, closeTo(260, 1e-6));
      expect(middle.y, closeTo(230, 1e-6));
      editor.undo();
      expect(editor.document.frames, isEmpty);

      final both = Document(
        molecule: ethane(const Point2(300, 400)),
        frames: {0: frame},
      );
      editor
        ..snaps = false
        ..dragTemplate(both, const Point2(200, 200))
        ..dragTemplate(both, const Point2(260, 230))
        ..dropTemplate();
      final moved = framePageBox(frameOf(editor));
      expect((moved.topLeft + moved.bottomRight).x / 2, closeTo(260, 1e-6));
      final atom = modelToPage(editor.molecule.atoms.values.first.position);
      expect(atom.x, closeTo(260, 20));
    });

    test('a handle or margin let go where it was adds no undo step', () {
      final editor = framedEthane();
      final saved = editor.document;
      final frame = frameOf(editor);
      editor
        ..startResizingFrame(0, FrameHandle.top)
        ..finishPreview()
        ..startEditingFrame(0)
        ..previewFrame(frame.copyWith(width: 300))
        ..previewFrame(frame.copyWith())
        ..finishPreview()
        ..updateFrame(0, frame.copyWith());

      expect(editor.canUndo, isFalse);
      expect(editor.document, same(saved));
    });

    test('undo while a handle is dragged puts the frame back, with nothing '
        'to redo', () {
      final editor = framedEthane();
      final saved = editor.document;
      editor
        ..startResizingFrame(0, FrameHandle.top)
        ..resizeFrame(topEdge + const Point2(0, -100))
        ..undo();

      expect(editor.document, same(saved));
      expect(editor.canRedo, isFalse);
      editor
        ..resizeFrame(topEdge + const Point2(0, -50))
        ..finishPreview();
      expect(editor.document, same(saved));
    });

    test('another change while a handle is dragged keeps the drag as a step '
        'before it', () {
      final editor = framedEthane();
      final saved = editor.document;
      editor
        ..startResizingFrame(0, FrameHandle.top)
        ..resizeFrame(topEdge + const Point2(0, -100));
      final resized = editor.document;
      editor.deleteFrame(0);

      expect(editor.hasPreview, isFalse);
      editor.undo();
      expect(editor.document, same(resized));
      editor.undo();
      expect(editor.document, same(saved));
    });
  });

  group('aligning and distributing', () {
    // The A4 in Word frame's text area.
    const left = 2.36 + 72;
    const right = 597.64 - 72;
    const top = topEdgeY + 72;
    const bottom = topEdgeY + 841.89 - 72;
    const inset = bareAtomHalfSize + HighlightLayout.padding;

    /// Ethanes with their first atoms at [ats], ids 2i and 2i + 1, inside
    /// the frame of [framedEthane], with the frame and all of them selected.
    Editor framedEthanes(
      List<Point2> ats, {
      Map<int, Arrow> arrows = const {},
    }) {
      var molecule = Molecule();
      for (final at in ats) {
        final ids = <int>[];
        for (final x in [0.0, 14.4]) {
          final int id;
          (molecule, id) = molecule.addAtom(
            Atom(carbon, position: pageToModel(at + Point2(x, 0))),
          );
          ids.add(id);
        }
        (molecule, _) = molecule.addBond(Bond(ids[0], ids[1]));
      }
      return Editor()
        ..load(
          Document(
            molecule: molecule,
            arrows: arrows,
            frames: {
              0: FramePresets.placed(
                FramePresets.a4InWord,
                const Point2(300, 400),
              ),
            },
          ),
        )
        ..select(atoms: molecule.atoms.keys.toSet(), frames: {0});
    }

    test('Align needs one item with a frame, and lines it up with the text '
        'area, the frame staying', () {
      final editor = framedEthane()..selectFrameWithContents(0);
      expect(editor.canAlignSelection, isTrue);
      expect(editor.canDistributeSelection, isFalse);
      final before = editor.document;

      expect(editor.alignSelection(ItemAlignment.left), isTrue);
      expectPage(atomAt(editor, 0), const Point2(left + inset, 300));
      editor.alignSelection(ItemAlignment.right);
      expectPage(atomAt(editor, 1), const Point2(right - inset, 300));
      editor.alignSelection(ItemAlignment.centre);
      expect(
        (atomAt(editor, 0).x + atomAt(editor, 1).x) / 2,
        closeTo(300, 1e-6),
      );
      editor.alignSelection(ItemAlignment.top);
      expectPage(atomAt(editor, 0), const Point2(300 - 7.2, top + inset));
      editor.alignSelection(ItemAlignment.bottom);
      expectPage(atomAt(editor, 0), const Point2(300 - 7.2, bottom - inset));
      editor.alignSelection(ItemAlignment.middle);
      expectPage(atomAt(editor, 0), const Point2(300 - 7.2, 400));
      expectPage(
        framePageBox(frameOf(editor)).topLeft,
        const Point2(2.36, topEdgeY),
      );

      for (var i = 0; i < 6; i++) {
        editor.undo();
      }
      expect(editor.document, same(before));
    });

    test('a frame alone gives Align nothing to line up', () {
      final editor = framedEthane()..select(frames: {0});
      expect(editor.canAlignSelection, isFalse);
      expect(editor.alignSelection(ItemAlignment.left), isFalse);
    });

    test('Distribute spreads a row across the text area, the gaps at the '
        'margins equal to the rest', () {
      final editor = framedEthanes(const [Point2(100, 300), Point2(400, 300)]);
      expect(editor.canDistributeSelection, isTrue);

      expect(editor.distributeSelection(horizontally: true), isTrue);
      const width = 14.4 + 2 * bareAtomHalfSize;
      const gap = (right - left - 2 * width) / 3;
      expectPage(
        atomAt(editor, 0),
        const Point2(left + gap + bareAtomHalfSize, 300),
      );
      expectPage(
        atomAt(editor, 2),
        const Point2(left + 2 * gap + width + bareAtomHalfSize, 300),
      );
      expect(
        atomAt(editor, 3).x + bareAtomHalfSize + gap,
        closeTo(right, 1e-6),
      );
    });

    test('and down a column', () {
      final editor = framedEthanes(const [Point2(200, 100), Point2(200, 500)]);

      expect(editor.distributeSelection(horizontally: false), isTrue);
      const height = 2 * bareAtomHalfSize;
      const gap = (bottom - top - 2 * height) / 3;
      expectPage(
        atomAt(editor, 0),
        const Point2(200, top + gap + bareAtomHalfSize),
      );
      expectPage(
        atomAt(editor, 2),
        const Point2(200, top + 2 * gap + height + bareAtomHalfSize),
      );
    });

    test('a reaction reaches from margin to margin, its arrow taking the '
        'rest', () {
      final editor = framedEthanes(
        const [Point2(100, 300), Point2(300, 300)],
        arrows: {
          0: Arrow(
            pageToModel(const Point2(130, 300)),
            pageToModel(const Point2(280, 300)),
            fromItems: const [ItemRef.atom(0)],
            toItems: const [ItemRef.atom(2)],
          ),
        },
      );

      expect(editor.distributeSelection(horizontally: true), isTrue);
      expect(editor.distributeSelection(horizontally: true), isFalse);
      expectPage(atomAt(editor, 0), const Point2(left + bareAtomHalfSize, 300));
      expectPage(
        atomAt(editor, 3),
        const Point2(right - bareAtomHalfSize, 300),
      );
      final arrow = editor.document.arrows[0]!;
      expect(modelToPage(arrow.tail).x, greaterThan(left + 14.4));
      expect(modelToPage(arrow.head).x, lessThan(right - 14.4));
      expect(
        modelToPage(arrow.head).x - modelToPage(arrow.tail).x,
        greaterThan(300),
      );
    });

    test('a level reaction spread down leaves its arrows out, so pressing '
        'again changes nothing', () {
      Arrow between(int from, int to, double tail, double head) => Arrow(
        pageToModel(Point2(tail, 300)),
        pageToModel(Point2(head, 300)),
        fromItems: [ItemRef.atom(from)],
        toItems: [ItemRef.atom(to)],
      );
      final editor = framedEthanes(
        const [Point2(100, 300), Point2(250, 301), Point2(400, 302)],
        arrows: {0: between(0, 2, 130, 230), 1: between(2, 4, 280, 380)},
      );

      expect(editor.distributeSelection(horizontally: false), isTrue);
      const height = 2 * bareAtomHalfSize;
      const gap = (bottom - top - 3 * height) / 4;
      expect(atomAt(editor, 0).y, closeTo(top + gap + bareAtomHalfSize, 1e-6));
      expect(
        atomAt(editor, 2).y,
        closeTo(top + 2 * gap + height + bareAtomHalfSize, 1e-6),
      );
      expect(
        atomAt(editor, 4).y,
        closeTo(bottom - gap - bareAtomHalfSize, 1e-6),
      );
      expect(atomAt(editor, 0).x, closeTo(100, 1e-6));
      final after = editor.document;

      expect(editor.distributeSelection(horizontally: false), isFalse);
      expect(editor.document, same(after));
    });
  });
}
