// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'view.dart';

/// How frames are drawn and grabbed. They're guides on screen, not part of
/// the drawing, so ACS style has nothing to say about them.
abstract final class FrameLayout {
  /// Both edges' lines; the one that only guides is dashed, [dash] on and
  /// off.
  static const lineWidth = 0.5;
  static const dash = 3.0;

  /// How far from either line a press still counts as on the frame, as a
  /// bracket's band does.
  static const bandWidth = 6.0;

  /// The resize handles at the page's corners and the middles of its
  /// edges, as large as an arrow's end handles.
  static const handleRadius = 2.5;

  /// How near a press grabs a handle.
  static const handleReach = 5.0;

  /// The name's letters at the top left corner of the page.
  static const nameSize = 6.0;
  static const nameInset = 3.0;

  /// A frame can't be dragged smaller than this, inside its margins.
  static const minTextSize = 2 * 14.4;

  /// Between a new frame and the last one, when everything is framed
  /// already.
  static const gap = 2 * 14.4;

  /// The margins a dragged margin snaps to, in points: none, Word's Narrow
  /// (½ inch), Moderate (¾ inch) and Normal (1 inch), 2 cm and 3 cm.
  static const marginSnaps = [
    (points: 0.0, name: null),
    (points: 36.0, name: 'Narrow'),
    (points: 54.0, name: 'Moderate'),
    (points: 72 / 2.54 * 2, name: null),
    (points: 72.0, name: 'Normal'),
    (points: 72 / 2.54 * 3, name: null),
  ];

  /// The name of a margin of [points], such as Normal, or null.
  static String? marginName(double points) {
    for (final snap in marginSnaps) {
      if (snap.name != null && (points - snap.points).abs() < 0.5) {
        return snap.name;
      }
    }
    return null;
  }

  /// How near a dragged edge snaps to a named size's width or height, in
  /// screen pixels, so it's as easy zoomed out, where a whole page fits
  /// the screen, as zoomed in.
  static const snapPixels = 10.0;
}

/// ISO and US page sizes in points, portrait, for naming frames and
/// snapping them while they're resized: A1 to A8, the large ones for
/// posters, the small ones for study cards, and Letter.
abstract final class PageSizes {
  static const a1 = (name: 'A1', width: 1683.78, height: 2383.94);
  static const a2 = (name: 'A2', width: 1190.55, height: 1683.78);
  static const a3 = (name: 'A3', width: 841.89, height: 1190.55);
  static const a4 = (name: 'A4', width: 595.28, height: 841.89);
  static const a5 = (name: 'A5', width: 419.53, height: 595.28);
  static const a6 = (name: 'A6', width: 297.64, height: 419.53);
  static const a7 = (name: 'A7', width: 209.76, height: 297.64);
  static const a8 = (name: 'A8', width: 147.4, height: 209.76);
  static const letter = (name: 'Letter', width: 612.0, height: 792.0);

  /// PowerPoint's widescreen slide, 13.333 by 7.5 inches, the other place
  /// drawings go; landscape by nature.
  static const slide = (name: 'Slide 16:9', width: 960.0, height: 540.0);

  static const all = [a1, a2, a3, a4, a5, a6, a7, a8, letter, slide];

  /// Word's Normal margins: 2.54 cm, exactly an inch.
  static const wordMargin = 72.0;

  /// The name of a page of [width] by [height] points, such as "A4" or
  /// "A4 landscape", or null for any other size.
  static String? nameOf(double width, double height) {
    for (final size in all) {
      if (_near(width, size.width) && _near(height, size.height)) {
        return size.name;
      }
      if (_near(width, size.height) && _near(height, size.width)) {
        return '${size.name} landscape';
      }
    }
    return null;
  }

  /// The names of the page sizes a side of [length] points belongs to, as
  /// a width or a height: a width of 210 mm is A4's, and A5's height, so
  /// it gives "A4" and "A5 landscape"; a height of 8.5 inches only
  /// Letter's width, so "Letter landscape". Empty for any other length.
  static List<String> namesOfSide(double length, {required bool width}) => [
    for (final size in all)
      if (_near(length, width ? size.width : size.height)) size.name,
    for (final size in all)
      if (_near(length, width ? size.height : size.width))
        '${size.name} landscape',
  ];

