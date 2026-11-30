// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart' show Arrow, ArrowKind, Point2;
import 'package:material_ui/material_ui.dart';

import '../editor/arrow_layout.dart';
import '../editor/coordinates.dart';
import '../editor/drawing.dart';
import '../editor/ring_template.dart';
import '../editor/settings.dart';
import 'drawing_painter.dart';

/// What the panel's heading carries while it's dragged to another edge.
final class TemplatePanelMove {
  const TemplatePanelMove();
}

/// Templates to drag onto the drawing, or to click for one in empty space,
/// docked to [side] of the window. There is no ring tool to switch to, so
/// nothing has to be switched back.
class TemplatePanel extends StatelessWidget {
  const TemplatePanel({
    super.key,
    required this.side,
    required this.closedSections,
    required this.onSectionToggled,
    required this.onPressed,
    required this.onRingDragStarted,
    required this.onArrowPressed,
    required this.onArrowDragStarted,
    required this.overCanvas,
    required this.onMoveStarted,
    required this.onMoveEnded,
  });

  static const ringsSection = 'rings';
  static const conformationsSection = 'conformations';
  static const arrowsSection = 'arrows';
  static const _ringSizes = [3, 4, 5, 6, 7, 8];
  static const _buttonSize = 40.0;

  /// The heading and every section title are centred in rows this high, so
  /// they line up beside each other when the panel lies along the top or
  /// bottom, though their sizes differ.
  static const _titleHeight = 30.0;
  static const _headingColor = Color(0xFF222222);
  static const _subheadingColor = Color(0xFF666666);
  static const background = Color(0xFFF7F7F7);

  final PanelSide side;

  /// The ids of the sections shown closed, such as [ringsSection].
  final Set<String> closedSections;
  final ValueChanged<String> onSectionToggled;
  final ValueChanged<RingTemplate> onPressed;
  final VoidCallback onRingDragStarted;
  final ValueChanged<ArrowKind> onArrowPressed;
  final VoidCallback onArrowDragStarted;

  /// While true, the dragged ring or arrow is drawn in the canvas, so the
  /// picture under the pointer hides.
  final ValueNotifier<bool> overCanvas;
  final VoidCallback onMoveStarted;
  final VoidCallback onMoveEnded;

  bool get _vertical => side == PanelSide.left || side == PanelSide.right;

