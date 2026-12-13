// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/coordinates.dart';
import '../editor/drawing.dart';
import '../editor/renderer.dart';
import 'drawing_painter.dart';

/// A bond drawn by the renderer as the canvas draws it, from left to right,
/// so a wedge's point, which marks the stereocentre, is on the left.
class BondPicture extends StatelessWidget {
  const BondPicture({
    super.key,
    this.order = BondOrder.single,
    this.stereo = BondStereo.none,
    this.dashedLines = 0,
  });

  final BondOrder order;
  final BondStereo stereo;

  /// How many of a double or triple bond's lines are dashed.
  final int dashedLines;

  static const size = Size(26, 16);

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: size,
    child: CustomPaint(painter: _BondPainter(order, stereo, dashedLines)),
  );
}

class _BondPainter extends CustomPainter {
  _BondPainter(this.order, this.stereo, this.dashedLines);

  final BondOrder order;
  final BondStereo stereo;
  final int dashedLines;

  /// In points, shorter than a bond, so the widths of wedges, double bonds
  /// and perspective bonds, which the ACS style sets apart from the length,
  /// are large enough to tell apart.
  static const _length = 9.0;

  /// In pixels, thicker than ACS proportions would make lines at this size.
  static const _lineWidth = 1.3;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width - 2) / _length;
    final carbon = ChemicalElement.parse('C');
    final molecule = Molecule(
      atoms: {
        0: Atom(carbon, position: pageToModel(const Point2(0, 0))),
        1: Atom(carbon, position: pageToModel(const Point2(_length, 0))),
      },
      bonds: {
        0: Bond(0, 1, order: order, stereo: stereo, dashedLines: dashedLines),
      },
    );
    final ops = [
      for (final op in renderMolecule(molecule))
        if (op is LineOp)
          LineOp(op.from, op.to, width: _lineWidth / scale)
        // A lone wedge has a stereo warning, which a picture leaves out.
        else if (op is! WarningOp)
          op,
    ];
    DrawingPainter(
      ops,
      scale,
      origin: Point2(-1 / scale, -size.height / scale / 2),
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_BondPainter oldDelegate) =>
      order != oldDelegate.order ||
      stereo != oldDelegate.stereo ||
      dashedLines != oldDelegate.dashedLines;
}

/// An allyl cation's two bonds drawn delocalised by the renderer, as the
/// canvas draws them: single lines with a curve inside their bend.
class DelocalisedPicture extends StatelessWidget {
  const DelocalisedPicture({super.key});

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: BondPicture.size,
    child: CustomPaint(painter: _DelocalisedPainter()),
  );
}

class _DelocalisedPainter extends CustomPainter {
  /// In pixels, as for the other bond pictures.
  static const _lineWidth = 1.3;

  @override
  void paint(Canvas canvas, Size size) {
    const length = AcsStyle.bondLength;
    final halfWidth = length * math.cos(math.pi / 6);
    const rise = length / 2;
    final scale = (size.width - 2) / (2 * halfWidth);
    final carbon = ChemicalElement.parse('C');
    Atom at(double x, double y, {int charge = 0}) =>
        Atom(carbon, position: pageToModel(Point2(x, y)), charge: charge);
    final molecule = Molecule(
      atoms: {
        0: at(0, 0),
        1: at(halfWidth, rise),
        2: at(2 * halfWidth, 0, charge: 1),
      },
      bonds: {
        0: const Bond(0, 1, order: BondOrder.double, delocalised: true),
        1: const Bond(1, 2, delocalised: true),
      },
    );
    final ops = [
      for (final op in renderMolecule(molecule))
        if (op is LineOp)
          LineOp(op.from, op.to, width: _lineWidth / scale)
        else if (op is! WarningOp && op is! ChargeOp)
          op,
    ];
    // The curve lies below the bend, a bond spacing above the lowest atom.
    const top = -AcsStyle.bondSpacing;
    const height = rise + AcsStyle.bondSpacing - top;
    DrawingPainter(
      ops,
      scale,
      origin: Point2(
        -1 / scale,
        top + height / 2 - size.height / scale / 2,
      ),
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_DelocalisedPainter oldDelegate) => false;
}

/// Two bonds crossing: the bond being edited across, in black, and another
/// in grey, with a gap in whichever is behind, as the canvas draws them.
class CrossingPicture extends StatelessWidget {
  const CrossingPicture({super.key, required this.inFront});

  /// Whether the bond being edited is drawn in front.
  final bool inFront;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: BondPicture.size,
    child: CustomPaint(painter: _CrossingPainter(inFront)),
  );
}

class _CrossingPainter extends CustomPainter {
  _CrossingPainter(this.inFront);

  final bool inFront;

  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final edited = Paint()
      ..color = Colors.black
      ..strokeWidth = 1.6;
    final other = Paint()
      ..color = Colors.black38
      ..strokeWidth = 1.6;
    final middle = size.center(Offset.zero);
    final across = (Offset(1, middle.dy), Offset(size.width - 1, middle.dy));
    final up = (
      Offset(middle.dx - size.height / 2, size.height),
      Offset(middle.dx + size.height / 2, 0),
    );
    final (front, frontPaint, back, backPaint) = inFront
        ? (across, edited, up, other)
        : (up, other, across, edited);
    final (from, to) = back;
    final direction = (to - from) / (to - from).distance;
    canvas
      ..drawLine(from, middle - direction * _gap, backPaint)
      ..drawLine(middle + direction * _gap, to, backPaint)
      ..drawLine(front.$1, front.$2, frontPaint);
  }

  @override
  bool shouldRepaint(_CrossingPainter oldDelegate) =>
      inFront != oldDelegate.inFront;
}