  static bool _near(double a, double b) => (a - b).abs() < 0.5;
}

/// A frame as File → Add Frame adds it, before it's placed.
typedef FramePreset = ({
  String name,
  double width,
  double height,
  FrameMargins margins,
  bool cutAtTextArea,
  FrameUnit unit,
});

/// The frames File → Add Frame offers: an A4 page with Word's margins, cut
/// at the text area, as that's what's pasted into Word; a bare A4 page;
/// and a custom one, the size of A4 in Word's text area, to drag to size.
abstract final class FramePresets {
  static const a4InWord = (
    name: 'A4 in Word',
    width: 595.28,
    height: 841.89,
    margins: FrameMargins.all(PageSizes.wordMargin),
    cutAtTextArea: true,
    unit: FrameUnit.mm,
  );

  static const a4Page = (
    name: 'A4 page',
    width: 595.28,
    height: 841.89,
    margins: FrameMargins.none,
    cutAtTextArea: false,
    unit: FrameUnit.mm,
  );

  static const custom = (
    name: 'Custom',
    width: 595.28 - 2 * PageSizes.wordMargin,
    height: 841.89 - 2 * PageSizes.wordMargin,
    margins: FrameMargins.none,
    cutAtTextArea: false,
    unit: FrameUnit.mm,
  );

  static const builtIn = [a4InWord, a4Page, custom];

  /// [frame]'s size, margins, cutting edge and unit as a preset, to add
  /// the next custom frame as the last one was made, or called [name] to
  /// save it.
  static FramePreset of(Frame frame, {String? name}) => (
    name: name ?? custom.name,
    width: frame.width,
    height: frame.height,
    margins: frame.margins,
    cutAtTextArea: frame.cutAtTextArea,
    unit: frame.unit,
  );

  /// [preset] as a frame whose page is centred on [centre], on the page.
  static Frame placed(FramePreset preset, Point2 centre) => at(
    preset,
    Point2(centre.x - preset.width / 2, centre.y - preset.height / 2),
  );

  /// [preset] as a frame whose page's top left corner is at [topLeft], on
  /// the page.
  static Frame at(FramePreset preset, Point2 topLeft) => Frame(
    topLeft: pageToModel(topLeft),
    width: preset.width,
    height: preset.height,
    margins: preset.margins,
    cutAtTextArea: preset.cutAtTextArea,
    name: preset.name,
    unit: preset.unit,
  );
}

/// [preset] in words, for the Library's Frames tab, such as "A4 · 210 ×
/// 297 mm · margins 25.4 mm · cut at the text area": its named size, if
/// any, its width and height in its unit, its margins, one number when
/// they're the same all round, and which edge exports cut at, when the
/// margins make two.
String frameDescription(FramePreset preset) {
  final unit = preset.unit;
  String length(double points) => unit.format(points);
  final margins = preset.margins;
  return [
    ?PageSizes.nameOf(preset.width, preset.height),
    '${length(preset.width)} × ${length(preset.height)} ${unit.symbol}',
    if (margins.isNone)
      'no margins'
    else if (margins == FrameMargins.all(margins.left))
      'margins ${length(margins.left)} ${unit.symbol}'
    else
      'margins ${length(margins.left)} / ${length(margins.top)} / '
          '${length(margins.right)} / ${length(margins.bottom)} '
          '${unit.symbol} (left / top / right / bottom)',
    if (!margins.isNone)
      preset.cutAtTextArea ? 'cut at the text area' : 'cut at the page edge',
  ].join(' · ');
}

/// A side of a frame, for its margins.
enum FrameSide {
  left('Left'),
  top('Top'),
  right('Right'),
  bottom('Bottom');

  const FrameSide(this.label);

  final String label;

  bool get isHorizontal => this == left || this == right;

