// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart'
    show Frame, FrameMargins, FrameUnit;
import 'package:material_ui/material_ui.dart';

import '../editor/frames.dart';
import 'copyable_area.dart';

/// Shows the Frame Size dialog for [frame], calling [onChanged] with every
/// change so the canvas shows it at once, and returns the frame as it was
/// when OK was pressed, or null for Cancel. Save as Preset… calls
/// [onSaveAsPreset] with the frame as it is then, and the dialog stays
/// open; without it the button is greyed out. It opens at the window's
/// right edge, over as little of the fitted frame as possible, with only a
/// faint veil over the canvas, so the drawing stays legible, and can be
/// dragged anywhere by its title.
Future<Frame?> showFrameSizeDialog(
  BuildContext context, {
  required Frame frame,
  required ValueChanged<Frame> onChanged,
  ValueChanged<Frame>? onSaveAsPreset,
}) => showDialog<Frame>(
  context: context,
  barrierColor: Colors.black.withValues(alpha: 0.15),
  builder: (context) => FrameSizeDialog(
    frame: frame,
    onChanged: onChanged,
    onSaveAsPreset: onSaveAsPreset,
  ),
);

class FrameSizeDialog extends StatefulWidget {
  const FrameSizeDialog({
    super.key,
    required this.frame,
    required this.onChanged,
    this.onSaveAsPreset,
  });

  final Frame frame;
  final ValueChanged<Frame> onChanged;
  final ValueChanged<Frame>? onSaveAsPreset;

  static const saveAsPreset = 'Save as Preset…';

  static const title = 'Frame Size';

  @override
  State<FrameSizeDialog> createState() => _FrameSizeDialogState();
}

class _FrameSizeDialogState extends State<FrameSizeDialog> {
  late Frame _frame = widget.frame;
  var _offset = Offset.zero;
  late var _sameAllRound =
      _frame.margins == FrameMargins.all(_frame.margins.left);

  final _width = TextEditingController();
  final _height = TextEditingController();
  final _margins = {
    for (final side in FrameSide.values) side: TextEditingController(),
  };

  /// The field being typed in, whose text is left alone when the others
  /// are rewritten from the frame, so the caret stays put.
  TextEditingController? _typing;

  static const _custom = 'Custom';
  static const _marginPresets = <String, FrameMargins?>{
    'None': FrameMargins.none,
    'Narrow': FrameMargins.all(36),
    'Moderate': FrameMargins(left: 54, top: 72, right: 54, bottom: 72),
    'Normal': FrameMargins.all(72),
    _custom: null,
  };

  @override
  void initState() {
    super.initState();
    _showFrame();
  }

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    for (final controller in _margins.values) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Writes the frame's lengths into the fields, except the one being
  /// typed in.
  void _showFrame() {
    final unit = _frame.unit;
    void show(TextEditingController controller, double points) {
      if (controller == _typing) return;
      controller.text = unit.format(points);
    }

    show(_width, _frame.width);
    show(_height, _frame.height);
    for (final side in FrameSide.values) {
      show(_margins[side]!, frameMargin(_frame, side));
    }
  }

  /// Takes [changed] as the frame, unless it can't be, such as margins
  /// wider than the page, and shows it on the canvas.
  void _apply(Frame Function(Frame) change) {
    final Frame changed;
    try {
      changed = change(_frame);
    } on ArgumentError {
      return;
    }
    setState(() {
      _frame = changed;
      _showFrame();
    });
    widget.onChanged(changed);
  }

  /// [frame] named by its size, as resizing names it.
  static Frame _named(Frame frame) {
    final name = PageSizes.nameOf(frame.width, frame.height);
    return frame.copyWith(name: name, clearName: name == null);
  }

  double? _parsed(String text) {
    final value = double.tryParse(text.replaceAll(',', '.').trim());
    return value != null && value.isFinite && value >= 0
        ? _frame.unit.toPoints(value)
        : null;
  }

  bool get _landscape => _frame.width > _frame.height;

  /// The named size the frame has, either way round, or Custom.
  String get _sizeName {
    for (final size in PageSizes.all) {
      final (w, h) = _landscape
          ? (size.height, size.width)
          : (size.width, size.height);
      if ((_frame.width - w).abs() < 0.5 && (_frame.height - h).abs() < 0.5) {
        return size.name;
      }
    }
    return _custom;
  }

  String get _marginPresetName {
    for (final MapEntry(key: name, value: margins) in _marginPresets.entries) {
      if (margins == _frame.margins) return name;
    }
    return _custom;
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: CopyableArea(
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label,
    void Function(double points) changed, {
    bool allowsZero = false,
    double width = 96,
  }) => SizedBox(
    width: width,
    child: Focus(
      onFocusChange: (focused) {
        if (focused) {
          _typing = controller;
        } else {
          _typing = null;
          setState(_showFrame);
        }
      },
      child: TextField(
        controller: controller,
        textAlign: TextAlign.right,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          suffixText: _frame.unit.symbol,
        ),
        onChanged: (text) {
          final points = _parsed(text);
          if (points != null && (points > 0 || allowsZero)) changed(points);
        },
      ),
    ),
  );

  Widget _marginField(FrameSide side) => _field(
    _margins[side]!,
    side.label,
    (points) => _apply(
      (frame) => frame.copyWith(
        margins: _sameAllRound
            ? FrameMargins.all(points)
            : marginsWith(frame, side, points),
      ),
    ),
    allowsZero: true,
  );

