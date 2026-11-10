import 'dart:async';
import 'dart:math' as math;

import 'package:covalence_core/covalence_core.dart'
    show BondOrder, BondStereo, Molecule, Point2;
import 'package:flutter/gestures.dart'
    show
        PointerDeviceKind,
        kDoubleTapTimeout,
        kLongPressTimeout,
        kPrimaryMouseButton,
        kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../editor/acs_style.dart';
import '../editor/drawing.dart';
import '../editor/editor.dart';
import 'drawing_painter.dart';

/// Points are 1/72 inch and logical pixels about 1/96 inch. Structures show at
/// twice print size, because bonds at their real 14.4 pt are fiddly to hit.
const double _pixelsPerPoint = 2 * 96 / 72;

/// Stays white in dark mode too, because structures are drawn for print.
class DrawingCanvas extends StatefulWidget {
  const DrawingCanvas({
    super.key,
    required this.editor,
    required this.onChanged,
    required this.isInputBlocked,
  });

  final Editor editor;

  /// Called after every pointer event, so the parent can repaint the canvas
  /// and notice changes to the drawing.
  final VoidCallback onChanged;

  /// When true, a press only dismisses whatever blocks input, such as an
  /// open menu, and draws nothing.
  final bool Function() isInputBlocked;

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  static const _labelStyle = TextStyle(
    color: Colors.black,
    fontFamily: AcsStyle.fontFamily,
    fontSize: AcsStyle.fontSize * _pixelsPerPoint,
    height: 1,
  );

  /// How long after the window becomes active a press still counts as the
  /// click that activated it. Windows passes that click on to the app, and it
  /// can arrive just before or just after the activation.
  static const _activationGrace = Duration(milliseconds: 300);

  /// Touches from other fingers are ignored while one is drawing.
  int? _activePointer;
  int? _activeDevice;

  /// Opens the label field when a press on an atom is held.
  Timer? _longPress;

  /// The last click, while a second one would still make it a double click.
  _Click? _lastClick;
  Timer? _doubleClickWindow;

  /// How far apart, in logical pixels, the two clicks of a double click may
  /// be.
  static const _doubleClickSlop = 12.0;

  int? _editedAtomId;

  /// The bond whose popup is open, offering its orders and Delete.
  int? _editedBondId;
  final _labelController = _LabelEditingController();

  /// The label field and its trash can, so clicks on either don't count as
  /// clicking away.
  final _labelTapGroup = Object();

  /// The press that clicked away from the label field and applied it. The
  /// canvas may hear of it after the field, and then it mustn't draw too.
  int? _clickedAwayPointer;

