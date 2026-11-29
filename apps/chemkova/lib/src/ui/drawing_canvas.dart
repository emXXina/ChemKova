// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart'
    show
        ArrowKind,
        BondOrder,
        BondStereo,
        Document,
        Point2,
        TextItem,
        TextScript,
        findPlaceholder,
        isAttachmentPoint;
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDeviceKind,
        PointerPanZoomStartEvent,
        PointerPanZoomUpdateEvent,
        PointerScrollEvent,
        PointerSignalEvent,
        computePanSlop,
        kDoubleTapTimeout,
        kLongPressTimeout,
        kMiddleMouseButton,
        kPrimaryMouseButton,
        kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/atom_label.dart';
import '../editor/coordinates.dart';
import '../editor/drawing.dart';
import '../editor/editor.dart';
import '../editor/geometry.dart';
import '../editor/legend.dart';
import '../editor/renderer.dart';
import '../editor/ring_template.dart';
import '../editor/text_format.dart';
import '../editor/view.dart';
import 'bond_picture.dart';
import 'drawing_painter.dart';
import 'text_editing.dart';
import 'theme.dart';

/// Stays white in dark mode too, because structures are drawn for print.
class DrawingCanvas extends StatefulWidget {
  const DrawingCanvas({
    super.key,
    required this.editor,
    required this.onChanged,
    required this.isInputBlocked,
    required this.ringDragOverCanvas,
    required this.onCopy,
    required this.onCut,
    required this.onPaste,
    required this.canPaste,
  });

  final Editor editor;

  /// Called after every pointer event, so the parent can repaint the canvas
  /// and notice changes to the drawing.
  final VoidCallback onChanged;

  /// When true, a press only dismisses whatever blocks input, such as an
  /// open menu, and draws nothing.
  final bool Function() isInputBlocked;

  /// Set while a ring from the ring bar is dragged over the canvas, which
  /// then draws it where it would go.
  final ValueNotifier<bool> ringDragOverCanvas;

  /// Copy and Cut in the selection's popup, and Paste in the popup of empty
  /// canvas, which pastes where that popup was opened. The parent does the
  /// clipboard work, as it also does it for the shortcuts.
  final VoidCallback onCopy;
  final VoidCallback onCut;
  final void Function(Point2 at) onPaste;

  /// Whether the clipboard holds a copied drawing, so Paste can be offered.
  final Future<bool> Function() canPaste;

  @override
  State<DrawingCanvas> createState() => DrawingCanvasState();
}

class DrawingCanvasState extends State<DrawingCanvas> {
  /// Inherits nothing, because a text field merges its style with the
  /// theme's, whose letter spacing and leading the drawn labels don't have,
  /// and the field's caret and selection would drift from the drawing.
  TextStyle get _labelStyle => TextStyle(
    inherit: false,
    color: Colors.black,
    fontFamily: AcsStyle.fontFamily,
    fontSize: AcsStyle.fontSize * _pixelsPerPoint,
    height: 1,
    letterSpacing: 0,
    wordSpacing: 0,
    textBaseline: TextBaseline.alphabetic,
    leadingDistribution: TextLeadingDistribution.proportional,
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

  /// The atom whose label holding it opened, with where the press was, as
  /// dragging on from there picks it up and moves it.
  ({int atomId, Offset from, PointerDeviceKind kind})? _heldAtom;

  /// The last click, while a second one would still make it a double click.
  _Click? _lastClick;
  Timer? _doubleClickWindow;

  /// How far apart, in logical pixels, the two clicks of a double click may
  /// be.
  static const _doubleClickSlop = 12.0;

  int? _editedAtomId;

  /// The bond whose popup is open, offering its orders and Delete.
  int? _editedBondId;

  /// The atoms of the ring whose popup is open, opened from its inside.
  List<int>? _editedRing;

  /// The arrow whose popup is open, offering its kinds and Delete.
  int? _editedArrowId;

  /// The text being typed, centred on [_textAnchor] on the page; null for a
  /// new one, which is added once it's applied.
  int? _editedTextId;
  Point2? _textAnchor;
  final _textController = StyledTextController();
  final _textFocus = FocusNode();

  /// Where on the page the popup of empty canvas was opened, which offers
  /// Paste, and whether there's anything to paste.
  Point2? _pastePoint;
  var _canPaste = false;

  /// Where the click that opened the ring's popup was, while a second click
  /// there would make it a double click, which leaves the popup open.
  Offset? _ringOpeningClick;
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
    _editor.spanWidth = DrawingPainter.spanWidth;
    // The popup's buttons show the style of what's selected.
    _textController.addListener(() {
      if (_textAnchor != null) setState(() {});
    });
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

  /// The canvas's size in logical pixels, from its last layout.
  Point2 _canvasSize = const Point2(0, 0);

  /// The mouse moving the view with its middle button, and where it was.
  int? _panPointer;
  Offset? _panLast;

  /// The trackpad pinch's scale so far, to zoom by each change of it.
  double _pinchScale = 1;

  /// Where the pointer last hovered, so the highlight can follow when the
  /// view moves under a pointer that stays still.
  Offset? _hoverPosition;

  double get _pixelsPerPoint => _editor.view.pixelsPerPoint;

  void _setView(CanvasView view) {
    _editor
      ..view = view
      ..visiblePage = view.visiblePage(_canvasSize);
    if (_hoverPosition case final position? when !_isEditing) {
      _editor.hover(_toPage(position));
    }
    widget.onChanged();
  }

  Point2 get _canvasMiddle => _canvasSize * 0.5;

  /// To the next zoom step, around the middle of the canvas, as the + button
  /// and Ctrl and + do.
  void zoomIn() => _setView(_editor.view.stepped(_canvasMiddle, inwards: true));

  void zoomOut() =>
      _setView(_editor.view.stepped(_canvasMiddle, inwards: false));

  /// Moves the view a step the way [direction] points, such as left for
  /// (-1, 0), as the arrow keys, WASD and the arrows below the zoom do.
  void panView(Point2 direction) =>
      _setView(_editor.view.pannedBy(direction * -panStep));

  /// How far [panView] moves the view, in logical pixels.
  static const panStep = 40.0;

  /// Centres the whole drawing, zoomed out until it fits, for when the view
  /// has been moved away from it and it's lost.
  void fitDrawing() =>
      _setView(CanvasView.showing(_editor.drawingBounds, _canvasSize));

  Point2 _toPage(Offset position) =>
      _editor.view.toPage(Point2(position.dx, position.dy));

  Offset _toScreen(Point2 page) {
    final screen = _editor.view.toScreen(page);
    return Offset(screen.x, screen.y);
  }

  bool get _isEditing =>
      _editedAtomId != null ||
      _editedBondId != null ||
      _editedRing != null ||
      _editedArrowId != null ||
      _textAnchor != null ||
      _pastePoint != null;

  void _onHover(PointerHoverEvent event) {
    _hoverPosition = event.localPosition;
    _readModifiers();
    if (!_isEditing && _editor.hover(_toPage(event.localPosition))) {
      widget.onChanged();
    }
  }

  void _onExit(PointerExitEvent event) {
    _hoverPosition = null;
    if (_editor.hover(null)) widget.onChanged();
  }

  void _onDown(PointerDownEvent event) {
    // The middle button moves the view, as in most drawing programs.
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons == kMiddleMouseButton &&
        _activePointer == null) {
      setState(() {
        _panPointer = event.pointer;
        _panLast = event.localPosition;
      });
      return;
    }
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
    if (_textAnchor != null) {
      _applyText();
      return;
    }
    final opened = _ringOpeningClick;
    if (_editedRing != null &&
        opened != null &&
        (event.localPosition - opened).distance <= _doubleClickSlop) {
      _ringOpeningClick = null;
      return;
    }
    if (_editedBondId != null ||
        _editedRing != null ||
        _editedArrowId != null ||
        _pastePoint != null) {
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
    _readModifiers();
    _editor.press(_toPage(event.localPosition));
    final atomId = _editor.pressedAtomId;
    final bondId = _editor.pressedBondId;
    final textId = _editor.pressActsOnSelection ? null : _editor.pressedTextId;
    final arrowId = _editor.pressActsOnSelection
        ? null
        : _editor.pressedArrowId;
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
      if (lastClick.before.molecule.atoms.containsKey(atomId)) {
        _editor.revertTo(lastClick.before);
      }
      _startEditing(atomId!);
      return;
    }
    final ring =
        atomId == null && bondId == null && !_editor.pressActsOnSelection
        ? _editor.ringInsideAt(_toPage(event.localPosition))
        : null;
    final position = _toPage(event.localPosition);
    if (_editor.pressIsOnEmptyCanvas &&
        _editor.ringInsideAt(position) == null) {
      _longPress = Timer(kLongPressTimeout, () {
        if (_editor.isDragging || !_editor.hasPress) return;
        _editor.cancel();
        _startPasting(position);
      });
    } else if (atomId != null ||
        bondId != null ||
        textId != null ||
        arrowId != null ||
        ring != null) {
      _longPress = Timer(kLongPressTimeout, () {
        // Dragging away ends the chance of a long press.
        if (_editor.pressedAtomId != atomId ||
            _editor.pressedBondId != bondId ||
            _editor.pressedTextId != textId ||
            _editor.pressedArrowId != arrowId ||
            (ring != null && _editor.isDragging)) {
          return;
        }
        _editor.cancel();
        if (textId != null) {
          _startEditingText(textId);
        } else if (arrowId != null) {
          _startEditingArrow(arrowId);
        } else if (atomId != null) {
          _heldAtom = (
            atomId: atomId,
            from: event.localPosition,
            kind: event.kind,
          );
          _startEditing(atomId);
        } else if (bondId != null) {
          _startEditingBond(bondId);
        } else {
          _startEditingRing(ring!);
        }
      });
    }
    widget.onChanged();
  }

