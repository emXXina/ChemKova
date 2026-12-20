// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:chemkova_core/chemkova_core.dart'
    show
        ArrowKind,
        BondOrder,
        BondStereo,
        BracketKind,
        Document,
        Frame,
        Point2,
        TextItem,
        TextScript,
        findPlaceholder,
        isAttachmentPoint;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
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
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, RenderProxyBox;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/atom_label.dart';
import '../editor/brackets.dart';
import '../editor/coordinates.dart';
import '../editor/drawing.dart';
import '../editor/editor.dart';
import '../editor/frames.dart';
import '../editor/geometry.dart';
import '../editor/latex_symbols.dart';
import '../editor/label_caret.dart';
import '../editor/legend.dart';
import '../editor/reaction_cycles.dart';
import '../editor/renderer.dart';
import '../editor/ring_template.dart';
import '../editor/text_format.dart';
import '../editor/view.dart';
import '../editor/warnings.dart';
import 'bond_picture.dart';
import 'drawing_painter.dart';
import 'popup_buttons.dart';
import 'popup_pictures.dart';
import 'shortcut_keys.dart';
import 'template_panel.dart';
import 'text_editing.dart';
import 'theme.dart';

/// The ways of placing freely, with snapping off, that the hint during
/// drags names.
enum FreePlacement {
  /// Shift held.
  shift,

  /// A second finger resting on the canvas, or one holding the hint, on a
  /// touch screen.
  touch,
}