  ReadoutSide get readoutSide => switch (this) {
    left => ReadoutSide.left,
    top => ReadoutSide.top,
    right => ReadoutSide.right,
    bottom => ReadoutSide.bottom,
  };

  FrameSide get opposite => switch (this) {
    left => right,
    right => left,
    top => bottom,
    bottom => top,
  };
}

/// [frame]'s margin on [side], in points.
double frameMargin(Frame frame, FrameSide side) => switch (side) {
  FrameSide.left => frame.margins.left,
  FrameSide.top => frame.margins.top,
  FrameSide.right => frame.margins.right,
  FrameSide.bottom => frame.margins.bottom,
};

/// [frame]'s margins with [side]'s set to [points].
FrameMargins marginsWith(Frame frame, FrameSide side, double points) {
  final m = frame.margins;
  return FrameMargins(
    left: side == FrameSide.left ? points : m.left,
    top: side == FrameSide.top ? points : m.top,
    right: side == FrameSide.right ? points : m.right,
    bottom: side == FrameSide.bottom ? points : m.bottom,
  );
}

/// The side of [frame]'s text area whose dashed line is under
/// [pagePosition], to drag that margin, or null: where the frame has no
/// margins the lines coincide and the page edge wins, as it does wherever
/// the point is also on the page edge.
FrameSide? frameMarginAt(Frame frame, Point2 pagePosition) {
  if (frame.margins.isNone) return null;
  const reach = FrameLayout.bandWidth / 2;
  for (final (from, to) in boxSides(framePageBox(frame))) {
    if (distanceToSegment(pagePosition, from, to) <= reach) return null;
  }
  final sides = boxSides(frameTextBox(frame));
  FrameSide? nearest;
  var nearestDistance = reach;
  for (final (i, side) in [
    FrameSide.top,
    FrameSide.right,
    FrameSide.bottom,
    FrameSide.left,
  ].indexed) {
    final (from, to) = sides[i];
    final distance = distanceToSegment(pagePosition, from, to);
    if (distance <= nearestDistance) {
      nearest = side;
      nearestDistance = distance;
    }
  }
  return nearest;
}

/// [frame] with its margin on [side] dragged to [pagePosition]: the
/// margin becomes the distance from the page edge to the pointer, never
/// below nothing nor leaving the text area less than
/// [FrameLayout.minTextSize], and within [snapDistance] points of one of
/// [FrameLayout.marginSnaps] or of the opposite margin it snaps to it.
Frame frameWithMarginDragged(
  Frame frame,
  FrameSide side,
  Point2 pagePosition, {
  double snapDistance = 0,
}) {
  final page = framePageBox(frame);
  var margin = switch (side) {
    FrameSide.left => pagePosition.x - page.topLeft.x,
    FrameSide.top => pagePosition.y - page.topLeft.y,
    FrameSide.right => page.bottomRight.x - pagePosition.x,
    FrameSide.bottom => page.bottomRight.y - pagePosition.y,
  };
  if (snapDistance > 0) {
    double? nearest;
    var nearestDistance = snapDistance;
    for (final candidate in [
      for (final snap in FrameLayout.marginSnaps) snap.points,
      frameMargin(frame, side.opposite),
    ]) {
      final distance = (margin - candidate).abs();
      if (distance <= nearestDistance) {
        nearest = candidate;
        nearestDistance = distance;
      }
    }
    if (nearest != null) margin = nearest;
  }
  final room =
      (side.isHorizontal ? frame.width : frame.height) -
      frameMargin(frame, side.opposite) -
      FrameLayout.minTextSize;
  margin = margin.clamp(0.0, math.max(0.0, room));
  return frame.copyWith(margins: marginsWith(frame, side, margin));
}

/// What the readout along a horizontal edge shows while [frame] is
/// resized: its width in its unit, named. When the whole frame is a named
/// size, both readouts carry its name, such as "297 mm · A4 landscape";
/// otherwise the width names every size it's a side of, such as
/// "210 mm · A4 / A5 landscape", so it's clear what the edge snapped to
/// and that the other side decides which.
String widthReadout(Frame frame) => _lengthReadout(
  frame,
  frame.width,
  PageSizes.namesOfSide(frame.width, width: true),
);

