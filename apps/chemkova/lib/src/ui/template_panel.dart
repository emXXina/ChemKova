// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart' show Document, Point2;
import 'package:material_ui/material_ui.dart';

import '../editor/custom_groups.dart';
import '../editor/drawing.dart';
import '../editor/export_layout.dart';
import '../editor/number_keys.dart';
import '../editor/renderer.dart';
import '../editor/ring_template.dart';
import '../editor/settings.dart';
import 'drawing_painter.dart';
import 'group_library.dart';
import 'template_library.dart';

/// What the panel's heading carries while it's dragged to another edge.
final class TemplatePanelMove {
  const TemplatePanelMove();
}

/// A group dragged from the panel's Groups tab, by its label as typed.
final class GroupChoice {
  const GroupChoice(this.label);

  final String label;
}

/// Templates to drag onto the drawing, or to click for one in empty space,
/// docked to [side] of the window, and on its Groups tab, groups to drag
/// onto atoms. There is no ring tool to switch to, so nothing has to be
/// switched back.
class TemplatePanel extends StatelessWidget {
  const TemplatePanel({
    super.key,
    required this.side,
    this.extent,
    this.numberKeys = const {},
    required this.closedSections,
    required this.onSectionToggled,
    required this.onPressed,
    this.customSections = const [],
    required this.onCustomPressed,
    required this.onOpenTemplatesFolder,
    this.showsGroups = false,
    required this.onShowGroups,
    this.groupKeys = const {},
    this.customGroups = const [],
    required this.onGroupPressed,
    required this.onOpenGroupsFolder,
    required this.overCanvas,
    required this.onMoveStarted,
    required this.onMoveEnded,
  });

  static const ringsSection = 'rings';
  static const conformationsSection = 'conformations';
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

  /// The panel's width when it stands upright, or its height when it lies
  /// along the top or bottom, as dragged by its edge, or null when it fits
  /// what it shows.
  final double? extent;

  /// The number key that places each template, by [templateId] or
  /// [customTemplateId], which its tooltip names.
  final Map<String, int> numberKeys;

  /// [name] with the number key that places [id], as in Undo (Ctrl+Z).
  String _withKey(String name, String id) => switch (numberKeys[id]) {
    final key? => '$name ($key)',
    null => name,
  };

  /// The lowest the panel can be dragged along the top or bottom: room for
  /// a title and two rows of rings.
  static const minHeight = _titleHeight + 2 * _buttonSize;

  /// Room for the rings side by side, with their section's margins.
  static const _ringsWidth = 100.0;