  @override
  Widget build(BuildContext context) {
    final sections = [
      _section(ringsSection, 'Rings', _rings()),
      _section(conformationsSection, 'Conformations', _conformations()),
      _section(arrowsSection, 'Arrows', _arrows()),
    ];
    return ColoredBox(
      color: background,
      child: _vertical
          ? SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [_heading(), ...sections],
              ),
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [_heading(), ...sections],
              ),
            ),
    );
  }

  /// A subheading with an arrow that opens and closes what's below it, so
  /// the panel stays short as more kinds of templates are added.
  Widget _section(String id, String title, Widget content) {
    final open = !closedSections.contains(id);
    final subheading = InkWell(
      onTap: () => onSectionToggled(id),
      borderRadius: BorderRadius.circular(4),
      child: Container(
        height: _titleHeight,
        padding: const EdgeInsets.fromLTRB(4, 0, 8, 0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // A row centres a text by its line box, which leaves room for
            // descenders, so its letters sit lower than the middle. The
            // icons here and in the heading are moved down as far, measured
            // on a screenshot, so they line up with the letters.
            Transform.translate(
              offset: const Offset(0, 2),
              child: Icon(
                open ? Icons.expand_more : Icons.chevron_right,
                size: 16,
                color: _subheadingColor,
              ),
            ),
            const SizedBox(width: 2),
            Text(
              title,
              style: const TextStyle(fontSize: 12, color: _subheadingColor),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: _vertical
          ? const EdgeInsets.symmetric(horizontal: 4)
          : const EdgeInsets.only(left: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [subheading, if (open) content],
      ),
    );
  }

  /// Saturated rings beside their unsaturated ones when the panel stands
  /// upright, above them when it lies along the top or bottom.
  Widget _rings() => Column(
    children: _vertical
        ? [
            for (final size in _ringSizes)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _button(RingTemplate(size)),
                  _button(RingTemplate(size, unsaturated: true)),
                ],
              ),
          ]
        : [
            for (final unsaturated in [false, true])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final size in _ringSizes)
                    _button(RingTemplate(size, unsaturated: unsaturated)),
                ],
              ),
          ],
  );

  /// Each shape plain beside the one with a bold front when the panel
  /// stands upright, above it when it lies along the top or bottom, as the
  /// rings are. Shapes that aren't symmetric come mirrored too.
  Widget _conformations() {
    final shapes = [
      for (final conformation in RingConformation.values)
        for (final mirrored in [false, if (!conformation.symmetric) true])
          (conformation, mirrored),
    ];
    RingTemplate template(
      (RingConformation, bool) shape, {
      required bool boldFront,
    }) => RingTemplate.conformation(
      shape.$1,
      mirrored: shape.$2,
      boldFront: boldFront,
    );
    return Column(
      children: _vertical
          ? [
              for (final shape in shapes)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _button(template(shape, boldFront: false)),
                    _button(template(shape, boldFront: true)),
                  ],
                ),
            ]
          : [
              for (final boldFront in [false, true])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final shape in shapes)
                      _button(template(shape, boldFront: boldFront)),
                  ],
                ),
            ],
    );
  }

  /// Two side by side when the panel stands upright, the last alone in the
  /// first column when they're odd, all in a row when it lies along the top
  /// or bottom.
  Widget _arrows() {
    final buttons = [for (final kind in ArrowKind.values) _arrowButton(kind)];
    return _vertical
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < buttons.length; i += 2)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: buttons.sublist(
                    i,
                    math.min(i + 2, buttons.length),
                  ),
                ),
            ],
          )
        : Row(mainAxisSize: MainAxisSize.min, children: buttons);
  }

  static String arrowName(ArrowKind kind) => switch (kind) {
    ArrowKind.reaction => 'Reaction arrow',
    ArrowKind.equilibrium => 'Equilibrium arrow',
    ArrowKind.resonance => 'Resonance arrow',
    ArrowKind.retrosynthesis => 'Retrosynthesis arrow',
    ArrowKind.fishhook => 'Fishhook arrow',
  };

  Widget _arrowButton(ArrowKind kind) => Draggable<ArrowKind>(
    data: kind,
    dragAnchorStrategy: pointerDragAnchorStrategy,
    onDragStarted: onArrowDragStarted,
    feedback: ValueListenableBuilder(
      valueListenable: overCanvas,
      builder: (context, over, child) =>
          over ? const SizedBox.shrink() : child!,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: ArrowPicture(kind, width: 40),
      ),
    ),
    child: Tooltip(
      message: arrowName(kind),
      waitDuration: const Duration(milliseconds: 500),
      child: Semantics(
        label: arrowName(kind),
        button: true,
        child: InkWell(
          onTap: () => onArrowPressed(kind),
          borderRadius: BorderRadius.circular(4),
          child: SizedBox.square(
            dimension: _buttonSize,
            child: Center(child: ArrowPicture(kind, width: 30)),
          ),
        ),
      ),
    ),
  );

  /// Dragging the heading moves the panel to another edge of the window.
  Widget _heading() {
    final label = SizedBox(
      height: _titleHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 8, 0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.translate(
              offset: const Offset(0, 1),
              child: const Icon(
                Icons.drag_indicator,
                size: 16,
                color: _subheadingColor,
              ),
            ),
            const SizedBox(width: 2),
            const Text(
              'Templates',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _headingColor,
              ),
            ),
          ],
        ),
      ),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.move,
      child: Draggable<TemplatePanelMove>(
        data: const TemplatePanelMove(),
        // The drop edge is picked from where the drag is, which is then the
        // pointer rather than the corner of the heading.
        dragAnchorStrategy: pointerDragAnchorStrategy,
        onDragStarted: onMoveStarted,
        onDragEnd: (_) => onMoveEnded(),
        feedback: Material(
          elevation: 4,
          color: background,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
          child: label,
        ),
        childWhenDragging: Opacity(opacity: 0.4, child: label),
        child: label,
      ),
    );
  }

  Widget _button(RingTemplate template) => Draggable<RingTemplate>(
    data: template,
    dragAnchorStrategy: pointerDragAnchorStrategy,
    onDragStarted: onRingDragStarted,
    feedback: ValueListenableBuilder(
      valueListenable: overCanvas,
      builder: (context, over, child) =>
          over ? const SizedBox.shrink() : child!,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: RingPicture(template, size: 32),
      ),
    ),
    child: Tooltip(
      message: _ringTooltip(template),
      waitDuration: const Duration(milliseconds: 500),
      child: Semantics(
        label: template.name,
        button: true,
        child: InkWell(
          onTap: () => onPressed(template),
          borderRadius: BorderRadius.circular(4),
          child: SizedBox.square(
            dimension: _buttonSize,
            child: Center(child: RingPicture(template, size: 26)),
          ),
        ),
      ),
    ),
  );
}