  late final AppLifecycleListener _lifecycle;
  DateTime? _activatedAt;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => _activatedAt = DateTime.now(),
    );
  }

  bool get _isActivationClick {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return true;
    final activatedAt = _activatedAt;
    return activatedAt != null &&
        DateTime.now().difference(activatedAt) < _activationGrace;
  }

  Editor get _editor => widget.editor;

  Point2 _toPage(Offset position) =>
      Point2(position.dx / _pixelsPerPoint, position.dy / _pixelsPerPoint);

  void _onHover(PointerHoverEvent event) {
    if (_editedAtomId == null &&
        _editedBondId == null &&
        _editor.hover(_toPage(event.localPosition))) {
      widget.onChanged();
    }
  }

  void _onExit(PointerExitEvent event) {
    if (_editor.hover(null)) widget.onChanged();
  }

  void _onDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons == kSecondaryMouseButton) {
      _onRightClick(event);
      return;
    }
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
      return;
    }
    if (_isActivationClick || widget.isInputBlocked()) return;
    if (event.pointer == _clickedAwayPointer) return;
    if (_editedAtomId != null) {
      _applyLabel();
      return;
    }
    if (_editedBondId != null) {
      _stopEditing();
      return;
    }
    if (_activePointer != null) {
      if (event.device != _activeDevice) return;
      // A device can't press twice without releasing, so the release was
      // lost, for example to a file dialog that closed on a double-click.
      _longPress?.cancel();
      _editor.cancel();
    }
    _activePointer = event.pointer;
    _activeDevice = event.device;
    _editor.press(_toPage(event.localPosition));
    final atomId = _editor.pressedAtomId;
    final bondId = _editor.pressedBondId;
    final lastClick = _lastClick;
    _lastClick = null;
    _doubleClickWindow?.cancel();
    if (lastClick != null &&
        lastClick.isFollowedBy(atomId, bondId, event.localPosition)) {
      _editor.cancel();
      if (bondId != null) {
        // The first click already changed the bond's order; a double click
        // means the popup, so that change goes again.
        _editor.revertTo(lastClick.before);
        _startEditingBond(bondId);
        return;
      }
      // The first click already extended the atom with a bond; a double
      // click means the label, so that bond goes again.
      if (lastClick.before.atoms.containsKey(atomId)) {
        _editor.revertTo(lastClick.before);
      }
      _startEditing(atomId!);
      return;
    }
    if (atomId != null || bondId != null) {
      _longPress = Timer(kLongPressTimeout, () {
        // Dragging away ends the chance of a long press.
        if (_editor.pressedAtomId != atomId ||
            _editor.pressedBondId != bondId) {
          return;
        }
        _editor.cancel();
        if (atomId != null) {
          _startEditing(atomId);
        } else {
          _startEditingBond(bondId!);
        }
      });
    }
    widget.onChanged();
  }

  /// Opens the same popup as holding or double-clicking, as a shortcut for
  /// mouse users. Elsewhere it only closes an open popup.
  void _onRightClick(PointerDownEvent event) {
    if (_isActivationClick || widget.isInputBlocked()) return;
    if (_activePointer != null) return;
    _lastClick = null;
    final wasEditing = _editedAtomId != null || _editedBondId != null;
    if (_editedAtomId != null) {
      _applyLabel();
    } else if (wasEditing) {
      _stopEditing();
    }
    final (:atomId, :bondId) = _editor.itemAt(_toPage(event.localPosition));
    if (atomId != null) {
      _startEditing(atomId);
    } else if (bondId != null) {
      _startEditingBond(bondId);
    } else if (wasEditing) {
      widget.onChanged();
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    _editor.move(_toPage(event.localPosition));
    widget.onChanged();
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    _longPress?.cancel();
    final before = _editor.molecule;
    final clickedAtomId = _editor.isDragging ? null : _editor.pressedAtomId;
    final clickedBondId = _editor.pressedBondId;
    final wasClick = !_editor.isDragging && _editor.hasPress;
    _editor.release(_toPage(event.localPosition));
    if (wasClick) {
      _rememberClick(event.localPosition, clickedAtomId, clickedBondId, before);
    }
    widget.onChanged();
  }

  void _rememberClick(
    Offset position,
    int? atomId,
    int? bondId,
    Molecule before,
  ) {
    _lastClick = _Click(position, atomId, bondId, before);
    _doubleClickWindow?.cancel();
    _doubleClickWindow = Timer(kDoubleTapTimeout, () => _lastClick = null);
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    _longPress?.cancel();
    _editor.cancel();
    widget.onChanged();
  }

  void _startEditing(int atomId) {
    if (!mounted) return;
    _editor.hover(null);
    final text = _editor.labelText(atomId);
    _labelController.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() => _editedAtomId = atomId);
    widget.onChanged();
  }

  void _startEditingBond(int bondId) {
    if (!mounted) return;
    _editor.hover(null);
    setState(() => _editedBondId = bondId);
    widget.onChanged();
  }

  void _stopEditing() => setState(() {
    _editedAtomId = null;
    _editedBondId = null;
  });

  void _deleteAtom(int atomId) {
    _editor.deleteAtom(atomId);
    _stopEditing();
    widget.onChanged();
  }

  void _setBondOrder(int bondId, BondOrder order) {
    _editor.setBondOrder(bondId, order);
    _stopEditing();
    widget.onChanged();
  }

  void _setBondStereo(int bondId, BondStereo stereo) {
    _editor.setBondStereo(bondId, stereo);
    _stopEditing();
    widget.onChanged();
  }

  void _deleteBond(int bondId) {
    _editor.deleteBond(bondId);
    _stopEditing();
    widget.onChanged();
  }

  /// For Enter and clicking away. Empty text leaves the atom as it was, as
  /// Esc does, rather than holding the user in the field with an error.
  void _applyLabel() {
    final atomId = _editedAtomId;
    if (atomId == null) return;
    _editor.setAtomLabel(atomId, _labelController.text);
    _stopEditing();
    widget.onChanged();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _longPress?.cancel();
    _doubleClickWindow?.cancel();
    _labelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The undo button can remove the atom or bond whose popup is open.
    if (!_editor.molecule.atoms.containsKey(_editedAtomId)) {
      _editedAtomId = null;
    }
    if (!_editor.molecule.bonds.containsKey(_editedBondId)) {
      _editedBondId = null;
    }
    final editedAtomId = _editedAtomId;
    final editedBondId = _editedBondId;
    return Stack(
      children: [
        MouseRegion(
          onExit: _onExit,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerHover: _onHover,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onCancel,
            child: ColoredBox(
              color: Colors.white,
              child: CustomPaint(
                painter: DrawingPainter(
                  editedAtomId != null
                      ? _editor.editingLabelOf(
                          editedAtomId,
                          _labelController.text,
                        )
                      : editedBondId != null
                      ? _editor.highlighting(bondId: editedBondId)
                      : _editor.drawing,
                  _pixelsPerPoint,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
        if (editedAtomId != null) ...[
          _labelField(editedAtomId),
          _atomActions(editedAtomId),
        ],
        if (editedBondId != null) _bondActions(editedBondId),
      ],
    );
  }

  /// Centred below the atom, clear of its label field. Its buttons belong
  /// with the field, so clicking them doesn't count as clicking away.
  Widget _atomActions(int atomId) {
    final position = _editor.pagePositionOf(atomId);
    return _actionBar(
      Offset(position.x, position.y) * _pixelsPerPoint,
      0.75 * AcsStyle.fontSize * _pixelsPerPoint,
      [
        for (final (change, name) in [(1, 'Charge +'), (-1, 'Charge −')])
          TapRegion(
            groupId: _labelTapGroup,
            child: _action(name, () => _changeCharge(atomId, change)),
          ),
        TapRegion(
          groupId: _labelTapGroup,
          child: _deleteAction(() => _deleteAtom(atomId)),
        ),
      ],
    );
  }

  /// Applies the label typed so far along with the charge, in one undo step.
  /// The field stays open with the new label, so a second click makes 2+.
  void _changeCharge(int atomId, int change) {
    final typed = _labelController.text;
    _editor.setAtomLabel(
      atomId,
      typed.trim().isEmpty ? _editor.labelText(atomId) : typed,
      chargeChange: change,
    );
    final text = _editor.labelText(atomId);
    _labelController.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() {});
    widget.onChanged();
  }

  /// Centred below the middle of the bond. Esc closes it, like the label.
  /// Choosing the selected Wedge or Hash again turns it around.
  Widget _bondActions(int bondId) {
    final middle = _editor.pageMidpointOf(bondId);
    final bond = _editor.molecule.bonds[bondId]!;
    // Molfiles can give double bonds crossed lines, which are drawn plain.
    final plain =
        bond.stereo == BondStereo.none || bond.stereo == BondStereo.crossed;
    return _actionBar(Offset(middle.x, middle.y) * _pixelsPerPoint, 12, [
      for (final (option, name) in [
        (BondOrder.single, 'Single'),
        (BondOrder.double, 'Double'),
        (BondOrder.triple, 'Triple'),
      ])
        _action(
          name,
          () => _setBondOrder(bondId, option),
          selected: plain && option == bond.order,
        ),
      for (final (option, name) in [
        (BondStereo.wedge, 'Wedge'),
        (BondStereo.hash, 'Hash'),
        (BondStereo.wavy, 'Wavy'),
      ])
        _action(
          name,
          () => _setBondStereo(bondId, option),
          selected: bond.order == BondOrder.single && option == bond.stereo,
        ),
      _deleteAction(() => _deleteBond(bondId)),
    ], takesFocus: true);
  }

  KeyEventResult _closeOnEscape(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _stopEditing();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Centred [gap] logical pixels below [anchor], or above it when there's
  /// no room below, and moved sideways to stay inside the canvas. With
  /// [takesFocus], the bar has keyboard focus so Esc closes it; the atom's
  /// bar leaves focus to the label field.
  Widget _actionBar(
    Offset anchor,
    double gap,
    List<Widget> actions, {
    bool takesFocus = false,
  }) => Positioned.fill(
    child: CustomSingleChildLayout(
      delegate: _ActionBarLayout(anchor, gap),
      child: Focus(
        autofocus: takesFocus,
        canRequestFocus: takesFocus,
        skipTraversal: !takesFocus,
        onKeyEvent: _closeOnEscape,
        child: Material(
          color: Colors.white,
          elevation: 2,
          borderRadius: BorderRadius.circular(4),
          child: Row(mainAxisSize: MainAxisSize.min, children: actions),
        ),
      ),
    ),
  );

  static const _selectedActionBackground = Color(0xFFE4E4E4);

  Widget _action(
    String label,
    VoidCallback onPressed, {
    bool selected = false,
  }) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: Colors.black,
      backgroundColor: selected ? _selectedActionBackground : null,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      textStyle: const TextStyle(fontSize: 13),
    ),
    child: Text(label),
  );

  /// A red trash can instead of text, as an exception like the undo arrows:
  /// everyone recognises it.
  Widget _deleteAction(VoidCallback onPressed) => IconButton(
    onPressed: onPressed,
    tooltip: 'Delete',
    color: Colors.red,
    iconSize: 18,
    visualDensity: VisualDensity.compact,
    icon: const Icon(Icons.delete_outline),
  );

  /// Sits where the painter draws the label being typed, in the same font
  /// and size, starting where the drawn label starts. Its text is
  /// transparent: the painter draws label and highlight just as when
  /// hovering, so the field adds only its caret and selection. The typed text
  /// can have its hydrogens on the other side from the drawing, as in OH
  /// drawn as HO, but both are the same width.
  /// In logical pixels, like the painter measures the drawn label.
  double _labelWidth(Iterable<LabelSpan> spans) {
    var width = 0.0;
    for (final span in spans) {
      final painter = TextPainter(
        text: TextSpan(
          text: span.text,
          style: span.subscript
              ? _labelStyle.copyWith(
                  fontSize: _labelStyle.fontSize! * LabelLayout.subscriptScale,
                )
              : _labelStyle,
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      width += painter.width;
      painter.dispose();
    }
    return width;
  }

  Widget _labelField(int atomId) {
    final position = _editor.pagePositionOf(atomId);
    final label = _editor.labelWhileTyping(atomId, _labelController.text);
    final symbolWidth = _labelWidth([
      label.spans.isEmpty ? LabelSpan(_editor.labelLead(atomId)) : label.lead,
    ]);
    final leftOfAtom = label.spans.isEmpty
        ? symbolWidth / 2
        : _labelWidth(label.beforeLead) + symbolWidth / 2;

    return Positioned(
      left: position.x * _pixelsPerPoint - leftOfAtom,
      top: position.y * _pixelsPerPoint,
      child: FractionalTranslation(
        translation: const Offset(0, -0.5),
        child: Focus(
          onKeyEvent: _closeOnEscape,
          child: IntrinsicWidth(
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: symbolWidth),
              child: TextField(
                key: ValueKey(atomId),
                controller: _labelController,
                autofocus: true,
                style: _labelStyle.copyWith(color: Colors.transparent),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
                // The painter redraws the label as it's typed.
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _applyLabel(),
                groupId: _labelTapGroup,
                // Anywhere else, on the canvas, a menu or a button.
                onTapOutside: (event) {
                  _clickedAwayPointer = event.pointer;
                  _applyLabel();
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Places an action bar next to what it acts on, inside the canvas. The
/// canvas around it still takes clicks, because a layout only hits its
/// child.
class _ActionBarLayout extends SingleChildLayoutDelegate {
  _ActionBarLayout(this.anchor, this.gap);

  final Offset anchor;
  final double gap;

  /// Keeps the bar's shadow off the window's edge.
  static const _margin = 4.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxLeft = math.max(_margin, size.width - childSize.width - _margin);
    final left = (anchor.dx - childSize.width / 2).clamp(_margin, maxLeft);
    final below = anchor.dy + gap;
    final fitsBelow = below + childSize.height <= size.height - _margin;
    final top = fitsBelow
        ? below
        : math.max(_margin, anchor.dy - gap - childSize.height);
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_ActionBarLayout oldDelegate) =>
      anchor != oldDelegate.anchor || gap != oldDelegate.gap;
}

final class _Click {
  const _Click(this.position, this.atomId, this.bondId, this.before);

  final Offset position;

  /// The atom or bond clicked; both are null for a click on empty space.
  final int? atomId;
  final int? bondId;

  /// The drawing before the click changed it.
  final Molecule before;

  /// Whether a press on [pressedAtomId] or [pressedBondId] at [pressedAt]
  /// makes this click a double click: on the same atom or bond, or on the
  /// atom this click placed.
  bool isFollowedBy(int? pressedAtomId, int? pressedBondId, Offset pressedAt) {
    if ((pressedAt - position).distance >
        _DrawingCanvasState._doubleClickSlop) {
      return false;
    }
    if (pressedBondId != null) return bondId == pressedBondId;
    if (pressedAtomId == null) return false;
    return atomId == null && bondId == null
        ? !before.atoms.containsKey(pressedAtomId)
        : atomId == pressedAtomId;
  }
}

/// Draws hydrogen counts and charges smaller, as in the label itself. A text
/// field can't lower or raise them, so they stay on the line.
class _LabelEditingController extends TextEditingController {
  static final _runs = RegExp(r'[\d+\-−]+|[^\d+\-−]+');
  static final _small = RegExp(r'^[\d+\-−]');

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final fontSize = style?.fontSize ?? AcsStyle.fontSize;
    final subscript = style?.copyWith(
      fontSize: fontSize * LabelLayout.subscriptScale,
    );
    return TextSpan(
      style: style,
      children: [
        for (final match in _runs.allMatches(text))
          TextSpan(
            text: match[0],
            style: match[0]!.startsWith(_small) ? subscript : null,
          ),
      ],
    );
  }
}