  /// Opens the same popup as holding or double-clicking, as a shortcut for
  /// mouse users, and on empty canvas the one with Paste, as holding there
  /// does. On the selection it only closes an open popup.
  void _onRightClick(PointerDownEvent event) {
    if (_isActivationClick || widget.isInputBlocked()) return;
    if (_activePointer != null) return;
    _lastClick = null;
    final wasEditing = _isEditing;
    if (_editedAtomId != null) {
      _applyLabel();
    } else if (_textAnchor != null) {
      _applyText();
    } else if (wasEditing) {
      _stopEditing();
    }
    final position = _toPage(event.localPosition);
    final (:atomId, :bondId) = _editor.itemAt(position);
    final textId = _editor.textAt(position);
    final arrowId = _editor.arrowAt(position);
    final ring = _editor.ringInsideAt(position);
    if (textId != null && atomId == null) {
      _startEditingText(textId);
    } else if (arrowId != null && atomId == null) {
      _startEditingArrow(arrowId);
    } else if (atomId != null) {
      _startEditing(atomId);
    } else if (bondId != null) {
      _startEditingBond(bondId);
    } else if (ring != null) {
      _startEditingRing(ring);
    } else if (!_editor.isOnSelection(position)) {
      _startPasting(position);
    } else if (wasEditing) {
      widget.onChanged();
    }
  }