/// [widthReadout] for a vertical edge: the height.
String heightReadout(Frame frame) => _lengthReadout(
  frame,
  frame.height,
  PageSizes.namesOfSide(frame.height, width: false),
);

String _lengthReadout(Frame frame, double points, List<String> names) {
  final text = '${frame.unit.format(points)} ${frame.unit.symbol}';
  final whole = PageSizes.nameOf(frame.width, frame.height);
  if (whole != null) return '$text · $whole';
  return names.isEmpty ? text : '$text · ${names.join(' / ')}';
}

/// The readouts for [frame] while [handle] is dragged, each outside the
/// page: the width along the top or bottom edge, whichever the handle
/// moves, or the bottom for a side handle, as a width reads along a
/// horizontal edge; the height beside the left or right edge likewise,
/// or the right for a top or bottom handle. A side handle changes only
/// the width, so it shows only that; a corner both.
List<ReadoutOp> resizeReadouts(Frame frame, FrameHandle handle) {
  final page = framePageBox(frame);
  return [
    if (handle.movesLeft || handle.movesRight)
      handle.movesTop
          ? ReadoutOp(
              FrameHandle.top.on(page),
              widthReadout(frame),
              ReadoutSide.top,
            )
          : ReadoutOp(
              FrameHandle.bottom.on(page),
              widthReadout(frame),
              ReadoutSide.bottom,
            ),
    if (handle.movesTop || handle.movesBottom)
      handle.movesLeft
          ? ReadoutOp(
              FrameHandle.left.on(page),
              heightReadout(frame),
              ReadoutSide.left,
            )
          : ReadoutOp(
              FrameHandle.right.on(page),
              heightReadout(frame),
              ReadoutSide.right,
            ),
  ];
}

/// The readout for [frame]'s margin on [side] while it's dragged, beside
/// the middle of its line, in the margin.
ReadoutOp marginReadoutOp(Frame frame, FrameSide side) {
  final text = frameTextBox(frame);
  final at = switch (side) {
    FrameSide.left => FrameHandle.left.on(text),
    FrameSide.top => FrameHandle.top.on(text),
    FrameSide.right => FrameHandle.right.on(text),
    FrameSide.bottom => FrameHandle.bottom.on(text),
  };
  return ReadoutOp(at, marginReadout(frame, side), side.readoutSide);
}

/// What a readout shows while [frame]'s margin on [side] is dragged, such
/// as "Left 25.4 mm · Normal".
String marginReadout(Frame frame, FrameSide side) {
  final points = frameMargin(frame, side);
  final unit = frame.unit;
  final text = '${side.label} ${unit.format(points)} ${unit.symbol}';
  return switch (FrameLayout.marginName(points)) {
    final name? => '$text · $name',
    null => text,
  };
}

/// [frame]'s page on the page, in points.
PageBox framePageBox(Frame frame) {
  final topLeft = modelToPage(frame.topLeft);
  return (
    topLeft: topLeft,
    bottomRight: Point2(topLeft.x + frame.width, topLeft.y + frame.height),
  );
}

/// [frame]'s text area, inside its margins.
PageBox frameTextBox(Frame frame) {
  final page = framePageBox(frame);
  return (
    topLeft: Point2(
      page.topLeft.x + frame.margins.left,
      page.topLeft.y + frame.margins.top,
    ),
    bottomRight: Point2(
      page.bottomRight.x - frame.margins.right,
      page.bottomRight.y - frame.margins.bottom,
    ),
  );
}

/// The edge exports cut at: the text area, or the page edge.
PageBox frameCutBox(Frame frame) =>
    frame.cutAtTextArea ? frameTextBox(frame) : framePageBox(frame);

