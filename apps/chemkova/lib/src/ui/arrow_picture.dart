// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart'
    show Arrow, ArrowBranch, ArrowKind, Point2;
import 'package:material_ui/material_ui.dart';

import '../editor/arrow_layout.dart';
import '../editor/coordinates.dart';
import '../editor/drawing.dart';
import 'drawing_painter.dart';

String arrowName(ArrowKind kind) => switch (kind) {
  ArrowKind.reaction => 'Reaction arrow',
  ArrowKind.equilibrium => 'Equilibrium arrow',
  ArrowKind.resonance => 'Resonance arrow',
  ArrowKind.retrosynthesis => 'Retrosynthesis arrow',
  ArrowKind.fishhook => 'Fishhook arrow',
};

/// An arrow drawn as it will be placed, straight, with lines thick enough
/// to see at this size; a fishhook with its barb on the [otherBarb] side.
class ArrowPicture extends StatelessWidget {
  const ArrowPicture(
    this.kind, {
    super.key,
    required this.width,
    this.otherBarb = false,
  }) : out = false,
       into = false,
       branches = false;

  /// A reaction arrow with a branch going [out] or coming [into] it, or
  /// both, or none, all four drawn alike as the choices they are.
  const ArrowPicture.branches({
    super.key,
    required this.width,
    required this.out,
    required this.into,
  }) : kind = ArrowKind.reaction,
       otherBarb = false,
       branches = true;

  final ArrowKind kind;
  final double width;
  final bool otherBarb;
  final bool out;
  final bool into;
  final bool branches;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    // The branch choices are taller, so a branch can rise well clear of
    // the arrow's own head.
    height: branches ? 20 : width / 2,
    child: CustomPaint(
      painter: _ArrowPainter(
        kind,
        otherBarb: otherBarb,
        out: out,
        into: into,
        branches: branches,
      ),
    ),
  );
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(
    this.kind, {
    required this.otherBarb,
    required this.out,
    required this.into,
    required this.branches,
  });

  final ArrowKind kind;
  final bool otherBarb;
  final bool out;
  final bool into;
  final bool branches;

  /// In points, short, so the head is large beside it.
  static const _length = 24.0;

  /// In points, a little longer for the branch choices, which are taller.
  static const _branchedLength = 26.0;

  /// In points, sweeping a quarter turn up off the arrow, so a branch's
  /// head stands well above the arrow's.
  static const _branchLength = 16.0;
  static const _lineWidth = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    final length = branches ? _branchedLength : _length;
    // With both, each branch is where it is in its own picture, the one
    // coming in shorter, so it stays clear of the one going out.
    final drawn = arrowOps(
      Arrow(
        pageToModel(const Point2(0, 0)),
        pageToModel(Point2(length, 0)),
        kind: kind,
        otherBarb: otherBarb,
        branchOut: out ? _branch(out: true) : null,
        branchIn: into ? _branch(out: false, short: out) : null,
      ),
    );
    final (topLeft, bottomRight) = _bounds(drawn);
    // A branch can reach back past the tail, so the branch choices fit
    // their box.
    final scale = branches
        ? size.width / math.max(length + 2, bottomRight.x - topLeft.x)
        : size.width / (length + 2);
    final ops = [
      for (final op in drawn)
        if (op is LineOp)
          LineOp(op.from, op.to, width: _lineWidth / scale)
        else
          op,
    ];
    DrawingPainter(
      ops,
      scale,
      // Its box centred, as a curve or branch reaches out to one side.
      origin: Point2(
        (topLeft.x + bottomRight.x) / 2 - size.width / scale / 2,
        (topLeft.y + bottomRight.y) / 2 - size.height / scale / 2,
      ),
    ).paint(canvas, size);
  }

  /// A branch sweeping a quarter turn up off the arrow, going [out] just
  /// before its middle or coming in just after it, so it stands clear of
  /// the arrow's ends, or [short]er.
  static ArrowBranch _branch({required bool out, bool short = false}) {
    final reach = pageToModel(
      Point2(short ? 0.7 * _branchLength : _branchLength, 0),
    ).x;
    return ArrowBranch(
      junction: out ? 0.4 : 0.6,
      along: (out ? 1 : -1) * reach * math.cos(math.pi / 4),
      across: reach * math.sin(math.pi / 4),
      angle: (out ? 1 : -1) * math.pi / 2,
    );
  }

  /// The box around [ops]' lines and heads, with room for the lines'
  /// width.
  static (Point2, Point2) _bounds(List<DrawOp> ops) {
    final points = [
      for (final op in ops)
        ...switch (op) {
          LineOp(:final from, :final to) => [from, to],
          PolygonOp(:final points) => points,
          _ => const <Point2>[],
        },
    ];
    const room = 1.0;
    return (
      Point2(
        points.map((p) => p.x).reduce(math.min) - room,
        points.map((p) => p.y).reduce(math.min) - room,
      ),
      Point2(
        points.map((p) => p.x).reduce(math.max) + room,
        points.map((p) => p.y).reduce(math.max) + room,
      ),
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter oldDelegate) =>
      kind != oldDelegate.kind ||
      out != oldDelegate.out ||
      into != oldDelegate.into ||
      branches != oldDelegate.branches;
}