  @override
  Widget build(BuildContext context) {
    final hasMargins = !_frame.margins.isNone;
    return Dialog(
      alignment: Alignment.centerRight,
      insetPadding: const EdgeInsets.all(24),
      child: Transform.translate(
        offset: _offset,
        child: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MouseRegion(
                cursor: SystemMouseCursors.move,
                child: GestureDetector(
                  onPanUpdate: (details) =>
                      setState(() => _offset += details.delta),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                    color: Colors.transparent,
                    child: Text(
                      FrameSizeDialog.title,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _heading('Size'),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButton<String>(
                            value: _sizeName,
                            isExpanded: true,
                            // Keeps focus after a pick, which would grey it.
                            focusColor: Colors.transparent,
                            // Custom only shows what the fields made,
                            // as there's no size for it to jump to.
                            items: [
                              for (final size in PageSizes.all)
                                DropdownMenuItem(
                                  value: size.name,
                                  child: Text(size.name),
                                ),
                              if (_sizeName == _custom)
                                const DropdownMenuItem(
                                  value: _custom,
                                  enabled: false,
                                  child: Text(_custom),
                                ),
                            ],
                            onChanged: (name) {
                              final size = PageSizes.all
                                  .where((size) => size.name == name)
                                  .firstOrNull;
                              if (size == null) return;
                              final (width, height) = _landscape
                                  ? (size.height, size.width)
                                  : (size.width, size.height);
                              _apply(
                                (frame) => _named(
                                  frame.copyWith(width: width, height: height),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Greyed out for a custom size, whose width and
                        // height say which way it lies.
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('Portrait'),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text('Landscape'),
                            ),
                          ],
                          selected: {_landscape},
                          onSelectionChanged: _sizeName == _custom
                              ? null
                              : (selection) {
                                  if (selection.single != _landscape) {
                                    _apply(
                                      (frame) => _named(frameTurned(frame)),
                                    );
                                  }
                                },
                          showSelectedIcon: false,
                          style: const ButtonStyle(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _field(
                          _width,
                          'Width',
                          (points) => _apply(
                            (frame) => _named(frame.copyWith(width: points)),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.fromLTRB(8, 0, 8, 10),
                          child: Text('×'),
                        ),
                        _field(
                          _height,
                          'Height',
                          (points) => _apply(
                            (frame) => _named(frame.copyWith(height: points)),
                          ),
                        ),
                        const SizedBox(width: 16),
                        // Styled as a field, so its underline and label
                        // line up with the fields'.
                        SizedBox(
                          width: 72,
                          child: DropdownButtonFormField<FrameUnit>(
                            initialValue: _frame.unit,
                            // The fields' style; a dropdown's own is bolder.
                            style: Theme.of(context).textTheme.bodyLarge,
                            decoration: const InputDecoration(
                              labelText: 'Unit',
                              isDense: true,
                            ),
                            items: [
                              for (final unit in FrameUnit.values)
                                DropdownMenuItem(
                                  value: unit,
                                  child: Text(unit.symbol),
                                ),
                            ],
                            onChanged: (unit) {
                              if (unit == null) return;
                              _typing = null;
                              _apply((frame) => frame.copyWith(unit: unit));
                            },
                          ),
                        ),
                      ],
                    ),
                    _heading('Margins'),
                    DropdownButton<String>(
                      value: _marginPresetName,
                      isExpanded: true,
                      focusColor: Colors.transparent,
                      items: [
                        for (final name in _marginPresets.keys)
                          DropdownMenuItem(value: name, child: Text(name)),
                      ],
                      onChanged: (name) {
                        final margins = _marginPresets[name];
                        if (margins == null) return;
                        _apply((frame) => frame.copyWith(margins: margins));
                      },
                    ),
                    Row(
                      children: [
                        Checkbox(
                          value: _sameAllRound,
                          onChanged: (on) {
                            setState(() => _sameAllRound = on ?? false);
                            if (_sameAllRound) {
                              _apply(
                                (frame) => frame.copyWith(
                                  margins: FrameMargins.all(frame.margins.left),
                                ),
                              );
                            }
                          },
                        ),
                        const CopyableArea(child: Text('Same all round')),
                      ],
                    ),
                    // Laid out as on the page: Top above, Left and Right
                    // either side, Bottom below.
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Center(
                        child: Column(
                          children: [
                            _marginField(FrameSide.top),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _marginField(FrameSide.left),
                                const SizedBox(width: 136),
                                _marginField(FrameSide.right),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _marginField(FrameSide.bottom),
                          ],
                        ),
                      ),
                    ),
                    _heading('Cut at'),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Page edge')),
                        ButtonSegment(value: true, label: Text('Text area')),
                      ],
                      selected: {hasMargins && _frame.cutAtTextArea},
                      onSelectionChanged: hasMargins
                          ? (selection) => _apply(
                              (frame) => frame.copyWith(
                                cutAtTextArea: selection.single,
                              ),
                            )
                          : null,
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Row(
                  children: [
                    // Apart on the left, as it changes the library, not
                    // the drawing.
                    TextButton(
                      onPressed: switch (widget.onSaveAsPreset) {
                        final save? => () => save(_frame),
                        null => null,
                      },
                      child: const Text(FrameSizeDialog.saveAsPreset),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, _frame),
                      child: const Text('OK'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