  /// Shift adds to the selection and turns snapping off, for bonds,
  /// templates and selections. It's read with each pointer event, and
  /// `EditorScreen` updates it when Shift alone is pressed or let go.
  void _readModifiers() {
    final shift = HardwareKeyboard.instance.isShiftPressed;
    _editor
      ..extendsSelection = shift
      ..snaps = !shift;
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer == _panPointer) {
      final delta = event.localPosition - _panLast!;
      _panLast = event.localPosition;
      _setView(_editor.view.pannedBy(Point2(delta.dx, delta.dy)));
      return;
    }
    if (event.pointer != _activePointer) return;
    _readModifiers();
    if (_heldAtom case (:final atomId, :final from, :final kind)?) {
      // A held atom stays put until the pointer clearly moves on.
      if ((event.localPosition - from).distance <= computePanSlop(kind, null)) {
        return;
      }
      _heldAtom = null;
      _stopEditing();
      _editor.startMoving({atomId}, _toPage(from));
    }
    _editor.move(_toPage(event.localPosition));
    widget.onChanged();
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer == _panPointer) {
      setState(() => _panPointer = null);
      return;
    }
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    _heldAtom = null;
    _longPress?.cancel();
    final before = _editor.document;
    final clickedAtomId = _editor.isDragging ? null : _editor.pressedAtomId;
    final clickedBondId = _editor.pressedBondId;
    final wasClick = !_editor.isDragging && _editor.hasPress;
    final clickedTextId = wasClick && !_editor.pressActsOnSelection
        ? _editor.pressedTextId
        : null;
    final clickedArrowId = wasClick && !_editor.pressActsOnSelection
        ? _editor.pressedArrowId
        : null;
    final position = _toPage(event.localPosition);
    final clickedRing =
        wasClick &&
            clickedAtomId == null &&
            clickedBondId == null &&
            !_editor.pressActsOnSelection
        ? _editor.ringInsideAt(position)
        : null;
    _editor.release(position);
    if (clickedTextId != null) {
      _startEditingText(clickedTextId);
      return;
    }
    if (clickedArrowId != null) {
      _startEditingArrow(clickedArrowId);
      return;
    }
    if (clickedRing != null) {
      _startEditingRing(clickedRing);
      _ringOpeningClick = event.localPosition;
      _doubleClickWindow?.cancel();
      _doubleClickWindow = Timer(
        kDoubleTapTimeout,
        () => _ringOpeningClick = null,
      );
      return;
    }
    if (wasClick) {
      _rememberClick(event.localPosition, clickedAtomId, clickedBondId, before);
    }
    widget.onChanged();
  }

  /// With Ctrl, the wheel zooms around the pointer. While a number key
  /// holds a ring, or a ring or arrow is dragged from the Templates panel,
  /// it turns that, and over the selection or an arrow it turns that. Otherwise it
  /// scrolls the view, sideways with Shift.
  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final scroll = event as PointerScrollEvent;
      final delta = scroll.scrollDelta;
      final at = Point2(scroll.localPosition.dx, scroll.localPosition.dy);
      final keyboard = HardwareKeyboard.instance;
      if (keyboard.isControlPressed) {
        if (delta.dy == 0) return;
        // A wheel notch is about 100 pixels; touchpads send smaller steps,
        // which zoom less.
        final factor = math.pow(_wheelZoomStep, -delta.dy / 100).toDouble();
        _setView(_editor.view.zoomedTo(_editor.view.zoom * factor, at));
        return;
      }
      if (delta.dy != 0) {
        // Down turns clockwise, like a dial under the finger.
        final steps = delta.dy > 0 ? -1 : 1;
        final at = _toPage(scroll.localPosition);
        if (_editor.turnHeldRing(steps) ||
            _editor.turnDraggedRing(steps) ||
            _editor.turnDraggedArrow(steps) ||
            _editor.turnSelectionAt(at, steps) ||
            _editor.turnArrowAt(at, steps)) {
          widget.onChanged();
          return;
        }
      }
      final sideways = keyboard.isShiftPressed && delta.dx == 0;
      _setView(
        _editor.view.pannedBy(
          sideways ? Point2(-delta.dy, 0) : Point2(-delta.dx, -delta.dy),
        ),
      );
    });
  }

  /// How much one wheel notch zooms with Ctrl.
  static const _wheelZoomStep = 1.2;

  /// Two fingers on a trackpad move the view, and pinching zooms it around
  /// the fingers.
  void _onPanZoomStart(PointerPanZoomStartEvent event) => _pinchScale = 1;

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    final at = Point2(event.localPosition.dx, event.localPosition.dy);
    var view = _editor.view.pannedBy(
      Point2(event.localPanDelta.dx, event.localPanDelta.dy),
    );
    if (event.scale > 0 && event.scale != _pinchScale) {
      view = view.zoomedTo(view.zoom * event.scale / _pinchScale, at);
      _pinchScale = event.scale;
    }
    _setView(view);
  }

  void _rememberClick(
    Offset position,
    int? atomId,
    int? bondId,
    Document before,
  ) {
    _lastClick = _Click(position, atomId, bondId, before);
    _doubleClickWindow?.cancel();
    _doubleClickWindow = Timer(kDoubleTapTimeout, () => _lastClick = null);
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer == _panPointer) {
      setState(() => _panPointer = null);
      return;
    }
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    _heldAtom = null;
    _longPress?.cancel();
    _editor.cancel();
    widget.onChanged();
  }

  /// Starts moving [atomIds] when their move handle is pressed, after
  /// [close] closes the popup, applying a label as clicking away would. The
  /// handle goes with it, but keeps getting the pointer's events until it's
  /// let go.
  void _pickUpByHandle(
    Set<int> atomIds,
    VoidCallback close,
    PointerDownEvent event,
  ) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
      return;
    }
    if (_activePointer != null) return;
    close();
    if (!atomIds.every(_editor.molecule.atoms.containsKey)) return;
    _activePointer = event.pointer;
    _activeDevice = event.device;
    _readModifiers();
    _editor.startMoving(atomIds, _toPage(_canvasPosition(event.position)));
    widget.onChanged();
  }

  void _onHandleMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    _readModifiers();
    _editor.move(_toPage(_canvasPosition(event.position)));
    widget.onChanged();
  }

  void _onHandleUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    _editor.release(_toPage(_canvasPosition(event.position)));
    widget.onChanged();
  }

  /// [global] in the canvas's own coordinates, for pointers pressed on a
  /// popup above it.
  Offset _canvasPosition(Offset global) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(global);

  void _onRingDragMove(DragTargetDetails<RingTemplate> details) {
    final box = context.findRenderObject()! as RenderBox;
    if (_editedAtomId != null) _applyLabel();
    if (_textAnchor != null) _applyText();
    if (_editedBondId != null) _stopEditing();
    widget.ringDragOverCanvas.value = true;
    _readModifiers();
    _editor.dragRing(details.data, _toPage(box.globalToLocal(details.offset)));
    widget.onChanged();
  }

  void _onRingDragLeave(RingTemplate? template) {
    widget.ringDragOverCanvas.value = false;
    if (template != null) _editor.dragRing(template, null);
    widget.onChanged();
  }

  void _onRingDrop(DragTargetDetails<RingTemplate> details) {
    _onRingDragMove(details);
    widget.ringDragOverCanvas.value = false;
    _editor.dropRing();
    widget.onChanged();
  }

  void _onArrowDragMove(DragTargetDetails<ArrowKind> details) {
    final box = context.findRenderObject()! as RenderBox;
    if (_editedAtomId != null) _applyLabel();
    if (_textAnchor != null) _applyText();
    if (_isEditing) _stopEditing();
    widget.ringDragOverCanvas.value = true;
    _editor.dragArrow(details.data, _toPage(box.globalToLocal(details.offset)));
    widget.onChanged();
  }

  void _onArrowDragLeave(ArrowKind? kind) {
    widget.ringDragOverCanvas.value = false;
    if (kind != null) _editor.dragArrow(kind, null);
    widget.onChanged();
  }

  void _onArrowDrop(DragTargetDetails<ArrowKind> details) {
    _onArrowDragMove(details);
    widget.ringDragOverCanvas.value = false;
    _editor.dropArrow();
    widget.onChanged();
  }

  void _startEditingArrow(int arrowId) {
    if (!mounted) return;
    _editor
      ..hover(null)
      ..clearSelection();
    setState(() => _editedArrowId = arrowId);
    widget.onChanged();
  }

  void _setArrowKind(int arrowId, ArrowKind kind) {
    _editor.setArrowKind(arrowId, kind);
    _stopEditing();
    widget.onChanged();
  }

  void _deleteArrow(int arrowId) {
    _editor.deleteArrow(arrowId);
    _stopEditing();
    widget.onChanged();
  }

  void _startEditing(int atomId) {
    if (!mounted) return;
    _editor
      ..hover(null)
      ..clearSelection();
    final text = _editor.labelText(atomId);
    _labelController.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() => _editedAtomId = atomId);
    widget.onChanged();
  }

  /// Opens the field for typing text [textId], or a new text centred on
  /// [anchor] for a null one.
  void _startEditingText(int? textId, [Point2? anchor]) {
    if (!mounted) return;
    _editor
      ..hover(null)
      ..clearSelection();
    final text = textId == null ? null : _editor.document.texts[textId];
    _textController.load(
      text == null ? StyledText.empty : StyledText.fromRuns(text.runs),
    );
    setState(() {
      _editedTextId = text == null ? null : textId;
      _textAnchor = text == null ? anchor : _editor.pageAnchorOf(textId!);
    });
    widget.onChanged();
  }

  /// For T: starts a text at the pointer, or edits the text under it.
  /// Returns whether the pointer is over the canvas.
  bool startTextAtPointer() {
    final hover = _hoverPosition;
    if (hover == null || _isEditing || _editor.hasPress) return false;
    final position = _toPage(hover);
    _startEditingText(_editor.textAt(position), position);
    return true;
  }

  /// For Enter and clicking away, which keep what was typed, as for labels;
  /// undo takes it back. A text emptied of letters goes.
  void _applyText() {
    final anchor = _textAnchor;
    if (anchor == null) return;
    _textController.finishWord();
    _editor.setText(_editedTextId, anchor, _textController.styled.toRuns());
    _stopEditing();
    widget.onChanged();
  }

  void _deleteText() {
    if (_editedTextId case final textId?) _editor.deleteText(textId);
    _stopEditing();
    widget.onChanged();
  }

  void _startEditingBond(int bondId) {
    if (!mounted) return;
    _editor
      ..hover(null)
      ..clearSelection();
    setState(() => _editedBondId = bondId);
    widget.onChanged();
  }

  void _startEditingRing(List<int> ring) {
    if (!mounted) return;
    _editor
      ..hover(null)
      ..clearSelection();
    setState(() => _editedRing = ring);
    widget.onChanged();
  }

  /// Paste is offered at once, and enabled as soon as the clipboard has been
  /// read, which takes a moment.
  void _startPasting(Point2 position) {
    if (!mounted) return;
    _editor
      ..hover(null)
      ..clearSelection();
    setState(() {
      _pastePoint = position;
      _canPaste = false;
    });
    widget.onChanged();
    widget.canPaste().then((canPaste) {
      if (mounted && _pastePoint == position) {
        setState(() => _canPaste = canPaste);
      }
    });
  }

  void _pasteHere(Point2 position) {
    _stopEditing();
    widget.onPaste(position);
  }

  void _rotateDoubleBonds(List<int> ring) {
    _editor.rotateRingDoubleBonds(ring);
    setState(() {});
    widget.onChanged();
  }

  void _setRingSaturated(List<int> ring, bool saturated) {
    _editor.setRingSaturated(ring, saturated);
    setState(() {});
    widget.onChanged();
  }

  void _deleteRing(List<int> ring) {
    _editor.deleteRing(ring);
    _stopEditing();
    widget.onChanged();
  }

  /// Deletes the bond or ring whose popup is open, as its trash can does,
  /// for Delete and Backspace. Returns whether one was open.
  bool deleteEdited() {
    if (_editedBondId case final bondId?) {
      _deleteBond(bondId);
      return true;
    }
    if (_editedRing case final ring?) {
      _deleteRing(ring);
      return true;
    }
    if (_editedArrowId case final arrowId?) {
      _deleteArrow(arrowId);
      return true;
    }
    return false;
  }

  void _stopEditing() => setState(() {
    _editedAtomId = null;
    _editedBondId = null;
    _editedTextId = null;
    _textAnchor = null;
    _editedArrowId = null;
    _editedRing = null;
    _pastePoint = null;
    _ringOpeningClick = null;
  });

  void _deleteAtom(int atomId) {
    _editor.deleteAtom(atomId);
    _stopEditing();
    widget.onChanged();
  }

  /// The popup stays open for a double bond, so the same button can switch
  /// the side of its second line right away.
  void _setBondOrder(int bondId, BondOrder order) {
    _editor.setBondOrder(bondId, order);
    _keepOpenIf(order == BondOrder.double);
    widget.onChanged();
  }

  /// The popup stays open for a wedge, hash or perspective bond, so the
  /// same button can turn it around right away.
  void _setBondStereo(int bondId, BondStereo stereo) {
    _editor.setBondStereo(bondId, stereo);
    _keepOpenIf(
      stereo == BondStereo.wedge ||
          stereo == BondStereo.hash ||
          stereo == BondStereo.perspective,
    );
    widget.onChanged();
  }

  void _keepOpenIf(bool open) {
    if (open) {
      setState(() {});
    } else {
      _stopEditing();
    }
  }

  /// The popup stays open, so the line can be switched back at once.
  void _switchDoubleBondSide(int bondId) {
    _editor.switchDoubleBondSide(bondId);
    setState(() {});
    widget.onChanged();
  }

  /// The popup closes, as a bond is seldom sent the other way right after.
  void _bringBondToFront(int bondId) {
    _editor.bringBondToFront(bondId);
    _stopEditing();
    widget.onChanged();
  }

  void _moveBondToBack(int bondId) {
    _editor.moveBondToBack(bondId);
    _stopEditing();
    widget.onChanged();
  }

  void _deleteSelection() {
    _editor.deleteSelection();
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
    _textController.dispose();
    _textFocus.dispose();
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
    if (_editedRing case final ring? when !isRing(_editor.molecule, ring)) {
      _editedRing = null;
    }
    if (!_editor.document.arrows.containsKey(_editedArrowId)) {
      _editedArrowId = null;
    }
    if (_editedTextId case final textId?
        when !_editor.document.texts.containsKey(textId)) {
      _editedTextId = null;
      _textAnchor = null;
    }
    final editedAtomId = _editedAtomId;
    final editedBondId = _editedBondId;
    final editedRing = _editedRing;
    final selectionBounds = _isEditing || _editor.hasPress
        ? null
        : _editor.selectionBounds;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Templates and dragged selections stay on it, and the rotation
        // handle moves aside at its edges.
        _canvasSize = Point2(
          constraints.biggest.width,
          constraints.biggest.height,
        );
        _editor.visiblePage = _editor.view.visiblePage(_canvasSize);
        // Zoomed or moved, the drawing reaches past the canvas, and mustn't
        // be painted over the menus and the Templates panel.
        return ClipRect(
          child: _layers(
            editedAtomId,
            editedBondId,
            editedRing,
            selectionBounds,
          ),
        );
      },
    );
  }

  Widget _layers(
    int? editedAtomId,
    int? editedBondId,
    List<int>? editedRing,
    ({Point2 topLeft, Point2 bottomRight})? selectionBounds,
  ) {
    return Stack(
      children: [
        DragTarget<ArrowKind>(
          onMove: _onArrowDragMove,
          onLeave: _onArrowDragLeave,
          onAcceptWithDetails: _onArrowDrop,
          builder: (context, candidates, rejected) => DragTarget<RingTemplate>(
            onMove: _onRingDragMove,
            onLeave: _onRingDragLeave,
            onAcceptWithDetails: _onRingDrop,
            builder: (context, candidates, rejected) => MouseRegion(
              onExit: _onExit,
              cursor: switch (_editor.hoveredSelectionPart) {
                _ when _panPointer != null => SystemMouseCursors.move,
                // Texts and charges are moved by dragging them.
                // Their ends are stretched, and Windows has no grab cursor.
                SelectionPart.none when _editor.isOverArrowEnd =>
                  SystemMouseCursors.precise,
                SelectionPart.none when _editor.isOverMovable =>
                  SystemMouseCursors.move,
                SelectionPart.body => SystemMouseCursors.move,
                // Windows has no grab cursor, but a hand for clicking.
                SelectionPart.rotationHandle ||
                SelectionPart.reflectHandle => SystemMouseCursors.click,
                SelectionPart.none => MouseCursor.defer,
              },
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerHover: _onHover,
                onPointerDown: _onDown,
                onPointerMove: _onMove,
                onPointerUp: _onUp,
                onPointerCancel: _onCancel,
                onPointerSignal: _onSignal,
                onPointerPanZoomStart: _onPanZoomStart,
                onPointerPanZoomUpdate: _onPanZoomUpdate,
                child: ColoredBox(
                  color: Colors.white,
                  child: CustomPaint(
                    painter: DrawingPainter(
                      editedAtomId != null
                          ? _editor.editingLabelOf(
                              editedAtomId,
                              _labelController.text,
                            )
                          : _textAnchor != null
                          ? _editor.editingTextOf(
                              _editedTextId,
                              _textAnchor!,
                              _textController.styled.toRuns(),
                            )
                          : _editedArrowId != null
                          ? _editor.highlighting(arrowId: _editedArrowId)
                          : editedBondId != null
                          ? _editor.highlighting(bondId: editedBondId)
                          : editedRing != null
                          ? _editor.highlighting(ring: editedRing)
                          : _editor.drawing,
                      _pixelsPerPoint,
                      origin: _editor.view.origin,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (editedAtomId != null) ...[
          _labelField(editedAtomId),
          _atomActions(editedAtomId),
          _atomMoveHandle(editedAtomId),
        ],
        if (_textAnchor case final anchor?) ...[
          _textField(anchor),
          _textActions(anchor),
        ],
        if (editedBondId != null) ...[
          _bondActions(editedBondId),
          _bondMoveHandle(editedBondId),
        ],
        if (_editedArrowId case final arrowId?) _arrowActions(arrowId),
        if (editedRing != null) ...[
          _ringActions(editedRing),
          _ringMoveHandle(editedRing),
        ],
        if (selectionBounds != null) _selectionActions(selectionBounds),
        if (_pastePoint case final position?) _pasteActions(position),
        if (!_isEditing) ?_hoveredWarnings(),
        Positioned(top: 8, right: 8, child: _viewControls()),
      ],
    );
  }

  /// In the upper right corner: Fit, which brings the whole drawing
  /// back into view, and the zoom as a percentage of print size, between
  /// − and +, which everyone knows from zooming elsewhere. Below them, on a
  /// card of their own lined up on the right, arrows move the view, for those
  /// without a middle button or trackpad.
  Widget _viewControls() {
    final view = _editor.view;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _card(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: 'Fit the drawing into view',
                child: _action('Fit', fitDrawing),
              ),
              _zoomButton(
                Icons.remove,
                'Zoom Out (Ctrl+Minus or Ctrl+Wheel Down)',
                view.zoom > CanvasView.minZoom ? zoomOut : null,
              ),
              SizedBox(
                width: _percentWidth,
                child: Text(
                  '${view.percent}%',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              _zoomButton(
                Icons.add,
                'Zoom In (Ctrl+Plus or Ctrl+Wheel Up)',
                view.zoom < CanvasView.maxZoom ? zoomIn : null,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _card(
            Padding(
              padding: const EdgeInsets.all(_panPadPadding),
              child: _panPad(),
            ),
          ),
        ),
      ],
    );
  }

  static const _percentWidth = 44.0;
  static const _panButtonDiameter = 20.0;

  /// Round buttons as far out as lets neighbours just touch.
  static const _panButtonReach = _panButtonDiameter / math.sqrt2;
  static const _panPadSize = 2 * _panButtonReach + _panButtonDiameter;
  static const _panPadPadding = 3.0;

  static Widget _card(Widget child) => Material(
    color: Colors.white,
    elevation: 1,
    borderRadius: BorderRadius.circular(4),
    child: child,
  );

  /// Four arrows from the middle outwards, each a button that moves the
  /// view that way and repeats while held.
  Widget _panPad() {
    const size = _panPadSize;
    const diameter = _panButtonDiameter;
    const reach = _panButtonReach;
    Widget arrow(String name, String keys, Point2 direction) => Positioned(
      left: size / 2 + direction.x * reach - diameter / 2,
      top: size / 2 + direction.y * reach - diameter / 2,
      child: Tooltip(
        message: 'Move View $name ($keys)',
        child: _RepeatingButton(
          onPressed: () => panView(direction),
          size: const Size.square(diameter),
          child: CustomPaint(painter: _PanArrowPainter(direction)),
        ),
      ),
    );

    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          arrow('Up', 'Up Arrow or W', const Point2(0, -1)),
          arrow('Left', 'Left Arrow or A', const Point2(-1, 0)),
          arrow('Right', 'Right Arrow or D', const Point2(1, 0)),
          arrow('Down', 'Down Arrow or S', const Point2(0, 1)),
        ],
      ),
    );
  }

  Widget _zoomButton(IconData icon, String tooltip, VoidCallback? onPressed) =>
      IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        iconSize: 18,
        visualDensity: VisualDensity.compact,
        icon: Icon(icon),
      );

  /// Below the selection, so it can be copied, cut and deleted without a
  /// keyboard. The rotation handle is above it.
  Widget _selectionActions(({Point2 topLeft, Point2 bottomRight}) bounds) =>
      _actionBar(
        _toScreen(
          Point2(
            (bounds.topLeft.x + bounds.bottomRight.x) / 2,
            bounds.bottomRight.y,
          ),
        ),
        _popupGap(HighlightLayout.bandWidth / 2),
        [
          _action('Copy', widget.onCopy, shortcut: 'Ctrl+C'),
          _action('Cut', widget.onCut, shortcut: 'Ctrl+X'),
          _deleteAction(_deleteSelection),
        ],
        top: bounds.topLeft.y,
      );

  /// Opened by holding or right-clicking empty canvas, just below that
  /// point, where Paste puts the copy. Paste stays greyed out while the
  /// clipboard holds no drawing, so it's clear where pasting is.
  /// Text starts a text there, so text can be added without a keyboard
  /// shortcut.
  Widget _pasteActions(Point2 position) => _actionBar(
    _toScreen(position),
    _popupGap(0),
    [
      _action(
        'Paste',
        _canPaste ? () => _pasteHere(position) : null,
        shortcut: 'Ctrl+V',
      ),
      _action('Text', () {
        _stopEditing();
        _startEditingText(null, position);
      }, shortcut: 'T'),
    ],
    takesFocus: true,
  );

  /// Below the text being typed. Its buttons belong with the field, so
  /// clicking them doesn't count as clicking away, and each shows whether
  /// the selection, or what's typed next, has its style.
  Widget _textActions(Point2 anchor) {
    final (topLeft, bottomRight) = textBounds(
      _typedText(anchor),
      DrawingPainter.spanWidth,
    );
    Widget styleAction(
      String name,
      String shortcut,
      bool selected,
      VoidCallback toggle,
    ) => TapRegion(
      groupId: _labelTapGroup,
      child: _action(
        name,
        () {
          toggle();
          _textFocus.requestFocus();
        },
        selected: selected,
        shortcut: shortcut,
      ),
    );
    final controller = _textController;
    return _actionBar(
      _toScreen(Point2(anchor.x, bottomRight.y)),
      _popupGap(HighlightLayout.padding),
      [
        styleAction('Bold', 'Ctrl+B', controller.isBold, controller.toggleBold),
        styleAction(
          'Subscript',
          'Ctrl+#',
          controller.hasScript(TextScript.subscript),
          () => controller.toggleScript(TextScript.subscript),
        ),
        styleAction(
          'Superscript',
          'Ctrl++',
          controller.hasScript(TextScript.superscript),
          () => controller.toggleScript(TextScript.superscript),
        ),
        TapRegion(
          groupId: _labelTapGroup,
          child: _action('Formula', () {
            controller.formatAsFormula();
            _textFocus.requestFocus();
          }),
        ),
        TapRegion(groupId: _labelTapGroup, child: _deleteAction(_deleteText)),
      ],
      top: topLeft.y,
    );
  }

  /// The text being typed, laid out as the painter draws it.
  TextOp _typedText(Point2 anchor) => renderText(
    null,
    TextItem(_textController.styled.toRuns(), position: pageToModel(anchor)),
  );

  /// Sits where the painter draws the text being typed, in the same font,
  /// sizes and line spacing, so each line's caret lands on the drawn line.
  /// Its text is transparent, as the label field's is: the painter draws
  /// the text with its subscripts lowered and superscripts raised, which a
  /// text field can't do. Enter and clicking away apply what was typed, and
  /// Esc leaves the text as it was, as for labels; Shift+Enter starts a new
  /// line. Enter is handled here, before the text field, which on Windows
  /// would put in a line break of its own.
  Widget _textField(Point2 anchor) {
    final style = _labelStyle.copyWith(color: Colors.transparent);
    final strut = StrutStyle(
      fontFamily: AcsStyle.fontFamily,
      fontSize: style.fontSize,
      height: TextLayout.lineHeight / AcsStyle.fontSize,
      leadingDistribution: TextLeadingDistribution.proportional,
      forceStrutHeight: true,
    );
    final measured = TextPainter(
      text: _textController.buildTextSpan(
        context: context,
        style: style,
        withComposing: false,
      ),
      strutStyle: strut,
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    final width = measured.width;
    measured.dispose();
    final line = TextPainter(
      text: TextSpan(text: 'X', style: style),
      strutStyle: strut,
      textDirection: TextDirection.ltr,
    )..layout();
    final baseline = line.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    line.dispose();
    // RenderEditable keeps this much room after the text for the caret.
    const cursorWidth = 1.5;
    const caretMargin = 1 + cursorWidth;
    final screen = _toScreen(
      Point2(
        anchor.x,
        anchor.y + AcsStyle.fontSize * LabelLayout.capHeight / 2,
      ),
    );
    return Positioned(
      left: screen.dx - width / 2,
      top: screen.dy - baseline,
      width: width + caretMargin,
      child: Focus(
        onKeyEvent: (node, event) {
          final key = event.logicalKey;
          if (event is! KeyUpEvent &&
              (key == LogicalKeyboardKey.enter ||
                  key == LogicalKeyboardKey.numpadEnter)) {
            if (HardwareKeyboard.instance.isShiftPressed) {
              _textController.insertLineBreak();
            } else if (event is KeyDownEvent) {
              _applyText();
            }
            return KeyEventResult.handled;
          }
          if (event is KeyDownEvent && key == LogicalKeyboardKey.escape) {
            _stopEditing();
            widget.onChanged();
            return KeyEventResult.handled;
          }
          return _textController.handleShortcut(event)
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        },
        child: TextField(
          key: ValueKey(('text', _editedTextId)),
          controller: _textController,
          focusNode: _textFocus,
          autofocus: true,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          textAlign: TextAlign.center,
          style: style,
          strutStyle: strut,
          cursorWidth: cursorWidth,
          // Green would vanish on the green highlight.
          cursorColor: Colors.black,
          decoration: const InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
          ),
          groupId: _labelTapGroup,
          onTapOutside: (event) {
            _clickedAwayPointer = event.pointer;
            _applyText();
          },
        ),
      ),
    );
  }

  /// Centred below the atom, clear of its label field. Its buttons belong
  /// with the field, so clicking them doesn't count as clicking away.
  /// Below them, for Ac, Pr, Ts or Ar, a choice between the group and the
  /// element, so it's clear which one the label means, and after a divider
  /// Expand while the typed label is a group ChemKova knows or a placeholder
  /// with a definition, one for each of its options when it has several,
  /// and Add Definition for any placeholder, greyed out for the element.
  Widget _atomActions(int atomId) {
    final position = _editor.pagePositionOf(atomId);
    final typed = _typedLabel(atomId);
    final rest = readLabel(typed).rest;
    final readings = ambiguousLabels[rest];
    final atom = _editor.molecule.atoms[atomId]!;
    final isElement = atom.alias == null && atom.element.symbol == rest;
    final isPlaceholder = _editor.isPlaceholderLabel(atomId, typed);
    final options = isPlaceholder
        ? _editor.definitionOptions(atomId, typed)
        : const <DefinitionOption>[];
    Widget inField(Widget child) =>
        TapRegion(groupId: _labelTapGroup, child: child);
    return _actionBar(
      _toScreen(position),
      _popupGap(_labelFieldReach),
      [
        // An attachment point is no atom, so it has no charge.
        if (!isAttachmentPoint(atom))
          for (final (change, name, key) in [
            (1, 'Charge +', '+'),
            (-1, 'Charge −', '−'),
          ])
            inField(
              _action(
                name,
                () => _changeCharge(atomId, change),
                shortcut: key,
              ),
            ),
        inField(_deleteAction(() => _deleteAtom(atomId))),
      ],
      moreRows: [
        [
          if (readings != null) ...[
            inField(
              _action(
                readings.group,
                () => _setReading(atomId, rest, element: false),
                selected: atom.alias == rest,
              ),
            ),
            inField(
              _action(
                readings.element,
                () => _setReading(atomId, rest, element: true),
                selected: isElement,
              ),
            ),
            _actionDivider,
          ],
          if (_editor.isGroupLabel(typed, atomId: atomId))
            inField(_action('Expand', () => _expandLabel(atomId)))
          else if (isPlaceholder) ...[
            if (options.length == 1)
              inField(
                _action(
                  'Expand',
                  () => _expandDefinition(atomId, options.single),
                ),
              )
            else
              for (final option in options)
                inField(
                  _action(
                    'Expand to ${_editor.definitionName(option)}',
                    () => _expandDefinition(atomId, option),
                  ),
                ),
            inField(_action('Add Definition', () => _addDefinition(atomId))),
          ]
          // Greyed out for the element, such as argon, so the buttons
          // don't jump when switching between the readings.
          else if (readings != null)
            if (findPlaceholder(rest) == null ||
                _editor.legend.optionsFor(rest).isNotEmpty)
              inField(_action('Expand', null))
            else
              inField(_action('Add Definition', null)),
        ],
      ],
    );
  }

  /// The field stays open, so the other reading is one click away.
  void _setReading(int atomId, String label, {required bool element}) {
    _editor.setLabelReading(atomId, label, element: element);
    _showLabelText(atomId);
    widget.onChanged();
  }

  /// The label as typed so far, or the atom's own while the field is empty.
  String _typedLabel(int atomId) {
    final typed = _labelController.text;
    return typed.trim().isEmpty ? _editor.labelText(atomId) : typed;
  }

  /// Writes the start of the placeholder's definition below the drawing,
  /// for its fragment to be drawn on from, or a label typed after it.
  /// It may go below what's in view, so the view follows.
  void _addDefinition(int atomId) {
    final box = _editor.addDefinition(atomId, _typedLabel(atomId));
    _stopEditing();
    if (box != null) _bringIntoView(box);
    widget.onChanged();
  }

  /// Moves the view as little as it takes to show [box], and zooms out
  /// until it shows both [box] and what's in view now, if it doesn't fit.
  void _bringIntoView(PageBox box) {
    final visible = _editor.view.visiblePage(_canvasSize);
    final margin = _viewMargin / _pixelsPerPoint;
    final wanted = (
      topLeft: box.topLeft - Point2(margin, margin),
      bottomRight: box.bottomRight + Point2(margin, margin),
    );
    final fits =
        wanted.bottomRight.x - wanted.topLeft.x <=
            visible.bottomRight.x - visible.topLeft.x &&
        wanted.bottomRight.y - wanted.topLeft.y <=
            visible.bottomRight.y - visible.topLeft.y;
    if (fits) {
      final shift = Point2(
        math.max(0, wanted.bottomRight.x - visible.bottomRight.x) +
            math.min(0, wanted.topLeft.x - visible.topLeft.x),
        math.max(0, wanted.bottomRight.y - visible.bottomRight.y) +
            math.min(0, wanted.topLeft.y - visible.topLeft.y),
      );
      if (shift.x == 0 && shift.y == 0) return;
      _setView(_editor.view.pannedBy(shift * -_pixelsPerPoint));
      return;
    }
    _setView(
      CanvasView.showing((
        topLeft: Point2(
          math.min(visible.topLeft.x, wanted.topLeft.x),
          math.min(visible.topLeft.y, wanted.topLeft.y),
        ),
        bottomRight: Point2(
          math.max(visible.bottomRight.x, wanted.bottomRight.x),
          math.max(visible.bottomRight.y, wanted.bottomRight.y),
        ),
      ), _canvasSize),
    );
  }

  /// Room in logical pixels that [_bringIntoView] leaves around what it
  /// shows, clear of the view controls and panels at the edges.
  static const _viewMargin = 48.0;

  void _expandDefinition(int atomId, DefinitionOption option) {
    _editor.expandPlaceholder(atomId, _typedLabel(atomId), option);
    _stopEditing();
    widget.onChanged();
  }

  void _expandLabel(int atomId) {
    _editor.expandLabel(atomId, _typedLabel(atomId));
    _stopEditing();
    widget.onChanged();
  }

  /// Applies the label typed so far along with the charge, in one undo step.
  /// The field stays open with the new label, so a second click makes 2+.
  void _changeCharge(int atomId, int change) {
    _editor.setAtomLabel(atomId, _typedLabel(atomId), chargeChange: change);
    _showLabelText(atomId);
    widget.onChanged();
  }

  /// The field shows the atom's label again, selected, after a button in
  /// its popup changed it.
  void _showLabelText(int atomId) {
    final text = _editor.labelText(atomId);
    _labelController.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() {});
  }

  /// Centred below the bond, level with its lower end, so it doesn't cover
  /// a slanted one. Esc closes it, like the label.
  /// The bonds show as pictures, as students often don't know their names,
  /// in groups: orders with the dashed partial bond, then wedges, hashes
  /// and wavy bonds, which carry stereo, then unwedged hashes, which carry
  /// stereo outside rings and show depth in them, beside bold and
  /// perspective bonds, which only show depth. The
  /// tooltips name them and say what choosing them again does: the
  /// selected Double switches the side of its second line, and the selected
  /// Wedge, Hash or Perspective turns it around. For a bond crossing others, a picture of the
  /// crossing as it would become brings it to the front or moves it back.
  Widget _bondActions(int bondId) {
    final bond = _editor.molecule.bonds[bondId]!;
    // Molfiles can give double bonds crossed lines, which are drawn plain.
    final plain =
        bond.stereo == BondStereo.none || bond.stereo == BondStereo.crossed;
    Widget orderAction(BondOrder option, String tooltip) {
      final selected = plain && option == bond.order;
      final switchesSide =
          selected &&
          option == BondOrder.double &&
          _editor.canSwitchDoubleBondSide(bondId);
      return _pictureAction(
        BondPicture(order: option),
        tooltip,
        switchesSide
            ? () => _switchDoubleBondSide(bondId)
            : () => _setBondOrder(bondId, option),
        selected: selected,
      );
    }

    Widget stereoAction(BondStereo option, String tooltip) {
      final selected = bond.order == BondOrder.single && option == bond.stereo;
      return _pictureAction(
        BondPicture(stereo: option),
        tooltip,
        () => _setBondStereo(bondId, option),
        selected: selected,
      );
    }

    return _actionBar(
      _toScreen(_editor.pageBelowBond(bondId)),
      _popupGap(HighlightLayout.bandWidth / 2),
      [
        orderAction(BondOrder.single, 'Single bond'),
        orderAction(
          BondOrder.double,
          'Double bond (click again to put the second line on the other '
          'side)',
        ),
        orderAction(BondOrder.triple, 'Triple bond'),
        orderAction(
          BondOrder.partial,
          'Dashed bond, without stereochemistry: partial bond, as in a '
          'transition state, or hydrogen bond',
        ),
        _actionDivider,
        stereoAction(
          BondStereo.wedge,
          'Wedge, for stereochemistry: bond pointing towards you, from the '
          'stereocentre at its narrow end (click again to turn it around)',
        ),
        stereoAction(
          BondStereo.hash,
          'Hash, for stereochemistry: bond pointing away from you, from the '
          'stereocentre at its narrow end (click again to turn it around)',
        ),
        stereoAction(
          BondStereo.wavy,
          'Wavy bond, for stereochemistry: configuration unknown or mixed',
        ),
        _actionDivider,
        stereoAction(
          BondStereo.unwedgedHash,
          'Plain hashed bond: in a ring, a back edge for depth; elsewhere, '
          'for stereochemistry',
        ),
        _actionDivider,
        stereoAction(
          BondStereo.bold,
          'Bold bond, for depth without stereochemistry: front edge of a '
          'ring drawn in perspective',
        ),
        stereoAction(
          BondStereo.perspective,
          'Perspective bond, for depth without stereochemistry: widens '
          'towards a bold front edge (click again to turn it around)',
        ),
        if (_editor.canBringBondToFront(bondId)) ...[
          _actionDivider,
          _pictureAction(
            const CrossingPicture(inFront: true),
            'Bring to front',
            () => _bringBondToFront(bondId),
          ),
        ] else if (_editor.canMoveBondToBack(bondId)) ...[
          _actionDivider,
          _pictureAction(
            const CrossingPicture(inFront: false),
            'Move to back',
            () => _moveBondToBack(bondId),
          ),
        ],
        _deleteAction(() => _deleteBond(bondId)),
      ],
      takesFocus: true,
      top: _editor.pageTopOfBond(bondId),
    );
  }

  /// Below the arrow, with its four kinds by name and the one it is
  /// marked, in two rows, as one would be too wide for small windows.
  /// Delete and Backspace delete it too, as for bonds.
  Widget _arrowActions(int arrowId) {
    final bounds = _editor.arrowBoundsOf(arrowId);
    final kind = _editor.document.arrows[arrowId]!.kind;
    Widget kindAction(ArrowKind option, String name) => _action(
      name,
      () => _setArrowKind(arrowId, option),
      selected: option == kind,
    );
    return _actionBar(
      _toScreen(
        Point2(
          (bounds.topLeft.x + bounds.bottomRight.x) / 2,
          bounds.bottomRight.y,
        ),
      ),
      _popupGap(ArrowHandleOp.radius),
      [
        kindAction(ArrowKind.reaction, 'Reaction'),
        kindAction(ArrowKind.equilibrium, 'Equilibrium'),
        _deleteAction(() => _deleteArrow(arrowId)),
      ],
      moreRows: [
        [
          kindAction(ArrowKind.resonance, 'Resonance'),
          kindAction(ArrowKind.retrosynthesis, 'Retrosynthesis'),
        ],
      ],
      takesFocus: true,
      top: bounds.topLeft.y,
    );
  }

  /// Below the ring, so it doesn't hide it. It stays open, except after
  /// Delete, so the double bonds can be moved round again and again. It
  /// offers only what applies: what the ring isn't yet, so both for a
  /// partly unsaturated one such as cyclohexene, and Rotate Double Bonds
  /// only where they can move.
  Widget _ringActions(List<int> ring) {
    final molecule = _editor.molecule;
    final bottom = ring
        .map((id) => modelToPage(molecule.atoms[id]!.position))
        .reduce((a, b) => a.y > b.y ? a : b);
    final centre = modelToPage(ringCentre(molecule, ring));
    return _actionBar(
      _toScreen(Point2(centre.x, bottom.y)),
      _popupGap(HighlightLayout.bandWidth / 2),
      [
        if (!_editor.isRingSaturated(ring))
          _action('Saturated', () => _setRingSaturated(ring, true)),
        if (_editor.canUnsaturateRing(ring))
          _action('Unsaturated', () => _setRingSaturated(ring, false)),
        if (_editor.canRotateDoubleBonds(ring))
          _action('Rotate Double Bonds', () => _rotateDoubleBonds(ring)),
        _deleteAction(() => _deleteRing(ring)),
      ],
      takesFocus: true,
      top: ring
          .map((id) => modelToPage(molecule.atoms[id]!.position).y)
          .reduce(math.min),
    );
  }

  /// The explanation of the warnings whose highlight is under the pointer,
  /// below it like a popup. The panel below the canvas still lists them, as
  /// touch screens can't hover. It lets the pointer through, so it can't
  /// hide what's under it from clicks, and so its link is left out.
  Widget? _hoveredWarnings() {
    final hovered = _editor.hoveredWarnings;
    if (hovered == null) return null;
    final (:warnings, :anchor, :top, :onAtom) = hovered;
    return _hoverCard(
      anchor,
      top: top,
      onAtom: onAtom,
      color: warningBackground,
      lines: [for (final warning in warnings) warning.message],
    );
  }

  Widget _hoverCard(
    Point2 anchor, {
    double? top,
    required bool onAtom,
    required Color color,
    required List<String> lines,
  }) {
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomSingleChildLayout(
          delegate: _ActionBarLayout(
            _toScreen(anchor),
            _popupGap(
              onAtom ? _labelFieldReach : HighlightLayout.bandWidth / 2,
            ),
            top: top == null ? null : _toScreen(Point2(0, top)).dy,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Material(
              color: color,
              elevation: 2,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in lines)
                      _BalancedText(
                        line,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF222222),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  KeyEventResult _closeOnEscape(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _stopEditing();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Room in logical pixels that popups, the warning card and move handles
  /// keep from the highlight of what they act on, so it isn't crowded.
  static const _popupRoom = 10.0;

  /// The gap below an anchor for a popup, past a highlight reaching [reach]
  /// points below it.
  double _popupGap(double reach) => reach * _pixelsPerPoint + _popupRoom;

  /// From an atom to the edge of its label field, in points.
  static const _labelFieldReach = 0.75 * AcsStyle.fontSize;

  /// Centred [gap] logical pixels below [anchor], or above it when there's
  /// no room below, and moved sideways to stay inside the canvas. With
  /// [takesFocus], the bar has keyboard focus so Esc closes it; the atom's
  /// bar leaves focus to the label field. [top], on the page, is the top of
  /// what it acts on, when that isn't level with [anchor]. [moreRows] go below the
  /// actions, for bars too wide for one row; empty ones are left out.
  Widget _actionBar(
    Offset anchor,
    double gap,
    List<Widget> actions, {
    List<List<Widget>> moreRows = const [],
    bool takesFocus = false,
    double? top,
  }) => Positioned.fill(
    child: CustomSingleChildLayout(
      delegate: _ActionBarLayout(
        anchor,
        gap,
        top: top == null ? null : _toScreen(Point2(0, top)).dy,
      ),
      child: Focus(
        autofocus: takesFocus,
        canRequestFocus: takesFocus,
        skipTraversal: !takesFocus,
        onKeyEvent: _closeOnEscape,
        child: Material(
          color: Colors.white,
          elevation: 2,
          borderRadius: BorderRadius.circular(4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Wraps onto another line in windows too narrow for it.
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions,
              ),
              for (final row in moreRows)
                if (row.isNotEmpty)
                  Row(mainAxisSize: MainAxisSize.min, children: row),
            ],
          ),
        ),
      ),
    ),
  );

  static const _selectedActionBackground = Color(0xFFE4E4E4);

  /// Disabled for a null [onPressed].
  /// A [shortcut], such as Ctrl+C, is its tooltip, so the popup stays short
  /// while the key can be found; the tooltip doesn't repeat the label.
  Widget _action(
    String label,
    VoidCallback? onPressed, {
    bool selected = false,
    String? shortcut,
  }) {
    final button = TextButton(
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
    return shortcut == null
        ? button
        : Tooltip(message: shortcut, child: button);
  }

  /// A picture instead of text, for bonds, whose names students often
  /// don't know.
  Widget _pictureAction(
    Widget picture,
    String tooltip,
    VoidCallback onPressed, {
    bool selected = false,
  }) => IconButton(
    onPressed: onPressed,
    tooltip: tooltip,
    iconSize: BondPicture.size.width,
    style: IconButton.styleFrom(
      backgroundColor: selected ? _selectedActionBackground : null,
      padding: const EdgeInsets.all(5),
      minimumSize: const Size(36, 36),
      // Otherwise Flutter pads each button to 48 pixels for touch, which
      // makes the bond popup too wide for small windows.
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    icon: picture,
  );

  static const _actionDivider = SizedBox(
    height: 20,
    child: VerticalDivider(width: 9, thickness: 1),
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

  /// Dragged to move the atom, for those who don't know they can hold it
  /// and drag on, above its label as the selection's handles are above it.
  Widget _atomMoveHandle(int atomId) {
    final position = _toScreen(_editor.pagePositionOf(atomId));
    final label = _editor.labelWhileTyping(atomId, _labelController.text);
    final spans = label.spans.isEmpty
        ? [LabelSpan(_editor.labelLead(atomId))]
        : label.spans;
    final symbolWidth = _labelWidth([
      label.spans.isEmpty ? spans.single : label.lead,
    ]);
    final left =
        position.dx -
        (label.spans.isEmpty ? 0 : _labelWidth(label.beforeLead)) -
        symbolWidth / 2;
    final width = _labelWidth(spans);
    return _moveHandle(
      atomIds: {atomId},
      above: Offset(
        left + width / 2,
        position.dy - _labelFieldReach * _pixelsPerPoint,
      ),
      right: Offset(left + width, position.dy),
      tooltip: 'Move (or hold the atom and drag, or Shift+click and drag)',
      close: _applyLabel,
    );
  }

  Widget _bondMoveHandle(int bondId) {
    final bond = _editor.molecule.bonds[bondId]!;
    return _moveHandleOver({bond.begin, bond.end}, 'Move (or drag the bond)');
  }

  Widget _ringMoveHandle(List<int> ring) =>
      _moveHandleOver(ring.toSet(), 'Move (or drag from inside the ring)');

  /// Above the middle of [atomIds], or right of them, past the highlight
  /// of their bonds.
  Widget _moveHandleOver(Set<int> atomIds, String tooltip) {
    final points = [
      for (final id in atomIds) _toScreen(_editor.pagePositionOf(id)),
    ];
    final left = points.map((p) => p.dx).reduce(math.min);
    final right = points.map((p) => p.dx).reduce(math.max);
    final top = points.map((p) => p.dy).reduce(math.min);
    final bottom = points.map((p) => p.dy).reduce(math.max);
    final reach = HighlightLayout.bandWidth / 2 * _pixelsPerPoint;
    return _moveHandle(
      atomIds: atomIds,
      above: Offset((left + right) / 2, top - reach),
      right: Offset(right + reach, (top + bottom) / 2),
      tooltip: tooltip,
      close: _stopEditing,
    );
  }

  /// Drawn like the selection's rotation and reflect handles, a symbol
  /// without a button, but in ChemKova's green, as what it moves has the
  /// green highlight while its popup is open. It sits above [above], the top
  /// middle of what it moves, as far as the selection's handles keep from
  /// it, or right of [right] at the canvas's top edge. The tooltip names the
  /// other ways, as the handle is how they're found. [close] closes the
  /// popup, or applies a label, first.
  Widget _moveHandle({
    required Set<int> atomIds,
    required Offset above,
    required Offset right,
    required String tooltip,
    required VoidCallback close,
  }) {
    final distance =
        _MoveHandlePainter.distance * _pixelsPerPoint + _popupRoom / 2;
    const grab = RotationHandleOp.radius + 2;
    final size = 2 * grab * _pixelsPerPoint;
    final over = above - Offset(0, distance);
    final centre = over.dy - size / 2 >= 0 ? over : right + Offset(distance, 0);
    return Positioned(
      left: centre.dx - size / 2,
      top: centre.dy - size / 2,
      width: size,
      height: size,
      child: TapRegion(
        groupId: _labelTapGroup,
        child: Tooltip(
          message: tooltip,
          child: MouseRegion(
            cursor: SystemMouseCursors.move,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) => _pickUpByHandle(atomIds, close, event),
              onPointerMove: _onHandleMove,
              onPointerUp: _onHandleUp,
              onPointerCancel: _onCancel,
              child: CustomPaint(painter: _MoveHandlePainter(_pixelsPerPoint)),
            ),
          ),
        ),
      ),
    );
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
      left: _toScreen(position).dx - leftOfAtom,
      top: _toScreen(position).dy,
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
                cursorColor: Colors.black,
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
/// A line with arrowheads at both ends and a bar across its middle.
/// Acts once when pressed, and again and again while held, as scroll
/// arrows do, with a mouse or a finger.
class _RepeatingButton extends StatefulWidget {
  const _RepeatingButton({
    required this.onPressed,
    required this.size,
    required this.child,
  });

  final VoidCallback onPressed;
  final Size size;
  final Widget child;

  @override
  State<_RepeatingButton> createState() => _RepeatingButtonState();
}

class _RepeatingButtonState extends State<_RepeatingButton> {
  Timer? _repeat;

  void _start() {
    widget.onPressed();
    _repeat = Timer(const Duration(milliseconds: 400), () {
      _repeat = Timer.periodic(
        const Duration(milliseconds: 50),
        (_) => widget.onPressed(),
      );
    });
  }

  void _stop() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () {},
    onTapDown: (_) => _start(),
    onTapUp: (_) => _stop(),
    onTapCancel: _stop,
    customBorder: const CircleBorder(),
    child: SizedBox.fromSize(size: widget.size, child: widget.child),
  );
}

/// An arrow along its box, its tail at the middle of the pad and its head
/// at the edge, pointing the way [direction] does.
class _PanArrowPainter extends CustomPainter {
  const _PanArrowPainter(this.direction);

  final Point2 direction;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black87
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final forward = Offset(direction.x, direction.y);
    final side = Offset(-forward.dy, forward.dx);
    final centre = size.center(Offset.zero);
    final half = math.max(size.width, size.height) / 2;
    final tail = centre - forward * (half - 6);
    final tip = centre + forward * (half - 2.5);
    const head = 4.0;
    canvas
      ..drawLine(tail, tip, paint)
      ..drawPath(
        Path()
          ..moveTo(
            (tip - forward * head + side * head).dx,
            (tip - forward * head + side * head).dy,
          )
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(
            (tip - forward * head - side * head).dx,
            (tip - forward * head - side * head).dy,
          ),
        paint,
      );
  }

  @override
  bool shouldRepaint(_PanArrowPainter oldDelegate) =>
      oldDelegate.direction != direction;
}

/// Wraps into lines of even length, as narrow as the lines it needs at the
/// full width allow, so the last line doesn't end up with a lone word, as
/// CSS's `text-wrap: balance` does.
class _BalancedText extends StatelessWidget {
  const _BalancedText(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        textWidthBasis: TextWidthBasis.longestLine,
      );
      int linesAt(double width) {
        painter.layout(maxWidth: width);
        return painter.computeLineMetrics().length;
      }

      final lines = linesAt(constraints.maxWidth);
      var narrow = 0.0;
      var wide = painter.width;
      if (lines > 1) {
        while (wide - narrow > 1) {
          final middle = (narrow + wide) / 2;
          if (linesAt(middle) > lines) {
            narrow = middle;
          } else {
            wide = middle;
          }
        }
      }
      painter.dispose();
      // Rounded up, as the Text may measure a fraction wider.
      return SizedBox(
        width: math.min(wide.ceilToDouble() + 1, constraints.maxWidth),
        child: Text(text, style: style),
      );
    },
  );
}

/// Four arrows out from the middle, in the sizes, in points, of the
/// selection's rotation and reflect handles, so it reads as one of them.
class _MoveHandlePainter extends CustomPainter {
  _MoveHandlePainter(this.pixelsPerPoint);

  final double pixelsPerPoint;

  /// From the label's edge to the handle's middle, as the selection's
  /// handles keep from its box.
  static const distance = RotationHandleOp.radius + 4;

  static final _line = Paint()
    ..color = chemKovaGreen
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9;
  static final _head = Paint()..color = chemKovaGreen;

  @override
  void paint(Canvas canvas, Size size) {
    const radius = RotationHandleOp.radius;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(pixelsPerPoint);
    for (final direction in const [
      Offset(1, 0),
      Offset(-1, 0),
      Offset(0, 1),
      Offset(0, -1),
    ]) {
      final across = Offset(-direction.dy, direction.dx);
      final tip = direction * (radius + 1);
      canvas
        ..drawLine(Offset.zero, tip - direction * 2, _line)
        ..drawPath(
          Path()..addPolygon([
            tip,
            tip - direction * 2.2 + across * 1.5,
            tip - direction * 2.2 - across * 1.5,
          ], true),
          _head,
        );
    }
  }

  @override
  bool shouldRepaint(_MoveHandlePainter oldDelegate) =>
      oldDelegate.pixelsPerPoint != pixelsPerPoint;
}

class _ActionBarLayout extends SingleChildLayoutDelegate {
  _ActionBarLayout(this.anchor, this.gap, {double? top})
    : top = top ?? anchor.dy;

  final Offset anchor;
  final double gap;

  /// The top of what the bar acts on, which it keeps [gap] above when
  /// there's no room below.
  final double top;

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
    final y = fitsBelow
        ? below
        : math.max(_margin, top - gap - childSize.height);
    return Offset(left, y);
  }

  @override
  bool shouldRelayout(_ActionBarLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      gap != oldDelegate.gap ||
      top != oldDelegate.top;
}

final class _Click {
  const _Click(this.position, this.atomId, this.bondId, this.before);

  final Offset position;

  /// The atom or bond clicked; both are null for a click on empty space.
  final int? atomId;
  final int? bondId;

  /// The drawing before the click changed it.
  final Document before;

  /// Whether a press on [pressedAtomId] or [pressedBondId] at [pressedAt]
  /// makes this click a double click: on the same atom or bond, or on the
  /// atom this click placed.
  bool isFollowedBy(int? pressedAtomId, int? pressedBondId, Offset pressedAt) {
    if ((pressedAt - position).distance > DrawingCanvasState._doubleClickSlop) {
      return false;
    }
    if (pressedBondId != null) return bondId == pressedBondId;
    if (pressedAtomId == null) return false;
    return atomId == null && bondId == null
        ? !before.molecule.atoms.containsKey(pressedAtomId)
        : atomId == pressedAtomId;
  }
}

/// Lays its text out as the label is drawn, so the field's caret and
/// selection fit the drawing underneath. Hydrogen counts are smaller, as in
/// the label itself; a text field can't lower them, so they stay on the
/// line. The charge at the end takes next to no room, as it's drawn apart
/// from the label, beside the atom where it was turned to.
class _LabelEditingController extends TextEditingController {
  static final _runs = RegExp(r'[\d+\-−]+|[^\d+\-−]+');
  static final _small = RegExp(r'^[\d+\-−]');

  /// Small enough to take no room, as Flutter needs a size above zero.
  static const _hiddenFontSize = 0.01;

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
    final end = chargeStart(text) ?? text.length;
    return TextSpan(
      style: style,
      children: [
        for (final match in _runs.allMatches(text.substring(0, end)))
          TextSpan(
            text: match[0],
            style: match[0]!.startsWith(_small) ? subscript : null,
          ),
        if (end < text.length)
          TextSpan(
            text: text.substring(end),
            style: style?.copyWith(fontSize: _hiddenFontSize, letterSpacing: 0),
          ),
      ],
    );
  }
}