  static const _headingPadding = EdgeInsets.fromLTRB(4, 0, 8, 0);
  static const _gripWidth = 16.0;
  static const _gripGap = 2.0;
  static const _tabPadding = 6.0;
  static const _tabStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
  );
  static const _tabTitles = ['Templates', 'Groups'];

  /// The narrowest the panel can be dragged when it stands upright: room
  /// for the rings side by side, or for the heading with its grip and both
  /// tabs if that's wider. The tabs are measured at the window's text
  /// scale, as a fixed width cut the Groups tab off once it was there, and
  /// in the style the heading's texts inherit from the Scaffold's Material,
  /// the theme's body style, whose letter spacing made them wider than the
  /// bare style. The theme is asked rather than `DefaultTextStyle`, as
  /// [context] may be above the Scaffold, where that's still plain.
  static double minWidthOf(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final body = Theme.of(context).textTheme.bodyMedium;
    final style = body?.merge(_tabStyle) ?? _tabStyle;
    var width = _headingPadding.horizontal + _gripWidth + _gripGap;
    for (final title in _tabTitles) {
      final painter = TextPainter(
        text: TextSpan(text: title, style: style),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout();
      width += painter.width + 2 * _tabPadding;
      painter.dispose();
    }
    return math.max(_ringsWidth, width.ceilToDouble());
  }

  /// The ids of the sections shown closed, such as [ringsSection].
  final Set<String> closedSections;
  final ValueChanged<String> onSectionToggled;
  final ValueChanged<RingTemplate> onPressed;

  /// The templates in the library's Templates folder.
  final List<TemplateSection> customSections;
  final ValueChanged<CustomTemplate> onCustomPressed;
  final VoidCallback onOpenTemplatesFolder;

  /// Whether the Groups tab shows, rather than the templates.
  final bool showsGroups;
  final ValueChanged<bool> onShowGroups;

  /// The number key that writes each group over an atom, by its label.
  final Map<String, int> groupKeys;

  /// The groups in the library's Groups folder; those that can't be used
  /// are left out.
  final List<CustomGroup> customGroups;
  final ValueChanged<String> onGroupPressed;
  final VoidCallback onOpenGroupsFolder;

  /// While true, the dragged ring is drawn in the canvas, so the
  /// picture under the pointer hides.
  final ValueNotifier<bool> overCanvas;
  final VoidCallback onMoveStarted;
  final VoidCallback onMoveEnded;

  bool get _vertical => side == PanelSide.left || side == PanelSide.right;

  /// Whether the panel stands upright with a width of its own, which long
  /// section titles are cut short to fit.
  bool get _narrowed => extent != null && _vertical;

  /// Two rings wide, as drawings are mostly wider than rings.
  static const _customButtonSize = Size(2 * _buttonSize, _buttonSize);

  /// How many custom templates go side by side in an upright panel, or
  /// above each other in one along the top or bottom: as many as its width
  /// or height has room for, or one or two while it fits what it shows.
  int get _customPerLine {
    final extent = this.extent;
    if (extent == null) return _vertical ? 1 : 2;
    final room = _vertical
        ? (extent - 8) / _customButtonSize.width
        : (extent - _titleHeight) / _customButtonSize.height;
    return math.max(1, room.floor());
  }

  @override
  Widget build(BuildContext context) {
    final sections = showsGroups ? _groupSections() : _templateSections();
    return ColoredBox(
      color: background,
      child: _vertical
          ? SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _heading(),
                  // The tabs' line, as tabs sit on one.
                  const Divider(height: 1, color: Color(0xFFDDDDDD)),
                  const SizedBox(height: 4),
                  ...sections,
                ],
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

  List<Widget> _templateSections() => [
    _section(ringsSection, 'Rings', _rings()),
    _section(conformationsSection, 'Conformations', _conformations()),
    for (final (index, section) in customSections.indexed)
      // The Custom section explains where templates come from while there
      // are none, and gives way to the subfolders' once there are some.
      if (section.templates.isNotEmpty || customSections.length == 1)
        _section(
          section.id,
          section.title,
          index == 0 && section.templates.isEmpty
              ? _noCustomTemplates()
              : _customTemplates(section),
        ),
  ];

  /// The groups ChemKova knows, then the user's own, which say where they
  /// come from while there are none.
  List<Widget> _groupSections() {
    final custom = [
      for (final group in customGroups)
        if (group.group != null) group,
    ];
    return [
      for (final section in builtInGroupSections)
        _section(
          section.id,
          section.title,
          _groupGrid([
            for (final label in section.labels)
              if (groupPicture(label) case final picture?)
                _groupButton(label, picture),
          ]),
        ),
      _section(
        customGroupsSection,
        'Custom',
        custom.isEmpty
            ? _hint(
                'Parts of structures saved with Save as Group… show up '
                'here.',
                onOpenGroupsFolder,
              )
            : _groupGrid([
                for (final group in custom)
                  _groupButton(group.label, group.document!),
              ]),
      ),
    ];
  }

  /// Wide enough for most labels, two side by side in an upright panel
  /// that fits what it shows.
  static const _groupButtonSize = Size(_buttonSize + 4, 28);

  /// As many groups side by side as an upright panel's width has room for,
  /// or above each other as the height of one along the top or bottom has.
  Widget _groupGrid(List<Widget> buttons) {
    final extent = this.extent;
    final room = _vertical
        ? ((extent ?? 2 * _buttonSize + 16) - 8) / _groupButtonSize.width
        : ((extent ?? minHeight) - _titleHeight) / _groupButtonSize.height;
    final perLine = math.max(1, room.floor());
    final lines = [
      for (var i = 0; i < buttons.length; i += perLine)
        buttons.sublist(i, math.min(i + perLine, buttons.length)),
    ];
    return _vertical
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in lines)
                Row(mainAxisSize: MainAxisSize.min, children: line),
            ],
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in lines)
                Column(mainAxisSize: MainAxisSize.min, children: line),
            ],
          );
  }

  /// A text button showing [label] as drawn, with [picture], the group
  /// drawn out, in its tooltip. Clicking it changes the selected atoms or
  /// places it on its own; dragging it onto an atom labels that atom.
  Widget _groupButton(String label, Document picture) {
    final text = Text(
      shownLabel(label),
      maxLines: 1,
      style: const TextStyle(fontSize: 13, color: _headingColor),
    );
    final name = switch (groupKeys[label]) {
      final key? => '${shownLabel(label)} ($key)',
      null => shownLabel(label),
    };
    final button = Tooltip(
      richMessage: WidgetSpan(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            SizedBox(
              width: 120,
              height: 64,
              child: TemplatePicture(picture),
            ),
          ],
        ),
      ),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFCCCCCC)),
        borderRadius: BorderRadius.circular(4),
      ),
      waitDuration: const Duration(milliseconds: 500),
      child: Semantics(
        label: label,
        button: true,
        child: InkWell(
          onTap: () => onGroupPressed(label),
          borderRadius: BorderRadius.circular(4),
          child: SizedBox.fromSize(
            size: _groupButtonSize,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Center(
                child: FittedBox(fit: BoxFit.scaleDown, child: text),
              ),
            ),
          ),
        ),
      ),
    );
    return Draggable<GroupChoice>(
      data: GroupChoice(label),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: Material(
          color: Colors.transparent,
          child: Padding(padding: const EdgeInsets.all(4), child: text),
        ),
      ),
      child: button,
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
            if (_narrowed)
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: _subheadingColor),
                ),
              )
            else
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

  /// In rows of [_customPerLine] when the panel stands upright, and in
  /// columns of as many when it lies along the top or bottom, so a larger
  /// panel shows more of them at once.
  Widget _customTemplates(TemplateSection section) {
    final buttons = [
      for (final template in section.templates) _customButton(template),
    ];
    final perLine = _customPerLine;
    final lines = [
      for (var i = 0; i < buttons.length; i += perLine)
        buttons.sublist(i, math.min(i + perLine, buttons.length)),
    ];
    if (_vertical) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            Row(mainAxisSize: MainAxisSize.min, children: line),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines)
          Column(mainAxisSize: MainAxisSize.min, children: line),
      ],
    );
  }

  Widget _noCustomTemplates() => _hint(
    'Drawings in the Templates folder show up here.',
    onOpenTemplatesFolder,
  );

  /// [text] with Open Folder below it, lined up with the section's title,
  /// as wide as the rings, or as the panel once it's given a width.
  Widget _hint(String text, VoidCallback onOpenFolder) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 0, 4, 8),
    child: SizedBox(
      width: _narrowed
          ? null
          : _vertical
          ? 2 * _buttonSize + 8
          : 4 * _buttonSize,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              height: 1.35,
              color: _subheadingColor,
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: onOpenFolder,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(fontSize: 12),
            ),
            child: const Text('Open Folder'),
          ),
        ],
      ),
    ),
  );

  /// Greyed out when its file can't be read, saying why, so it can be
  /// fixed, on hover and on a click.
  Widget _customButton(CustomTemplate template) {
    final document = template.document;
    final name = template.pathInSection.contains('/')
        ? template.pathInSection
        : template.name;
    final button = Tooltip(
      message: switch (template.error) {
        final error? => '$name can\'t be placed: $error',
        null => _withKey(name, customTemplateId(template.pathInTemplates)),
      },
      waitDuration: const Duration(milliseconds: 500),
      child: Semantics(
        label: template.name,
        button: true,
        child: InkWell(
          onTap: () => onCustomPressed(template),
          borderRadius: BorderRadius.circular(4),
          child: SizedBox.fromSize(
            size: _customButtonSize,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: document == null
                  ? const Icon(
                      Icons.broken_image_outlined,
                      size: 20,
                      color: _subheadingColor,
                    )
                  : TemplatePicture(document),
            ),
          ),
        ),
      ),
    );
    if (document == null) return button;
    return Draggable<Document>(
      data: document,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: ValueListenableBuilder(
        valueListenable: overCanvas,
        builder: (context, over, child) =>
            over ? const SizedBox.shrink() : child!,
        child: FractionalTranslation(
          translation: const Offset(-0.5, -0.5),
          child: SizedBox(
            width: 2 * _buttonSize,
            height: _buttonSize,
            child: TemplatePicture(document),
          ),
        ),
      ),
      child: button,
    );
  }

  /// A tab in the heading, dark with a bar along its bottom while it's
  /// [shown], as tabs look, and grey otherwise; clicking it shows the
  /// groups for [show], or the templates. Both are as bold, so switching
  /// doesn't change their widths.
  Widget _tab(String title, {required bool shown, required bool show}) =>
      GestureDetector(
        onTap: () => onShowGroups(show),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            height: _titleHeight,
            padding: const EdgeInsets.symmetric(horizontal: _tabPadding),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: shown ? _headingColor : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Text(
              title,
              style: _tabStyle.copyWith(
                color: shown ? _headingColor : _subheadingColor,
              ),
            ),
          ),
        ),
      );

  /// Dragging the heading moves the panel to another edge of the window,
  /// and its tabs switch between templates and groups.
  Widget _heading() {
    final label = SizedBox(
      height: _titleHeight,
      child: Padding(
        padding: _headingPadding,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.drag_indicator,
              size: _gripWidth,
              color: _subheadingColor,
            ),
            const SizedBox(width: _gripGap),
            _tab(_tabTitles[0], shown: !showsGroups, show: false),
            _tab(_tabTitles[1], shown: showsGroups, show: true),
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
      message: _withKey(template.name, templateId(template)),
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
  const RingPicture(
    this.template, {
    super.key,
    required this.size,
    this.circled = false,
  });

  final RingTemplate template;
  final double size;

  /// Drawn with a circle inside instead of double bonds, as an aromatic
  /// ring can be.
  final bool circled;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _RingPainter(template, circled: circled),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.template, {this.circled = false});

  final RingTemplate template;
  final bool circled;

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
                for (var i = 0; i < 2 * (template.size ~/ 2); i += 2) i,
              }
            : const <int>{});
    final n = corners.length;
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = _lineWidth
      ..style = PaintingStyle.stroke;
    canvas.drawPath(Path()..addPolygon(corners, true), paint);
    final middle = corners.reduce((a, b) => a + b) / n.toDouble();
    if (circled) {
      // As the canvas draws it: 0.65 of the way to the bonds.
      final inside = (middle - (corners[0] + corners[1]) / 2).distance;
      canvas.drawCircle(middle, inside * 0.65, paint);
      return;
    }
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
      template != oldDelegate.template ||
      circled != oldDelegate.circled;
}