/// A ring's name with the number key that places it, as in Undo (Ctrl+Z).
/// The key places the saturated ring, and pressing it again the
/// unsaturated one; conformations have no key.
String _ringTooltip(RingTemplate template) {
  if (template.conformation != null) return template.name;
  final presses = template.unsaturated ? ' twice' : '';
  return '${template.name} (${template.size}$presses)';
}

/// A ring drawn as it will be placed, with its double bonds inside. For
/// Rotate Double Bonds, [rotated] moves them round by one bond and draws a
/// circular arrow in the middle.
class RingPicture extends StatelessWidget {
  const RingPicture(
    this.template, {
    super.key,
    required this.size,
    this.rotated = false,
  });

  final RingTemplate template;
  final double size;
  final bool rotated;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _RingPainter(template, rotated: rotated)),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.template, {this.rotated = false});

  final RingTemplate template;
  final bool rotated;

  /// Thicker than ACS proportions would make them, which at this size
  /// would hardly differ from plain bonds.
  static const _lineWidth = 1.2;
  static const _boldWidth = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final conformation = template.conformation;
    final corners = conformation == null
        ? _regularCorners(template.size, size, centre)
        : _conformationCorners(template.corners, size, centre);
    final doubleBonds =
        conformation?.doubleBonds ??
        (template.unsaturated
            ? {
                for (var i = 0; i < 2 * (template.size ~/ 2); i += 2)
                  rotated ? i + 1 : i,
              }
            : const <int>{});
    final n = corners.length;
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = _lineWidth
      ..style = PaintingStyle.stroke;
    canvas.drawPath(Path()..addPolygon(corners, true), paint);
    final middle = corners.reduce((a, b) => a + b) / n.toDouble();
    if (rotated) _paintTurnArrow(canvas, middle, size.shortestSide * 0.17);
    for (final i in doubleBonds) {
      final a = corners[i];
      final b = corners[(i + 1) % n];
      // Inner lines, shortened at both ends, as double bonds in rings are.
      final towards = middle - (a + b) / 2;
      final inward = towards / towards.distance * size.shortestSide * 0.09;
      canvas.drawLine(
        Offset.lerp(a, b, 0.2)! + inward,
        Offset.lerp(a, b, 0.8)! + inward,
        paint,
      );
    }
    if (conformation == null || !template.boldFront) return;
    final front = conformation.frontBonds;
    final fill = Paint()..color = Colors.black;
    final frontCorners = {
      for (final i in front) ...[i, (i + 1) % n],
    };
    // Each side widens from its far corner towards the front.
    for (final (from, to, wideFrom) in [
      for (final i in front) (corners[i], corners[(i + 1) % n], _boldWidth),
      for (final i in frontSides(conformation))
        frontCorners.contains(i)
            ? (corners[(i + 1) % n], corners[i], _lineWidth)
            : (corners[i], corners[(i + 1) % n], _lineWidth),
    ]) {
      final normal = Offset(from.dy - to.dy, to.dx - from.dx);
      final unit = normal / normal.distance / 2;
      canvas.drawPath(
        Path()..addPolygon([
          from + unit * wideFrom,
          to + unit * _boldWidth,
          to - unit * _boldWidth,
          from - unit * wideFrom,
        ], true),
        fill,
      );
    }
    // Round joins, so the bold corners meet without notches.
    for (final i in frontCorners) {
      canvas.drawCircle(corners[i], _boldWidth / 2, fill);
    }
  }

  /// Three quarters of a circle, clockwise, with a head at its end.
  static void _paintTurnArrow(Canvas canvas, Offset middle, double radius) {
    const start = -math.pi / 2;
    const sweep = 1.5 * math.pi;
    canvas.drawArc(
      Rect.fromCircle(center: middle, radius: radius),
      start,
      sweep,
      false,
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke,
    );
    final end = middle + Offset.fromDirection(start + sweep, radius);
    // Clockwise on screen, so at the end the arc heads this way.
    final along = Offset.fromDirection(start + sweep + math.pi / 2);
    final across = Offset(-along.dy, along.dx);
    final head = radius * 0.8;
    canvas.drawPath(
      Path()..addPolygon([
        end + along * head,
        end - across * head * 0.6,
        end + across * head * 0.6,
      ], true),
      Paint()..color = Colors.black,
    );
  }

  /// Turned like the ring it places, in y-down screen coordinates.
  static List<Offset> _regularCorners(int n, Size size, Offset centre) {
    final step = 2 * math.pi / n;
    final start = n == 6 ? math.pi / 2 : math.pi / 2 + step / 2;
    final radius = size.shortestSide / 2 - 1;
    return [
      for (var i = 0; i < n; i++)
        centre + Offset.fromDirection(start + i * step, radius),
    ];
  }

  /// Scaled to fill the picture's width or height, whichever it meets
  /// first, with y flipped from molfile coordinates.
  static List<Offset> _conformationCorners(
    List<Point2> corners,
    Size size,
    Offset centre,
  ) {
    final xs = corners.map((corner) => corner.x);
    final ys = corners.map((corner) => corner.y);
    final left = xs.reduce(math.min);
    final right = xs.reduce(math.max);
    final bottom = ys.reduce(math.min);
    final top = ys.reduce(math.max);
    final scale = math.min(
      (size.width - 2) / (right - left),
      (size.height - 2) / (top - bottom),
    );
    final middle = Offset((left + right) / 2, (bottom + top) / 2);
    return [
      for (final corner in corners)
        centre + Offset(corner.x - middle.dx, middle.dy - corner.y) * scale,
    ];
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      template != oldDelegate.template || rotated != oldDelegate.rotated;
}

