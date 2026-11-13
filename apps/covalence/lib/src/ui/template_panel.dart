import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../editor/ring_template.dart';
import '../editor/settings.dart';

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
    required this.overCanvas,
    required this.onMoveStarted,
    required this.onMoveEnded,
  });

  static const ringsSection = 'rings';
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

  /// While true, the dragged ring is drawn in the canvas, so the picture
  /// under the pointer hides.
  final ValueNotifier<bool> overCanvas;
  final VoidCallback onMoveStarted;
  final VoidCallback onMoveEnded;

  bool get _vertical => side == PanelSide.left || side == PanelSide.right;

  @override
  Widget build(BuildContext context) {
    final sections = [_section(ringsSection, 'Rings', _rings())];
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
      message: template.name,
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

/// A ring drawn as it will be placed, with its double bonds inside.
class RingPicture extends StatelessWidget {
  const RingPicture(this.template, {super.key, required this.size});

  final RingTemplate template;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _RingPainter(template)),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.template);

  final RingTemplate template;

  @override
  void paint(Canvas canvas, Size size) {
    final n = template.size;
    final step = 2 * math.pi / n;
    // Turned like the ring it places, in y-down screen coordinates.
    final start = n == 6 ? math.pi / 2 : math.pi / 2 + step / 2;
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 1;
    final corners = [
      for (var i = 0; i < n; i++)
        centre + Offset.fromDirection(start + i * step, radius),
    ];
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(Path()..addPolygon(corners, true), paint);
    if (!template.unsaturated) return;
    for (var i = 0; i < 2 * (n ~/ 2); i += 2) {
      final a = corners[i];
      final b = corners[(i + 1) % n];
      // Inner lines, shortened at both ends, as double bonds in rings are.
      final inward = (centre - (a + b) / 2) * 0.25;
      canvas.drawLine(
        Offset.lerp(a, b, 0.2)! + inward,
        Offset.lerp(a, b, 0.8)! + inward,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      template != oldDelegate.template;
}