/// A drawing scaled down to fit, as it will be placed.
class TemplatePicture extends StatelessWidget {
  const TemplatePicture(
    this.document, {
    super.key,
    this.maxScale = 1,
    this.sameScaleAs,
  });

  final Document document;

  /// How far a small drawing is blown up at most: print size for the
  /// panel's buttons, which stay as large as the ring pictures, more where
  /// a picture is there to be looked at closely.
  final double maxScale;

  /// Another drawing shown beside it in a frame of the same size, which it
  /// takes the same scale as, so the larger one looks larger, as when two
  /// versions of a group are compared.
  final Document? sameScaleAs;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _TemplatePainter(document, maxScale, sameScaleAs),
    size: Size.infinite,
  );
}

class _TemplatePainter extends CustomPainter {
  _TemplatePainter(this.document, this.maxScale, this.sameScaleAs);

  final Document document;
  final double maxScale;
  final Document? sameScaleAs;

  /// Laid out once for each drawing, as the panel is built again whenever
  /// the drawing changes.
  static final _layouts = Expando<ExportLayout>();

  /// Lines stay this wide in pixels however far the drawing is scaled down,
  /// as the ring pictures' are.
  static const _minLineWidth = 1.0;

  @override
  void paint(Canvas canvas, Size size) {
    final layout = _layoutOf(document);
    if (layout.width <= 0 || layout.height <= 0) return;
    double fit(ExportLayout layout) => layout.width <= 0 || layout.height <= 0
        ? double.infinity
        : math.min(size.width / layout.width, size.height / layout.height);
    final scale = math.min(
      maxScale,
      math.min(fit(layout), switch (sameScaleAs) {
        final other? => fit(_layoutOf(other)),
        null => double.infinity,
      }),
    );
    final minWidth = _minLineWidth / scale;
    final ops = [
      for (final op in layout.ops)
        switch (op) {
          LineOp(:final from, :final to, :final width) when width < minWidth =>
            LineOp(from, to, width: minWidth),
          CircleOp(:final centre, :final radius, :final width)
              when width < minWidth =>
            CircleOp(centre, radius, width: minWidth),
          _ => op,
        },
    ];
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(
        -(layout.left + layout.right) / 2,
        -(layout.top + layout.bottom) / 2,
      );
    DrawingPainter(ops, 1).paint(canvas, Size.zero);
    canvas.restore();
  }

  static ExportLayout _layoutOf(Document document) =>
      _layouts[document] ??= ExportLayout(
        renderDocument(document, widthOf: DrawingPainter.spanWidth),
        DrawingPainter.spanWidth,
      );

  @override
  bool shouldRepaint(_TemplatePainter oldDelegate) =>
      !identical(document, oldDelegate.document) ||
      maxScale != oldDelegate.maxScale ||
      !identical(sameScaleAs, oldDelegate.sameScaleAs);
}