/// [document]'s frames in reading order, for exports of only frames: a row
/// at a time from the top, where frames whose pages overlap in height make
/// a row, and left to right within it, so pages laid side by side on the
/// canvas come out in that order, and moving a frame reorders them.
List<Frame> framesInReadingOrder(Document document) {
  final frames = document.frames.values.toList()
    ..sort((a, b) {
      final byTop = framePageBox(a).topLeft.y.compareTo(
        framePageBox(b).topLeft.y,
      );
      return byTop != 0
          ? byTop
          : framePageBox(a).topLeft.x.compareTo(framePageBox(b).topLeft.x);
    });
  final ordered = <Frame>[];
  var row = <Frame>[];
  var rowBottom = double.negativeInfinity;
  void endRow() {
    row.sort(
      (a, b) =>
          framePageBox(a).topLeft.x.compareTo(framePageBox(b).topLeft.x),
    );
    ordered.addAll(row);
    row = [];
  }

  for (final frame in frames) {
    final page = framePageBox(frame);
    if (row.isNotEmpty && page.topLeft.y >= rowBottom) endRow();
    row.add(frame);
    rowBottom = row.length == 1
        ? page.bottomRight.y
        : math.max(rowBottom, page.bottomRight.y);
  }
  endRow();
  return ordered;
}

/// Where exports of only frames cut, a box per frame in reading order
/// ([framesInReadingOrder]), or an empty list for a drawing without frames.
List<PageBox> frameCutBoxes(Document document) => [
  for (final frame in framesInReadingOrder(document)) frameCutBox(frame),
];

/// The sides of [box] as lines, clockwise from the top.
List<(Point2, Point2)> boxSides(PageBox box) {
  final (:topLeft, :bottomRight) = box;
  final topRight = Point2(bottomRight.x, topLeft.y);
  final bottomLeft = Point2(topLeft.x, bottomRight.y);
  return [
    (topLeft, topRight),
    (topRight, bottomRight),
    (bottomRight, bottomLeft),
    (bottomLeft, topLeft),
  ];
}

/// Whether [point] lies inside [box].
bool boxContains(PageBox box, Point2 point) =>
    point.x >= box.topLeft.x &&
    point.x <= box.bottomRight.x &&
    point.y >= box.topLeft.y &&
    point.y <= box.bottomRight.y;

/// What frame [frameId] of [document] draws.
FrameOp frameOp(Document document, int frameId) {
  final frame = document.frames[frameId]!;
  return FrameOp(
    framePageBox(frame),
    frameTextBox(frame),
    cutAtTextArea: frame.cutAtTextArea,
    name: frame.name,
  );
}

/// Every frame in [document], in id order, drawn behind the drawing.
List<FrameOp> renderFrames(Document document) => [
  for (final id in document.frames.keys) frameOp(document, id),
];

/// Bands behind frame [frameId]'s cutting edge, for highlighting it; the
/// dashed guide stays as drawn, so the two can still be told apart while
/// the frame's popup is open and the cut is switched.
List<BondHighlightOp> frameHighlight(Document document, int frameId) => [
  for (final (from, to) in boxSides(frameCutBox(document.frames[frameId]!)))
    BondHighlightOp(from, to, FrameLayout.bandWidth),
];

/// The frame whose edges are under [pagePosition], or null. The one drawn
/// last wins where frames overlap.
int? frameUnder(Document document, Point2 pagePosition) {
  for (final MapEntry(key: id, value: frame)
      in document.frames.entries.toList().reversed) {
    for (final box in {framePageBox(frame), frameTextBox(frame)}) {
      for (final (from, to) in boxSides(box)) {
        if (distanceToSegment(pagePosition, from, to) <=
            FrameLayout.bandWidth / 2) {
          return id;
        }
      }
    }
  }
  return null;
}

/// A corner or the middle of an edge of a frame's page, where a handle
/// resizes it. The sides named are the ones that move.
enum FrameHandle {
  topLeft(movesTop: true, movesLeft: true),
  top(movesTop: true),
  topRight(movesTop: true, movesRight: true),
  right(movesRight: true),
  bottomRight(movesBottom: true, movesRight: true),
  bottom(movesBottom: true),
  bottomLeft(movesBottom: true, movesLeft: true),
  left(movesLeft: true);

  const FrameHandle({
    this.movesTop = false,
    this.movesRight = false,
    this.movesBottom = false,
    this.movesLeft = false,
  });