/// How many drags placed freely one way hide the hint naming that way.
const freeHintUses = 5;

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
    required this.onSaveAsTemplate,
    required this.onSaveAsGroup,
    required this.onFrameSize,
    required this.onTemplateDropped,
    this.showsViewControls = true,
    this.sideMargins = EdgeInsets.zero,
    this.fitsAtTop = false,
    this.popupMargins = EdgeInsets.zero,
    this.recordedFrame,
    this.onLongPressMoves,
    this.onWindowResizedByHand,
    this.showsShiftHint = true,
    this.showsTouchHint = true,
    this.onPlacedFreely,
  });

  /// Whether a drag with the mouse, or one by touch or pen, shows the hint
  /// at the canvas's edge naming how to place freely: Shift, or holding the
  /// hint or a second finger. Either still shows while a drag seems to
  /// fight the snapping.
  final bool showsShiftHint;
  final bool showsTouchHint;

  /// Called once a drag that was placed freely ends, for each way it was.
  final ValueChanged<FreePlacement>? onPlacedFreely;

  /// Called after a layout where the window changed size by the user's
  /// hand, as told apart from a size [DrawingCanvasState.expectWindowSize]
  /// said ChemKova gives it and from the screen's scale changing.
  final VoidCallback? onWindowResizedByHand;

  /// Called when a press held long enough picks up what's under it, so a
  /// drag from then on moves it, such as a structure held by its bond or a
  /// caption moved alone, which presentation mode's key caps name Long
  /// drag. Not for empty canvas, where a drag still selects.
  final VoidCallback? onLongPressMoves;

  /// Room kept at the canvas's left and right sides by Fit, the zoom and
  /// the arrows, and by the drawing when it's fitted, more than usual, as
  /// Shorts keep their sides clear where they meet the window's.
  final EdgeInsets sideMargins;

  /// Whether Fit, opening a drawing and resizing the window show the
  /// drawing just below the canvas's top, with room for the rotation
  /// handle, rather than a little above centre, as in Shorts, where it then
  /// sits just below presentation mode's caption.
  final bool fitsAtTop;

  /// Room popups and warning cards keep at the canvas's left and right
  /// sides, more than usual, as in Shorts, from the window's sides and from
  /// the Templates panel alike.
  final EdgeInsets popupMargins;

  /// The frame recorded alone, whose lines and name aren't drawn meanwhile,
  /// so videos don't show them at their edges; the recorder's red border
  /// marks it on screen instead.
  final Frame? recordedFrame;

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

  /// Save as Template… in the selection's popup, which the parent asks a
  /// name for and saves in the library.
  final VoidCallback onSaveAsTemplate;

  /// Save as Group… in the selection's popup, which the parent asks a label
  /// for and saves in the library.
  final VoidCallback onSaveAsGroup;

  /// The ruler in a frame's popup, which the parent answers with the Frame
  /// Size dialog.
  final ValueChanged<int> onFrameSize;

  /// A custom template dragged in and dropped, so the parent takes in the
  /// groups its file carries.
  final ValueChanged<Document> onTemplateDropped;

  /// Whether Fit, the zoom and the arrows are in the canvas's corner; the
  /// parent places them itself otherwise, from
  /// [DrawingCanvasState.viewControls].
  final bool showsViewControls;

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
    fontFamilyFallback: AcsStyle.fontFamilyFallback,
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

  /// Fingers that touched the canvas while another pointer pressed or
  /// dragged, and fingers holding the hint, which turn snapping off as
  /// Shift does until they're lifted.
  final _freeingFingers = <int>{};
  final _hintFingers = <int>{};

  /// Freeing fingers still down after their drag ended, whose release is
  /// left alone.
  final _spentFingers = <int>{};

  /// The kind of pointer that pressed last, which the hint's wording and
  /// whether it can be held depend on.
  PointerDeviceKind? _pressKind;
  Duration _pressTime = Duration.zero;
  Offset _pressedWhere = Offset.zero;
  Offset _dragAt = Offset.zero;
  Document? _documentAtPress;

  /// Whether a handle being dragged has moved past the slop.
  var _handleMoved = false;

  /// The ways the drag under way has been placed freely.
  final _placedFreely = <FreePlacement>{};

  /// Whether the drag under way seems to fight the snapping, which shows
  /// the hint even once it's learned.
  var _fightsSnapping = false;

  /// The drag's pointer positions over the last [_fightWindow].
  final _recentMoves = <(Duration, Offset)>[];

  /// The last drag that changed the drawing, by what it was before and
  /// where and when the drag started.
  ({Document before, Offset at, Duration time})? _lastDrop;

  /// A pointer staying within [_fightArea] for [_fightWindow] while moving
  /// back and forth over [_fightPath], turning back [_fightTurns] times, is
  /// taken to be fighting the snapping. The area is wide, as an arrow's
  /// snaps jump farther than an atom's, and the turns tell wobbling from a
  /// slow drag on.
  static const _fightWindow = Duration(milliseconds: 1500);
  static const _fightArea = 64.0;
  static const _fightPath = 60.0;
  static const _fightTurns = 3;
  static const _fightStep = 2.0;

  /// The pointer dragging a ring or template in from the Templates panel,
  /// while it's over the canvas, which a second finger turns snapping off
  /// for too, and the last pointer pressed anywhere in the window, which
  /// such a drag starts with.
  int? _panelPointer;
  var _panelDragOver = false;
  ({int pointer, PointerDeviceKind kind, Duration time})? _lastDown;

  /// A drag starting within [_redragSlop] of where one that was undone
  /// started, within [_redragTime], is taken to try it again freely.
  static const _redragSlop = 24.0;
  static const _redragTime = Duration(minutes: 1);

  /// How far above the canvas's bottom the drag must be for the hint to
  /// stay there rather than move to the top.
  static const _hintClearance = 120.0;
  var _hintAtTop = false;

  /// Opens a popup when a press is held, or picks up a held atom, bond or
  /// ring.
  Timer? _longPress;

  /// What holding picked up, an atom, a bond with its atoms or a ring, with
  /// where the press was, until the pointer moves it or lets go: it's shown
  /// selected under the move pointer, a drag moves it alone, and letting go
  /// without moving opens its label or popup, as holding texts and arrows
  /// opens theirs. Bonds to atoms outside it stretch.
  ({Offset from, PointerDeviceKind kind, Document document, VoidCallback onLetGo})?
  _held;

  Timer? _doubleClickWindow;

  /// How far apart, in logical pixels, the two clicks of a double click may
  /// be.
  static const _doubleClickSlop = 12.0;

  int? _editedAtomId;

  /// The bond whose popup is open, offering its orders and Delete.
  int? _editedBondId;

  /// The atoms of the ring whose popup is open, opened from its inside.
  List<int>? _editedRing;

  /// The reaction cycle whose popup is open, opened from its band, and
  /// where on the page it was opened, which the popup stands below.
  ({ReactionCycle cycle, Point2 at})? _editedCycle;

  /// The arrow whose popup is open, offering its kinds and Delete.
  int? _editedArrowId;

  /// The bracket whose popup is open, offering its shapes and Delete.
  int? _editedBracketId;

  /// The frame whose popup is open, and where it was opened, as a frame
  /// can be larger than the canvas, so its popup sits by the pointer.
  ({int id, Point2 at})? _editedFrame;

  /// The side of the margin being dragged by its dashed line, for the
  /// cursor.
  FrameSide? _draggedMarginSide;

  /// The side of a frame's margin under the pointer, for the cursor.
  FrameSide? _hoveredMarginSide;

  /// The charge, by its atom, or the electron pair or radical electron
  /// whose popup is open, which has the trash can.
  int? _editedChargeAtomId;
  ElectronMarkRef? _editedElectronMark;

  /// The text being typed, centred on [_textAnchor] on the page; null for a
  /// new one, which is added once it's applied.
  int? _editedTextId;

  /// The formula caption or reaction sign whose popup is open, which has no
  /// field: a formula is worked out rather than typed, and a plus or minus has
  /// nothing to type.
  int? _fixedTextId;
  Point2? _textAnchor;
  final _textController = StyledTextController();
  final _textFocus = FocusNode();

  /// Where on the page the popup of empty canvas was opened, which offers
  /// Paste, and whether there's anything to paste.
  Point2? _pastePoint;
  var _canPaste = false;

  /// Where the click that opened the popup of a ring, a charge or an
  /// electron mark was, while a second click there would make it a double
  /// click, which leaves the popup open.
  Offset? _openingClick;
  final _labelController = _LabelEditingController();
  final _labelFocus = FocusNode();

  /// Where the label field was clicked, on the page, while the button is
  /// down.
  Point2? _labelClick;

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
    GestureBinding.instance.pointerRouter.addGlobalRoute(_watchAnyPointer);
    _editor.spanWidth = DrawingPainter.spanWidth;
    // The popup's buttons show the style of what's selected.
    _textController.addListener(() {
      if (_textAnchor == null) return;
      _placeCaretOnStack();
      setState(() {});
    });
    // The caret shows only while the field has focus.
    _textFocus.addListener(() {
      if (_textAnchor != null) setState(() {});
    });
    // The painter redraws the label as it's typed, and the caret moves.
    _labelController.addListener(() {
      if (_editedAtomId == null) return;
      _placeLabelCaretOnStack();
      setState(() {});
    });
    _labelFocus.addListener(() {
      if (_editedAtomId != null) setState(() {});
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

  /// The handle a pointer is dragging until it's let go: a shaping or
  /// joining handle of the arrow whose popup is open, a frame's handle or
  /// margin line, or the radius handle of the cycle whose popup is open.
  ({
    int pointer,
    int device,
    void Function(Point2 pagePosition) onMove,
    void Function(PointerUpEvent event) onUp,
    VoidCallback onCancel,
  })?
  _handleDrag;

  /// Whether the pointer is over a handle that's dragged so, or an arrow
  /// end's handle, for the cursor.
  bool _overShapeHandle = false;

  /// The point on the arrow whose popup is open, which has its own popup
  /// with the trash can, in place of the arrow's.
  ({int arrowId, int index})? _editedArrowPoint;

  /// The trackpad pinch's scale so far, to zoom by each change of it.
  double _pinchScale = 1;

  /// Where a mouse or pen last was over the canvas, hovering or pressed,
  /// so the highlight can follow when the view moves under a pointer that
  /// stays still, and keys find it after a click or an edit.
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

  /// Where a key's zoom stays fixed: the pointer while it's over the canvas,
  /// as keys act on what's under it, and the middle of the canvas otherwise.
  Point2 get _pointerOrMiddle => switch (_hoverPosition) {
    final at? => Point2(at.dx, at.dy),
    null => _canvasMiddle,
  };

  /// To the next zoom step, around the middle of the canvas, as the + button
  /// does, or around the pointer for [aroundPointer], as Ctrl and + does.
  void zoomIn({bool aroundPointer = false}) => _setView(
    _editor.view.stepped(
      aroundPointer ? _pointerOrMiddle : _canvasMiddle,
      inwards: true,
    ),
  );

  void zoomOut({bool aroundPointer = false}) => _setView(
    _editor.view.stepped(
      aroundPointer ? _pointerOrMiddle : _canvasMiddle,
      inwards: false,
    ),
  );

  /// To [percent] as the zoom shows it, within the limits, around the
  /// middle of the canvas, as typed into the zoom.
  void zoomTo(double percent) => _setView(
    _editor.view.zoomedTo(CanvasView.zoomForPercent(percent), _canvasMiddle),
  );

  /// Moves the view a step the way [direction] points, such as left for
  /// (-1, 0), as the arrow keys and the arrows below the zoom do.
  void panView(Point2 direction) =>
      _setView(_editor.view.pannedBy(direction * -panStep));

  /// How far [panView] moves the view, in logical pixels.
  static const panStep = 40.0;

  /// Where [box] is in the window, in logical pixels, or null before the
  /// canvas is laid out, as for recording a frame.
  Rect? windowRectOf(PageBox box) {
    final render = context.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return null;
    }
    return Rect.fromPoints(
      render.localToGlobal(_toScreen(box.topLeft)),
      render.localToGlobal(_toScreen(box.bottomRight)),
    );
  }

  /// Where the canvas is in the window, in logical pixels, or null before
  /// it's laid out.
  Rect? get windowRect {
    final render = context.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return null;
    }
    return render.localToGlobal(Offset.zero) & render.size;
  }

  /// What the canvas painted last, kept for [drawingPicture].
  DrawingPainter? _painter;

  /// The drawing as the canvas paints it, on white, in window coordinates
  /// and reaching past the canvas's edges, for recording a frame that
  /// reaches past them: the video shows it there, below the window's
  /// picture cut at the canvas. Null before the canvas is painted.
  ui.Picture? drawingPicture() {
    final painter = _painter;
    final rect = windowRect;
    if (painter == null || rect == null) return null;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawPaint(Paint()..color = Colors.white)
      ..translate(rect.left, rect.top);
    painter.paint(canvas, rect.size);
    return recorder.endRecording();
  }

  final _viewControlsKey = GlobalKey(debugLabel: 'view controls');

  /// Where Fit, the zoom and the arrows are in the window, wherever they're
  /// placed, with their cards' shadows, so recordings of a frame can leave
  /// them out.
  Rect? get viewControlsWindowRect {
    final render = _viewControlsKey.currentContext?.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return null;
    }
    return (render.localToGlobal(Offset.zero) & render.size).inflate(
      floatingGlowBlur * 2,
    );
  }

  /// [ops] without the recorded frame's lines, and without the bands and
  /// handles that highlight or select it, which also lie along its edges.
  List<DrawOp> _withoutRecordedFrame(List<DrawOp> ops) {
    final frame = widget.recordedFrame;
    if (frame == null) return ops;
    // Point2 has no equality of its own.
    (double, double) key(Point2 point) => (point.x, point.y);
    final page = framePageBox(frame);
    final pageKey = (key(page.topLeft), key(page.bottomRight));
    final sides = {
      for (final (from, to) in boxSides(frameCutBox(frame)))
        (key(from), key(to)),
    };
    final handles = {
      for (final handle in FrameHandle.values) key(handle.on(page)),
    };
    return [
      for (final op in ops)
        if (!switch (op) {
          FrameOp() => (key(op.page.topLeft), key(op.page.bottomRight)) ==
              pageKey,
          BondHighlightOp() => sides.contains((key(op.from), key(op.to))),
          SelectedBondOp() => sides.contains((key(op.from), key(op.to))),
          FrameHandleOp() => handles.contains(key(op.centre)),
          _ => false,
        })
          op,
    ];
  }

  /// Shows the whole drawing, zoomed out until it fits, for when the view
  /// has been moved away from it and it's lost. [keepZoom] keeps the zoom
  /// where the drawing fits at it, as for Fit, instead of going back to the
  /// default, as for an opened drawing.
  void fitDrawing({bool keepZoom = false}) => _setView(
    CanvasView.showing(
      _editor.drawingBounds,
      _canvasSize,
      upTo: keepZoom ? _editor.view.zoom : CanvasView.defaultZoom,
      handleRoom: _handleRoom,
      left: widget.sideMargins.left,
      right: widget.sideMargins.right,
    ),
  );

  /// Room for the rotation handle above a drawing shown at the top, for
  /// [DrawingCanvas.fitsAtTop].
  double? get _handleRoom =>
      widget.fitsAtTop ? Editor.rotationHandleRoom : null;

  /// Adds a frame from File → Add Frame and brings all of it into view,
  /// zoomed out as needed but never in, as Fit does. Returns its id.
  int addFrame(FramePreset preset) {
    _stopEditing();
    final id = _editor.addFrame(preset);
    _setView(
      CanvasView.showing(
        _editor.frameBoundsOf(id),
        _canvasSize,
        upTo: _editor.view.zoom,
      ),
    );
    return id;
  }

  /// The window's size at the last layout, to tell a resized window from
  /// the canvas changing size inside it.
  Size _windowSize = Size.zero;

  /// The view the last resize fitted the drawing into, and the zoom from
  /// before it, so growing the window again zooms back in to that zoom
  /// while nothing else has changed the view since.
  CanvasView? _fittedOnResize;
  double _zoomBeforeResize = CanvasView.defaultZoom;

  /// The screen's pixels per logical pixel at the last layout.
  double _windowRatio = 0;

  /// While ChemKova gives the window a recording's shape or its own back,
  /// the size it said the window gets, or null where it couldn't say, and
  /// once the window got there, that size, so a resize back to it isn't
  /// taken for one by hand; [_expecting] until it's there, for at most
  /// [_expectedFor].
  Size? _givenWindow;
  var _expecting = false;
  final _expectedSince = Stopwatch();
  static const _expectedFor = Duration(seconds: 1);

  /// How far the window may end up from the size it was given, in logical
  /// pixels, as the runners round.
  static const _givenSlack = 2.0;

  /// Keeps the zoom, and what was in the canvas's middle there, while the
  /// window takes [size], in logical pixels, or a size ChemKova can't tell
  /// for null, rather than zooming out to fit the drawing as a resize by
  /// hand does, until it has it or a second has passed.
  void expectWindowSize(Size? size) {
    _givenWindow = size;
    _expecting = true;
    _expectedSince
      ..reset()
      ..start();
    if (size != null && _near(_windowSize, size)) _expecting = false;
  }

  /// For a runner that couldn't change the window after all.
  void stopExpectingWindowSize() {
    _expecting = false;
    _givenWindow = null;
  }

  static bool _near(Size a, Size b) =>
      (a.width - b.width).abs() <= _givenSlack &&
      (a.height - b.height).abs() <= _givenSlack;

  /// Whether [window] is a size ChemKova gave the window, or one on its
  /// way there.
  bool _givenWindowSize(Size window) {
    final given = _givenWindow;
    if (_expecting && _expectedSince.elapsed > _expectedFor) {
      _expecting = false;
    }
    if (_expecting) {
      if (given != null && _near(window, given)) _expecting = false;
      return true;
    }
    return given != null && _near(window, given);
  }

  /// Keeps the zoom and the page point in the canvas's middle, as when the
  /// window takes a recording's shape, and counts that zoom as the one from
  /// before any resize, so a later resize by hand fits from there.
  void _keepZoomAndMiddle(Point2 oldSize, Point2 size) {
    final view = _editor.view;
    final kept = oldSize.x > 0 && oldSize.y > 0
        ? CanvasView(
            origin:
                view.toPage(oldSize * 0.5) - size * (0.5 / view.pixelsPerPoint),
            zoom: view.zoom,
          )
        : view;
    _zoomBeforeResize = kept.zoom;
    _fittedOnResize = null;
    if (identical(kept, view)) return;
    _editor.view = kept;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_editor.view, kept)) return;
      _setView(kept);
    });
  }

  /// Fits the drawing into the canvas when the window was resized, during
  /// layout so the new size never shows the old view. The canvas changing
  /// size inside the window, as when a warning shows below it, keeps the
  /// view, so the drawing doesn't move under the pointer. A first layout,
  /// or one from or to nothing, as when the window is minimised, keeps the
  /// view, as does an empty drawing.
  void _resized(Point2 size, Size window, double ratio) {
    final oldSize = _canvasSize;
    _canvasSize = size;
    final old = _windowSize;
    final oldRatio = _windowRatio;
    _windowSize = window;
    _windowRatio = ratio;
    if (old == window ||
        old.isEmpty ||
        window.isEmpty ||
        size.x <= 0 ||
        size.y <= 0) {
      return;
    }
    if (_givenWindowSize(window)) {
      _keepZoomAndMiddle(oldSize, size);
      return;
    }
    _givenWindow = null;
    // The screen's scale changes as the window moves to another monitor,
    // which isn't the user resizing it.
    if (ratio == oldRatio && widget.onWindowResizedByHand != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onWindowResizedByHand?.call();
      });
    }
    final bounds = _editor.drawingBounds;
    if (bounds == null) return;
    if (!identical(_editor.view, _fittedOnResize)) {
      _zoomBeforeResize = _editor.view.zoom;
    }
    final view = CanvasView.showing(
      bounds,
      size,
      upTo: _zoomBeforeResize,
      handleRoom: _handleRoom,
      left: widget.sideMargins.left,
      right: widget.sideMargins.right,
    );
    _fittedOnResize = view;
    _editor.view = view;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_editor.view, view)) return;
      _setView(view);
    });
  }

  Point2 _toPage(Offset position) =>
      _editor.view.toPage(Point2(position.dx, position.dy));

  Offset _toScreen(Point2 page) {
    final screen = _editor.view.toScreen(page);
    return Offset(screen.x, screen.y);
  }

  /// Whether something on the canvas is under way that Esc ends first, such
  /// as a popup or a label being typed.
  bool get isBusy => _isEditing;

  bool get _isEditing =>
      _editedAtomId != null ||
      _editedBondId != null ||
      _editedRing != null ||
      _editedCycle != null ||
      _editedArrowId != null ||
      _editedBracketId != null ||
      _editedFrame != null ||
      _editsMark ||
      _fixedTextId != null ||
      _textAnchor != null ||
      _pastePoint != null;

  bool get _editsMark =>
      _editedChargeAtomId != null || _editedElectronMark != null;

  void _onHover(PointerHoverEvent event) {
    _hoverPosition = event.localPosition;
    _readModifiers();
    final arrowId = _editedArrowId;
    final cycle = _editedCycle;
    final position = _toPage(event.localPosition);
    final over =
        (arrowId != null &&
            (_editor.arrowShapeHandleAt(arrowId, position) != null ||
                _editor.arrowJoinHandleAt(arrowId, position) != null ||
                _editor.isOnArrowEnd(arrowId, position))) ||
        (cycle != null &&
            _editor.isOnCycleRadiusHandle(cycle.cycle, cycle.at, position)) ||
        _frameHandleUnder(position) != null;
    if (over != _overShapeHandle) setState(() => _overShapeHandle = over);
    final marginSide = over ? null : _editor.frameMarginUnder(position)?.side;
    if (marginSide != _hoveredMarginSide) {
      setState(() => _hoveredMarginSide = marginSide);
    }
    if (!_isEditing && _editor.hover(position)) widget.onChanged();
  }

  /// A handle of a frame that shows its handles, the hovered one, a
  /// selected one or the one whose popup is open, within reach of
  /// [position], or null.
  ({int frameId, FrameHandle handle})? _frameHandleUnder(Point2 position) {
    for (final id in {
      ?_editedFrame?.id,
      ..._editor.selectedFrameIds,
      ?_editor.frameAt(position),
    }) {
      if (_editor.frameHandleOf(id, position) case final handle?) {
        return (frameId: id, handle: handle);
      }
    }
    return null;
  }

  /// Tells the editor again what's under a pointer that stays still, for a
  /// key, as clicks and edits forget it until the pointer moves.
  void refreshHover() {
    final position = _hoverPosition;
    if (position == null || _isEditing || _editor.hasPress) return;
    if (_editor.hover(_toPage(position))) widget.onChanged();
  }

  /// Touch leaves nothing under a pointer once lifted, and a drag can end
  /// outside the canvas, which it then left without a hover to exit.
  void _trackPointer(PointerEvent event) {
    final Offset(:dx, :dy) = event.localPosition;
    final inside =
        dx >= 0 && dy >= 0 && dx <= _canvasSize.x && dy <= _canvasSize.y;
    _hoverPosition = event.kind != PointerDeviceKind.touch && inside
        ? event.localPosition
        : null;
  }

  void _onExit(PointerExitEvent event) {
    _hoverPosition = null;
    if (_hoveredMarginSide != null) {
      setState(() => _hoveredMarginSide = null);
    }
    if (_editor.hover(null)) widget.onChanged();
  }

  /// Has the pointer of [event] drag a handle the editor was just told
  /// of: [onMove] gets where it is on the page, and letting go keeps what
  /// the drag shows, unless [onUp] and [onCancel] say otherwise.
  void _startHandleDrag(
    PointerDownEvent event, {
    required void Function(Point2 pagePosition) onMove,
    void Function(PointerUpEvent event)? onUp,
    VoidCallback? onCancel,
  }) {
    setState(() {
      _handleDrag = (
        pointer: event.pointer,
        device: event.device,
        onMove: onMove,
        onUp: onUp ?? (_) => _editor.finishPreview(),
        onCancel: onCancel ?? _editor.cancelPreview,
      );
    });
    widget.onChanged();
  }

  void _onDown(PointerDownEvent event) {
    _trackPointer(event);
    if (event.kind == PointerDeviceKind.touch &&
        _pressPointer != null &&
        _pressPointer != event.pointer) {
      _freeingFingers.add(event.pointer);
      updateSnapping();
      return;
    }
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
    _watchPress(event);
    if (_editedAtomId != null) {
      _applyLabel();
      return;
    }
    if (_textAnchor != null) {
      _applyText();
      return;
    }
    // The second click of a double click on what the first one opened a
    // popup for leaves it open, rather than closing it or grabbing a handle
    // that came with it.
    if (_openingClick case final opened?
        when (event.localPosition - opened).distance <= _doubleClickSlop) {
      _openingClick = null;
      return;
    }
    if (_handleDrag case final drag?) {
      if (event.device != drag.device) return;
      // A device can't press twice without releasing, so the release was
      // lost.
      drag.onCancel();
      _handleDrag = null;
      _draggedMarginSide = null;
    }
    if (_activePointer == null) {
      final position = _toPage(event.localPosition);
      if (_editedArrowId case final arrowId?) {
        if (_editor.arrowJoinHandleAt(arrowId, position) case final handle?) {
          _editor.startJoiningArrow(arrowId, handle, position);
          _startHandleDrag(
            event,
            onMove: _editor.joinArrow,
            onUp: (_) => _editor.finishJoiningArrow(),
            onCancel: _editor.cancelJoiningArrow,
          );
          return;
        }
        if (_editor.arrowShapeHandleAt(arrowId, position) case final handle?) {
          _readModifiers();
          _editor.startShapingArrow(arrowId, handle, position);
          _editedArrowPoint = null;
          final from = event.localPosition;
          _startHandleDrag(
            event,
            onMove: _editor.shapeArrow,
            // A point pressed and let go without moving opens its popup.
            onUp: (up) {
              if (handle.part == ArrowShapePart.point &&
                  _editedArrowId == arrowId &&
                  (up.localPosition - from).distance <=
                      computePanSlop(up.kind, null)) {
                _editor.cancelShapingArrow();
                _editedArrowPoint = (arrowId: arrowId, index: handle.index);
              } else {
                _editor.finishShapingArrow();
              }
            },
            onCancel: _editor.cancelShapingArrow,
          );
          return;
        }
      }
      // A frame's handle resizes it, whatever popup is open, which closes.
      if (_frameHandleUnder(position) case (:final frameId, :final handle)) {
        _stopEditing();
        _editor.startResizingFrame(frameId, handle);
        _startHandleDrag(event, onMove: _editor.resizeFrame);
        return;
      }
      // A frame's dashed margin line drags that margin.
      if (_editor.frameMarginUnder(position) case (
        :final frameId,
        :final side,
      )) {
        _stopEditing();
        _editor.startDraggingMargin(frameId, side);
        _draggedMarginSide = side;
        _startHandleDrag(event, onMove: _editor.dragMargin);
        return;
      }
      if (_editedCycle case (:final cycle, :final at)?
          when _editor.isOnCycleRadiusHandle(cycle, at, position)) {
        _editor.startResizingCycle(cycle, at, position);
        _startHandleDrag(event, onMove: _editor.resizeCycle);
        return;
      }
    }
    // An end's handle stretches the arrow as without the popup, which
    // closes, and wins over the atom or mark an anchored end sits beside.
    final arrowEndsFirst = switch (_editedArrowId) {
      final arrowId?
          when _activePointer == null &&
              _editor.isOnArrowEnd(arrowId, _toPage(event.localPosition)) =>
        arrowId,
      _ => null,
    };
    if (arrowEndsFirst != null) _stopEditing();
    if (_editedBondId != null ||
        _editedRing != null ||
        _editedCycle != null ||
        _editedArrowId != null ||
        _editedBracketId != null ||
        _editedFrame != null ||
        _editsMark ||
        _fixedTextId != null ||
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
      _held = null;
    }
    _activePointer = event.pointer;
    _activeDevice = event.device;
    _readModifiers();
    _editor.press(
      _toPage(event.localPosition),
      arrowEndsFirst: arrowEndsFirst,
    );
    final atomId = _editor.pressedAtomId;
    final bondId = _editor.pressedBondId;
    final textId = _editor.pressActsOnSelection ? null : _editor.pressedTextId;
    final arrowId = _editor.pressActsOnSelection
        ? null
        : _editor.pressedArrowId;
    final bracketId = _editor.pressActsOnSelection
        ? null
        : _editor.pressedBracketId;
    final frameId = _editor.pressActsOnSelection
        ? null
        : _editor.pressedFrameId;
    final chargeAtomId = _editor.pressActsOnSelection
        ? null
        : _editor.pressedChargeAtomId;
    final electronMark = _editor.pressActsOnSelection
        ? null
        : _editor.pressedElectronMark;
    final ring =
        atomId == null && bondId == null && !_editor.pressActsOnSelection
        ? _editor.ringInsideAt(_toPage(event.localPosition))
        : null;
    final position = _toPage(event.localPosition);
    if (_editor.pressIsOnEmptyCanvas &&
        _editor.ringInsideAt(position) == null) {
      // Held, it shows a dot, and letting go opens the popup with Paste,
      // or the cycle's in its band, while a drag still selects.
      final cycle = _editor.cycleBandAt(position);
      _longPress = Timer(kLongPressTimeout, () {
        if (_editor.isDragging || !_editor.hasPress) return;
        _held = (
          from: event.localPosition,
          kind: event.kind,
          document: _editor.document,
          onLetGo: cycle != null
              ? () => _startEditingCycle(cycle, position)
              : () => _startPasting(position),
        );
        _editor.liftPress();
        widget.onChanged();
      });
    } else if (atomId != null ||
        bondId != null ||
        textId != null ||
        arrowId != null ||
        bracketId != null ||
        frameId != null ||
        chargeAtomId != null ||
        electronMark != null ||
        ring != null) {
      _longPress = Timer(kLongPressTimeout, () {
        // Dragging away ends the chance of a long press, as does a key
        // that ends the press, such as undo.
        if (!_editor.hasPress ||
            _editor.pressedAtomId != atomId ||
            _editor.pressedBondId != bondId ||
            _editor.pressedTextId != textId ||
            _editor.pressedArrowId != arrowId ||
            _editor.pressedBracketId != bracketId ||
            _editor.pressedFrameId != frameId ||
            _editor.pressedChargeAtomId != chargeAtomId ||
            _editor.pressedElectronMark != electronMark ||
            (ring != null && _editor.isDragging)) {
          return;
        }
        // Held, it's lifted, and letting go opens it, while a drag moves it
        // alone, as for atoms, bonds and rings below.
        final VoidCallback? opens = switch ((
          textId,
          arrowId,
          bracketId,
          frameId,
        )) {
          (final textId?, _, _, _) => () => _startEditingText(textId),
          (_, final arrowId?, _, _) => () => _startEditingArrow(arrowId),
          (_, _, final bracketId?, _) => () => _startEditingBracket(bracketId),
          (_, _, _, final frameId?) => () =>
              _startEditingFrame(frameId, position),
          _ when chargeAtomId != null || electronMark != null => () =>
              _startEditingMark(chargeAtomId, electronMark),
          _ => null,
        };
        if (opens != null) {
          _held = (
            from: event.localPosition,
            kind: event.kind,
            document: _editor.document,
            onLetGo: opens,
          );
          _editor.liftPress();
          widget.onLongPressMoves?.call();
          widget.onChanged();
        } else {
          _editor.cancel();
          final (atomIds, onLetGo) = switch ((atomId, bondId)) {
            (final atomId?, _) => ({atomId}, () => _startEditing(atomId)),
            (_, final bondId?) => (
              {
                _editor.molecule.bonds[bondId]!.begin,
                _editor.molecule.bonds[bondId]!.end,
              },
              () => _startEditingBond(bondId),
            ),
            _ => (ring!.toSet(), () => _startEditingRing(ring)),
          };
          _held = (
            from: event.localPosition,
            kind: event.kind,
            document: _editor.document,
            onLetGo: onLetGo,
          );
          _editor.startMoving(atomIds, _toPage(event.localPosition));
          widget.onLongPressMoves?.call();
          widget.onChanged();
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
    // A point on the arrow whose popup is open opens its own popup, as a
    // click on it does.
    if (_editedArrowId case final arrowId?) {
      final handle = _editor.arrowShapeHandleAt(
        arrowId,
        _toPage(event.localPosition),
      );
      if (handle != null && handle.part == ArrowShapePart.point) {
        setState(
          () => _editedArrowPoint = (arrowId: arrowId, index: handle.index),
        );
        widget.onChanged();
        return;
      }
    }
    final wasEditing = _isEditing;
    _closePopup();
    final position = _toPage(event.localPosition);
    final (:chargeAtomId, :electronMark) = _editor.markAt(position);
    if (chargeAtomId != null || electronMark != null) {
      _startEditingMark(chargeAtomId, electronMark);
      return;
    }
    final (:atomId, :bondId) = _editor.itemAt(position);
    final textId = _editor.textAt(position);
    final arrowId = _editor.arrowAt(position);
    final bracketId = _editor.bracketAt(position);
    final frameId = _editor.frameAt(position);
    final ring = _editor.ringInsideAt(position);
    final cycle = _editor.cycleBandAt(position);
    if (textId != null && atomId == null) {
      _startEditingText(textId);
    } else if (arrowId != null && atomId == null) {
      _startEditingArrow(arrowId);
    } else if (bracketId != null && atomId == null) {
      _startEditingBracket(bracketId);
    } else if (frameId != null && atomId == null && bondId == null) {
      _startEditingFrame(frameId, position);
    } else if (atomId != null) {
      _startEditing(atomId);
    } else if (bondId != null) {
      _startEditingBond(bondId);
    } else if (ring != null) {
      _startEditingRing(ring);
    } else if (cycle != null && !_editor.isOnSelection(position)) {
      _startEditingCycle(cycle, position);
    } else if (!_editor.isOnSelection(position)) {
      _startPasting(position);
    } else if (wasEditing) {
      widget.onChanged();
    }
  }

  /// Shift adds to the selection and turns snapping off, for bonds,
  /// templates and selections, as a second finger or one on the hint does
  /// on a touch screen. It's read with each pointer event, and
  /// [updateSnapping] when Shift alone or a finger is pressed or let go.
  void _readModifiers() {
    _editor
      ..extendsSelection = HardwareKeyboard.instance.isShiftPressed
      ..snaps = !_placesFreely;
    _notePlacedFreely();
  }

  bool get _placesFreely =>
      HardwareKeyboard.instance.isShiftPressed ||
      _freeingFingers.isNotEmpty ||
      _hintFingers.isNotEmpty;

  /// Shows what's dragged with or without snapping at once, without
  /// waiting for the pointer to move.
  void updateSnapping() {
    final snaps = !_placesFreely;
    _notePlacedFreely();
    if (_editor.snaps != snaps) _editor.snaps = snaps;
    setState(() {});
    widget.onChanged();
  }

  void _notePlacedFreely() {
    if (!_dragsWithSnapping) return;
    if (HardwareKeyboard.instance.isShiftPressed) {
      _placedFreely.add(FreePlacement.shift);
    }
    if (_freeingFingers.isNotEmpty || _hintFingers.isNotEmpty) {
      _placedFreely.add(FreePlacement.touch);
    }
  }

  /// The pointer pressing or dragging, which other fingers turn snapping
  /// off for.
  int? get _pressPointer =>
      _handleDrag?.pointer ??
      (_editor.hasPress ? _activePointer : null) ??
      (_panelDragOver ? _panelPointer : null);

  /// Whether something is being dragged that snaps, which a rectangle
  /// selecting doesn't.
  bool get _dragsWithSnapping =>
      _panelDragOver ||
      (_handleDrag != null && _handleMoved) ||
      (_activePointer != null &&
          _editor.isDragging &&
          !_editor.isSelectingByRectangle);

  /// Whether the drag is by touch or pen, whose hint can be held, rather
  /// than by mouse or trackpad, whose hint names Shift.
  bool get _dragsByTouch => switch (_pressKind) {
    PointerDeviceKind.mouse || PointerDeviceKind.trackpad || null => false,
    _ => true,
  };

  bool get _showsFreeHint =>
      _dragsWithSnapping &&
      (_fightsSnapping ||
          _hintFingers.isNotEmpty ||
          (_dragsByTouch ? widget.showsTouchHint : widget.showsShiftHint));

  void _watchPress(PointerDownEvent event) {
    _pressKind = event.kind;
    _pressTime = event.timeStamp;
    _pressedWhere = event.localPosition;
    _dragAt = event.localPosition;
    _handleMoved = false;
    _placedFreely.clear();
    _recentMoves.clear();
    // After an undo, the drawing is the one before the drag that was undone.
    _fightsSnapping = switch (_lastDrop) {
      (:final before, :final at, :final time)? =>
        identical(_editor.document, before) &&
            _editor.canRedo &&
            (event.localPosition - at).distance <= _redragSlop &&
            event.timeStamp - time <= _redragTime,
      null => false,
    };
    _documentAtPress = _editor.document;
  }

  /// Notes the pointer wobbling back and forth in one spot, as when what's
  /// dragged keeps jumping into a snap that isn't wanted.
  void _watchMove(PointerMoveEvent event) =>
      _watchPosition(event.timeStamp, event.localPosition, event.kind);

  void _watchPosition(Duration now, Offset at, PointerDeviceKind kind) {
    _dragAt = at;
    if (_handleDrag != null &&
        (at - _pressedWhere).distance > computePanSlop(kind, null)) {
      _handleMoved = true;
    }
    if (_fightsSnapping) return;
    _recentMoves.add((now, at));
    while (now - _recentMoves.first.$1 > _fightWindow) {
      _recentMoves.removeAt(0);
    }
    if (now - _pressTime < _fightWindow || !_dragsWithSnapping) return;
    var bounds = Rect.fromPoints(_recentMoves.first.$2, _recentMoves.first.$2);
    var path = 0.0;
    var turns = 0;
    Offset? heading;
    for (var i = 1; i < _recentMoves.length; i++) {
      final at = _recentMoves[i].$2;
      final step = at - _recentMoves[i - 1].$2;
      bounds = bounds.expandToInclude(Rect.fromPoints(at, at));
      path += step.distance;
      // Steps too short to have a direction are left out, as a hand held
      // still trembles.
      if (step.distance < _fightStep) continue;
      if (heading != null &&
          heading.dx * step.dx + heading.dy * step.dy < 0) {
        turns++;
      }
      heading = step;
    }
    if (bounds.longestSide <= _fightArea &&
        path >= _fightPath &&
        turns >= _fightTurns) {
      _fightsSnapping = true;
    }
  }

  /// Called before a press or a handle drag ends, while it still shows what
  /// it dragged.
  void _endDrag(Duration time, {required bool dropped}) {
    if (_dragsWithSnapping) {
      for (final way in _placedFreely) {
        widget.onPlacedFreely?.call(way);
      }
      if (dropped && _documentAtPress != null) {
        _lastDrop = (before: _documentAtPress!, at: _pressedWhere, time: time);
      }
    }
    _placedFreely.clear();
    _recentMoves.clear();
    _fightsSnapping = false;
    _handleMoved = false;
    _hintFingers.clear();
    _spentFingers.addAll(_freeingFingers);
    _freeingFingers.clear();
    // Once the drop has been made as shown, templates dragged in and the
    // next press snap again.
    scheduleMicrotask(() {
      if (mounted && _pressPointer == null) _editor.snaps = !_placesFreely;
    });
  }

  /// Notes every press in the window, as a drag from the Templates panel
  /// starts outside the canvas, and follows such a drag's pointer while
  /// it's over the canvas, which the drag targets only give the position
  /// of the picture dragged.
  void _watchAnyPointer(PointerEvent event) {
    if (event is PointerDownEvent) {
      _lastDown = (
        pointer: event.pointer,
        kind: event.kind,
        time: event.timeStamp,
      );
    } else if (event is PointerMoveEvent &&
        _panelDragOver &&
        event.pointer == _panelPointer &&
        mounted) {
      final box = context.findRenderObject();
      if (box is RenderBox && box.attached) {
        _watchPosition(
          event.timeStamp,
          box.globalToLocal(event.position),
          event.kind,
        );
      }
    }
  }

  /// Called with each move of a ring or template dragged in from the
  /// panel, which starts watching it as a press does once it's over the
  /// canvas.
  void _watchPanelDrag() {
    if (_panelDragOver) return;
    _panelDragOver = true;
    _panelPointer = _lastDown?.pointer;
    _pressKind = _lastDown?.kind;
    _pressTime = _lastDown?.time ?? Duration.zero;
    _placedFreely.clear();
    _recentMoves.clear();
    _fightsSnapping = false;
  }

  /// Counts the ways a ring or template dropped from the panel was placed
  /// freely; one dragged off the canvas again counts nothing.
  void _endPanelDrag({required bool dropped}) {
    if (!_panelDragOver) return;
    if (!dropped) _placedFreely.clear();
    _endDrag(Duration.zero, dropped: false);
    _panelDragOver = false;
    _panelPointer = null;
  }

  /// A finger lifted from the canvas or the hint, after it turned snapping
  /// off. Returns whether [pointer] was one.
  bool _liftFinger(int pointer) {
    if (_freeingFingers.remove(pointer) || _hintFingers.remove(pointer)) {
      updateSnapping();
      return true;
    }
    return _spentFingers.remove(pointer);
  }

  void _onMove(PointerMoveEvent event) {
    _trackPointer(event);
    if (_handleDrag case final drag? when event.pointer == drag.pointer) {
      _watchMove(event);
      _readModifiers();
      drag.onMove(_toPage(event.localPosition));
      widget.onChanged();
      return;
    }
    if (event.pointer == _panPointer) {
      final delta = event.localPosition - _panLast!;
      _panLast = event.localPosition;
      _setView(_editor.view.pannedBy(Point2(delta.dx, delta.dy)));
      return;
    }
    if (event.pointer != _activePointer) return;
    _watchMove(event);
    _readModifiers();
    if (_held case (:final from, :final kind, document: _, onLetGo: _)?) {
      // What's held stays put until the pointer clearly moves on.
      if ((event.localPosition - from).distance <= computePanSlop(kind, null)) {
        return;
      }
      _held = null;
    }
    _editor.move(_toPage(event.localPosition));
    widget.onChanged();
  }

  void _onUp(PointerUpEvent event) {
    _trackPointer(event);
    if (_liftFinger(event.pointer)) return;
    if (_handleDrag case final drag? when event.pointer == drag.pointer) {
      _endDrag(event.timeStamp, dropped: true);
      setState(() {
        drag.onUp(event);
        _handleDrag = null;
        _draggedMarginSide = null;
      });
      widget.onChanged();
      return;
    }
    if (event.pointer == _panPointer) {
      setState(() => _panPointer = null);
      return;
    }
    if (event.pointer != _activePointer) return;
    _endDrag(event.timeStamp, dropped: true);
    _activePointer = null;
    _longPress?.cancel();
    if (_held case (from: _, kind: _, :final document, :final onLetGo)?) {
      _held = null;
      _editor.cancel();
      // Undone or deleted by a key while held, it may be gone.
      if (identical(_editor.document, document)) {
        onLetGo();
      } else {
        widget.onChanged();
      }
      return;
    }
    final clickedAtomId = _editor.isDragging ? null : _editor.pressedAtomId;
    final clickedBondId = _editor.pressedBondId;
    final wasClick = !_editor.isDragging && _editor.hasPress;
    final clickedTextId = wasClick && !_editor.pressActsOnSelection
        ? _editor.pressedTextId
        : null;
    final clickedArrowId = wasClick && !_editor.pressActsOnSelection
        ? _editor.pressedArrowId
        : null;
    final clickedBracketId = wasClick && !_editor.pressActsOnSelection
        ? _editor.pressedBracketId
        : null;
    final clickedFrameId = wasClick && !_editor.pressActsOnSelection
        ? _editor.pressedFrameId
        : null;
    final clickedChargeAtomId = wasClick && !_editor.pressActsOnSelection
        ? _editor.pressedChargeAtomId
        : null;
    final clickedElectronMark = wasClick && !_editor.pressActsOnSelection
        ? _editor.pressedElectronMark
        : null;
    final position = _toPage(event.localPosition);
    final clickedRing =
        wasClick &&
            clickedAtomId == null &&
            clickedBondId == null &&
            !_editor.pressActsOnSelection
        ? _editor.ringInsideAt(position)
        : null;
    final clickedCycle =
        wasClick &&
            clickedAtomId == null &&
            clickedBondId == null &&
            clickedRing == null &&
            !_editor.pressActsOnSelection
        ? _editor.cycleBandAt(position)
        : null;
    _editor.release(position);
    if (clickedTextId != null) {
      _startEditingText(clickedTextId);
      return;
    }
    if (clickedArrowId != null) {
      _startEditingArrow(clickedArrowId);
      _rememberOpeningClick(event.localPosition);
      return;
    }
    if (clickedBracketId != null) {
      _startEditingBracket(clickedBracketId);
      _rememberOpeningClick(event.localPosition);
      return;
    }
    if (clickedFrameId != null) {
      _startEditingFrame(clickedFrameId, position);
      _rememberOpeningClick(event.localPosition);
      return;
    }
    if (clickedChargeAtomId != null || clickedElectronMark != null) {
      _startEditingMark(clickedChargeAtomId, clickedElectronMark);
      _rememberOpeningClick(event.localPosition);
      return;
    }
    if (clickedRing != null) {
      _startEditingRing(clickedRing);
      _rememberOpeningClick(event.localPosition);
      return;
    }
    if (clickedCycle != null) {
      _startEditingCycle(clickedCycle, position);
      _rememberOpeningClick(event.localPosition);
      return;
    }
    widget.onChanged();
  }

  /// With Ctrl, or Command on a Mac, the wheel zooms around the pointer.
  /// Otherwise it scrolls the view, sideways with Shift.
  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final scroll = event as PointerScrollEvent;
      final delta = scroll.scrollDelta;
      final at = Point2(scroll.localPosition.dx, scroll.localPosition.dy);
      final keyboard = HardwareKeyboard.instance;
      if (isPrimaryModifierPressed) {
        if (delta.dy == 0) return;
        // A wheel notch is about 100 pixels; touchpads send smaller steps,
        // which zoom less.
        final factor = math.pow(_wheelZoomStep, -delta.dy / 100).toDouble();
        _setView(_editor.view.zoomedTo(_editor.view.zoom * factor, at));
        return;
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
    var pan = event.localPanDelta;
    if (defaultTargetPlatform == TargetPlatform.windows) {
      // Windows reports a pinch as DirectManipulation's content transform,
      // whose translation already holds the zoom's shift about the pointer,
      // position · (1 − scale), measured from the window's corner. Panning
      // by it too would shift the view twice and zoom about a point far
      // from the pointer. What's left after taking it out is the fingers'
      // own pan.
      pan += event.position * (event.scale - _pinchScale);
    }
    var view = _editor.view.pannedBy(Point2(pan.dx, pan.dy));
    if (event.scale > 0 && event.scale != _pinchScale) {
      view = view.zoomedTo(view.zoom * event.scale / _pinchScale, at);
      _pinchScale = event.scale;
    }
    _setView(view);
  }

  void _rememberOpeningClick(Offset position) {
    _openingClick = position;
    _doubleClickWindow?.cancel();
    _doubleClickWindow = Timer(kDoubleTapTimeout, () => _openingClick = null);
  }


  void _onCancel(PointerCancelEvent event) {
    if (_liftFinger(event.pointer)) return;
    if (_handleDrag case final drag? when event.pointer == drag.pointer) {
      _endDrag(event.timeStamp, dropped: false);
      setState(() {
        drag.onCancel();
        _handleDrag = null;
        _draggedMarginSide = null;
      });
      widget.onChanged();
      return;
    }
    if (event.pointer == _panPointer) {
      setState(() => _panPointer = null);
      return;
    }
    if (event.pointer != _activePointer) return;
    _endDrag(event.timeStamp, dropped: false);
    _activePointer = null;
    _held = null;
    _longPress?.cancel();
    _editor.cancel();
    widget.onChanged();
  }

  /// Closes the popup that's open, keeping a label or text typed so far,
  /// as clicking away does.
  void _closePopup() {
    if (_editedAtomId != null) {
      _applyLabel();
    } else if (_textAnchor != null) {
      _applyText();
    } else if (_isEditing) {
      _stopEditing();
    }
  }

  /// Where something dragged in from the panel is on the page. Whatever
  /// popup is open closes, as what it's for may change under it.
  Point2 _pageUnderDrag(Offset globalPosition) {
    _closePopup();
    final box = context.findRenderObject()! as RenderBox;
    return _toPage(box.globalToLocal(globalPosition));
  }

  void _onRingDragMove(DragTargetDetails<RingTemplate> details) {
    _watchPanelDrag();
    final position = _pageUnderDrag(details.offset);
    widget.ringDragOverCanvas.value = true;
    _readModifiers();
    _editor.dragRing(details.data, position);
    widget.onChanged();
  }

  void _onRingDragLeave(RingTemplate? template) {
    _endPanelDrag(dropped: false);
    widget.ringDragOverCanvas.value = false;
    if (template != null) _editor.dragRing(template, null);
    widget.onChanged();
  }

  void _onRingDrop(DragTargetDetails<RingTemplate> details) {
    _onRingDragMove(details);
    widget.ringDragOverCanvas.value = false;
    _editor.dropRing();
    _endPanelDrag(dropped: true);
    widget.onChanged();
  }

  void _onTemplateDragMove(DragTargetDetails<Document> details) {
    _watchPanelDrag();
    final position = _pageUnderDrag(details.offset);
    widget.ringDragOverCanvas.value = true;
    _readModifiers();
    _editor.dragTemplate(details.data, position);
    widget.onChanged();
  }

  void _onTemplateDragLeave(Document? template) {
    _endPanelDrag(dropped: false);
    widget.ringDragOverCanvas.value = false;
    if (template != null) _editor.dragTemplate(template, null);
    widget.onChanged();
  }

  void _onTemplateDrop(DragTargetDetails<Document> details) {
    _onTemplateDragMove(details);
    widget.ringDragOverCanvas.value = false;
    _editor.dropTemplate();
    _endPanelDrag(dropped: true);
    widget.onChanged();
    widget.onTemplateDropped(details.data);
  }

  /// A group dragged from the panel's Groups tab labels the atom it's
  /// dropped on, as typing it would, or goes on its own in empty space.
  Widget _groupDropTarget(Widget child) => DragTarget<GroupChoice>(
    onMove: (details) => _hoverGroupDrag(details.offset),
    onLeave: (_) {
      _editor.hover(null);
      widget.onChanged();
    },
    onAcceptWithDetails: (details) {
      final position = _hoverGroupDrag(details.offset);
      final label = details.data.label;
      if (!_editor.setHoveredElement(label)) {
        _editor.placeLabel(label, position);
      }
      widget.onChanged();
    },
    builder: (context, candidates, rejected) => child,
  );

  Point2 _hoverGroupDrag(Offset globalPosition) {
    final position = _pageUnderDrag(globalPosition);
    _editor.hover(position);
    widget.onChanged();
    return position;
  }

  /// Opens a popup, which [open] says what for, once the pointer's
  /// highlight and the selection are out of its way.
  void _openPopup(VoidCallback open) {
    if (!mounted) return;
    _editor
      ..hover(null)
      ..clearSelection();
    setState(open);
    widget.onChanged();
  }

  void _startEditingArrow(int arrowId) =>
      _openPopup(() => _editedArrowId = arrowId);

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

  /// Takes a point off the arrow, leaving the arrow's popup open.
  void _deleteArrowPoint(int arrowId, int index) {
    _editor.deleteArrowPoint(arrowId, index);
    setState(() => _editedArrowPoint = null);
    widget.onChanged();
  }

  void _addArrowPoint(int arrowId) {
    _editor.addArrowPoint(arrowId);
    widget.onChanged();
  }

  void _startEditingMark(int? chargeAtomId, ElectronMarkRef? electronMark) => _openPopup(() {
    _editedChargeAtomId = chargeAtomId;
    _editedElectronMark = electronMark;
  });

  /// Takes the charge off its atom, or the electron pair or radical
  /// electron.
  void _deleteMark(int? chargeAtomId, ElectronMarkRef? electronMark) {
    if (chargeAtomId != null) {
      _editor.setCharge(chargeAtomId, 0);
    } else if (electronMark != null) {
      _editor.removeElectronMark(electronMark);
    }
    _stopEditing();
    widget.onChanged();
  }

  void _startEditingBracket(int bracketId) =>
      _openPopup(() => _editedBracketId = bracketId);

  void _setBracketKind(int bracketId, BracketKind kind) {
    _editor.setBracketKind(bracketId, kind);
    _stopEditing();
    widget.onChanged();
  }

  void _toggleTransitionState(int bracketId) {
    _editor.toggleTransitionState(bracketId);
    _stopEditing();
    widget.onChanged();
  }

  /// The popup stays open, so a second click makes 2+.
  void _changeBracketCharge(int bracketId, int change) {
    _editor.changeBracketCharge(bracketId, change);
    setState(() {});
    widget.onChanged();
  }

  /// For + and −: adds [change] to the charge at the corner of the bracket
  /// whose popup is open, as its charge pictures do. Returns whether one
  /// was open.
  bool changeEditedCharge(int change) {
    final bracketId = _editedBracketId;
    if (bracketId == null) return false;
    _changeBracketCharge(bracketId, change);
    return true;
  }

  void _deleteBracket(int bracketId) {
    _editor.deleteBracket(bracketId);
    _stopEditing();
    widget.onChanged();
  }

  void _startEditingFrame(int frameId, Point2 at) =>
      _openPopup(() => _editedFrame = (id: frameId, at: at));

  /// Keeps the popup open, so several fields can be changed in a row; a
  /// change the frame can't take, such as margins wider than the page, is
  /// left as it was.
  void _updateFrame(int frameId, Frame Function(Frame) change) {
    final frame = _editor.document.frames[frameId];
    if (frame == null) return;
    final Frame changed;
    try {
      changed = change(frame);
    } on ArgumentError {
      return;
    }
    _editor.updateFrame(frameId, changed);
    setState(() {});
    widget.onChanged();
  }

  void _deleteFrame(int frameId) {
    _editor.deleteFrame(frameId);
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
  /// [anchor] for a null one. A formula caption or reaction plus or minus
  /// opens its popup instead, so it isn't turned into typed text by
  /// accident.
  void _startEditingText(int? textId, [Point2? anchor]) {
    if (!mounted) return;
    _editor
      ..hover(null)
      ..clearSelection();
    if (textId != null &&
        (_editor.showsFormula(textId) || _editor.isSign(textId))) {
      setState(() => _fixedTextId = textId);
      widget.onChanged();
      return;
    }
    final text = textId == null ? null : _editor.document.texts[textId];
    _textController.load(
      text == null ? StyledText.empty : StyledText.fromRuns(text.runs),
      autoFormat: text?.autoFormat ?? true,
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
    _editor.setText(
      _editedTextId,
      anchor,
      _textController.styled.toRuns(),
      autoFormat: _textController.autoFormat,
    );
    _stopEditing();
    widget.onChanged();
  }

  /// Keeps what was typed, then numbers the text, as Add Number does for
  /// a selected one, with a Roman numeral for [roman].
  void _addTextNumber({bool roman = false}) {
    final textId = _editedTextId;
    _applyText();
    if (textId != null) _editor.addNumberTo(textId, roman: roman);
    widget.onChanged();
  }

  void _deleteText() {
    if (_editedTextId ?? _fixedTextId case final textId?) {
      _editor.deleteText(textId);
    }
    _stopEditing();
    widget.onChanged();
  }

  void _editFormulaAsText(int textId) {
    _editor.keepFormulaAsText(textId);
    _stopEditing();
    _startEditingText(textId);
  }

  void _startEditingBond(int bondId) =>
      _openPopup(() => _editedBondId = bondId);

  void _startEditingRing(List<int> ring) =>
      _openPopup(() => _editedRing = ring);

  void _startEditingCycle(ReactionCycle cycle, Point2 at) =>
      _openPopup(() => _editedCycle = (cycle: cycle, at: at));

  void _makeRound(ReactionCycle cycle) {
    _editor.makeRound(cycle);
    setState(() {});
    widget.onChanged();
  }

  /// Paste is offered at once, and enabled as soon as the clipboard has been
  /// read, which takes a moment.
  void _startPasting(Point2 position) {
    if (!mounted) return;
    // The selection stays, as an arrow placed from this popup beside a
    // selected item joins everything selected.
    _editor.hover(null);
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
    if (_editedArrowPoint case (:final arrowId, :final index)?) {
      _deleteArrowPoint(arrowId, index);
      return true;
    }
    if (_editedArrowId case final arrowId?) {
      _deleteArrow(arrowId);
      return true;
    }
    if (_editedBracketId case final bracketId?) {
      _deleteBracket(bracketId);
      return true;
    }
    if (_editedFrame case (:final id, at: _)?) {
      _deleteFrame(id);
      return true;
    }
    if (_editsMark) {
      _deleteMark(_editedChargeAtomId, _editedElectronMark);
      return true;
    }
    if (_fixedTextId != null) {
      _deleteText();
      return true;
    }
    return false;
  }

  void _stopEditing() {
    // What's under a pointer that stayed where it was lights up again once
    // the popup is gone, rather than at the pointer's next move.
    if (_isEditing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) refreshHover();
      });
    }
    setState(() {
      _overShapeHandle = false;
      _editedArrowPoint = null;
      _editedAtomId = null;
      _editedBondId = null;
      _editedTextId = null;
      _fixedTextId = null;
      _textAnchor = null;
      _editedArrowId = null;
      _editedBracketId = null;
      _editedFrame = null;
      _editedChargeAtomId = null;
      _editedElectronMark = null;
      _editedRing = null;
      _editedCycle = null;
      _pastePoint = null;
      _openingClick = null;
    });
  }

  /// Closes the popup and selects what it acted on, so the selection's
  /// popup opens on it.
  void _selectItems({
    Set<int> atoms = const {},
    Set<int> texts = const {},
    Set<int> arrows = const {},
  }) {
    _stopEditing();
    _editor.select(atoms: atoms, texts: texts, arrows: arrows);
    widget.onChanged();
  }

  /// Applies the label typed so far first, as clicking away would.
  void _selectAtom(int atomId) {
    _applyLabel();
    _selectItems(atoms: {atomId});
  }

  /// Keeps what was typed first, so a new text is added and selected, or
  /// the arrow it became, such as for ->.
  void _selectText() {
    final anchor = _textAnchor;
    if (anchor == null) return;
    _textController.finishWord();
    final textId = _editor.setText(
      _editedTextId,
      anchor,
      _textController.styled.toRuns(),
      autoFormat: _textController.autoFormat,
    );
    _selectItems(
      texts: {?textId},
      arrows: textId == null ? _editor.selectedArrowIds : const {},
    );
  }

  /// First in each popup, set apart by a thin line. A dashed rectangle
  /// with a pointer, the sign for selecting from image editors, is an
  /// exception to text labels like the trash can.
  Widget _selectAction(VoidCallback onPressed) =>
      _button(PopupButtons.select, onPressed);

  void _deleteAtom(int atomId) {
    _editor.deleteAtom(atomId);
    _stopEditing();
    widget.onChanged();
  }

  /// The popup stays open, so the same button can go on to the next way of
  /// dashing the lines.
  void _cycleDashedLines(int bondId) {
    _editor.cycleDashedLines(bondId);
    setState(() {});
    widget.onChanged();
  }

  /// The popup stays open for a double bond, so the same button can switch
  /// the side of its second line right away, and for a bond with a dashed
  /// line, so it can dash others.
  void _setBondOrder(int bondId, BondOrder order, {int dashedLines = 0}) {
    _editor.setBondOrder(bondId, order, dashedLines: dashedLines);
    _keepOpenIf(order == BondOrder.double || dashedLines > 0);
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

  /// The popup stays open, so the bonds can be drawn localised again at
  /// once.
  void _setDelocalised(int bondId, bool delocalised) {
    _editor.setDelocalised(bondId, delocalised);
    setState(() {});
    widget.onChanged();
  }

  void _aromatiseRing(List<int> ring) {
    _editor.aromatiseRing(ring);
    setState(() {});
    widget.onChanged();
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

  void _reflectSelection() {
    _editor.reflectSelection();
    widget.onChanged();
  }

  void _groupSelection() {
    _editor.groupSelection();
    widget.onChanged();
  }

  void _setSelectionDelocalised(bool delocalised) {
    _editor.setSelectionDelocalised(delocalised);
    setState(() {});
    widget.onChanged();
  }

  void _ungroupSelection() {
    _editor.ungroupSelection();
    widget.onChanged();
  }

  void _addNumber({bool roman = false}) {
    _editor.addNumber(roman: roman);
    widget.onChanged();
  }

  void _addFormula() {
    _editor.addFormula();
    widget.onChanged();
  }

  void _addBrackets() {
    _editor.addBrackets();
    widget.onChanged();
  }

  void _alignSelection(ItemAlignment alignment) {
    _editor.alignSelection(alignment);
    widget.onChanged();
  }

  void _distributeSelection({required bool horizontally}) {
    _editor.distributeSelection(horizontally: horizontally);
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
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_watchAnyPointer);
    _lifecycle.dispose();
    _longPress?.cancel();
    _doubleClickWindow?.cancel();
    _labelController.dispose();
    _labelFocus.dispose();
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
    if (_editedCycle case (:final cycle, at: _)?
        when !_editor.isCycle(cycle)) {
      _editedCycle = null;
    }
    if (!_editor.document.arrows.containsKey(_editedArrowId)) {
      _editedArrowId = null;
    }
    if (!_editor.document.brackets.containsKey(_editedBracketId)) {
      _editedBracketId = null;
    }
    if (_editedFrame case (:final id, at: _)?
        when !_editor.document.frames.containsKey(id)) {
      _editedFrame = null;
    }
    if (_editsMark &&
        _editor.markBounds(
              chargeAtomId: _editedChargeAtomId,
              electronMark: _editedElectronMark,
            ) ==
            null) {
      _editedChargeAtomId = null;
      _editedElectronMark = null;
    }
    if (_fixedTextId case final textId?
        when !_editor.showsFormula(textId) && !_editor.isSign(textId)) {
      _fixedTextId = null;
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
        _resized(
          Point2(constraints.biggest.width, constraints.biggest.height),
          MediaQuery.sizeOf(context),
          MediaQuery.devicePixelRatioOf(context),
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
    // Made before the popups, which go below what it highlights.
    final painter = _painter = DrawingPainter(
      _withoutRecordedFrame(
        editedAtomId != null
            ? _editor.editingLabelOf(editedAtomId, _labelController.text)
            : _textAnchor != null
            ? _editor.editingTextOf(
                _editedTextId,
                _textAnchor!,
                _textController.shown.toRuns(),
              )
            : _editedArrowId != null
            ? _editor.highlighting(arrowId: _editedArrowId, shapesArrow: true)
            : _editedBracketId != null
            ? _editor.highlighting(bracketId: _editedBracketId)
            : _editedFrame != null
            ? _editor.highlighting(frameId: _editedFrame!.id)
            : _editsMark
            ? _editor.highlighting(
                chargeAtomId: _editedChargeAtomId,
                electronMark: _editedElectronMark,
              )
            : _fixedTextId != null
            ? _editor.highlighting(textId: _fixedTextId)
            : editedBondId != null
            ? _editor.highlighting(bondId: editedBondId)
            : editedRing != null
            ? _editor.highlighting(ring: editedRing)
            : _editedCycle != null
            ? _editor.highlighting(
                cycle: _editedCycle!.cycle,
                cycleHandleNear: _editedCycle!.at,
              )
            : _editor.drawing,
      ),
      _pixelsPerPoint,
      origin: _editor.view.origin,
      handleScale: _editor.view.handleScale,
    );
    final layers = Stack(
      children: [
        DragTarget<Document>(
          onMove: _onTemplateDragMove,
          onLeave: _onTemplateDragLeave,
          onAcceptWithDetails: _onTemplateDrop,
          builder: (context, candidates, rejected) => DragTarget<RingTemplate>(
            onMove: _onRingDragMove,
            onLeave: _onRingDragLeave,
            onAcceptWithDetails: _onRingDrop,
            builder: (context, candidates, rejected) => MouseRegion(
              onExit: _onExit,
              cursor: switch (_editor.hoveredSelectionPart) {
                _ when _panPointer != null => SystemMouseCursors.move,
                // A margin's dashed line moves across or up and down.
                _ when (_draggedMarginSide ?? _hoveredMarginSide) != null =>
                  (_draggedMarginSide ?? _hoveredMarginSide)!.isHorizontal
                      ? SystemMouseCursors.resizeLeftRight
                      : SystemMouseCursors.resizeUpDown,
                // Shaping handles turn an end, as end handles stretch it.
                _
                    when _handleDrag != null || _overShapeHandle =>
                  SystemMouseCursors.precise,
                // Texts and charges are moved by dragging them.
                // Their ends are stretched, and Windows has no grab cursor.
                SelectionPart.none when _editor.isOverArrowEnd =>
                  SystemMouseCursors.precise,
                SelectionPart.none when _editor.isOverMovable =>
                  SystemMouseCursors.move,
                // A drag from an atom draws, so it shows a different cursor
                // from bonds and rings, which a drag moves.
                SelectionPart.none when _editor.isOverAtom =>
                  SystemMouseCursors.precise,
                SelectionPart.body => SystemMouseCursors.move,
                // Windows has no grab cursor, but a hand for clicking.
                SelectionPart.rotationHandle => SystemMouseCursors.click,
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
                // On a layer of its own, so the popups and fields on top
                // changing don't paint the drawing again, nor it them.
                child: RepaintBoundary(
                  child: ColoredBox(
                    color: Colors.white,
                    child: CustomPaint(
                      painter: painter,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (editedAtomId != null) ...[
          _labelField(editedAtomId),
          ?_labelCaret(),
          _atomActions(editedAtomId),
        ],
        if (_textAnchor case final anchor?) ...[
          _textField(anchor),
          ?_textCaret(anchor),
          _textActions(anchor),
        ],
        if (editedBondId != null) _bondActions(editedBondId),
        // A point that's gone, as after an undo, leaves the arrow's popup.
        if (_editedArrowPoint case (:final arrowId, :final index)?
            when _editor.arrowPointAt(arrowId, index) != null)
          ?_arrowPointActions(arrowId, index)
        else if (_editedArrowId case final arrowId?)
          _arrowActions(arrowId),
        if (_editedBracketId case final bracketId?)
          _bracketActions(bracketId),
        if (_editedFrame case (:final id, :final at)?) _frameActions(id, at),
        if (_editsMark) ?_markActions(),
        if (_fixedTextId case final textId?) _fixedTextActions(textId),
        if (editedRing != null) _ringActions(editedRing),
        if (_editedCycle case (:final cycle, :final at)?)
          _cycleActions(cycle, at),
        if (selectionBounds != null) _selectionActions(selectionBounds),
        if (selectionBounds != null) ?_rotationHandleTooltip(),
        if (_pastePoint case final position?) _pasteActions(position),
        if (!_isEditing) ?_hoveredWarnings(),
        if (_showsFreeHint) _freePlacementHint(),
        if (widget.showsViewControls)
          Positioned(
            top: viewControlsInset,
            right: viewControlsInset + widget.sideMargins.right,
            child: viewControls(),
          ),
      ],
    );
    return _groupDropTarget(layers);
  }

  /// In the upper right corner: Fit, which brings the whole drawing
  /// back into view, and the zoom as a percentage of the default, between
  /// − and +, which everyone knows from zooming elsewhere. Below them, on a
  /// card of their own lined up on the right, arrows move the view, for those
  /// without a middle button or trackpad.
  Widget viewControls() {
    final view = _editor.view;
    return Column(
      key: _viewControlsKey,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _card(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: 'Fit the drawing into view',
                child: _action('Fit', () => fitDrawing(keepZoom: true)),
              ),
              _zoomButton(
                Icons.remove,
                keyNames('Zoom Out (Ctrl+Minus or Ctrl+Wheel Down)'),
                view.zoom > CanvasView.minZoom ? zoomOut : null,
              ),
              SizedBox(
                width: _percentWidth,
                child: _ZoomField(percent: view.percent, onSubmitted: zoomTo),
              ),
              _zoomButton(
                Icons.add,
                keyNames('Zoom In (Ctrl+Plus or Ctrl+Wheel Up)'),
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

  /// During a drag that snaps, centred at the canvas's bottom, or its top
  /// while the drag is near the bottom: how to place freely. With a mouse
  /// it names Shift; by touch or pen it's held, by the other hand, as a
  /// second finger anywhere on the canvas can be, and shows that snapping
  /// is off while it is.
  Widget _freePlacementHint() {
    final touch = _dragsByTouch;
    // Held, it stays where the finger is.
    if (_hintFingers.isEmpty) {
      _hintAtTop = _dragAt.dy > _canvasSize.y - _hintClearance;
    }
    final low = _hintAtTop;
    final colors = Theme.of(context).colorScheme;
    final free = !_editor.snaps;
    return Positioned(
      left: widget.sideMargins.left + viewControlsInset,
      right: widget.sideMargins.right + viewControlsInset,
      top: low ? viewControlsInset : null,
      bottom: low ? null : viewControlsInset,
      child: Center(
        child: IgnorePointer(
          ignoring: !touch,
          child: Listener(
            onPointerDown: (event) {
              _hintFingers.add(event.pointer);
              updateSnapping();
            },
            onPointerUp: (event) => _liftFinger(event.pointer),
            onPointerCancel: (event) => _liftFinger(event.pointer),
            child: _floating(
              free ? colors.secondaryContainer : Colors.white,
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Text(
                  touch
                      ? 'Hold here to place freely'
                      : 'Hold Shift to place freely',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// How far [viewControls] are from the canvas's top and right edges.
  static const viewControlsInset = 8.0;

  static const _percentWidth = 44.0;
  static const _panButtonDiameter = 20.0;

  /// Round buttons as far out as lets neighbours just touch.
  static const _panButtonReach = _panButtonDiameter / math.sqrt2;
  static const _panPadSize = 2 * _panButtonReach + _panButtonDiameter;
  static const _panPadPadding = 3.0;

  static Widget _card(Widget child) => _floating(Colors.white, child);

  /// A popup's surface, with [floatingShadows] all round it.
  static Widget _floating(Color color, Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(4),
      boxShadow: floatingShadows,
    ),
    child: Material(
      color: color,
      borderRadius: BorderRadius.circular(4),
      child: child,
    ),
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
          arrow('Up', 'Up Arrow', const Point2(0, -1)),
          arrow('Left', 'Left Arrow', const Point2(-1, 0)),
          arrow('Right', 'Right Arrow', const Point2(1, 0)),
          arrow('Down', 'Down Arrow', const Point2(0, 1)),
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

  /// The rotation handle is painted with the drawing, so its tooltip sits
  /// on a box over it that lets the pointer through to the canvas, which
  /// still grabs and turns it.
  Widget? _rotationHandleTooltip() {
    final centre = _editor.restingRotationHandle;
    if (centre == null) return null;
    final reach = _editor.rotationHandleGrabRadius * _pixelsPerPoint;
    final screen = _toScreen(centre);
    return Positioned(
      left: screen.dx - reach,
      top: screen.dy - reach,
      width: 2 * reach,
      height: 2 * reach,
      child: const _PointerThrough(
        child: Tooltip(
          message: 'Rotate',
          waitDuration: Duration(milliseconds: 500),
          preferBelow: false,
          child: ColoredBox(
            color: Color(0x00000000),
            child: SizedBox.expand(),
          ),
        ),
      ),
    );
  }

  /// Below the selection, so it can be copied, cut, grouped, mirrored,
  /// aligned and deleted without a keyboard. All pictures, as in the bond
  /// popup, going from what takes it out of the drawing (the clipboard,
  /// then templates and groups) to what's added to it, Mirror, and what
  /// belongs together and where things sit, with the trash can last. The
  /// rotation handle is above it. It keeps its shape, as the ring popup does, so
  /// buttons don't jump as the selection changes: the number for
  /// structures that all have a number, the formula for structures that
  /// all have a formula caption, the delocalised picture for selections
  /// without conjugated bonds, marked where they're all delocalised, the
  /// brackets for a selection of texts at brackets alone, Group for fewer
  /// than two items, Ungroup for a selection without a group, and Mirror
  /// for selections without atoms or arrows, as texts stay readable, are
  /// greyed out, Save as Group… with why in its tooltip.
  Widget _selectionActions(({Point2 topLeft, Point2 bottomRight}) bounds) {
    // Clear of the rotation handle too, which sits above the selection, or
    // below it when there's no room above.
    // Clear of its captions too, such as a number just added from it.
    final clear = _editor.selectionPopupBounds ?? bounds;
    var top = clear.topLeft.y;
    var bottom = clear.bottomRight.y;
    if (_editor.restingRotationHandle case final handle?) {
      final reach = _editor.rotationHandleGrabRadius;
      top = math.min(top, handle.y - reach);
      bottom = math.max(bottom, handle.y + reach);
    }
    final delocalised = _editor.isSelectionDelocalised;
    return _actionBar(
      _toScreen(
        Point2((bounds.topLeft.x + bounds.bottomRight.x) / 2, bottom),
      ),
      _popupGap(HighlightLayout.bandWidth / 2),
      // What's hovered is highlighted beside the selection.
      belowHighlights: false,
      [
        // The clipboard's icons, which every program shows.
        _button(PopupButtons.copy, widget.onCopy),
        _button(PopupButtons.cut, widget.onCut),
        _actionDivider,
        _button(PopupButtons.saveAsTemplate, widget.onSaveAsTemplate),
        _saveAsGroupAction(),
        _actionDivider,
        // Pictures of what they add, as in the bond and bracket popups.
        _button(
          PopupButtons.addNumber,
          _editor.canAddNumber ? _addNumber : null,
        ),
        _button(
          PopupButtons.addRomanNumber,
          _editor.canAddNumber ? () => _addNumber(roman: true) : null,
        ),
        _button(
          PopupButtons.addFormula,
          _editor.canAddFormula ? _addFormula : null,
        ),
        _button(
          PopupButtons.delocalise,
          delocalised || _editor.canDelocaliseSelection
              ? () => _setSelectionDelocalised(!delocalised)
              : null,
          selected: delocalised,
        ),
        _button(
          PopupButtons.addBrackets,
          _editor.canAddBrackets ? _addBrackets : null,
        ),
        _actionDivider,
        // ⟵|⟶, a mirror with an arrow out to either side, says it better
        // than a word, so it's an exception like the trash can.
        _button(
          PopupButtons.mirror,
          _editor.canReflectSelection ? _reflectSelection : null,
        ),
        _actionDivider,
        // Next to aligning, which takes a group as one item.
        _button(
          PopupButtons.group,
          _editor.canGroupSelection ? _groupSelection : null,
        ),
        _button(
          PopupButtons.ungroup,
          _editor.canUngroupSelection ? _ungroupSelection : null,
        ),
        _actionDivider,
        ..._arrangeActions(),
        _actionDivider,
        _deleteAction(_deleteSelection),
      ],
      top: top,
    );
  }

  /// The selection popup's buttons that line items up and space them
  /// evenly: pictures, like the bond and ring popups', of what each does,
  /// with tooltips naming them, in groups set apart by thin lines. They're
  /// always there, so the popup keeps its shape: greyed out for fewer than
  /// two items, and Distribute for fewer than three, as the outermost two
  /// stay where they are. In the popup rather than a menu, which would
  /// cover the items as they move.
  List<Widget> _arrangeActions() {
    final canAlign = _editor.canAlignSelection;
    final canDistribute = _editor.canDistributeSelection;
    Widget align(ArrangePicture shown, ItemAlignment to) => _button(
      PopupButtons.arrange(shown),
      canAlign ? () => _alignSelection(to) : null,
    );
    Widget distribute(ArrangePicture shown, {required bool horizontally}) =>
        _button(
          PopupButtons.arrange(shown),
          canDistribute
              ? () => _distributeSelection(horizontally: horizontally)
              : null,
        );
    return [
      align(ArrangePicture.left, ItemAlignment.left),
      align(ArrangePicture.centre, ItemAlignment.centre),
      align(ArrangePicture.right, ItemAlignment.right),
      _actionDivider,
      align(ArrangePicture.top, ItemAlignment.top),
      align(ArrangePicture.middle, ItemAlignment.middle),
      align(ArrangePicture.bottom, ItemAlignment.bottom),
      _actionDivider,
      distribute(ArrangePicture.across, horizontally: true),
      distribute(ArrangePicture.down, horizontally: false),
    ];
  }

  /// Opened by holding or right-clicking empty canvas, just below that
  /// point, where Paste puts the copy. Paste stays greyed out while the
  /// clipboard holds no drawing, so it's clear where pasting is.
  /// Text starts a text there, so text can be added without a keyboard
  /// shortcut. All are pictures: Paste's and Text's the usual icons, the
  /// plus, the minus and the arrows what they place there, joined to what's
  /// beside it, with the keys that place them at the pointer in their
  /// tooltips.
  Widget _pasteActions(Point2 position) =>
      _actionBar(_toScreen(position), _popupGap(0), belowHighlights: false, [
        _button(
          PopupButtons.paste,
          _canPaste ? () => _pasteHere(position) : null,
        ),
        _button(
          PopupButtons.text,
          () {
            _stopEditing();
            _startEditingText(null, position);
          },
        ),
        _actionDivider,
        _button(
          PopupButtons.plus,
          () {
            _stopEditing();
            _editor.placePlus(position);
            widget.onChanged();
          },
        ),
        _button(
          PopupButtons.minus,
          () {
            _stopEditing();
            _editor.placeMinus(position);
            widget.onChanged();
          },
        ),
        _actionDivider,
        for (final kind in ArrowKind.values)
          _button(
            PopupButtons.arrow(kind, withKey: true),
            () {
              _stopEditing();
              _editor.addArrow(kind, at: position);
              widget.onChanged();
            },
          ),
      ], takesFocus: true);

  /// By the pointer, as a frame can be larger than the canvas: Select,
  /// which takes the frame with what it holds; the ruler, which opens the
  /// Frame Size dialog for exact numbers; which edge exports cut at, two
  /// pictures greyed out without margins, where the edges are one; Turn;
  /// and the trash can. It stays open after a cut or turn, so they can be
  /// tried in a row.
  Widget _frameActions(int frameId, Point2 at) {
    final frame = _editor.document.frames[frameId]!;
    final margins = frame.margins;
    void cutAt(bool textArea) => _updateFrame(
      frameId,
      (frame) => frame.copyWith(cutAtTextArea: textArea),
    );
    return _actionBar(
      _toScreen(at),
      _popupGap(FrameLayout.bandWidth / 2),
      belowHighlights: false,
      [
        _selectAction(() {
          _stopEditing();
          _editor.selectFrameWithContents(frameId);
          widget.onChanged();
        }),
        _actionDivider,
        _button(PopupButtons.frameSize, () {
          _stopEditing();
          widget.onFrameSize(frameId);
        }),
        _actionDivider,
        _button(
          PopupButtons.cutAtPageEdge,
          margins.isNone ? null : () => cutAt(false),
          selected: !margins.isNone && !frame.cutAtTextArea,
        ),
        _button(
          PopupButtons.cutAtTextArea,
          margins.isNone ? null : () => cutAt(true),
          selected: !margins.isNone && frame.cutAtTextArea,
        ),
        _button(
          PopupButtons.turnFrame,
          () => _updateFrame(frameId, (frame) => _named(frameTurned(frame))),
        ),
        _actionDivider,
        _deleteAction(() => _deleteFrame(frameId)),
      ],
      takesFocus: true,
    );
  }

  /// [frame] named by its size, as resizing names it.
  static Frame _named(Frame frame) {
    final name = PageSizes.nameOf(frame.width, frame.height);
    return frame.copyWith(name: name, clearName: name == null);
  }

  /// Below the text being typed. Its buttons belong with the field, so
  /// clicking them doesn't count as clicking away, and each style shows
  /// whether the selection, or what's typed next, has it. co2 turns
  /// formatting formulas while typing off for this text, and on again. Add Number is
  /// greyed out for a new text, a number, a caption, a text at a bracket
  /// and a text that has a number already.
  Widget _textActions(Point2 anchor) {
    final (topLeft, bottomRight) = textBounds(
      _typedText(anchor),
      DrawingPainter.spanWidth,
    );
    Widget styleAction(
      PopupButton button,
      bool selected,
      VoidCallback apply,
    ) => TapRegion(
      groupId: _labelTapGroup,
      child: _button(
        button,
        () {
          apply();
          _textFocus.requestFocus();
        },
        selected: selected,
      ),
    );
    final controller = _textController;
    final editedTextId = _editedTextId;
    return _actionBar(
      _toScreen(Point2(anchor.x, bottomRight.y)),
      _popupGap(HighlightLayout.padding),
      [
        TapRegion(groupId: _labelTapGroup, child: _selectAction(_selectText)),
        TapRegion(groupId: _labelTapGroup, child: _actionDivider),
        styleAction(
          PopupButtons.bold,
          controller.isBold,
          controller.toggleBold,
        ),
        styleAction(
          PopupButtons.italic,
          controller.isItalic,
          controller.toggleItalic,
        ),
        styleAction(
          PopupButtons.smallCaps,
          controller.isSmallCaps,
          controller.toggleSmallCaps,
        ),
        TapRegion(groupId: _labelTapGroup, child: _actionDivider),
        styleAction(
          PopupButtons.subscript,
          controller.hasScript(TextScript.subscript),
          () => controller.toggleScript(TextScript.subscript),
        ),
        styleAction(
          PopupButtons.superscript,
          controller.hasScript(TextScript.superscript),
          () => controller.toggleScript(TextScript.superscript),
        ),
        TapRegion(groupId: _labelTapGroup, child: _actionDivider),
        styleAction(
          PopupButtons.autoFormat(on: controller.autoFormat),
          !controller.autoFormat,
          controller.toggleAutoFormat,
        ),
        // Inside the field's group, so a click on it isn't a click away.
        TapRegion(groupId: _labelTapGroup, child: _actionDivider),
        for (final roman in [false, true])
          TapRegion(
            groupId: _labelTapGroup,
            child: _button(
              roman
                  ? PopupButtons.addTextRomanNumber
                  : PopupButtons.addTextNumber,
              editedTextId != null && _editor.canAddNumberTo(editedTextId)
                  ? () => _addTextNumber(roman: roman)
                  : null,
            ),
          ),
        TapRegion(groupId: _labelTapGroup, child: _deleteAction(_deleteText)),
      ],
      top: topLeft.y,
    );
  }

  /// Below a formula caption, whose popup without style buttons tells it
  /// from a typed text that looks the same. Unlink and Edit, a broken link,
  /// makes it typed text to change, and the style buttons come with that,
  /// as the formula is styled as it's worked out. A reaction plus or minus
  /// has nothing to type or style, so its popup is without that too.
  Widget _fixedTextActions(int textId) {
    final (topLeft, bottomRight) = textBounds(
      renderText(textId, _editor.document.texts[textId]!),
      DrawingPainter.spanWidth,
    );
    return _actionBar(
      _toScreen(Point2((topLeft.x + bottomRight.x) / 2, bottomRight.y)),
      _popupGap(HighlightLayout.padding),
      [
        _selectAction(() => _selectItems(texts: {textId})),
        _actionDivider,
        if (!_editor.isSign(textId)) ...[
          _button(PopupButtons.unlink, () => _editFormulaAsText(textId)),
          _actionDivider,
        ],
        _deleteAction(_deleteText),
      ],
      takesFocus: true,
      top: topLeft.y,
    );
  }

  /// The text being typed, laid out as the painter draws it.
  TextOp _typedText(Point2 anchor) => renderText(
    null,
    TextItem(_textController.shown.toRuns(), position: pageToModel(anchor)),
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
      fontFamilyFallback: AcsStyle.fontFamilyFallback,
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
          final keyboard = HardwareKeyboard.instance;
          if (event is! KeyUpEvent &&
              (key == LogicalKeyboardKey.arrowRight ||
                  key == LogicalKeyboardKey.arrowLeft) &&
              !keyboard.isShiftPressed &&
              !keyboard.isControlPressed &&
              !keyboard.isAltPressed &&
              !keyboard.isMetaPressed &&
              _textController.stepCaret(
                forward: key == LogicalKeyboardKey.arrowRight,
              )) {
            return KeyEventResult.handled;
          }
          return _textController.handleShortcut(event)
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        },
        child: Listener(
          onPointerDown: (event) {
            final box = context.findRenderObject()! as RenderBox;
            _textClick = _toPage(box.globalToLocal(event.position));
            // The field may have placed the caret already, before this
            // listener above it hears of the click.
            _placeCaretOnStack();
          },
          onPointerUp: (event) => scheduleMicrotask(() {
            _placeCaretOnStack();
            _textClick = null;
          }),
          onPointerCancel: (event) => _textClick = null,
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
            // _textCaret draws it, raised or lowered with the text.
            showCursor: false,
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
      ),
    );
  }

  /// Where the text field was clicked, on the page, while the button is
  /// down.
  Point2? _textClick;

  /// While the text field is clicked on a subscript and a superscript
  /// stacked on each other, puts the caret in the one above or below,
  /// whichever was clicked (`textCaretAt`), as soon as the field places it,
  /// before it's drawn, as the field lays the text out on one line and only
  /// goes by where across the click was. The field places it as the button
  /// goes down, and again on the release, after which this runs once more.
  /// Drags and double-clicks select, which this leaves to the field.
  void _placeCaretOnStack() {
    final (click, anchor) = (_textClick, _textAnchor);
    if (click == null || anchor == null || !mounted) return;
    // Shift+click extends the selection from where the caret was.
    if (HardwareKeyboard.instance.isShiftPressed) return;
    final range = _textController.selection;
    if (!range.isValid || !range.isCollapsed) return;
    final caret = textCaretAt(
      _typedText(anchor),
      DrawingPainter.spanWidth,
      click,
    );
    if (caret == null) return;
    final breaks = _textLineBreak.allMatches(_textController.text).toList();
    final lineStart = caret.line == 0 ? 0 : breaks[caret.line - 1].end;
    final offset = lineStart + caret.column;
    if (range.start == offset &&
        _textController.caretScript == caret.script) {
      return;
    }
    _textController.placeCaret(offset, script: caret.script);
  }

  /// The text field's caret, drawn where the painter draws the text, as
  /// the field can't raise or lower it: small and raised after a
  /// superscript, centred on a charge's sign after one, small and lowered
  /// after a subscript, and in the row of a stacked subscript and
  /// superscript that the arrow keys or a click put it in
  /// (`StyledTextController.caretScript`). It blinks as the field's
  /// would, and only while the field has focus and nothing is selected.
  Widget? _textCaret(Point2 anchor) {
    final range = _textController.selection;
    if (!range.isValid || !range.isCollapsed || !_textFocus.hasFocus) {
      return null;
    }
    final before = _textController.text.substring(0, range.start);
    final breaks = _textLineBreak.allMatches(before).toList();
    final (top, bottom) = textCaret(
      _typedText(anchor),
      DrawingPainter.spanWidth,
      breaks.length,
      breaks.isEmpty ? range.start : range.start - breaks.last.end,
      script: _textController.caretScript,
    );
    const width = 1.5;
    final screenTop = _toScreen(top);
    final screenBottom = _toScreen(bottom);
    return Positioned(
      left: screenTop.dx - width / 2,
      top: screenTop.dy,
      width: width,
      height: screenBottom.dy - screenTop.dy,
      child: IgnorePointer(
        child: _BlinkingCaret(
          key: ValueKey((range, _textController.caretScript)),
        ),
      ),
    );
  }

  static final _textLineBreak = RegExp('\r\n|\r|\n');

  /// Centred below the atom, clear of its label field. Its buttons belong
  /// with the field, so clicking them doesn't count as clicking away.
  /// Charge +, Charge −, Electron Pair and Radical are pictures, as in the
  /// bond popup, before a divider and the trash can. Below them, for Ac,
  /// Pr, Ts or Ar, a choice between the group and the element, so it's
  /// clear which one the label means, and after a divider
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
        inField(_selectAction(() => _selectAtom(atomId))),
        inField(_actionDivider),
        // An attachment point is no atom, so it has no charge.
        if (!isAttachmentPoint(atom)) ...[
          for (final change in const [1, -1])
            inField(
              _button(
                PopupButtons.charge(atom.element.symbol, positive: change > 0),
                () => _changeCharge(atomId, change),
              ),
            ),
          inField(
            _button(
              PopupButtons.electronPair(
                atom.element.symbol,
                lines: _editor.electronPairLines,
              ),
              () => _addElectronPair(atomId),
            ),
          ),
          inField(
            _button(
              PopupButtons.radical(atom.element.symbol),
              () => _addRadical(atomId),
            ),
          ),
          inField(_actionDivider),
        ],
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
    if (box != null) bringIntoView(box);
    widget.onChanged();
  }

  /// Moves the view as little as it takes to show [box], and zooms out
  /// until it shows both [box] and what's in view now, if it doesn't fit.
  void bringIntoView(PageBox box) {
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

  /// Room in logical pixels that [bringIntoView] leaves around what it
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

  /// Applies the label typed so far along with a new electron pair, in one
  /// undo step, as [_changeCharge] does, so each click adds another pair.
  void _addElectronPair(int atomId) {
    _editor.setAtomLabel(
      atomId,
      _typedLabel(atomId),
      addElectronPair: true,
    );
    _showLabelText(atomId);
    widget.onChanged();
  }

  /// Applies the label typed so far along with a radical electron, in one
  /// undo step, as [_addElectronPair] does, so a second click makes a
  /// triplet.
  void _addRadical(int atomId) {
    _editor.setAtomLabel(atomId, _typedLabel(atomId), addRadical: true);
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
  /// in groups by what they mean: whole bonds, which are the orders and
  /// Delocalised, then bonds forming or breaking in a transition state,
  /// which are the dashed bond and the double and triple bond with a
  /// dashed line, then the dotted hydrogen bond, which isn't covalent,
  /// then wedges, hashes
  /// and wavy bonds, which carry stereo, then unwedged hashes, which carry
  /// stereo outside rings and show depth in them, beside bold and
  /// perspective bonds, which only show depth. The
  /// tooltips name them and say what choosing them again does: the
  /// selected Double switches the side of its second line, and the selected
  /// Wedge, Hash or Perspective turns it around. For a bond crossing others, a picture of the
  /// crossing as it would become brings it to the front or moves it back.
  /// Delocalised, after the orders, draws its conjugated system or aromatic
  /// rings delocalised, greyed out where there's none, and choosing it
  /// again, or an order, draws them as their orders say again.
  Widget _bondActions(int bondId) {
    final bond = _editor.molecule.bonds[bondId]!;
    final delocalised = _editor.isDelocalised(bondId);
    // Molfiles can give double bonds crossed lines, which are drawn plain.
    final plain =
        !delocalised &&
        (bond.stereo == BondStereo.none || bond.stereo == BondStereo.crossed);
    Widget orderAction(BondOrder option) {
      final selected = plain && option == bond.order && bond.dashedLines == 0;
      final switchesSide =
          selected &&
          option == BondOrder.double &&
          _editor.canSwitchDoubleBondSide(bondId);
      return _button(
        PopupButtons.bondOrder(option),
        switchesSide
            ? () => _switchDoubleBondSide(bondId)
            : () => _setBondOrder(bondId, option),
        selected: selected,
      );
    }

    // Choosing the selected one again dashes a double bond's other line,
    // and a triple bond's other outer line, both, all three, then one again.
    Widget dashedAction(BondOrder option) {
      final selected = plain && option == bond.order && bond.dashedLines > 0;
      return _button(
        PopupButtons.dashedBond(option),
        selected
            ? () => _cycleDashedLines(bondId)
            : () => _setBondOrder(bondId, option, dashedLines: 1),
        selected: selected,
      );
    }

    Widget stereoAction(BondStereo option) {
      final selected = bond.order == BondOrder.single && option == bond.stereo;
      return _button(
        PopupButtons.bondStereo(option),
        () => _setBondStereo(bondId, option),
        selected: selected,
      );
    }

    return _actionBar(
      _toScreen(_editor.pageBelowBond(bondId)),
      _popupGap(HighlightLayout.bandWidth / 2),
      [
        _selectAction(() => _selectItems(atoms: {bond.begin, bond.end})),
        _actionDivider,
        orderAction(BondOrder.single),
        orderAction(BondOrder.double),
        orderAction(BondOrder.triple),
        _button(
          PopupButtons.delocalisedBond,
          delocalised || _editor.canDelocalise(bondId)
              ? () => _setDelocalised(bondId, !delocalised)
              : null,
          selected: delocalised,
        ),
        _actionDivider,
        orderAction(BondOrder.transitionState),
        dashedAction(BondOrder.double),
        dashedAction(BondOrder.triple),
        _actionDivider,
        orderAction(BondOrder.hydrogenBond),
        _actionDivider,
        stereoAction(BondStereo.wedge),
        stereoAction(BondStereo.hash),
        stereoAction(BondStereo.wavy),
        _actionDivider,
        stereoAction(BondStereo.unwedgedHash),
        _actionDivider,
        stereoAction(BondStereo.bold),
        stereoAction(BondStereo.perspective),
        if (_editor.canBringBondToFront(bondId)) ...[
          _actionDivider,
          _button(
            PopupButtons.bringToFront,
            () => _bringBondToFront(bondId),
          ),
        ] else if (_editor.canMoveBondToBack(bondId)) ...[
          _actionDivider,
          _button(PopupButtons.moveToBack, () => _moveBondToBack(bondId)),
        ],
        _deleteAction(() => _deleteBond(bondId)),
      ],
      takesFocus: true,
      top: _editor.pageTopOfBond(bondId),
    );
  }

  /// Below the arrow, laid out like the bond's: a picture of each kind,
  /// straight whatever its shape, as they're about the kinds, with
  /// the one it is marked and tooltips naming them, then its branches,
  /// Other Side and Other Barb, Add Point and the trash can.
  /// Delete and Backspace delete it too, as for bonds.
  Widget _arrowActions(int arrowId) {
    final bounds = _editor.arrowBoundsOf(arrowId);
    final arrow = _editor.document.arrows[arrowId]!;
    final kind = arrow.kind;
    return _actionBar(
      _toScreen(
        Point2(
          (bounds.topLeft.x + bounds.bottomRight.x) / 2,
          bounds.bottomRight.y,
        ),
      ),
      _popupGap(_handleRadius),
      [
        _selectAction(() => _selectItems(arrows: {arrowId})),
        _actionDivider,
        for (final option in ArrowKind.values)
          _button(
            PopupButtons.arrow(option),
            () => _setArrowKind(arrowId, option),
            selected: option == kind,
          ),
        _actionDivider,
        // Greyed out on kinds that have no branches.
        for (final (:out, :into) in PopupButtons.branchChoices)
          _button(
            PopupButtons.branches(out: out, into: into),
            _editor.canBranchArrow(arrowId)
                ? () {
                    _editor.setArrowBranches(arrowId, out: out, into: into);
                    widget.onChanged();
                  }
                : null,
            selected:
                _editor.canBranchArrow(arrowId) &&
                (arrow.branchOut != null) == out &&
                (arrow.branchIn != null) == into,
          ),
        _actionDivider,
        // Greyed out where there's no other side.
        _button(
          PopupButtons.otherSide,
          _editor.canTurnArrowOver(arrowId)
              ? () {
                  _editor.turnArrowOver(arrowId);
                  widget.onChanged();
                }
              : null,
        ),
        // Greyed out on every kind but a fishhook.
        _button(
          PopupButtons.otherBarb,
          _editor.canTurnArrowBarb(arrowId)
              ? () {
                  _editor.turnArrowBarb(arrowId);
                  widget.onChanged();
                }
              : null,
          selected: arrow.otherBarb,
        ),
        _actionDivider,
        _button(PopupButtons.addPoint, () => _addArrowPoint(arrowId)),
        _actionDivider,
        _deleteAction(() => _deleteArrow(arrowId)),
      ],
      takesFocus: true,
      top: bounds.topLeft.y,
    );
  }

  /// Below point [index] on arrow [arrowId], which its square handle opened
  /// with a click: the trash can, which takes the point off. Null once the
  /// point is gone.
  Widget? _arrowPointActions(int arrowId, int index) {
    final point = _editor.arrowPointAt(arrowId, index);
    if (point == null) return null;
    return _actionBar(
      _toScreen(point),
      _popupGap(_handleRadius),
      [_deleteAction(() => _deleteArrowPoint(arrowId, index))],
      takesFocus: true,
      top: point.y,
      belowHighlights: false,
    );
  }

  /// Below the charge, electron pair or radical electron whose popup is
  /// open, which a click on it opened: the trash can, which takes it off,
  /// as for a point on an arrow. Null once it's gone, such as after an
  /// undo.
  Widget? _markActions() {
    final chargeAtomId = _editedChargeAtomId;
    final electronMark = _editedElectronMark;
    final bounds = _editor.markBounds(
      chargeAtomId: chargeAtomId,
      electronMark: electronMark,
    );
    if (bounds == null) return null;
    final (:topLeft, :bottomRight) = bounds;
    return _actionBar(
      _toScreen(Point2((topLeft.x + bottomRight.x) / 2, bottomRight.y)),
      _popupGap(HighlightLayout.padding),
      [_deleteAction(() => _deleteMark(chargeAtomId, electronMark))],
      takesFocus: true,
      top: topLeft.y,
    );
  }

  /// Below the bracket, laid out like the arrow's: a picture of each shape,
  /// with the one it is marked and tooltips naming them, then ‡ for a
  /// transition state, marked while it has one, with + and − for the
  /// charge at the top corner, and the trash can, which
  /// deletes the bracket and leaves what it encloses.
  Widget _bracketActions(int bracketId) {
    final bounds = _editor.bracketBoundsOf(bracketId);
    final kind = _editor.document.brackets[bracketId]!.kind;
    return _actionBar(
      _toScreen(
        Point2(
          (bounds.topLeft.x + bounds.bottomRight.x) / 2,
          bounds.bottomRight.y,
        ),
      ),
      _popupGap(BracketLayout.bandWidth / 2),
      [
        // Brackets follow what they enclose, which is what gets selected.
        _selectAction(() {
          final items = bracketItems(_editor.document, bracketId);
          _selectItems(
            atoms: items.atoms,
            texts: items.texts,
            arrows: items.arrows,
          );
        }),
        _actionDivider,
        for (final option in BracketKind.values)
          _button(
            PopupButtons.bracket(option),
            () => _setBracketKind(bracketId, option),
            selected: option == kind,
          ),
        _actionDivider,
        _button(
          PopupButtons.transitionState,
          () => _toggleTransitionState(bracketId),
          selected: _editor.isTransitionState(bracketId),
        ),
        for (final change in const [1, -1])
          _button(
            PopupButtons.bracketCharge(positive: change > 0),
            () => _changeBracketCharge(bracketId, change),
          ),
        _actionDivider,
        _deleteAction(() => _deleteBracket(bracketId)),
      ],
      takesFocus: true,
      top: bounds.topLeft.y,
    );
  }

  /// Below the ring, so it doesn't hide it, laid out like the bond's, with
  /// the same pictures whatever the ring is, so they don't jump: the ring
  /// saturated and unsaturated, Saturate and Unsaturate, drawn as the
  /// Templates panel draws rings of its size, with what it is marked,
  /// neither for a partly unsaturated one such as cyclohexene, and
  /// Unsaturate greyed out where no double bond fits; the ring with a
  /// circle, Aromatise, greyed out where no arrangement of double bonds
  /// makes it aromatic, with Unsaturate showing the double bonds again;
  /// then the trash can. The marked Unsaturate moves the double bonds round
  /// instead, as the marked Double switches a bond's side, and the popup
  /// stays open, except after Delete, so they can be moved round again and
  /// again.
  Widget _ringActions(List<int> ring) {
    final molecule = _editor.molecule;
    final bottom = ring
        .map((id) => modelToPage(molecule.atoms[id]!.position))
        .reduce((a, b) => a.y > b.y ? a : b);
    final centre = modelToPage(ringCentre(molecule, ring));
    final saturated = _editor.isRingSaturated(ring);
    final canUnsaturate = _editor.canUnsaturateRing(ring);
    final circled = _editor.isRingCircled(ring);
    final fullyUnsaturated = !saturated && !canUnsaturate && !circled;
    // Templates go up to eight atoms, which stands for larger rings too.
    final size = math.min(ring.length, 8);
    return _actionBar(
      _toScreen(Point2(centre.x, bottom.y)),
      _popupGap(HighlightLayout.bandWidth / 2),
      [
        _selectAction(() => _selectItems(atoms: {...ring})),
        _actionDivider,
        _button(
          PopupButtons.saturate(size),
          () => _setRingSaturated(ring, true),
          selected: saturated,
        ),
        _button(
          PopupButtons.unsaturate(size),
          saturated && !canUnsaturate
              ? null
              : fullyUnsaturated && _editor.canRotateDoubleBonds(ring)
              ? () => _rotateDoubleBonds(ring)
              : () => _setRingSaturated(ring, false),
          selected: fullyUnsaturated,
        ),
        _button(
          PopupButtons.aromatise(size),
          !circled && _editor.canAromatiseRing(ring)
              ? () => _aromatiseRing(ring)
              : null,
          selected: circled,
        ),
        _actionDivider,
        _deleteAction(() => _deleteRing(ring)),
      ],
      takesFocus: true,
      top: ring
          .map((id) => modelToPage(molecule.atoms[id]!.position).y)
          .reduce(math.min),
    );
  }

  /// The popup of a reaction cycle, below where it was opened in its band,
  /// as the cycle is large and the band runs all round it, or below the
  /// radius handle beside that when it's lower, so it doesn't cover it:
  /// Select, a thin line, and Make Round, a picture of a cycle of arcs,
  /// greyed out when it's round already. It stays open after Make Round,
  /// so what it did can be seen with the cycle highlighted.
  Widget _cycleActions(ReactionCycle cycle, Point2 at) {
    final items = _editor.cycleItems(cycle);
    final handle = _editor.cycleRadiusHandle(cycle, near: at);
    final below = handle != null && handle.y > at.y;
    return _actionBar(
      _toScreen(below ? handle : at),
      below ? _popupGap(_handleRadius) : _popupRoom,
      top: handle == null
          ? null
          : math.min(at.y, handle.y - _handleRadius),
      belowHighlights: false,
      [
        _selectAction(
          () => _selectItems(
            atoms: items.atoms,
            texts: items.texts,
            arrows: items.arrows,
          ),
        ),
        _actionDivider,
        _button(
          PopupButtons.makeRound,
          _editor.canMakeRound(cycle) ? () => _makeRound(cycle) : null,
        ),
      ],
      takesFocus: true,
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
      lines: [for (final warning in warnings) _withFix(warning)],
    );
  }

  /// A warning's buttons are in the warnings panel, as the card goes away
  /// when the pointer leaves the atom, so the card points there.
  static String _withFix(AtomWarning warning) => switch (warning.actions) {
    [] => warning.message,
    [final action, ...] =>
      '${warning.message} ${action.title} in the warnings panel below fixes '
          'it.',
  };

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
            sides: widget.popupMargins,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: _floating(
              color,
              Padding(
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
      widget.onChanged();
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

  /// An arrow's handle's radius on the page, as it's drawn at this zoom.
  double get _handleRadius => ArrowHandleOp.radius * _editor.view.handleScale;

  /// From an atom to the edge of its label field, in points.
  static const _labelFieldReach = 0.75 * AcsStyle.fontSize;

  /// Centred [gap] logical pixels below [anchor], or above it when there's
  /// no room below, and moved sideways to stay inside the canvas. With
  /// [takesFocus], the bar has keyboard focus so Esc closes it; the atom's
  /// bar leaves focus to the label field. [top], on the page, is the top of
  /// what it acts on, when that isn't level with [anchor]. [moreRows] go below the
  /// actions, for bars too wide for one row; empty ones are left out.
  /// [belowHighlights] keeps it clear of everything highlighted, below or
  /// above it all, as with an arrow's popup the structures it joins, which
  /// belong to it and are dragged off it there; popups opened at a point
  /// rather than below an item leave it out.
  Widget _actionBar(
    Offset anchor,
    double gap,
    List<Widget> actions, {
    List<List<Widget>> moreRows = const [],
    bool takesFocus = false,
    double? top,
    bool belowHighlights = true,
  }) {
    // Where the bar's top goes below, and its bottom above.
    var below = anchor.dy + gap;
    var above = (top == null ? anchor.dy : _toScreen(Point2(0, top)).dy) - gap;
    if (_painter?.highlightBounds case final bounds? when belowHighlights) {
      below = math.max(
        below,
        _toScreen(Point2(0, bounds.bottom)).dy + _popupRoom,
      );
      above = math.min(
        above,
        _toScreen(Point2(0, bounds.top)).dy - _popupRoom,
      );
    }
    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _ActionBarLayout(
          Offset(anchor.dx, below),
          0,
          top: above,
          sides: widget.popupMargins,
        ),
        child: Focus(
          autofocus: takesFocus,
          canRequestFocus: takesFocus,
          skipTraversal: !takesFocus,
          onKeyEvent: _closeOnEscape,
          child: _floating(
            Colors.white,
            Column(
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
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: row,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _selectedActionBackground = Color(0xFFE4E4E4);

  /// Disabled for a null [onPressed].
  /// A [shortcut], such as Ctrl+C, is its tooltip, so the popup stays short
  /// while the key can be found; the tooltip doesn't repeat the label. A
  /// [tooltip] adds what the label can't say briefly.
  /// Greyed out, with the reason in its tooltip, unless the selection is
  /// joined to the rest of its structure by exactly one bond.
  Widget _saveAsGroupAction() {
    final problem = _editor.selectionAsGroup.problem;
    const button = PopupButtons.saveAsGroup;
    return _pictureAction(
      button.picture,
      problem == null ? button.tooltip : 'Save as group…\n$problem',
      problem == null ? widget.onSaveAsGroup : null,
    );
  }

  Widget _action(
    String label,
    VoidCallback? onPressed, {
    bool selected = false,
    String? tooltip,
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
    return tooltip == null
        ? button
        : Tooltip(message: keyNames(tooltip), child: button);
  }

  Widget _button(
    PopupButton button,
    VoidCallback? onPressed, {
    bool selected = false,
  }) => _pictureAction(
    button.picture,
    button.tooltip,
    onPressed,
    selected: selected,
  );

  /// A picture instead of text, for bonds, whose names students often
  /// don't know, and likewise for rings, arrows and text styles.
  /// Greyed out without [onPressed], as a text button is, since a picture
  /// keeps its own colours.
  Widget _pictureAction(
    Widget picture,
    String tooltip,
    VoidCallback? onPressed, {
    bool selected = false,
  }) => IconButton(
    onPressed: onPressed,
    tooltip: keyNames(tooltip),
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
    icon: onPressed == null ? Opacity(opacity: 0.38, child: picture) : picture,
  );

  static const _actionDivider = SizedBox(
    height: 20,
    child: VerticalDivider(width: 9, thickness: 1),
  );

  /// A red trash can instead of text, as an exception like the undo arrows:
  /// everyone recognises it.
  Widget _deleteAction(VoidCallback onPressed) => IconButton(
    onPressed: onPressed,
    tooltip: PopupButtons.deleteTooltip,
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
      // Raised spans, such as the mass number of ¹³C before its symbol,
      // are as small as subscripts.
      final painter = TextPainter(
        text: TextSpan(
          text: span.text,
          style: span.small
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
    final typed = TypedLabel.of(label, _labelController.text);
    _labelController.drawn = typed;
    final symbolWidth = _labelWidth([
      label.spans.isEmpty ? LabelSpan(_editor.labelLead(atomId)) : label.lead,
    ]);
    final leftOfAtom = label.spans.isEmpty
        ? symbolWidth / 2
        : spanOffsets(label.spans, [
                for (final span in label.spans) _labelWidth([span]),
              ])[label.leadIndex] +
              symbolWidth / 2;

    return Positioned(
      left: _toScreen(position).dx - leftOfAtom,
      top: _toScreen(position).dy,
      child: FractionalTranslation(
        translation: const Offset(0, -0.5),
        child: Focus(
          onKeyEvent: _labelKeys,
          child: IntrinsicWidth(
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: symbolWidth),
              child: Listener(
                onPointerDown: (event) {
                  final box = context.findRenderObject()! as RenderBox;
                  _labelClick = _toPage(box.globalToLocal(event.position));
                  _placeLabelCaretOnStack();
                },
                onPointerUp: (event) => scheduleMicrotask(() {
                  _placeLabelCaretOnStack();
                  _labelClick = null;
                }),
                onPointerCancel: (event) => _labelClick = null,
                child: TextField(
                  key: ValueKey(atomId),
                  controller: _labelController,
                  focusNode: _labelFocus,
                  autofocus: true,
                  style: _labelStyle.copyWith(color: Colors.transparent),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                  ),
                  onSubmitted: (_) => _applyLabel(),
                  cursorColor: Colors.black,
                  // _labelCaret draws it, raised or lowered with the label,
                  // while the typed label matches the drawn one.
                  showCursor: typed == null,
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
      ),
    );
  }

  /// Esc leaves the atom as it was. Left and Right step the caret through
  /// the places of the drawn label (`TypedLabel.stops`), where the field
  /// alone would stop at the ^, _ and braces that take no room, and walk a
  /// stacked pair in the order typed.
  KeyEventResult _labelKeys(FocusNode node, KeyEvent event) {
    if (_closeOnEscape(node, event) == KeyEventResult.handled) {
      return KeyEventResult.handled;
    }
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyUpEvent &&
        (key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.arrowLeft) &&
        !keyboard.isShiftPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed &&
        _labelController.stepCaret(
          forward: key == LogicalKeyboardKey.arrowRight,
        )) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// While the label field is clicked on a subscript and a superscript
  /// stacked on each other, puts the caret in the row that was clicked
  /// (`TypedLabel.stopAt`), as [_placeCaretOnStack] does for texts.
  void _placeLabelCaretOnStack() {
    final (click, typed) = (_labelClick, _labelController.drawn);
    if (click == null || typed == null || !mounted) return;
    if (typed.text != _labelController.text) return;
    if (HardwareKeyboard.instance.isShiftPressed) return;
    final range = _labelController.selection;
    if (!range.isValid || !range.isCollapsed) return;
    final stop = typed.stopAt(DrawingPainter.spanWidth, click);
    if (stop == null ||
        range.start == stop.offset &&
            _labelController.caretScript == stop.script) {
      return;
    }
    _labelController.placeCaret(stop.offset, script: stop.script);
  }

  /// The label field's caret, drawn where the painter draws the label, as
  /// the field can't raise or lower it: small and raised in a placeholder's
  /// number or a superscript, small and lowered in a subscript, and in the
  /// row of a stacked pair that the arrow keys or a click put it in
  /// (`_LabelEditingController.caretScript`), as [_textCaret] draws a
  /// text's. Only while the typed label matches the drawn one character
  /// for character (`TypedLabel`); otherwise the field shows its own.
  Widget? _labelCaret() {
    final typed = _labelController.drawn;
    final range = _labelController.selection;
    if (typed == null ||
        typed.text != _labelController.text ||
        !range.isValid ||
        !range.isCollapsed ||
        !_labelFocus.hasFocus) {
      return null;
    }
    final (top, bottom) = typed.caret(
      DrawingPainter.spanWidth,
      range.start,
      script: _labelController.caretScript,
    );
    // As wide as the field's own.
    const width = 2.0;
    final screenTop = _toScreen(top);
    final screenBottom = _toScreen(bottom);
    return Positioned(
      left: screenTop.dx - width / 2,
      top: screenTop.dy,
      width: width,
      height: screenBottom.dy - screenTop.dy,
      child: IgnorePointer(
        child: _BlinkingCaret(
          key: ValueKey((range, _labelController.caretScript)),
        ),
      ),
    );
  }
}

/// Black, as green would vanish on the green highlight, and shown again
/// whenever it's rebuilt with another key, so it doesn't blink out while
/// it moves.
class _BlinkingCaret extends StatefulWidget {
  const _BlinkingCaret({super.key});

  @override
  State<_BlinkingCaret> createState() => _BlinkingCaretState();
}

class _BlinkingCaretState extends State<_BlinkingCaret> {
  var _shown = true;
  late final Timer _timer;

  static const _halfPeriod = Duration(milliseconds: 500);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_halfPeriod, (_) {
      setState(() => _shown = !_shown);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _shown ? const ColoredBox(color: Colors.black) : const SizedBox.expand();
}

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

/// The zoom's percentage, which turns into a field on a click: Enter
/// applies the number typed, with or without %, and Escape or clicking
/// elsewhere leaves the zoom as it was.
class _ZoomField extends StatefulWidget {
  const _ZoomField({required this.percent, required this.onSubmitted});

  final int percent;
  final ValueChanged<double> onSubmitted;

  @override
  State<_ZoomField> createState() => _ZoomFieldState();
}

class _ZoomFieldState extends State<_ZoomField> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  var _editing = false;

  static const _style = TextStyle(fontSize: 13);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _stop();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _start() {
    final text = '${widget.percent}';
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() => _editing = true);
    _focus.requestFocus();
  }

  void _stop() {
    if (!_editing || !mounted) return;
    setState(() => _editing = false);
    _focus.unfocus();
  }

  /// German keyboards type a decimal comma.
  void _submit(String text) {
    final percent = double.tryParse(
      text.replaceAll('%', '').replaceAll(',', '.').trim(),
    );
    if (percent != null && percent.isFinite && percent > 0) {
      widget.onSubmitted(percent);
    }
    _stop();
  }

  KeyEventResult _cancelOnEscape(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _stop();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (!_editing) {
      return Tooltip(
        message: 'Click to Type a Zoom',
        child: InkWell(
          onTap: _start,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              '${widget.percent}%',
              textAlign: TextAlign.center,
              style: _style,
            ),
          ),
        ),
      );
    }
    return Focus(
      onKeyEvent: _cancelOnEscape,
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        textAlign: TextAlign.center,
        style: _style,
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(vertical: 4),
          suffixText: '%',
          suffixStyle: _style,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,%\s]')),
        ],
        onSubmitted: _submit,
        onTapOutside: (_) => _stop(),
      ),
    );
  }
}

/// Hit like its child, so tooltips in it see the pointer, but reports
/// a miss, so the [Stack] goes on to the canvas below and it gets the
/// pointer too.
class _PointerThrough extends SingleChildRenderObjectWidget {
  const _PointerThrough({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPointerThrough();
}

class _RenderPointerThrough extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    super.hitTest(result, position: position);
    return false;
  }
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

/// Places an action bar next to what it acts on, inside the canvas. The
/// canvas around it still takes clicks, because a layout only hits its
/// child.
class _ActionBarLayout extends SingleChildLayoutDelegate {
  _ActionBarLayout(
    this.anchor,
    this.gap, {
    double? top,
    this.sides = EdgeInsets.zero,
  }) : top = top ?? anchor.dy;

  final Offset anchor;
  final double gap;

  /// More room kept at the left and right, as Shorts keep their sides clear.
  final EdgeInsets sides;

  /// The top of what the bar acts on, which it keeps [gap] above when
  /// there's no room below.
  final double top;

  /// Keeps the bar's shadow off the window's edge.
  static const _margin = 4.0;

  /// No wider than the room between the margins, so a popup wraps there
  /// rather than reaching past them, as under the Templates panel in a
  /// Short.
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen().copyWith(
        maxWidth: math.max(
          0.0,
          constraints.maxWidth - 2 * _margin - sides.horizontal,
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final minLeft = _margin + sides.left;
    final maxLeft = math.max(
      minLeft,
      size.width - childSize.width - _margin - sides.right,
    );
    final left = (anchor.dx - childSize.width / 2).clamp(minLeft, maxLeft);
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
      top != oldDelegate.top ||
      sides != oldDelegate.sides;
}

/// Lays its text out as the label is drawn, so the field's caret and
/// selection fit the drawing underneath. Letters are in the case they're
/// drawn in, as "ch2o" is drawn CH₂O. Hydrogen counts are smaller, as in
/// the label itself; a text field can't lower them, so they stay on the
/// line. The charge at the end takes next to no room, as it's drawn apart
/// from the label, beside the atom where it was turned to. A LaTeX command
/// for a symbol, such as \mu, becomes the symbol as soon as its name is
/// typed, as in texts.
class _LabelEditingController extends TextEditingController {
  static final _small = RegExp(r'[\d+\-−]');

  /// Small enough to take no room, as Flutter needs a size above zero.
  static const _hiddenFontSize = 0.01;

  /// The typed label matched with the drawn one, set by the field's build
  /// before the caret's, or null while they differ, when the field shows
  /// its own caret.
  TypedLabel? drawn;

  /// The row the caret stands in where a subscript and a superscript are
  /// stacked, as the same offset can be the end of one and the line after
  /// the pair (`TypedLabel.stops`), or null where the character before it
  /// decides. The arrow keys and clicks on such a pair set it. Any other
  /// change of the text or caret clears it.
  TextScript? get caretScript => _caretScript;
  TextScript? _caretScript;

  /// Steps the caret right, or left when [forward] is false, to the next
  /// of [TypedLabel.stops], so a stacked pair is walked as it's seen and
  /// the ^, _ and braces that take no room are passed over. Returns
  /// whether it did, leaving the rest to the field.
  bool stepCaret({required bool forward}) {
    final drawn = this.drawn;
    final range = selection;
    if (drawn == null ||
        drawn.text != text ||
        !range.isValid ||
        !range.isCollapsed) {
      return false;
    }
    final index = drawn.stopIndex(range.start, _caretScript);
    final target = index + (forward ? 1 : -1);
    if (index < 0 || target < 0 || target >= drawn.stops.length) return false;
    final stop = drawn.stops[target];
    placeCaret(stop.offset, script: stop.script);
    return true;
  }

  /// Puts the caret at [offset], in the row [script] where a subscript and
  /// a superscript are stacked.
  void placeCaret(int offset, {TextScript? script}) {
    value = value.copyWith(selection: TextSelection.collapsed(offset: offset));
    _caretScript = script;
    notifyListeners();
  }

  @override
  set value(TextEditingValue newValue) {
    // The field sets the value again unchanged, which keeps the row.
    if (newValue.text != value.text || newValue.selection != value.selection) {
      _caretScript = null;
    }
    final caret = newValue.selection.start;
    if (newValue.text.length == text.length + 1 &&
        newValue.selection.isCollapsed &&
        caret > 0 &&
        caret <= newValue.text.length) {
      if (symbolCommandBefore(newValue.text, caret) case (
        :final start,
        :final symbol,
      )) {
        newValue = TextEditingValue(
          text: newValue.text.replaceRange(start, caret, symbol),
          selection: TextSelection.collapsed(offset: start + symbol.length),
        );
      }
    }
    super.value = newValue;
  }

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
    final hidden = style?.copyWith(
      fontSize: _hiddenFontSize,
      letterSpacing: 0,
    );
    final end = chargeStart(text) ?? text.length;
    final shown = typedInDrawnCase(text);
    final label = shown.substring(0, end);
    final drawn = this.drawn;
    final matched = drawn != null && drawn.text == text ? drawn : null;
    // The ^ and _ that aren't drawn take no room, and what they raise or
    // lower is as small as the drawing's, so the caret stays on it. The
    // second of a stacked pair takes no room of its own either, as it's
    // drawn over or under the first; where it's the wider, the pair's extra
    // width is spread over its characters, so what follows lines up.
    final runs = <(String, TextStyle?)>[];
    for (final (i, script) in labelCharScripts(label).indexed) {
      final TextStyle? runStyle;
      if (matched == null) {
        runStyle = switch (script) {
          null => hidden,
          TextScript.normal when !_small.hasMatch(label[i]) => null,
          _ => subscript,
        };
      } else if (matched.spanOf(i) case final span?) {
        runStyle = matched.isStacked(span)
            ? style?.copyWith(
                fontSize: _hiddenFontSize,
                letterSpacing:
                    matched.stackedExtra(span, DrawingPainter.spanWidth) *
                    fontSize /
                    AcsStyle.fontSize /
                    matched.spans[span].text.length,
              )
            : matched.spans[span].small
            ? subscript
            : null;
      } else {
        runStyle = hidden;
      }
      if (runs.isNotEmpty && runs.last.$2 == runStyle) {
        runs.last = (runs.last.$1 + label[i], runStyle);
      } else {
        runs.add((label[i], runStyle));
      }
    }
    return TextSpan(
      style: style,
      children: [
        for (final (piece, runStyle) in runs)
          TextSpan(text: piece, style: runStyle),
        if (end < text.length)
          TextSpan(text: text.substring(end), style: hidden),
      ],
    );
  }
}