/// An arrow drawn as it will be placed, with lines thick enough to see at
/// this size, bent by [bend] as [Arrow.bend], as the popup of a bent arrow
/// shows its kinds.
class ArrowPicture extends StatelessWidget {
  const ArrowPicture(
    this.kind, {
    super.key,
    this.bend = 0,
    required this.width,
  });

  final ArrowKind kind;
  final double bend;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: width / 2,
    child: CustomPaint(painter: _ArrowPainter(kind, bend)),
  );
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.kind, this.bend);

  final ArrowKind kind;
  final double bend;

  /// In points, short, so the head is large beside it.
  static const _length = 24.0;
  static const _lineWidth = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / (_length + 2);
    final arrow = Arrow(
      pageToModel(const Point2(0, 0)),
      pageToModel(const Point2(_length, 0)),
      kind: kind,
      bend: bend,
    );
    final (topLeft, bottomRight) = arrowBounds(arrow);
    final ops = [
      for (final op in arrowOps(arrow))
        if (op is LineOp)
          LineOp(op.from, op.to, width: _lineWidth / scale)
        else
          op,
    ];
    DrawingPainter(
      ops,
      scale,
      // A curve's box centred, as it reaches out to one side.
      origin: Point2(
        -1,
        (topLeft.y + bottomRight.y) / 2 - size.height / scale / 2,
      ),
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_ArrowPainter oldDelegate) =>
      kind != oldDelegate.kind || bend != oldDelegate.bend;
}