  final bool movesTop;
  final bool movesRight;
  final bool movesBottom;
  final bool movesLeft;

  /// Where it sits on [box].
  Point2 on(PageBox box) {
    final (:topLeft, :bottomRight) = box;
    final middle = (topLeft + bottomRight) * 0.5;
    return Point2(
      movesLeft
          ? topLeft.x
          : movesRight
          ? bottomRight.x
          : middle.x,
      movesTop
          ? topLeft.y
          : movesBottom
          ? bottomRight.y
          : middle.y,
    );
  }
}

/// The handle of [frame] within reach of [pagePosition], the nearest, or
/// null. [scale] is how large handles are drawn ([CanvasView.handleScale]).
FrameHandle? frameHandleAt(Frame frame, Point2 pagePosition, double scale) {
  final box = framePageBox(frame);
  FrameHandle? nearest;
  var nearestDistance = FrameLayout.handleReach * scale;
  for (final handle in FrameHandle.values) {
    final distance = handle.on(box).distanceTo(pagePosition);
    if (distance <= nearestDistance) {
      nearest = handle;
      nearestDistance = distance;
    }
  }
  return nearest;
}

/// [frame] with [handle] dragged to [pagePosition]: the sides the handle
/// names follow it, the others stay, the text area never shrinks below
/// [FrameLayout.minTextSize], and a width or height within [snapDistance]
/// points of a named page size's, either way round, snaps to it, so one
/// edge at a time reaches A4, or A5 landscape from A4 by its bottom edge
/// alone. The name follows the size: a named size's, or none for any
/// other.
Frame frameResized(
  Frame frame,
  FrameHandle handle,
  Point2 pagePosition, {
  double snapDistance = 0,
}) {
  final page = framePageBox(frame);
  final margins = frame.margins;
  final minWidth = margins.left + margins.right + FrameLayout.minTextSize;
  final minHeight = margins.top + margins.bottom + FrameLayout.minTextSize;
  var left = page.topLeft.x;
  var top = page.topLeft.y;
  var right = page.bottomRight.x;
  var bottom = page.bottomRight.y;
  if (handle.movesLeft) left = math.min(pagePosition.x, right - minWidth);
  if (handle.movesRight) right = math.max(pagePosition.x, left + minWidth);
  if (handle.movesTop) top = math.min(pagePosition.y, bottom - minHeight);
  if (handle.movesBottom) bottom = math.max(pagePosition.y, top + minHeight);
  if (snapDistance > 0) {
    if (_snapped(right - left, snapDistance) case final width?) {
      if (handle.movesLeft) left = right - width;
      if (handle.movesRight) right = left + width;
    }
    if (_snapped(bottom - top, snapDistance) case final height?) {
      if (handle.movesTop) top = bottom - height;
      if (handle.movesBottom) bottom = top + height;
    }
  }
  final width = right - left;
  final height = bottom - top;
  return frame.copyWith(
    topLeft: pageToModel(Point2(left, top)),
    width: width,
    height: height,
    name: PageSizes.nameOf(width, height),
    clearName: PageSizes.nameOf(width, height) == null,
  );
}

/// The named page sizes' side within [snapDistance] of [length], the
/// nearest, or null.
double? _snapped(double length, double snapDistance) {
  double? nearest;
  var nearestDistance = snapDistance;
  for (final size in PageSizes.all) {
    for (final side in [size.width, size.height]) {
      final distance = (length - side).abs();
      if (distance <= nearestDistance) {
        nearest = side;
        nearestDistance = distance;
      }
    }
  }
  return nearest;
}

/// [frame] turned from portrait to landscape or back: width and height
/// swapped, with the margins turned along, so what was the top margin is
/// the left one, keeping the top left corner.
Frame frameTurned(Frame frame) => frame.copyWith(
  width: frame.height,
  height: frame.width,
  margins: FrameMargins(
    left: frame.margins.top,
    top: frame.margins.right,
    right: frame.margins.bottom,
    bottom: frame.margins.left,
  ),
);
