// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'anchored_arrows.dart';
import 'arrow_layout.dart';
import 'atom_label.dart';
import 'attached_texts.dart';
import 'brackets.dart';
import 'charge_layout.dart';
import 'coefficients.dart';
import 'compound_numbers.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'electron_layout.dart';
import 'geometry.dart';
import 'joined_arrows.dart';
import 'frames.dart';
import 'joined_items.dart';
import 'label_metrics.dart';
import 'layout_cache.dart';
import 'legend.dart';
import 'reaction_cycles.dart';
import 'reaction_plus.dart';
import 'reagents.dart';
import 'renderer.dart';
import 'ring_template.dart';
import 'snapping.dart';
import 'text_format.dart';
import 'view.dart';
import 'warnings.dart';

export 'arrow_layout.dart' show ArrowEnd;

/// Draws atoms and bonds from press, move and release events, so mouse, pen
/// and touch all work the same way. Event positions are page coordinates.
final class Editor {
  static const _atomHitRadius = 0.3 * modelBondLength;

  /// Around an atom's centre, where it wins over its bonds' lines, which
  /// win in the rest of [_atomHitRadius], so most of a bond's length can be
  /// clicked (item 351).
  static const _atomCoreRadius = 0.2 * modelBondLength;

  /// From a bond's lines as drawn, in page points.
  static const _bondHitDistance = 0.2 * AcsStyle.bondLength;
  static const _dragThreshold = 0.25 * modelBondLength;

  /// Bonds being drawn, and ones joining a dragged selection to the rest,
  /// point in steps of 15°, as in ChemDraw: the 30° of chains and six-rings
  /// and the 45° and 90° between them.
  static const _angleStep = math.pi / 12;
  static final _carbon = ChemicalElement.parse('C');

  Molecule get molecule => _molecule;

  /// The molecule and the texts around it.
  Document get document => _document;
  var _document = Document();

  Molecule get _molecule => _document.molecule;

  set _molecule(Molecule molecule) =>
      _document = _document.withMolecule(molecule);
  _Gesture? _gesture;
  int? _hoveredAtomId;
  int? _hoveredBondId;
  int? _hoveredTextId;
  int? _hoveredArrowId;
  int? _hoveredBracketId;
  int? _hoveredFrameId;

  /// The end of [_hoveredArrowId] under the pointer, which a drag stretches.
  ArrowEnd? _hoveredArrowEnd;

  /// The arrow whose curve a shaping handle is changing, while its popup
  /// is open: which handle, how far the press was from its centre, and the
  /// arrow as shaped so far.
  ({
    int arrowId,
    ArrowShapeHandle handle,
    Point2 grabbed,
    ArrowPath track,
    Arrow shaped,
  })?
  _shaping;

  /// Joining one more item to an arrow's end by the + beside its handle,
  /// or changing one of several it joins by that item's handle, while the
  /// arrow's popup is open: the handle, where the pointer is on the page,
  /// and the arrow as it would join once dropped there.
  ({int arrowId, ArrowJoinHandle handle, Point2 at, Arrow joined})? _joining;

  /// The atom whose charge is under the pointer.
  int? _hoveredChargeAtomId;

  /// The electron pair or radical electron under the pointer.
  ElectronMarkRef? _hoveredElectronMark;

  /// The atoms of the ring whose inside is under the pointer, away from its
  /// atoms and bonds.
  List<int>? _hoveredRing;

  /// The reaction cycle whose band, along the inside of its arrows and
  /// members, is under the pointer, away from everything drawn.
  ReactionCycle? _hoveredCycle;

  /// A change shown while it's being made, by a frame's handle or margin
  /// line, the Frame Size dialog or a round cycle's radius handle:
  /// [_document] holds what it gives so far, and the preview the drawing
  /// before, which each move changes afresh, [cancelPreview] puts back and
  /// [finishPreview] makes one undo step from.
  _Preview? _preview;

  /// Where the pointer is, for keys that place something there.
  Point2? _hoverPosition;

  /// The ring placed last, in order around it, which Delete deletes as a
  /// ring while it's still the selection.
  List<int>? _placedRing;

  /// Whether the selection is what a template just placed. Pressing on it
  /// or outside it clears it and does what it would do anyway, such as
  /// drawing on from an atom, while dragging it still moves it, so placing
  /// a ring costs no extra click before drawing on.
  bool _lightSelection = false;

  /// The ring being dragged onto the drawing, shown where it would go.
  ({RingTemplate template, Point2 pagePosition})? _ringDrag;

  /// The drawing before a custom template was dragged onto it. While it's
  /// dragged over the canvas, the template is in the drawing, selected and
  /// moved as a dragged selection, so it snaps and merges as one does.
  Document? _beforeTemplate;

  /// Whether Esc dropped the template being dragged, so it stays out until
  /// the drag ends.
  var _templateDragCancelled = false;

  /// The selected atoms. A bond counts as selected when both its atoms are.
  var _selection = <int>{};
  var _selectedTexts = <int>{};
  var _selectedArrows = <int>{};
  var _selectedFrames = <int>{};

  /// What the last arrow key nudge of the selection made, so further ones
  /// join its undo step. [unmerged] is what it made before atoms that
  /// landed on others merged with them, with the selection then, which
  /// further ones go on from, so nudging on past an atom or back again
  /// parts them. [selected] is the selection it left, as only the same
  /// one is nudged on.
  ({
    Document after,
    Document unmerged,
    Set<int> unmergedSelection,
    List<Set<int>> selected,
  })?
  _selectionStep;

  SelectionPart _hoveredSelectionPart = SelectionPart.none;

  /// Whether what's drawn or placed snaps: bonds being drawn to 15° steps
  /// and onto atoms where they end, templates and dragged selections onto
  /// atoms and bonds, and the rotation handle to steps of [turnStep].
  /// The UI turns this off while Shift is held. Changing it updates a bond
  /// being drawn and a selection being dragged at once.
  bool get snaps => _snaps;
  var _snaps = true;

  set snaps(bool snaps) {
    if (snaps == _snaps) return;
    _snaps = snaps;
    if (_gesture?.lastPosition case final position?) move(position);
  }

  /// Whether presses add to the selection instead of replacing it, as while
  /// Shift is held: a click on an atom or bond adds it, or takes it out if
  /// it's selected, and a drag from empty space adds what it encloses.
  bool extendsSelection = false;

  /// The page in view, so a dragged selection stays on it, below the menus
  /// and panels around it. Null for no limit.
  PageBox? visiblePage;

  /// How far the canvas is zoomed and where it's moved to. Undo leaves it.
  CanvasView view = const CanvasView();

  /// Measures spans for the boxes of texts, which are hit and selected
  /// anywhere inside. The UI passes the widths the screen draws with.
  SpanWidth spanWidth = estimateSpanWidth;

  /// [spanWidth] with [circledCharges] and [electronPairLines], for layouts
  /// that place items by their boxes.
  LabelMetrics get metrics => LabelMetrics(
    spanWidth,
    circledCharges: circledCharges,
    electronPairLines: electronPairLines,
  );

  /// The box around the whole drawing, labels and texts included, or null
  /// when it's empty, for showing all of it.
  PageBox? get drawingBounds => _boundsOf(_document, _allOf(_document));

  /// The part of the selection under the pointer, or being dragged, for the
  /// pointer's shape.
  SelectionPart get hoveredSelectionPart => switch (_gesture?.kind) {
    _PressKind.selection => SelectionPart.body,
    _PressKind.rotationHandle => SelectionPart.rotationHandle,
    _PressKind.item || null => _hoveredSelectionPart,
  };

  /// Whether a text, arrow, charge, electron pair, radical electron, bond or
  /// the inside of a ring is under the pointer, or being dragged, so the
  /// pointer can show that dragging moves it. Dragged bonds and rings move
  /// as the selection, which shows it there.
  bool get isOverMovable {
    final gesture = _gesture;
    if (gesture != null && gesture.isDragging) {
      return gesture.kind == _PressKind.item &&
          (gesture.textId != null ||
              gesture.chargeAtomId != null ||
              gesture.electronMark != null ||
              gesture.frameId != null ||
              (gesture.arrowId != null && gesture.arrowEnd == null));
    }
    return _hoveredTextId != null ||
        _hoveredChargeAtomId != null ||
        _hoveredElectronMark != null ||
        _hoveredBondId != null ||
        _hoveredRing != null ||
        _hoveredBracketId != null ||
        _hoveredFrameId != null ||
        (_hoveredArrowId != null && _hoveredArrowEnd == null);
  }

  /// Whether an arrow's end is under the pointer, or being dragged, so the
  /// pointer can show that dragging stretches the arrow.
  bool get isOverArrowEnd {
    final gesture = _gesture;
    if (gesture != null && gesture.current != null) {
      return gesture.kind == _PressKind.item && gesture.arrowEnd != null;
    }
    return _hoveredArrowEnd != null;
  }

  /// Earlier drawings, most recent last. Documents are immutable, so keeping
  /// them is cheap and needs no undo code for each kind of edit.
  final _undoStack = <Document>[];
  final _redoStack = <Document>[];

  /// How many steps can be undone. Older ones are dropped, so a long session
  /// doesn't keep growing in memory and in the session file.
  static const mostUndoSteps = 500;

  void _dropOldestSteps() {
    final extra = _undoStack.length - mostUndoSteps;
    if (extra <= 0) return;
    _undoStack.removeRange(0, extra);
    if (_rubbingBase case final base?) _rubbingBase = math.max(0, base - extra);
  }

  bool get canUndo => _undoStack.isNotEmpty;

  bool get canRedo => _redoStack.isNotEmpty;

  /// Also drops the bond being dragged, if any. While a template is
  /// dragged in, taking it out again is all undo and redo do, as for
  /// [deleteSelection], so it never gets into the history undropped and
  /// backing out of the drag takes no earlier change with it.
  void undo() {
    if (_beforeTemplate != null) {
      cancel();
      return;
    }
    cancelPreview();
    if (_undoStack.isEmpty) return;
    _redoStack.add(_document);
    _restore(_undoStack.removeLast());
  }

  void redo() {
    if (_beforeTemplate != null) {
      cancel();
      return;
    }
    cancelPreview();
    if (_redoStack.isEmpty) return;
    _undoStack.add(_document);
    _restore(_redoStack.removeLast());
  }

  /// Takes back the last change without offering it for redo, as if it never
  /// happened, but only if it was made to [before]. Returns whether it did.
  bool revertTo(Document before) {
    if (_undoStack.isEmpty || !identical(_undoStack.last, before)) {
      return false;
    }
    _restore(_undoStack.removeLast());
    return true;
  }

  /// Keeps the selection, so undoing a move leaves the same atoms selected
  /// where they were; atoms that undo removes drop out of it.
  void _restore(Document document) {
    _document = document;
    _setGrowing(_growing, document.molecule);
    stopRubbing();
    _gesture = null;
    _shaping = null;
    _joining = null;
    _preview = null;
    _ringDrag = null;
    _beforeTemplate = null;
    _templateDragCancelled = false;
    _clearHover();
  }

  void _clearHover() {
    _hoveredSelectionPart = SelectionPart.none;
    _hoveredAtomId = null;
    _hoveredBondId = null;
    _hoveredTextId = null;
    _hoveredArrowId = null;
    _hoveredBracketId = null;
    _hoveredFrameId = null;
    _hoveredArrowEnd = null;
    _hoveredChargeAtomId = null;
    _hoveredElectronMark = null;
    _hoveredRing = null;
    _hoveredCycle = null;
    _hoverPosition = null;
  }

  void _recordChangeFrom(Document before, {bool attaches = true}) {
    if (identical(before, _document)) return;
    if (_preview case final preview?) {
      // Another change made while a handle is dragged builds on what the
      // drag shows, so that's kept as a step of its own before it, and the
      // drag ends there.
      _preview = null;
      if (!identical(before, preview.before)) _undoStack.add(preview.before);
    }
    _settleChangeFrom(before, attaches: attaches);
    _undoStack.add(before);
    _redoStack.clear();
    _dropOldestSteps();
  }

  /// Has what belongs to what was changed since [before] follow it:
  /// captions, groups, brackets, joined arrows and the like. Without
  /// [attaches], new structures aren't written on arrows they're beside, as
  /// where a paste has chosen the arrow already.
  void _settleChangeFrom(Document before, {bool attaches = true}) {
    _molecule = withValidDelocalisation(
      withRingChargesPlaced(
        // Not with Shift held, which places things as the user says.
        snaps
            ? _withRoomForMirrors(
                before.molecule,
                _withRoomForNewBonds(before.molecule, _molecule),
              )
            : _withRoomForNewBonds(before.molecule, _molecule),
      ),
    );
    // New items, such as an atom placed with a click or a pasted
    // structure, are written on an arrow they're beside as structures
    // dropped there are, and join free arrow ends and plus sides beside
    // them as items dragged there do.
    final _Parts added = (
      atoms: {
        for (final id in _molecule.atoms.keys)
          if (!before.molecule.atoms.containsKey(id)) id,
      },
      texts: {
        for (final id in _document.texts.keys)
          if (!before.texts.containsKey(id)) id,
      },
      arrows: {
        for (final id in _document.arrows.keys)
          if (!before.arrows.containsKey(id)) id,
      },
    );
    _document = _withJoiningMoved(
      before,
      attaches
          ? _withStructuresAttached(_document, added.atoms)
          : _document,
      added,
    );
    final live = withLiveArrowParts(
      _withLiveGroups(
        withLiveJoinedArrows(
          before,
          withLiveAttachedTexts(
            before,
            withLiveBrackets(
              withPlusesCarried(
                before,
                withLiveReagents(
                  before,
                  _withArrowFollowersCarried(before, _document),
                ),
                metrics,
              ),
            ),
          ),
        ),
      ),
      metrics,
    );
    _document = laidOutAttachedTexts(live, metrics);
    _noteEdit(before.molecule, _document.molecule);
  }

  /// Whether [drawing], [warnings] and [hoveredWarnings] show the warnings
  /// about likely mistakes, such as too many bonds (`Settings.showWarnings`).
  bool showWarnings = true;

  /// Whether they show those about SMILES and molfile exports differing
  /// from the drawing too (`Settings.exportWarningsOnCanvas`), which
  /// [exportWarnings] holds either way.
  bool showExportWarnings = true;

  bool _shows(AtomWarning warning) =>
      _showsKind(warning) && !_isHeld(warning);

  bool _showsKind(AtomWarning warning) =>
      warning.aboutExports ? showExportWarnings : showWarnings;

  /// Atoms of the structure the latest edits are growing. Their unfinished
  /// warnings (`AtomWarning.unfinished`), such as a wedge at an atom with
  /// only two bonds, wait, as drawing on settles most of them, and shown at
  /// once they'd flicker with every bond and teach users to ignore the
  /// orange. They show once the drawing goes on somewhere else, with an
  /// edit that touches neither these atoms nor their neighbours, and on
  /// Esc, a pause, saving, copying and Export As ([settleWarnings]).
  var _growing = <int>{};

  /// [_growing] with its neighbours, as the branch drawn on from a centre
  /// is what tells its neighbours apart.
  var _heldAtoms = <int>{};

  bool _isHeld(AtomWarning warning) =>
      warning.unfinished && _heldAtoms.contains(warning.atomId);

  void _setGrowing(Set<int> atoms, Molecule molecule) {
    _growing = {
      for (final id in atoms)
        if (molecule.atoms.containsKey(id)) id,
    };
    _heldAtoms = {
      for (final id in _growing) ...[
        id,
        for (final bondId in molecule.bondIdsOf(id))
          molecule.bonds[bondId]!.otherAtom(id),
      ],
    };
  }

  /// Whether any warning waits for the drawing to go on.
  bool get holdsWarnings =>
      _growing.isNotEmpty &&
      _allWarningsOf(
        _document,
      ).any((warning) => _isHeld(warning) && _showsKind(warning));

  /// Shows the warnings that wait (see [_growing]).
  void settleWarnings() {
    _growing = {};
    _heldAtoms = {};
  }

  /// Notes an edit from [before] to [after] for the warnings that wait: one
  /// that touches the structure being grown, or an atom beside it, grows it
  /// on; any other, such as a new structure or a caption, starts afresh
  /// with what it touched.
  void _noteEdit(Molecule before, Molecule after) {
    final touched = {
      for (final MapEntry(key: id, value: atom) in after.atoms.entries)
        if (!_unchangedAtom(before.atoms[id], atom) ||
            !_sameBonds(before, after, id))
          id,
    };
    // Moving a charge, an electron pair or a radical dot round its atom
    // settles nothing and starts nothing: it neither hides a warning that
    // shows nor shows one that waits.
    if (touched.isEmpty &&
        after.atoms.entries.any(
          (entry) => _marksMoved(before.atoms[entry.key], entry.value),
        )) {
      return;
    }
    _setGrowing(
      touched.any(_heldAtoms.contains) ? {..._growing, ...touched} : touched,
      after,
    );
  }

  /// Whether [after] has its charge, an electron pair or a radical dot
  /// elsewhere round it than [before].
  static bool _marksMoved(Atom? before, Atom after) {
    if (before == null) return false;
    if (before.chargeAngle != after.chargeAngle) return true;
    final pairs = before.electronPairs;
    if (pairs.length == after.electronPairs.length) {
      for (final (i, pair) in pairs.indexed) {
        if (pair.angle != after.electronPairs[i].angle) return true;
      }
    }
    final dots = before.radicalAngles;
    if (dots.length != after.radicalAngles.length) return true;
    for (final (i, angle) in dots.indexed) {
      if (angle != after.radicalAngles[i]) return true;
    }
    return false;
  }

  /// Unlike [_sameAtom], this counts the position and leaves out where the
  /// charge, the electron pairs and the radical dots are round the atom
  /// ([_marksMoved]).
  static bool _unchangedAtom(Atom? before, Atom after) =>
      before != null &&
      before.element.symbol == after.element.symbol &&
      before.position.x == after.position.x &&
      before.position.y == after.position.y &&
      before.charge == after.charge &&
      before.isotope == after.isotope &&
      before.radical == after.radical &&
      before.explicitHydrogens == after.explicitHydrogens &&
      before.alias == after.alias &&
      before.electronPairs.length == after.electronPairs.length &&
      before.hydrogensFirst == after.hydrogensFirst;

  static bool _sameBonds(Molecule before, Molecule after, int atomId) {
    final bondIds = after.bondIdsOf(atomId);
    if (before.bondIdsOf(atomId).length != bondIds.length) return false;
    for (final bondId in bondIds) {
      final was = before.bonds[bondId];
      final bond = after.bonds[bondId]!;
      if (was == null ||
          was.begin != bond.begin ||
          was.end != bond.end ||
          was.order != bond.order ||
          was.stereo != bond.stereo) {
        return false;
      }
    }
    return true;
  }

  /// Which of [document]'s warnings [drawing] and [warnings] show: those
  /// [_shows], and while [document] is the drawing with a bond being
  /// dragged or a selection being moved, only the unfinished ones at atoms
  /// flagged already, so a problem the drop would cause, such as too many
  /// bonds, shows before it, but nothing flickers as the pointer moves.
  bool Function(AtomWarning) _shownIn(Document document) {
    if (identical(document.molecule, _molecule) ||
        (_gesture == null && _ringDrag == null)) {
      return _shows;
    }
    final flagged = {
      for (final warning in _warningsOf(_document))
        if (warning.unfinished) warning.atomId,
    };
    return (warning) =>
        _shows(warning) &&
        (!warning.unfinished || flagged.contains(warning.atomId));
  }

  /// Draws charges in circles, on screen and in [exportDrawing]. Circles
  /// are larger than plain signs, so changing it lays the drawing out again
  /// around them, without an undo step, as nothing was edited.
  bool get circledCharges => _circledCharges;
  bool _circledCharges = false;
  set circledCharges(bool circled) {
    if (circled == _circledCharges) return;
    _circledCharges = circled;
    _document = laidOutAttachedTexts(_document, metrics);
  }

  /// Draws electron pairs as lines rather than pairs of dots, on screen and
  /// in [exportDrawing]. Lines reach further along a label, and boxes take
  /// pairs in, so changing it lays the drawing out again, as
  /// [circledCharges] does.
  bool get electronPairLines => _electronPairLines;
  bool _electronPairLines = false;
  set electronPairLines(bool lines) {
    if (lines == _electronPairLines) return;
    _electronPairLines = lines;
    _document = laidOutAttachedTexts(_document, metrics);
  }

  /// Draws delocalised bonds' curves dashed, on screen and in
  /// [exportDrawing].
  bool dashedDelocalisation = false;

  /// The molecule as SMILES holds it, with known groups as their atoms,
  /// without the legend's fragments, and with the placeholders it defines
  /// one way filled in ([fillInDefinitions]).
  Molecule get expandedMolecule {
    final structure = fillInDefinitions(_document, spanWidth).molecule;
    return expandAbbreviations(
      structure,
      onwardOffset: onwardOffsets(structure, spanWidth),
    );
  }

  /// What exports show: the drawing without highlights or warnings.
  List<DrawOp> get exportDrawing => renderDocument(
    _document,
    circledCharges: circledCharges,
    dashedDelocalisation: dashedDelocalisation,
    electronPairLines: electronPairLines,
    widthOf: spanWidth,
  );

  /// The atom, bond, charge or electron pair under the pointer is
  /// highlighted behind everything else, and a charge or electron pair
  /// keeps its highlight while it's dragged.
  /// An atom drawn without a label shows its label instead, on the same
  /// highlight.
  List<DrawOp> get drawing => [
    // Behind everything, as selections are.
    ..._liftedOps(),
    ...highlighting(
      atomId: _hoveredAtomId,
      bondId: _hoveredBondId,
      textId: _hoveredTextId ?? _gesture?.draggedTextId,
      arrowId: _hoveredArrowId ?? _gesture?.draggedArrowId,
      bracketId: _hoveredBracketId,
      frameId: _hoveredFrameId,
      chargeAtomId: _hoveredChargeAtomId ?? _gesture?.chargeAtomId,
      electronMark: _hoveredElectronMark ?? _gesture?.electronMark,
      ring: _gesture == null && _ringDrag == null ? _hoveredRing : null,
      cycle: _gesture == null && _ringDrag == null ? _hoveredCycle : null,
    ),
  ];

  /// How a held press shows it's lifted, until it moves: a text or an
  /// arrow as if selected, a bracket highlighted with what it encloses, a
  /// frame highlighted, and empty canvas with a dot where it's held.
  Iterable<DrawOp> _liftedOps() sync* {
    final gesture = _gesture;
    if (gesture == null || !gesture.lifted || gesture.isDragging) return;
    if (gesture.bracketId case final bracketId?
        when _document.brackets.containsKey(bracketId)) {
      yield* bracketHighlight(_document, bracketId, metrics);
      yield* _bracketContent(_document, bracketId);
    } else if (gesture.frameId case final frameId?
        when _document.frames.containsKey(frameId)) {
      yield* frameHighlight(_document, frameId);
    } else if (gesture.textId case final textId?
        when _document.texts.containsKey(textId)) {
      yield SelectedTextOp(metrics.text(textId, _document.texts[textId]!));
    } else if (gesture.arrowId case final arrowId?) {
      if (_document.arrows[arrowId] case final arrow?) {
        for (final (from, to) in arrowPieces(arrow)) {
          yield SelectedBondOp(from, to, arrowBandWidth(arrow));
        }
      }
    } else if (gesture.pressesNothing) {
      yield SelectedAtomOp(AtomFrame(modelToPage(gesture.pressedAt), null));
    }
  }

  /// [drawing] with [atomId], [bondId], the charge of [chargeAtomId] or
  /// the electron pair or radical electron [electronMark] highlighted
  /// instead of what's under the pointer, such as while its popup is open,
  /// with the arrow's shaping handles for [shapesArrow].
  List<DrawOp> highlighting({
    int? atomId,
    int? bondId,
    int? textId,
    int? arrowId,
    bool shapesArrow = false,
    int? bracketId,
    int? frameId,
    int? chargeAtomId,
    ElectronMarkRef? electronMark,
    List<int>? ring,
    ReactionCycle? cycle,
    Point2? cycleHandleNear,
  }) {
    final previewLabel =
        atomId != null &&
            atomLabel(_molecule, atomId) == null &&
            !isAttachmentPoint(_molecule.atoms[atomId]!)
        ? drawnLabel(_molecule, atomId)
        : null;
    final previewHydrogens = previewLabel == null
        ? null
        : stackedHydrogens(_molecule, atomId!);
    final pending = _pendingDocument();
    // A selection being dragged, such as a fragment moved by its bond,
    // shows what it would belong to where it is dropped.
    final draggedSelection = _gesture?.isDragging ?? false
        ? _selectedParts
        : _nothing;
    final joins = (_gesture?.isDragging ?? false) || _ringDrag != null
        ? _newJoins(_document, pending)
        : _noJoins;
    final text = pending.texts[textId];
    final arrow = pending.arrows[arrowId];
    final selection = _selectionOps(pending);
    final ops = [
      // Selected items, and those a rectangle being dragged would select,
      // leave out their warnings' highlights, which would hide the
      // selection's; they come back once it's cleared, and the panel still
      // lists them.
      for (final op in _render(pending, selected: _shownSelection(pending)))
        // A charge or electron mark beside a bare atom moves out of the way
        // of its preview.
        if (op is ChargeOp && previewLabel != null && op.atomId == atomId)
          op.withLabel(previewLabel)
        else if (op is ElectronMarksOp &&
            previewLabel != null &&
            op.atomId == atomId)
          op.withLabel(previewLabel)
        else
          op,
    ];
    return [
      // Frames lie behind everything, as pages do.
      ...renderFrames(pending),
      ..._definitionLinks(
        pending,
        atomIds: {?atomId, ...draggedSelection.atoms},
        textIds: {?textId, ...draggedSelection.texts},
      ),
      ..._attachmentLinks(
        pending,
        {?textId, ...draggedSelection.texts, ...joins.pluses},
        highlighted: {?atomId, ...draggedSelection.atoms},
        alsoOf: {
          ?chargeAtomId,
          ?electronMark?.atomId,
          ...?ring,
          if (_molecule.bonds[bondId] case final bond?) ...[
            bond.begin,
            bond.end,
          ],
        },
        highlightedArrows: {
          ?arrowId,
          ...draggedSelection.arrows,
          ...joins.arrows,
          ...?cycle?.arrows,
        },
      ),
      if (cycle != null)
        for (final id in cycle.arrows)
          if (id != arrowId)
            if (pending.arrows[id] case final cycleArrow?)
              ...arrowHighlight(cycleArrow),
      ..._joinOps(pending, (
        arrows: joins.arrows.difference({?arrowId, ...draggedSelection.arrows}),
        pluses: joins.pluses.difference({?textId, ...draggedSelection.texts}),
      )),
      ...selection.where((op) => op is! RotationHandleOp),
      if (ring != null && isRing(_molecule, ring))
        ringHighlight(_molecule, ring),
      if (atomId != null && previewLabel == null)
        atomHighlight(_molecule, atomId),
      if (bondId != null) bondHighlight(_molecule, bondId, widthOf: spanWidth),
      if (text != null) TextHighlightOp(metrics.text(textId, text)),
      if (arrow != null) ...[
        ...arrowHighlight(arrow),
        ..._partHighlights(pending.molecule, arrow, ops),
      ],
      if (bracketId != null && pending.brackets.containsKey(bracketId)) ...[
        ...bracketHighlight(pending, bracketId, metrics),
        ..._bracketContent(pending, bracketId),
      ],
      if (frameId != null && pending.frames.containsKey(frameId))
        ...frameHighlight(pending, frameId),
      for (final op in ops)
        if (op is ChargeOp && op.atomId == chargeAtomId) ChargeHighlightOp(op),
      if (electronMark != null)
        for (final op in ops)
          if (op is ElectronMarksOp &&
              op.atomId == electronMark.atomId &&
              electronMark.index < op.marks.length)
            ElectronMarkHighlightOp(op, electronMark.index),
      ...ops,
      if (previewLabel != null)
        HoverLabelOp(previewLabel, hydrogens: previewHydrogens),
      if (arrow != null) ...[
        for (final (_, point) in _arrowEnds(arrow)) ArrowHandleOp(point),
        if (shapesArrow) ...[
          for (final (:handle, :from, :centre) in _shapeHandles(arrow))
            switch (handle.part) {
              ArrowShapePart.point => ArrowPointHandleOp(centre),
              ArrowShapePart.junction => ArrowJunctionHandleOp(centre),
              _ => ArrowShapeHandleOp(from!, centre),
            },
          for (final (:handle, :centre) in _joinHandles(pending, arrow))
            handle.member == null
                ? ArrowJoinHandleOp(centre)
                : ArrowMemberHandleOp(centre),
          if (_joining case final joining? when joining.arrowId == arrowId)
            ArrowShapeHandleOp(
              modelToPage(joining.handle.head ? arrow.head : arrow.tail),
              joining.at,
            ),
        ],
      ],
      if (cycle != null && cycleHandleNear != null)
        if (cycleRadiusHandle(cycle, near: cycleHandleNear) case final handle?)
          ArrowHandleOp(handle),
      if (pending.frames[frameId] case final frame?)
        for (final handle in FrameHandle.values)
          FrameHandleOp(handle.on(framePageBox(frame))),
      if (_preview case _FrameResize(:final frameId, :final handle)
          when pending.frames.containsKey(frameId))
        ...resizeReadouts(pending.frames[frameId]!, handle),
      if (_preview case _MarginDrag(:final frameId, :final side)
          when pending.frames.containsKey(frameId))
        marginReadoutOp(pending.frames[frameId]!, side),
      // On top of everything, as a press on it turns the selection whatever
      // lies underneath.
      ...selection.whereType<RotationHandleOp>(),
    ];
  }

  /// [document] as drawn. The last one is kept and given again, the same
  /// list, while nothing it's drawn from changes, as when the pointer only
  /// moves over the drawing, so nothing is drawn afresh then.
  List<DrawOp> _render(
    Document document, {
    int? editedAtomId,
    int? editedTextId,
    _Parts? selected,
  }) {
    final quietAtoms = selected?.atoms ?? const <int>{};
    final quietTexts = selected?.texts ?? const <int>{};
    final from = [
      document,
      _document,
      _gesture != null,
      _ringDrag != null,
      editedAtomId,
      editedTextId,
      showWarnings,
      showExportWarnings,
      _heldAtoms,
      circledCharges,
      dashedDelocalisation,
      electronPairLines,
      spanWidth,
      bondEndLabels,
      groupsVersion,
    ];
    bool sameIds(Set<int> a, Set<int> b) =>
        a.length == b.length && a.containsAll(b);
    if (_rendered case final kept?
        when _sameInputs(kept.from, from) &&
            sameIds(kept.quietAtoms, quietAtoms) &&
            sameIds(kept.quietTexts, quietTexts)) {
      return kept.ops;
    }
    final ops = List<DrawOp>.unmodifiable(
      renderDocument(
        document,
        editedAtomId: editedAtomId,
        editedTextId: editedTextId,
        quietAtomIds: quietAtoms,
        quietTextIds: quietTexts,
        showsWarning: _shownIn(document),
        circledCharges: circledCharges,
        dashedDelocalisation: dashedDelocalisation,
        electronPairLines: electronPairLines,
        widthOf: spanWidth,
      ),
    );
    _rendered = (
      from: from,
      quietAtoms: {...quietAtoms},
      quietTexts: {...quietTexts},
      ops: ops,
    );
    return ops;
  }

  ({
    List<Object?> from,
    Set<int> quietAtoms,
    Set<int> quietTexts,
    List<DrawOp> ops,
  })?
  _rendered;

  /// [drawing] while [atomId]'s label is typed in the field of its popup,
  /// with [text] typed so far. It's drawn exactly like hovering over the
  /// atom, with the label applying the text would give, so the field can
  /// show the text as typed. [after] is the label shown for what was typed
  /// before, which free text carries on from (see [labelWhileTyping]).
  List<DrawOp> editingLabelOf(int atomId, String text, {TypedLabel? after}) {
    final (:label, :molecule) = _typedLabel(atomId, text, after);
    final shown = label.spans.isEmpty
        ? LabelOp(label.anchor, [LabelSpan(labelLead(atomId))])
        : label;
    final drawnBefore = atomLabel(_molecule, atomId) != null;
    final typed = label.spans.isNotEmpty;
    final charge = chargeOf(
      molecule ?? _molecule,
      atomId,
      shown,
      circled: circledCharges,
      electronPairLines: electronPairLines,
    );
    final marks = electronMarksOf(
      molecule ?? _molecule,
      atomId,
      shown,
      charge: charge,
      lines: electronPairLines,
    );
    return [
      ...renderFrames(_document),
      ..._definitionLinks(_document, atomIds: {atomId}),
      if (drawnBefore || !typed)
        AtomHighlightOp(AtomFrame(pagePositionOf(atomId), shown)),
      ..._render(_pendingDocument(), editedAtomId: atomId),
      if (typed) drawnBefore ? label : HoverLabelOp(label),
      ?charge,
      ?marks,
    ];
  }

  /// The label [atomId] would get if [text] were applied, laid out as it
  /// would be drawn; no spans for empty text. Applies it to the current
  /// molecule and puts that back, so the preview can't differ from Enter.
  ///
  /// Except for where free text stands while it's typed. Text on the way
  /// to a label ChemKova reads is free text at most keys, as L_nPd^{(0 is
  /// before its brace closes, and placing it by free text's rules made
  /// the label jump away and back. So free text keeps the letter that was
  /// on the atom in the label shown for the text before it, [after], where
  /// it stood, and the label moves only once it reads as something.
  /// Applying it places it by its own rules.
  LabelOp labelWhileTyping(int atomId, String text, {TypedLabel? after}) =>
      _typedLabel(atomId, text, after).label;

  /// [labelWhileTyping], with the molecule the text would give, or null for
  /// empty text.
  ({LabelOp label, Molecule? molecule}) _typedLabel(
    int atomId,
    String text, [
    TypedLabel? after,
  ]) {
    final saved = _document;
    try {
      if (!_applyLabel(atomId, text)) {
        return (
          label: LabelOp(pagePositionOf(atomId), const []),
          molecule: null,
        );
      }
      final label = fullLabel(_molecule, atomId);
      return (
        label: after == null || !_isFreeText(_molecule, atomId)
            ? label
            : _carryingOn(label, text, after),
        molecule: _molecule,
      );
    } finally {
      _document = saved;
    }
  }

  /// Whether [atomId]'s label is text ChemKova doesn't read: no element,
  /// group or placeholder it knows.
  static bool _isFreeText(Molecule molecule, int atomId) {
    final atom = molecule.atoms[atomId]!;
    final alias = atom.alias;
    if (alias == null || isAttachmentPoint(atom)) return false;
    final placeholder = findPlaceholders(alias)?.placeholder;
    if (placeholder != null) return placeholder.kind == PlaceholderKind.unknown;
    return findAbbreviation(
          alias,
          charge: atom.charge,
          bonds: molecule.bondIdsOf(atomId).length,
        ) ==
        null;
  }

  /// [label], free text typed as [text], with the letter that was on the
  /// atom in [after]'s label where it stood there, if it still has that
  /// letter.
  LabelOp _carryingOn(LabelOp label, String text, TypedLabel after) {
    if (after.text == text) return after.label;
    if (label.spans.isEmpty || after.label.spans.isEmpty) return label;
    final onAtom = after.label.lead.text[0];
    final at = label.spans.indexWhere((span) => span.text.contains(onAtom));
    if (at < 0) return label;
    double leftOf(LabelOp label, int index) {
      final span = label.spans[index];
      final before = span.withText(
        span.text.substring(0, span.text.indexOf(onAtom)),
      );
      final lefts = spanLefts(label, [
        for (final span in label.spans) spanWidth(span),
      ], widthOf: spanWidth);
      return lefts[index] + (before.text.isEmpty ? 0 : spanWidth(before));
    }

    final stood = leftOf(after.label, after.label.leadIndex);
    return LabelOp(
      Point2(label.anchor.x + stood - leftOf(label, at), label.anchor.y),
      label.spans,
      leadIndex: label.leadIndex,
      centred: label.centred,
      letterOnAtom: label.letterOnAtom,
    );
  }

  /// [drawing] while a text is typed in a field on top, with [runs] typed so
  /// far, centred on [anchor] on the page, in place of text [textId] if
  /// it's in the drawing already. It's drawn on the hover highlight, so it's
  /// clear where the text goes even before anything is typed; the field
  /// shows only its caret and selection.
  /// With [moves], text [textId] was dragged to [anchor] while it was
  /// typed, and shows what it would attach to there, as a new text does.
  List<DrawOp> editingTextOf(
    int? textId,
    Point2 anchor,
    List<TextRun> runs, {
    bool moves = false,
  }) {
    final existing = _document.texts[textId];
    final typed =
        existing?.withRuns(runs).movedTo(pageToModel(anchor)) ??
        TextItem(runs, position: pageToModel(anchor));
    final preview = renderText(
      textId,
      typed,
      circledCharges: circledCharges,
    );
    var (withTyped, typedId) = existing != null
        ? (_document.replaceText(textId!, typed), textId)
        : _document.addText(typed);
    if (existing == null || (moves && _isMovedFrom(existing, anchor))) {
      withTyped = _withJoiningMoved(
        _document,
        withTextsAttachedWhereDropped(
          withTyped,
          [typedId],
          metrics,
          attaches: snaps,
        ),
        (atoms: const {}, texts: {typedId}, arrows: const {}),
      );
    }
    final joins = _newJoins(_document, withTyped);
    return [
      ...renderFrames(_document),
      ..._definitionLinks(withTyped, textIds: {typedId}),
      ..._attachmentLinks(
        withTyped,
        {typedId, ...joins.pluses},
        highlightedArrows: joins.arrows,
      ),
      ..._joinOps(withTyped, joins),
      TextHighlightOp(preview),
      ..._render(_document, editedTextId: textId),
      preview,
    ];
  }

  /// Highlights showing what belongs together when one of them is
  /// highlighted itself, hovered, dragged, alone or in a selection, or
  /// edited: a definition's text,
  /// its fragments' attachment points and the placeholders it defines. So
  /// it's clear a typed "R¹ = …" was read as a definition, and which
  /// fragment it takes, also while its text is moved towards one. A
  /// placeholder links to all its definitions, an attachment point only to
  /// its own fragment's and its definition. Other atoms and bonds of a
  /// fragment link to nothing, as they're part of the structure drawn.
  List<DrawOp> _definitionLinks(
    Document document, {
    Set<int> atomIds = const {},
    Set<int> textIds = const {},
  }) {
    final molecule = document.molecule;
    final atoms = {
      for (final id in atomIds)
        if (molecule.atoms[id] case final atom?
            when isAttachmentPoint(atom) || placeholderOf(atom) != null)
          id: atom,
    };
    if (textIds.isEmpty && atoms.isEmpty) return const [];
    final legend = readLegend(document, spanWidth);
    if (legend.definitions.isEmpty) return const [];
    final inFragments = legend.fragmentAtomIds;
    final linked = <Definition>{};
    final points = <int>{};
    for (final definition in legend.definitions) {
      if (textIds.contains(definition.textId)) {
        linked.add(definition);
        points.addAll(_pointsOf([definition]));
      }
    }
    for (final MapEntry(key: id, value: atom) in atoms.entries) {
      if (isAttachmentPoint(atom)) {
        final holder = legend.definitionHolding(id);
        if (holder == null) continue;
        linked.add(holder);
        for (final option in holder.options) {
          if (option is FragmentOption && option.atomIds.contains(id)) {
            points.addAll(option.attachmentPoints);
          }
        }
      } else if (!inFragments.contains(id)) {
        final definitions = legend.definitionsOf(placeholderOf(atom)!.label);
        linked.addAll(definitions);
        points.addAll(_pointsOf(definitions));
      }
    }
    final labels = {for (final definition in linked) ...definition.labels};
    return [
      for (final definition in linked)
        if (!textIds.contains(definition.textId))
          TextHighlightOp(
            metrics.text(
              definition.textId,
              document.texts[definition.textId]!,
            ),
          ),
      for (final point in points)
        if (!atomIds.contains(point)) atomHighlight(molecule, point),
      for (final MapEntry(key: id, value: other) in molecule.atoms.entries)
        if (!atomIds.contains(id) &&
            !inFragments.contains(id) &&
            labels.contains(placeholderOf(other)?.label))
          atomHighlight(molecule, id),
    ];
  }

  static const _Joins _noJoins = (arrows: {}, pluses: {});

  /// [to], a change of [from], with the texts and reagents on each arrow it
  /// moved carried along, so they keep their side of it.
  Document _withArrowFollowersCarried(Document from, Document to) =>
      withReagentsCarried(from, withArrowTextsCarried(from, to), metrics);

  /// [document] with the structures among [atoms] moved whole written on
  /// the arrow they're beside, or on none, as texts dropped there are,
  /// unless snapping is off. The legend's fragments are written on none.
  Document _withStructuresAttached(Document document, Set<int> atoms) {
    if (atoms.isEmpty || document.arrows.isEmpty) return document;
    return withStructuresAttachedWhereDropped(
      document,
      atoms,
      metrics,
      attaches: snaps,
      excluded: readLegend(document, spanWidth).fragmentAtomIds,
    );
  }

  /// The arrows and reaction pluses, or reagents' signs, that join an item
  /// in [after] that they didn't in [before], such as a free end a dragged
  /// structure comes up to, so what joins can be seen before it's dropped.
  static _Joins _newJoins(Document before, Document after) {
    bool gains(List<ItemRef?> now, List<ItemRef?> was) =>
        now.any((ref) => ref != null && !was.contains(ref));
    return (
      arrows: {
        for (final MapEntry(key: id, value: arrow) in after.arrows.entries)
          if (gains(arrowItems(arrow), switch (before.arrows[id]) {
            final was? => arrowItems(was),
            null => const [],
          }))
            id,
      },
      pluses: {
        for (final MapEntry(key: id, value: text) in after.texts.entries)
          if (isSignText(text) &&
              gains(
                [text.plusAfter, text.plusBefore],
                [before.texts[id]?.plusAfter, before.texts[id]?.plusBefore],
              ))
            id,
      },
    );
  }

  /// Highlights on the arrows and pluses of [joins] themselves, in
  /// [document].
  List<DrawOp> _joinOps(Document document, _Joins joins) => [
    for (final id in joins.arrows)
      if (document.arrows[id] case final arrow?) ...arrowHighlight(arrow),
    for (final id in joins.pluses)
      if (document.texts[id] case final text?)
        TextHighlightOp(metrics.text(id, text)),
  ];

  /// Highlights showing what the texts [textIds] belong to, as
  /// [_definitionLinks] does for definitions: a caption's structure and,
  /// once it's linked by hand, the line it keeps to ([_levelCaptions]), the
  /// arrow a text
  /// is on or the text a number is the number of, the
  /// reagent a sign stands before, and the structures and texts the
  /// arrows [highlightedArrows] join, and the arrow a structure among the
  /// atoms [highlighted] is written on, leaving out those atoms and arrows
  /// [highlightedArrows] themselves. The atoms [alsoOf] are those of other
  /// highlighted parts, such as a bond's, whose structure shows its arrow
  /// too.
  List<DrawOp> _attachmentLinks(
    Document document,
    Set<int> textIds, {
    Set<int> highlighted = const {},
    Set<int> alsoOf = const {},
    Set<int> highlightedArrows = const {},
  }) {
    final molecule = document.molecule;
    final atoms = {
      ..._wholeStructures(molecule, [
        for (final id in textIds) ...[
          ?document.texts[id]?.captionOf,
          ?document.texts[id]?.coefficientOf?.atomId,
        ],
      ]),
      // Items, with the structures an electron-pushing arrow ties to them.
      for (final id in [
        for (final id in textIds) ...[
          ?document.texts[id]?.plusAfter?.atomId,
          ?document.texts[id]?.plusBefore?.atomId,
        ],
        for (final id in highlightedArrows)
          if (document.arrows[id] case final arrow?)
            for (final ref in arrowItems(arrow)) ?ref.atomId,
      ])
        if (molecule.atoms.containsKey(id)) ...structureOf(molecule, id),
    };
    return [
      for (final id in textIds)
        if (document.texts[id]?.numberOf case final namedId?
            when !textIds.contains(namedId))
          if (document.texts[namedId] case final named?)
            TextHighlightOp(metrics.text(namedId, named)),
      for (final neighbour in {
        for (final id in textIds) ...[
          ?document.texts[id]?.plusAfter?.textId,
          ?document.texts[id]?.plusBefore?.textId,
          ?document.texts[id]?.coefficientOf?.textId,
        ],
        for (final id in highlightedArrows)
          if (document.arrows[id] case final arrow?)
            for (final ref in arrowItems(arrow)) ?ref.textId,
      })
        if (!textIds.contains(neighbour))
          if (document.texts[neighbour] case final named?)
            TextHighlightOp(metrics.text(neighbour, named)),
      for (final level in _levelCaptions(document, textIds))
        TextHighlightOp(metrics.text(level, document.texts[level]!)),
      for (final id in textIds)
        if (document.texts[id]?.onArrow case final arrowId?
            when !highlightedArrows.contains(arrowId))
          if (document.arrows[arrowId] case final arrow?)
            ...arrowHighlight(arrow),
      for (final MapEntry(key: arrowId, value: arrow)
          in document.arrows.entries)
        if (!highlightedArrows.contains(arrowId) &&
            arrow.reagents.any(
              (id) =>
                  molecule.atoms.containsKey(id) &&
                  _structureOf(
                    molecule,
                    id,
                  ).any((atom) => highlighted.contains(atom) || alsoOf.contains(atom)),
            ))
          ...arrowHighlight(arrow),
      for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
        if (atoms.contains(bond.begin) &&
            !(highlighted.contains(bond.begin) &&
                highlighted.contains(bond.end)))
          bondHighlight(molecule, id, widthOf: spanWidth),
      for (final id in atoms)
        if (!highlighted.contains(id)) atomHighlight(molecule, id),
    ];
  }

  /// For each caption among [textIds] linked by hand ([TextItem.levelWith]),
  /// either way round, every caption on its line in [document], so it's
  /// clear which line it keeps to, leaving out [textIds]. The layout keeps
  /// only links that hold, so linked captions stand on one line.
  static Set<int> _levelCaptions(Document document, Set<int> textIds) {
    final linked = {
      for (final text in document.texts.values)
        if (text.captionOf != null) ...[?text.levelWith],
      for (final MapEntry(key: id, value: text) in document.texts.entries)
        if (text.captionOf != null && text.levelWith != null) id,
    };
    return {
      for (final id in textIds)
        if (linked.contains(id))
          if (document.texts[id] case final text? when text.captionOf != null)
            for (final MapEntry(key: otherId, value: other)
                in document.texts.entries)
              if (other.captionOf != null &&
                  (other.position.y - text.position.y).abs() < 1e-9)
                otherId,
    }.difference(textIds);
  }

  /// Highlights on what bracket [bracketId] encloses whenever it's
  /// highlighted itself, hovered or with its popup open, as for
  /// definitions, so it's clear what it belongs to and what its popup acts
  /// on.
  List<DrawOp> _bracketContent(Document document, int bracketId) {
    final items = bracketItems(document, bracketId);
    final molecule = document.molecule;
    return [
      for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
        if (items.atoms.contains(bond.begin) && items.atoms.contains(bond.end))
          bondHighlight(molecule, id, widthOf: spanWidth),
      for (final id in items.atoms) atomHighlight(molecule, id),
      for (final id in items.texts)
        TextHighlightOp(metrics.text(id, document.texts[id]!)),
      for (final id in items.arrows)
        if (document.arrows[id] case final arrow?) ...arrowHighlight(arrow),
    ];
  }

  static List<int> _pointsOf(Iterable<Definition> definitions) => [
    for (final definition in definitions)
      for (final option in definition.options)
        if (option is FragmentOption) ...option.attachmentPoints,
  ];

  /// Where text [textId] is centred on the page, as [editingTextOf] takes it.
  Point2 pageAnchorOf(int textId) =>
      modelToPage(_document.texts[textId]!.position);

  /// Applies a typed text in one undo step: changes text [textId] to [runs],
  /// or, for a null [textId] or one that's gone, adds a text centred on
  /// [anchor] on the page, which attaches where it is and joins a free end
  /// of an arrow or free side of a plus it's beside, as a dropped text
  /// does. Text without letters leaves the text as it was, as an emptied
  /// label leaves its atom, or adds nothing. A free text typed as nothing
  /// but an arrow, such as -> or <=>, becomes that arrow ([typedArrow]),
  /// placed as from the popup of empty canvas, as a lone + is a reaction
  /// plus. [typed] is what was typed for [runs], kept with the text to
  /// type on from. With [moves], an existing text was dragged to [anchor]
  /// while it was typed, and goes there as a dropped text would; otherwise
  /// it keeps its place. Returns the text's id, or null when there's none.
  int? setText(
    int? textId,
    Point2 anchor,
    List<TextRun> runs, {
    List<TextRun>? typed,
    bool moves = false,
  }) {
    final before = _document;
    final existing = _document.texts[textId];
    if (isBlankText(runs)) {
      if (existing == null) return null;
      runs = existing.runs;
      typed = existing.typed;
    }
    if (typedArrow(runs) case final typed?
        when existing == null || canJoin(textId!, existing)) {
      _dropLightSelection();
      clearSelection();
      final at = existing == null ? anchor : modelToPage(existing.position);
      if (existing != null) _document = _document.removeText(textId!);
      final id = _placeArrow(typed.kind, at, back: typed.back);
      _clearHoverIds();
      _recordChangeFrom(before);
      _selectPlaced((atoms: const {}, texts: const {}, arrows: {id}));
      return null;
    }
    if (existing == null) {
      final (added, id) = _document.addText(
        TextItem(runs, position: pageToModel(anchor), typed: typed),
      );
      final document = snaps ? _withTypedTextSnapped(added, id) : added;
      _document = _withJoiningMoved(
        before,
        withTextsAttachedWhereDropped(
          document,
          [id],
          metrics,
          attaches: snaps,
        ),
        (atoms: const {}, texts: {id}, arrows: const {}),
      );
      _recordChangeFrom(before);
      return id;
    }
    final retyped = !sameRuns(existing.runs, runs);
    if (moves && _isMovedFrom(existing, anchor)) {
      // Dragged while its popup was open, it's placed as a dropped text is.
      final moved = _document.replaceText(
        textId!,
        existing
            .withRuns(
              runs,
              showsFormula: retyped ? false : null,
              typed: typed ?? existing.typed,
            )
            .movedTo(pageToModel(anchor)),
      );
      final document = snaps ? _withTypedTextSnapped(moved, textId) : moved;
      _document = _withJoiningMoved(
        before,
        withTextsAttachedWhereDropped(
          document,
          [textId],
          metrics,
          attaches: snaps,
        ),
        (atoms: const {}, texts: {textId}, arrows: const {}),
      );
      _recordChangeFrom(before);
      return textId;
    }
    final typedBefore = existing.typed;
    final sameTyped = typed == null || typedBefore == null
        ? typed == typedBefore
        : sameRuns(typedBefore, typed);
    if (retyped || !sameTyped) {
      // A formula retyped is the user's text from then on, so it isn't
      // worked out again over it.
      _document = _document.replaceText(
        textId!,
        existing.withRuns(
          runs,
          showsFormula: retyped ? false : null,
          typed: typed,
        ),
      );
      _recordChangeFrom(before);
    }
    return textId;
  }

  /// Whether [anchor], where a text's popup has it, is away from where
  /// [text] is, as after dragging it while the popup was open.
  bool _isMovedFrom(TextItem text, Point2 anchor) {
    final at = modelToPage(text.position);
    return (at.x - anchor.x).abs() > 1e-6 || (at.y - anchor.y).abs() > 1e-6;
  }

  /// [document] with text [id], just typed, snapped as a text dragged
  /// there would be onto the line of an arrow's free end or a plus's free
  /// side it's typed beside, at the reaction's gap. Only once it's typed,
  /// as its width, and so its gap, changes while it is. A coefficient
  /// typed before a structure stands before it instead.
  Document _withTypedTextSnapped(Document document, int id) {
    final fragments = readLegend(document, spanWidth).fragmentAtomIds;
    if (isCoefficientText(document.texts[id]!) &&
        coefficientTarget(document, id, fragments, metrics) != null) {
      return document;
    }
    Point2 placed(Point2 point) => point;
    final shift = combinedSnap([
      ...freeArrowEndShift(
        document,
        placed,
        const {},
        {id},
        snapDistance,
        metrics,
        excluded: fragments,
      ),
      ...freePlusSideShift(
        document,
        placed,
        const {},
        {id},
        snapDistance,
        metrics,
        skippedAtoms: fragments,
      ),
    ], snapDistance);
    if (shift == null) return document;
    final text = document.texts[id]!;
    return document.replaceText(id, text.movedTo(text.position + shift));
  }

  /// Whether text [textId] is a formula caption, worked out from its
  /// structure rather than typed.
  bool showsFormula(int textId) =>
      _document.texts[textId]?.showsFormula ?? false;

  /// Whether text [textId] is a reaction plus or minus, as in A + B → C
  /// or − H₂O on an arrow, which has a popup of its own rather than the
  /// text field.
  bool isSign(int textId) {
    final text = _document.texts[textId];
    return text != null && isSignText(text) && text.onBracket == null;
  }

  /// Places a reaction plus centred on [pagePosition], lined up with what's
  /// beside it unless Shift is held, in one undo step.
  void placePlus(Point2 pagePosition) => _placeSign(pagePosition, plusRuns);

  /// Places a reaction minus centred on [pagePosition], the sign of a
  /// reagent on an arrow it's dropped before unless Shift is held, in one
  /// undo step.
  void placeMinus(Point2 pagePosition) => _placeSign(pagePosition, minusRuns);

  void _placeSign(Point2 pagePosition, List<TextRun> runs) {
    _dropLightSelection();
    clearSelection();
    setText(null, pagePosition, runs);
  }

  /// For +: places a reaction plus at the pointer when it's over empty
  /// canvas. Returns whether it did.
  bool placePlusAtPointer() => _placeAtPointer(placePlus);

  /// For −: places a reaction minus at the pointer when it's over empty
  /// canvas. Returns whether it did.
  bool placeMinusAtPointer() => _placeAtPointer(placeMinus);

  /// Places a reaction arrow at the pointer, as the popup of empty canvas
  /// does, for the A key, or one leaving a reaction plus under it
  /// ([addArrowFromPlus]). Returns whether there was empty canvas or a plus
  /// under it.
  bool placeArrowAtPointer() {
    if (_hoveredTextId case final textId? when _gesture == null) {
      return addArrowFromPlus(textId) != null;
    }
    return _placeAtPointer((at) {
      if (_movePlacedArrowTo(at)) return;
      final before = _document;
      final id = addArrow(ArrowKind.reaction, at: at);
      final arrow = _document.arrows[id];
      // One joining nothing is at the pointer already.
      if (!identical(before, _document) &&
          arrow != null &&
          (arrow.fromItems.isNotEmpty || arrow.toItems.isNotEmpty)) {
        _placedArrow = (arrowId: id, at: at, after: _document);
      }
    });
  }

  /// The reaction arrow A placed last and where the pointer was, for a
  /// second A in the same place to move it there ([_movePlacedArrowTo])
  /// while the drawing is still the one it was added to, [after], as for
  /// [_openArrow].
  ({int arrowId, Point2 at, Document after})? _placedArrow;

  /// How far the pointer may have moved since A for A again to count as
  /// pressed in the same place, so a nudge of the mouse doesn't matter.
  static const _samePlace = 4.0;

  /// Moves the arrow A just placed to [at], the pointer, when that's where
  /// it was then: over empty canvas still, as the arrow was joined and
  /// lined up elsewhere, so A again says it's wanted here instead. It keeps
  /// its direction and joins nothing, in an undo step of its own. Returns
  /// whether A was such a second press.
  bool _movePlacedArrowTo(Point2 at) {
    final placed = _placedArrow;
    if (placed == null ||
        !identical(placed.after, _document) ||
        placed.at.distanceTo(at) > _samePlace) {
      return false;
    }
    final arrow = _document.arrows[placed.arrowId];
    if (arrow == null) return false;
    final moved = _unjoinedArrow(
      _document.removeArrow(placed.arrowId),
      arrow.kind,
      at,
      _directionOf(arrow),
    );
    // Already as near as the page in view lets it be.
    if (_liesOn(moved, arrow)) return true;
    final before = _document;
    _dropLightSelection();
    clearSelection();
    _document = _document.replaceArrow(placed.arrowId, moved);
    _clearHoverIds();
    _recordChangeFrom(before);
    return true;
  }

  /// A new arrow of [kind] along [direction], centred on [at] and joining
  /// nothing, slid along its line where it would otherwise run over the end
  /// of an arrow in [document] that [at] lies beyond. Beside an arrow it
  /// stays at [at], parallel to it.
  Arrow _unjoinedArrow(
    Document document,
    ArrowKind kind,
    Point2 at,
    Point2 direction,
  ) {
    const half = ArrowLayout.defaultLength / 2;
    var slid = 0.0;
    // Sliding clear of one arrow can run over the next, so each gets a turn.
    for (var i = 0; i < document.arrows.length; i++) {
      final from = slid;
      for (final other in document.arrows.values) {
        final tail = modelToPage(other.tail) - at;
        final head = modelToPage(other.head) - at;
        final room = arrowHalfWidth(kind) + arrowHalfWidth(other.kind);
        final beside = direction.perpendicular;
        if (tail.dot(beside).abs() > room || head.dot(beside).abs() > room) {
          continue;
        }
        final first = math.min(tail.dot(direction), head.dot(direction));
        final last = math.max(tail.dot(direction), head.dot(direction));
        const clear = half + JoinedArrowLayout.gap;
        if (slid - clear >= last || slid + clear <= first) continue;
        if (last < 0 && slid >= 0) slid = last + clear;
        if (first > 0 && slid <= 0) slid = first - clear;
      }
      if (slid == from) break;
    }
    return _newArrow(kind, at + direction * slid, direction);
  }

  /// The way from [arrow]'s tail to its head on the page.
  Point2 _directionOf(Arrow arrow) {
    final along = modelToPage(arrow.head) - modelToPage(arrow.tail);
    return along.length > 1e-9 ? along.unit : const Point2(1, 0);
  }

  /// Adds a reaction arrow leaving reaction plus [plusId], as from the +
  /// between two starting materials that react together, joined to it at
  /// its tail: square to the line between what the plus joins, pointing
  /// down, or right when they stand above each other, and straight down
  /// from a plus beside one item or none. Its head is free to be dragged
  /// where it goes, or joins what's below. Returns its id, or null when
  /// [plusId] isn't a reaction plus. Where it would lie on an arrow already
  /// there, nothing is added, and that arrow's id is returned
  /// ([_recordUnlessOnArrow]).
  int? addArrowFromPlus(int plusId) {
    final text = _document.texts[plusId];
    if (text == null ||
        !isReactionPlus(text) ||
        isReagentSign(_document, text)) {
      return null;
    }
    final plus = ItemRef.text(plusId);
    final middle = joinedItem(_document, plus, metrics)!.middle;
    var out = const Point2(0, 1);
    final first = joinedItem(_document, text.plusAfter, metrics);
    final second = joinedItem(_document, text.plusBefore, metrics);
    if (first != null && second != null) {
      final row = second.middle - first.middle;
      if (row.length > 1e-9) {
        out = row.unit.perpendicular;
        if (out.y < -1e-9 || (out.y.abs() <= 1e-9 && out.x < 0)) {
          out = out * -1;
        }
      }
    }
    _dropLightSelection();
    clearSelection();
    final before = _document;
    final at =
        middle +
        out * (ArrowLayout.defaultLength / 2 + JoinedArrowLayout.gap);
    final arrow = _newArrow(ArrowKind.reaction, at, out).joining(plus, null);
    final (document, id) = _document.addArrow(arrow);
    _document = document;
    _clearHoverIds();
    return _recordUnlessOnArrow(before, id) ?? id;
  }

  /// Records arrow [id], added since [before], as [_recordChangeFrom] does,
  /// unless once laid out it lies on an arrow already there, both ends
  /// within [_sameArrowEnds] of that one's, either way round, as A pressed
  /// again near where it placed one finds the same place for it: then the
  /// drawing is [before] again, with no step to undo, as a second arrow
  /// hidden under the first could only be found by moving one of them.
  /// Returns the id of the arrow it would lie on, or null once recorded.
  int? _recordUnlessOnArrow(Document before, int id) {
    if (_preview == null) {
      final added = _document;
      _settleChangeFrom(before);
      final settled = _document;
      _document = added;
      if (settled.arrows[id] case final arrow?) {
        for (final MapEntry(key: other, value: there)
            in settled.arrows.entries) {
          if (other != id && _liesOn(arrow, there)) {
            _document = before;
            return other;
          }
        }
      }
    }
    _recordChangeFrom(before);
    return null;
  }

  /// Whether [a] and [b] have their ends in the same places, either way
  /// round.
  bool _liesOn(Arrow a, Arrow b) {
    final (tail, head) = (modelToPage(a.tail), modelToPage(a.head));
    final (t, h) = (modelToPage(b.tail), modelToPage(b.head));
    bool near(Point2 a, Point2 b) => a.distanceTo(b) <= _sameArrowEnds;
    return (near(tail, t) && near(head, h)) || (near(tail, h) && near(head, t));
  }

  /// How near each other two arrows' ends are for one to lie on the other.
  static const _sameArrowEnds = 0.5;

  /// For A over a bond, electron pair, radical electron or charge: adds a
  /// mechanism arrow anchored there ([mechanismArrowFrom]), its head free
  /// to be dragged where the electrons go, in one undo step. Returns
  /// whether the pointer was over one.
  bool addMechanismArrowAtPointer() {
    if (_gesture != null) return false;
    final part = _hoveredPart;
    return part != null && addMechanismArrowFrom(part);
  }

  /// The part under the pointer an arrow's end anchors to, as the hover
  /// shows it: an electron pair or radical electron, a charge, an atom or a
  /// bond, in that order, so a bare atom wins over the bonds meeting at it.
  ArrowPart? get _hoveredPart {
    if (_hoveredElectronMark case (:final atomId, :final index)) {
      return ArrowPart.electron(atomId, index);
    }
    if (_hoveredChargeAtomId case final atomId?) {
      return ArrowPart.charge(atomId);
    }
    if (_hoveredAtomId case final atomId?) return ArrowPart.atom(atomId);
    if (_hoveredBondId case final bondId?) return ArrowPart.bond(bondId);
    return null;
  }

  /// Adds a mechanism arrow anchored at [part] ([mechanismArrowFrom]), in
  /// one undo step, such as from the atom A was pressed over once no second
  /// letter has made the A a label. Returns whether it did.
  bool addMechanismArrowFrom(ArrowPart part) {
    if (_gesture != null) return false;
    // From an atom, the head goes where a bond added there would, as the
    // click does.
    final free = part.kind == ArrowPartKind.atom &&
            _molecule.atoms.containsKey(part.atomId)
        ? _freeDirection(part.atomId!)
        : null;
    final arrow = mechanismArrowFrom(
      _document,
      part,
      metrics,
      atomOut: free == null ? null : Point2(free.x, -free.y),
    );
    if (arrow == null) return false;
    _dropLightSelection();
    clearSelection();
    final before = _document;
    final (document, id) = _document.addArrow(arrow);
    _document = document;
    _clearHoverIds();
    _recordChangeFrom(before);
    _openArrow = (arrowId: id, after: _document);
    return true;
  }

  /// The mechanism arrow A started last, open for a second A to anchor its
  /// head ([anchorOpenArrowAtPointer]) while the drawing is still the one
  /// it was added to, [after]: so anything else changing the drawing closes
  /// it, and undoing back to that drawing, such as after anchoring the head
  /// to the wrong part, opens it again.
  ({int arrowId, Document after})? _openArrow;

  /// Anchors the head of the arrow A started last to the part under the
  /// pointer: the one the hover shows ([_hoveredPart]), as A starts an
  /// arrow from it, or else, between two atoms, where a bond would form, as
  /// dropping the head there finds it ([arrowPartAt]); in one undo step.
  /// Returns whether it did: not without an open arrow, nor once anything
  /// else has changed the drawing, nor with nothing under the pointer that
  /// a head anchors to. Over the arrow's own part nothing happens.
  bool anchorOpenArrowAtPointer() {
    final open = _openArrow;
    final position = _hoverPosition;
    if (open == null ||
        position == null ||
        _gesture != null ||
        !identical(open.after, _document)) {
      return false;
    }
    final arrow = _document.arrows[open.arrowId];
    if (arrow == null || arrow.headPart != null) return false;
    final part =
        _hoveredPart ??
        arrowPartAt(
          _document,
          position,
          metrics,
          head: true,
          tailPart: arrow.tailPart,
          skipped: readLegend(_document, spanWidth).fragmentAtomIds,
        );
    if (part == null) return false;
    if (part == arrow.tailPart) return true;
    final before = _document;
    _document = _document.replaceArrow(
      open.arrowId,
      arrow.anchoring(arrow.tailPart, part),
    );
    _recordChangeFrom(before);
    return true;
  }

  /// Calls [place] with the pointer's position when it's over empty
  /// canvas. Returns whether it did.
  bool _placeAtPointer(void Function(Point2) place) {
    final pagePosition = _hoverPosition;
    if (pagePosition == null ||
        _gesture != null ||
        !_itemAt(pagePosition).isNothing) {
      return false;
    }
    place(pagePosition);
    return true;
  }

  /// Makes formula caption [textId] ordinary text, kept as it is now and no
  /// longer worked out, so it can be typed in, in one undo step.
  void keepFormulaAsText(int textId) {
    final text = _document.texts[textId];
    if (text == null || !text.showsFormula) return;
    final before = _document;
    _document = _document.replaceText(
      textId,
      text.withRuns(text.runs, showsFormula: false),
    );
    _recordChangeFrom(before);
  }

  void deleteText(int textId) {
    if (!_document.texts.containsKey(textId)) return;
    final before = _document;
    _document = _document.removeText(textId);
    _clearHover();
    _recordChangeFrom(before);
  }

  /// The text at a point on the page, anywhere in its box, or null. The one
  /// drawn last wins where texts overlap.
  int? textAt(Point2 pagePosition) {
    for (final MapEntry(key: id, value: text)
        in _document.texts.entries.toList().reversed) {
      final (topLeft, bottomRight) = metrics.textBox(id, text);
      const margin = HighlightLayout.padding;
      if (pagePosition.x >= topLeft.x - margin &&
          pagePosition.x <= bottomRight.x + margin &&
          pagePosition.y >= topLeft.y - margin &&
          pagePosition.y <= bottomRight.y + margin) {
        return id;
      }
    }
    return null;
  }

  /// Highlights of the parts of [molecule] that [arrow] is anchored to, so
  /// it's clear where its electrons come from and go to, and while an end
  /// is dragged, what it would anchor to. Marks are found among [ops], as
  /// drawn.
  Iterable<DrawOp> _partHighlights(
    Molecule molecule,
    Arrow arrow,
    List<DrawOp> ops,
  ) sync* {
    for (final part in [?arrow.tailPart, ?arrow.headPart]) {
      switch (part.kind) {
        case ArrowPartKind.atom || ArrowPartKind.newBond:
          for (final id in [?part.atomId, ?part.otherAtomId]) {
            if (molecule.atoms.containsKey(id)) {
              yield atomHighlight(molecule, id);
            }
          }
        case ArrowPartKind.bond:
          if (molecule.bonds.containsKey(part.bondId)) {
            yield bondHighlight(molecule, part.bondId!, widthOf: spanWidth);
          }
        case ArrowPartKind.charge:
          for (final op in ops) {
            if (op is ChargeOp && op.atomId == part.atomId) {
              yield ChargeHighlightOp(op);
            }
          }
        case ArrowPartKind.electron:
          for (final op in ops) {
            if (op is ElectronMarksOp &&
                op.atomId == part.atomId &&
                part.index! < op.marks.length) {
              yield ElectronMarkHighlightOp(op, part.index!);
            }
          }
      }
    }
  }

  /// The arrow at a point on the page, or null.
  int? arrowAt(Point2 pagePosition) => _arrowAt(pagePosition)?.id;

  /// An arrow's handle within reach of [pagePosition], the nearest, or else
  /// an arrow whose band is under it. The arrow drawn last wins where
  /// arrows overlap.
  ({int id, ArrowEnd? end})? _arrowAt(Point2 pagePosition) {
    if (_arrowEndNear(_document.arrows.keys, pagePosition) case final end?) {
      return end;
    }
    for (final MapEntry(key: id, value: arrow)
        in _document.arrows.entries.toList().reversed) {
      if (_isOnArrow(arrow, pagePosition)) return (id: id, end: null);
    }
    return null;
  }

  /// Whether [point] is on [arrow]'s band, along its line or a branch's.
  static bool _isOnArrow(Arrow arrow, Point2 point) =>
      arrowPieces(arrow)
          .map((piece) => distanceToSegment(point, piece.$1, piece.$2))
          .reduce(math.min) <=
      arrowBandWidth(arrow) / 2;

  /// The handle of an end of one of arrows [arrowIds] within reach of
  /// [pagePosition], the nearest, or null.
  ({int id, ArrowEnd end})? _arrowEndNear(
    Iterable<int> arrowIds,
    Point2 pagePosition,
  ) {
    ({int id, ArrowEnd end})? nearest;
    var nearestDistance = _arrowEndGrabRadius;
    for (final id in arrowIds) {
      final arrow = _document.arrows[id];
      if (arrow == null) continue;
      for (final (end, point) in _arrowEnds(arrow)) {
        final distance = point.distanceTo(pagePosition);
        if (distance <= nearestDistance) {
          nearest = (id: id, end: end);
          nearestDistance = distance;
        }
      }
    }
    return nearest;
  }

  /// Whether the handle of an end of arrow [arrowId] is within reach of
  /// [pagePosition], whatever else lies there.
  bool isOnArrowEnd(int arrowId, Point2 pagePosition) =>
      _arrowEndNear([arrowId], pagePosition) != null;

  /// [arrow]'s ends on the page, with its branches' free ends, which have
  /// handles of their own.
  static List<(ArrowEnd, Point2)> _arrowEnds(Arrow arrow) => [
    (ArrowEnd.tail, modelToPage(arrow.tail)),
    (ArrowEnd.head, modelToPage(arrow.head)),
    for (final (:out, branch: _, :path) in arrowBranches(arrow))
      out
          ? (ArrowEnd.branchOut, path.head)
          : (ArrowEnd.branchIn, path.tail),
  ];

  /// A little more than the handle, so it's easy to grab, shrinking as the
  /// handle does when zoomed in ([CanvasView.handleScale]).
  double get _arrowEndGrabRadius =>
      (ArrowHandleOp.radius + 1.5) * view.handleScale;

  /// The arrow under the current press, until the press turns into a drag,
  /// which moves or stretches it.
  int? get pressedArrowId {
    final gesture = _gesture;
    return gesture == null || gesture.isDragging ? null : gesture.arrowId;
  }

  /// The box around arrow [arrowId] on the page with its shaping handles,
  /// for placing its popup clear of them.
  PageBox arrowBoundsOf(int arrowId) {
    final arrow = _document.arrows[arrowId]!;
    var (topLeft, bottomRight) = arrowBounds(arrow);
    final radius = ArrowHandleOp.radius * view.handleScale;
    final reach = Point2(radius, radius);
    for (final (handle: _, from: _, :centre) in _shapeHandles(arrow)) {
      topLeft = Point2(
        math.min(topLeft.x, centre.x - reach.x),
        math.min(topLeft.y, centre.y - reach.y),
      );
      bottomRight = Point2(
        math.max(bottomRight.x, centre.x + reach.x),
        math.max(bottomRight.y, centre.y + reach.y),
      );
    }
    return (topLeft: topLeft, bottomRight: bottomRight);
  }

  /// Adds an arrow of [kind] centred on [at], as from the popup of empty
  /// canvas, in one undo step, left unselected as a placed plus is. It joins
  /// and turns to what's around [at] as a dragged one does
  /// ([_arrowAround]), everything selected as one beside a selected item,
  /// and points right where nothing is near, or with Shift. Where it would
  /// lie on an arrow already there, it goes to [at] itself instead, pointing
  /// as that one does and joining nothing ([_unjoinedArrow]). Returns its
  /// id, or the id of an arrow lying there too, adding nothing
  /// ([_recordUnlessOnArrow]).
  int addArrow(ArrowKind kind, {required Point2 at}) {
    _dropLightSelection();
    final before = _document;
    final id = _placeArrow(kind, at);
    clearSelection();
    _clearHoverIds();
    final taken = _recordUnlessOnArrow(before, id);
    if (taken == null) return id;
    final (document, second) = _document.addArrow(
      _unjoinedArrow(
        _document,
        kind,
        at,
        _directionOf(_document.arrows[taken]!),
      ),
    );
    _document = document;
    return _unsnapped(() => _recordUnlessOnArrow(before, second)) ?? second;
  }

  /// Runs [change] with snapping off, as while Shift is held, so a new
  /// arrow joins nothing it lies near.
  T _unsnapped<T>(T Function() change) {
    final snapped = _snaps;
    _snaps = false;
    try {
      return change();
    } finally {
      _snaps = snapped;
    }
  }

  /// Adds an arrow of [kind] centred on [at] as [addArrow] does, without
  /// recording it, pointing the other way for [back], as ← is → turned
  /// round. Returns its id.
  int _placeArrow(ArrowKind kind, Point2 at, {bool back = false}) {
    final straight = _newArrow(kind, at, const Point2(1, 0));
    var arrow =
        (snaps ? _arrowAround(_document, straight, at) : null) ?? straight;
    if (back) {
      arrow = arrow
          .copyWith(tail: arrow.head, head: arrow.tail)
          .joiningItems(arrow.toItems, arrow.fromItems);
    }
    final (document, id) = _document.addArrow(arrow);
    _document = document;
    return id;
  }

  /// An arrow of [kind], [ArrowLayout.defaultLength] long, centred on [at],
  /// pointing along [direction], a unit vector on the page, kept on the
  /// page in view.
  Arrow _newArrow(ArrowKind kind, Point2 at, Point2 direction) {
    final half = direction * (ArrowLayout.defaultLength / 2);
    var tail = at - half;
    var head = at + half;
    if (visiblePage case final area?) {
      final reach = arrowHalfWidth(kind) + HighlightLayout.padding;
      final shift = shiftIntoView((
        topLeft: tail - Point2(reach, reach),
        bottomRight: head + Point2(reach, reach),
      ), area);
      tail = tail + shift;
      head = head + shift;
    }
    return Arrow(pageToModel(tail), pageToModel(head), kind: kind);
  }

  /// The shaping handles of [arrow] on the page, shown while its popup is
  /// open: at each end its tangent's far end, [from] the end, and for each
  /// point added on it the point itself, with no [from], and its tangent's
  /// two ends, [from] the point. They're where the curve's Bézier controls
  /// are, so what's dragged is what shapes it. Each branch has its
  /// junction's, with no [from], on the branch
  /// [ArrowLayout.junctionHandleReach] from the junction, nearer when
  /// zoomed in, as the handles shrink then, its tangent's
  /// at its free end, [from] that end, and its points' as the curve's,
  /// numbered on after them ([_pointSlot]).
  List<({ArrowShapeHandle handle, Point2? from, Point2 centre})>
  _shapeHandles(Arrow arrow) {
    final main = ArrowPath(arrow);
    final controls = main.controls;
    final last = controls.length - 1;
    return [
      (
        handle: (part: ArrowShapePart.tail, index: 0),
        from: controls[0],
        centre: controls[1],
      ),
      (
        handle: (part: ArrowShapePart.head, index: 0),
        from: controls[last],
        centre: controls[last - 1],
      ),
      for (var i = 0; i < arrow.points.length; i++)
        ..._pointHandles(controls, i, i),
      for (final (:out, :branch, :path) in arrowBranches(arrow, main)) ...[
        (
          handle: (part: ArrowShapePart.branchEnd, index: out ? 0 : 1),
          from: out ? path.head : path.tail,
          centre: path.controls[out ? path.controls.length - 2 : 1],
        ),
        for (var i = 0; i < branch.points.length; i++)
          ..._pointHandles(
            path.controls,
            i,
            _firstPointOn(arrow, out ? 0 : 1) + i,
          ),
        (
          handle: (part: ArrowShapePart.junction, index: out ? 0 : 1),
          from: null,
          centre: () {
            final reach = math.min(
              ArrowLayout.junctionHandleReach * view.handleScale,
              path.length / 3,
            );
            return path.at(out ? reach : path.length - reach);
          }(),
        ),
      ],
    ];
  }

  /// The handles of point [i] on a line with [controls] on the page, as
  /// [ArrowPath.controls] lists them, numbered [index] among the arrow's.
  static List<({ArrowShapeHandle handle, Point2? from, Point2 centre})>
  _pointHandles(List<Point2> controls, int i, int index) => [
    (
      handle: (part: ArrowShapePart.back, index: index),
      from: controls[3 * i + 3],
      centre: controls[3 * i + 2],
    ),
    (
      handle: (part: ArrowShapePart.forward, index: index),
      from: controls[3 * i + 3],
      centre: controls[3 * i + 4],
    ),
    (
      handle: (part: ArrowShapePart.point, index: index),
      from: null,
      centre: controls[3 * i + 3],
    ),
  ];

  /// The number of the first point on [arrow]'s branch going out, for
  /// [branch] 0, or coming in, for 1, among all its points: those on its
  /// curve come first, then those on the branch going out, then coming in.
  static int _firstPointOn(Arrow arrow, int branch) =>
      arrow.points.length +
      (branch == 1 ? arrow.branchOut?.points.length ?? 0 : 0);

  /// Where point [index] of [arrow] is, numbered as [_firstPointOn] says:
  /// on its curve for a null [branch], else on its branch going out for 0
  /// or coming in for 1, as point [at] there; or null when there's no such
  /// point.
  static ({int? branch, int at})? _pointSlot(Arrow arrow, int index) {
    if (index < 0) return null;
    if (index < arrow.points.length) return (branch: null, at: index);
    for (final branch in [0, 1]) {
      final points = _branchOf(arrow, branch)?.points ?? const [];
      final at = index - _firstPointOn(arrow, branch);
      if (at >= 0 && at < points.length) return (branch: branch, at: at);
    }
    return null;
  }

  /// The shaping handle of arrow [arrowId] within reach of [pagePosition],
  /// the nearest, points before tangents where they meet, or null.
  ArrowShapeHandle? arrowShapeHandleAt(int arrowId, Point2 pagePosition) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null) return null;
    ArrowShapeHandle? nearest;
    var nearestDistance = _arrowEndGrabRadius;
    for (final (:handle, :from, :centre) in _shapeHandles(arrow)) {
      final distance = centre.distanceTo(pagePosition) - (from == null ? 1 : 0);
      if (distance <= nearestDistance) {
        nearest = handle;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  /// Starts changing arrow [arrowId]'s curve by its shaping [handle],
  /// pressed at [pagePosition].
  void startShapingArrow(
    int arrowId,
    ArrowShapeHandle handle,
    Point2 pagePosition,
  ) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null) return;
    final track = ArrowPath(arrow);
    // A junction's handle sits off the curve, but slides the junction
    // itself along it.
    final centre = switch ((handle.part, _branchOf(arrow, handle.index))) {
      (ArrowShapePart.junction, final branch?) =>
        branchFrame(track, branch).junction,
      _ => _shapeHandles(arrow).firstWhere((h) => h.handle == handle).centre,
    };
    _shaping = (
      arrowId: arrowId,
      handle: handle,
      grabbed: centre - pagePosition,
      track: track,
      shaped: arrow,
    );
  }

  /// [arrow]'s branch going out for [index] 0, or coming in for 1.
  static ArrowBranch? _branchOf(Arrow arrow, int index) =>
      index == 0 ? arrow.branchOut : arrow.branchIn;

  /// Changes the curve so the shaping handle follows the pointer at
  /// [pagePosition] ([_withArrowShaped]).
  void shapeArrow(Point2 pagePosition) {
    final shaping = _shaping;
    final arrow = _document.arrows[shaping?.arrowId];
    if (shaping == null || arrow == null) return;
    _shaping = (
      arrowId: shaping.arrowId,
      handle: shaping.handle,
      grabbed: shaping.grabbed,
      track: shaping.track,
      shaped: _withArrowShaped(
        _document,
        arrow,
        shaping.handle,
        pagePosition + shaping.grabbed,
        track: shaping.track,
        lastShaped: shaping.shaped,
        id: shaping.arrowId,
      ),
    );
  }

  /// Keeps the shape the handle gave, in one undo step.
  void finishShapingArrow() {
    final shaping = _shaping;
    _shaping = null;
    if (shaping != null) _keepArrow(shaping.arrowId, shaping.shaped);
  }

  /// Has arrow [arrowId] be [changed], as a handle left it, in one undo
  /// step. A handle pressed and let go without moving changes nothing, so
  /// there's nothing to undo then, nor for an arrow that's gone.
  void _keepArrow(int arrowId, Arrow changed) {
    if (identical(_document.arrows[arrowId] ?? changed, changed)) return;
    final before = _document;
    _document = _document.replaceArrow(arrowId, changed);
    _recordChangeFrom(before);
  }

  /// The arrow a handle is shaping or joining, as it would be once let go.
  ({int arrowId, Arrow arrow})? get _handledArrow {
    if (_shaping case final shaping?) {
      return (arrowId: shaping.arrowId, arrow: shaping.shaped);
    }
    if (_joining case final joining?) {
      return (arrowId: joining.arrowId, arrow: joining.joined);
    }
    return null;
  }

  void cancelShapingArrow() => _shaping = null;

  /// The handles for joining items to [arrow]'s ends in [document]: a +
  /// beside the handle of each end that joins something and isn't
  /// anchored, on the left of the way the arrow leaves or arrives there,
  /// and one at the middle of each of several items an end joins as one.
  List<({ArrowJoinHandle handle, Point2 centre})> _joinHandles(
    Document document,
    Arrow arrow,
  ) {
    final path = ArrowPath(arrow);
    if (path.length == 0) return const [];
    final handles = <({ArrowJoinHandle handle, Point2 centre})>[];
    for (final head in [false, true]) {
      final items = head ? arrow.toItems : arrow.fromItems;
      final part = head ? arrow.headPart : arrow.tailPart;
      if (items.isEmpty || part != null) continue;
      final d = path.directionAt(head ? path.length : 0);
      final end = head ? path.head : path.tail;
      handles.add((
        handle: (head: head, member: null),
        centre:
            end +
            Point2(d.y, -d.x) * (JoinHandleLayout.offset * view.handleScale),
      ));
      if (items.length < 2) continue;
      for (final (index, ref) in items.indexed) {
        final item = joinedItem(document, ref, metrics);
        if (item == null) continue;
        handles.add((
          handle: (head: head, member: index),
          centre: item.middle,
        ));
      }
    }
    return handles;
  }

  /// The handle for joining items to an end of arrow [arrowId] within
  /// reach of [pagePosition], the nearest, or null.
  ArrowJoinHandle? arrowJoinHandleAt(int arrowId, Point2 pagePosition) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null) return null;
    ArrowJoinHandle? nearest;
    var nearestDistance = _arrowEndGrabRadius;
    for (final (:handle, :centre) in _joinHandles(_document, arrow)) {
      final distance = centre.distanceTo(pagePosition);
      if (distance <= nearestDistance) {
        nearest = handle;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  /// Starts joining an item to an end of arrow [arrowId] by [handle],
  /// pressed at [pagePosition].
  void startJoiningArrow(
    int arrowId,
    ArrowJoinHandle handle,
    Point2 pagePosition,
  ) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null) return;
    _joining = (
      arrowId: arrowId,
      handle: handle,
      at: pagePosition,
      joined: arrow,
    );
  }

  /// Takes the handle to [pagePosition], where the end would join the item
  /// nearest it ([_joinedBy]).
  void joinArrow(Point2 pagePosition) {
    final joining = _joining;
    final arrow = _document.arrows[joining?.arrowId];
    if (joining == null || arrow == null) return;
    _joining = (
      arrowId: joining.arrowId,
      handle: joining.handle,
      at: pagePosition,
      joined: _joinedBy(_document, arrow, joining.handle, pagePosition),
    );
  }

  /// Keeps what the handle joined, in one undo step.
  void finishJoiningArrow() {
    final joining = _joining;
    _joining = null;
    if (joining != null) _keepArrow(joining.arrowId, joining.joined);
  }

  void cancelJoiningArrow() => _joining = null;

  /// [arrow] as [handle] dropped at [pagePosition] joins it: the structure
  /// or text whose drawn parts come nearest there, within
  /// [JoinHandleLayout.reach], joined to the end too for the +, unless the
  /// end or the other end joins it already, or in place of the item for a
  /// member's handle, which is taken off the end where nothing is near.
  /// The arrow itself when nothing changes.
  Arrow _joinedBy(
    Document document,
    Arrow arrow,
    ArrowJoinHandle handle,
    Point2 pagePosition,
  ) {
    Nearby? nearest;
    for (final item in joinableItems(
      document,
      metrics,
      skippedAtoms: readLegend(document, spanWidth).fragmentAtomIds,
      withPluses: true,
    )) {
      final near = nearbyPart(document, item, pagePosition, metrics);
      if (near.distance <= JoinHandleLayout.reach &&
          (nearest == null || near.distance < nearest.distance)) {
        nearest = near;
      }
    }
    final found = nearest?.anchor;
    final items = handle.head ? arrow.toItems : arrow.fromItems;
    final others = handle.head ? arrow.fromItems : arrow.toItems;
    final taken =
        found != null &&
        (holdsItem(document, items, found) ||
            holdsItem(document, others, found));
    final List<ItemRef> joined;
    if (handle.member case final member?) {
      if (member >= items.length || (found != null && taken)) return arrow;
      joined = [
        for (final (i, ref) in items.indexed)
          if (i != member) ref else ?found,
      ];
    } else {
      if (found == null || taken) return arrow;
      joined = [...items, found];
    }
    return handle.head
        ? arrow.joiningItems(arrow.fromItems, joined)
        : arrow.joiningItems(joined, arrow.toItems);
  }

  /// Adds a point on arrow [arrowId]'s curve, in one undo step, halfway
  /// along its longest piece, which splits that piece in two without
  /// changing the curve, so the point only shapes it once it's dragged. An
  /// arc stays one ([arcPointShares]), so one joining structures stays on
  /// its circle.
  void addArrowPoint(int arrowId) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null) return;
    if (arcPointShares(arrow) case final shares?) {
      final ends = [0.0, ...shares, 1.0];
      var longest = 0;
      for (var i = 1; i + 1 < ends.length; i++) {
        if (ends[i + 1] - ends[i] > ends[longest + 1] - ends[longest]) {
          longest = i;
        }
      }
      final before = _document;
      _document = _document.replaceArrow(
        arrowId,
        arcWithPointsAt(arrow, [
          ...shares.take(longest),
          (ends[longest] + ends[longest + 1]) / 2,
          ...shares.skip(longest),
        ]),
      );
      _recordChangeFrom(before);
      return;
    }
    final controls = arrowControls(arrow);
    final pieces = (controls.length - 1) ~/ 3;
    double span(int piece) => controls[3 * piece].distanceTo(
      controls[3 * piece + 3],
    );
    var longest = 0;
    for (var piece = 1; piece < pieces; piece++) {
      if (span(piece) > span(longest)) longest = piece;
    }
    // De Casteljau's split at the middle of the piece's parameter.
    final [a, b, c, d] = controls.sublist(3 * longest, 3 * longest + 4);
    final ab = (a + b) * 0.5;
    final bc = (b + c) * 0.5;
    final cd = (c + d) * 0.5;
    final abc = (ab + bc) * 0.5;
    final bcd = (bc + cd) * 0.5;
    final middle = (abc + bcd) * 0.5;
    final split = [
      ...controls.sublist(0, 3 * longest),
      a,
      ab,
      abc,
      middle,
      bcd,
      cd,
      ...controls.sublist(3 * longest + 4),
    ];
    final before = _document;
    _document = _document.replaceArrow(
      arrowId,
      _withControls(arrow, split),
    );
    _recordChangeFrom(before);
  }

  /// Whether arrow [arrowId] can go round the other side: it's curved or
  /// branched, or anchored to parts of structures and ChemKova's curve of
  /// the other side is another curve ([hasOtherSide]).
  bool canTurnArrowOver(int arrowId) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null) return false;
    if (arrow.isAnchored) {
      return hasOtherSide(_document, arrow, metrics, id: arrowId);
    }
    return !arrow.isStraight || arrow.isBranched;
  }

  /// Arrow [arrowId] curved round the other side of the line between its
  /// ends, in one undo step: for an anchored arrow, the other side from
  /// the one ChemKova picks ([Arrow.otherSide]), such as to the right of a
  /// C=O instead of the left, with the turns and points shaped by hand
  /// mirrored along; for any other, its curve mirrored. Its branches are
  /// mirrored too and take what they join along
  /// ([withBranchItemsTurnedOver]), as they'd otherwise come straight back
  /// to it.
  void turnArrowOver(int arrowId) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null || !canTurnArrowOver(arrowId)) return;
    final mirrored = arrow.reflectedShape;
    final before = _document;
    _document = withBranchItemsTurnedOver(
      _document.replaceArrow(
        arrowId,
        arrow.isAnchored
            ? mirrored.copyWith(otherSide: !arrow.otherSide)
            : mirrored,
      ),
      arrowId,
      metrics,
    );
    _recordChangeFrom(before);
  }

  /// Whether arrow [arrowId] can be reversed: not a resonance arrow, whose
  /// heads are at both ends, and not one whose head sits where a bond
  /// forms, as electrons go to a new bond and never come from one.
  bool canReverseArrow(int arrowId) {
    final arrow = _document.arrows[arrowId];
    return arrow != null &&
        arrow.kind != ArrowKind.resonance &&
        arrow.headPart?.kind != ArrowPartKind.newBond;
  }

  /// Arrow [arrowId] pointing the other way ([reversedArrow]), in one undo
  /// step.
  void reverseArrow(int arrowId) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null || !canReverseArrow(arrowId)) return;
    final before = _document;
    _document = _document.replaceArrow(arrowId, reversedArrow(arrow));
    _recordChangeFrom(before);
  }

  /// Takes point [index] off arrow [arrowId], on its curve or a branch
  /// ([_pointSlot]), in one undo step. An arc stays one, its pieces either
  /// side of the point joined into one arc again.
  void deleteArrowPoint(int arrowId, int index) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null) return;
    final slot = _pointSlot(arrow, index);
    if (slot == null) return;
    final shares = arcPointShares(arrow);
    final before = _document;
    _document = _document.replaceArrow(arrowId, switch (slot.branch) {
      null when shares != null => arcWithPointsAt(
        arrow,
        [...shares]..removeAt(slot.at),
      ),
      null => arrow.copyWith(points: [...arrow.points]..removeAt(slot.at)),
      final int branch => _withBranch(
        arrow,
        branch,
        _branchOf(arrow, branch)!.copyWith(
          points: [..._branchOf(arrow, branch)!.points]..removeAt(slot.at),
        ),
      ),
    });
    _recordChangeFrom(before);
  }

  /// [arrow] with its branch going out, for [index] 0, or coming in, for 1,
  /// replaced by [branch].
  static Arrow _withBranch(Arrow arrow, int index, ArrowBranch branch) =>
      index == 0
      ? arrow.copyWith(branchOut: () => branch)
      : arrow.copyWith(branchIn: () => branch);

  static const _mostArrowAngle = math.pi * (1 - 1e-9);

  /// [arrow] with its curve given by [controls] in molfile coordinates, as
  /// [arrowControls] lists them, its ends staying.
  static Arrow _withControls(Arrow arrow, List<Point2> controls) {
    final chord = arrow.head - arrow.tail;
    final length = chord.length;
    if (length == 0) return arrow;
    // Straight back along the line between the ends is half a turn, which
    // files don't hold, so it stays just short of that.
    double angleOf(Point2 v) => math
        .atan2(chord.cross(v), chord.dot(v))
        .clamp(-_mostArrowAngle, _mostArrowAngle);
    final last = controls.length - 1;
    final leaving = controls[1] - controls[0];
    final arriving = controls[last] - controls[last - 1];
    return arrow.copyWith(
      tailAngle: angleOf(leaving),
      tailReach: () => leaving.length / length,
      headAngle: angleOf(arriving),
      headReach: () => arriving.length / length,
      points: [
        for (var i = 3; i < last; i += 3)
          () {
            final at = controls[i] - arrow.tail;
            final back = controls[i] - controls[i - 1];
            final forward = controls[i + 1] - controls[i];
            return ArrowPoint(
              along: chord.dot(at) / (length * length),
              across: chord.cross(at) / (length * length),
              angle: angleOf(forward.length > 0 ? forward : back),
              backReach: back.length / length,
              forwardReach: forward.length / length,
            );
          }(),
      ],
    );
  }

  /// Point [index] of arrow [arrowId] on the page, on its curve or a
  /// branch ([_pointSlot]), for placing its popup, or null when it's gone.
  Point2? arrowPointAt(int arrowId, int index) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null) return null;
    final slot = _pointSlot(arrow, index);
    if (slot == null) return null;
    final main = ArrowPath(arrow);
    final controls = switch (slot.branch) {
      null => main.controls,
      final int branch => branchControls(
        main,
        _branchOf(arrow, branch)!,
        out: branch == 0,
      ),
    };
    return controls[3 * slot.at + 3];
  }

  /// [arrow] with its shaping [handle] dragged to [target] on the page, its
  /// ends staying. An end's handle sets the way the curve leaves or
  /// arrives there, within [maxArrowAngle] of the line between the ends,
  /// and how far its tangent reaches; dragged round behind the end, beyond
  /// that, it stays at the limit it came from, as [lastShaped], the shape
  /// the drag's last event gave, was turned. Unless snapping is off, any
  /// tangent near level or upright on the page snaps to it ([_onAxis]),
  /// within [ArrowSnapping.straight] of that line the end is straight on
  /// it, an angle near the other end's, mirrored, makes the curve an arc
  /// ([ArrowSnapping.arc]), and a reach near the one that makes an arc goes
  /// back to it. A point's handle slides the point along [track], the curve
  /// as it was when the drag started, while it's near it, unless snapping
  /// is off ([_slidAlong]), and elsewhere moves it, reshaping the curve.
  /// Its tangent's handles turn its tangent and set how far it reaches on
  /// that side, snapping to the other side's reach near it. An arrow
  /// anchored to parts of structures turns and stretches its ends from
  /// ChemKova's own curve instead, so it goes on following its parts
  /// ([anchoredEndShaped]).
  Arrow _withArrowShaped(
    Document document,
    Arrow arrow,
    ArrowShapeHandle handle,
    Point2 target, {
    ArrowPath? track,
    Arrow? lastShaped,
    int? id,
  }) {
    final chord = arrow.head - arrow.tail;
    final length = chord.length;
    if (length == 0) return arrow;
    final to = pageToModel(target);
    double angleOf(Point2 v) => math.atan2(chord.cross(v), chord.dot(v));
    final index = handle.index;
    if (handle.part
        case ArrowShapePart.point ||
            ArrowShapePart.back ||
            ArrowShapePart.forward) {
      final slot = _pointSlot(arrow, index);
      if (slot == null) return arrow;
      if (handle.part == ArrowShapePart.point && snaps) {
        if (_movedPastJunction(arrow, slot, target) case final moved?) {
          return moved;
        }
      }
      if (slot.branch case final branch?) {
        return _withBranchPointShaped(
          arrow,
          handle.part,
          branch,
          slot.at,
          target,
        );
      }
    }
    switch (handle.part) {
      case ArrowShapePart.point:
        if (snaps && track != null) {
          if (_slidAlong(arrow, index, target, track) case final slid?) {
            return slid;
          }
        }
        final at = to - arrow.tail;
        return arrow.copyWith(
          points: [...arrow.points]
            ..[index] = arrow.points[index].copyWith(
              along: chord.dot(at) / (length * length),
              across: chord.cross(at) / (length * length),
            ),
        );
      case ArrowShapePart.back || ArrowShapePart.forward:
        final point = arrow.points[index];
        final at =
            arrow.tail +
            chord * point.along +
            Point2(-chord.y, chord.x) * point.across;
        final forward = handle.part == ArrowShapePart.forward;
        final v = _onAxis(forward ? to - at : at - to);
        if (v.length == 0) return arrow;
        // Near the other side's reach, the tangent is as long both ways.
        final other = forward ? point.backReach : point.forwardReach;
        final dragged = v.length / length;
        final reach =
            snaps &&
                other > 0 &&
                (dragged / other - 1).abs() < ArrowSnapping.reach
            ? other
            : dragged;
        return arrow.copyWith(
          points: [...arrow.points]
            ..[index] = forward
                ? point.copyWith(angle: angleOf(v), forwardReach: reach)
                : point.copyWith(angle: angleOf(v), backReach: reach),
        );
      case ArrowShapePart.junction:
        final branch = _branchOf(arrow, index);
        if (branch == null) return arrow;
        final line = track ?? ArrowPath(arrow);
        if (line.length == 0) return arrow;
        var (along, _) = _nearestAlong(line, target);
        // Clear of the head, which would cover it.
        final last = math.max(0.0, line.length - 2 * line.headLength);
        along = along.clamp(0.0, last);
        if (snaps && (along - line.length / 2).abs() < _junctionSnap) {
          along = line.length / 2;
        }
        final moved = branch.copyWith(junction: along / line.length);
        return index == 0
            ? arrow.copyWith(branchOut: () => moved)
            : arrow.copyWith(branchIn: () => moved);
      case ArrowShapePart.branchEnd:
        final branch = _branchOf(arrow, index);
        if (branch == null) return arrow;
        final out = index == 0;
        final frame = branchFrame(ArrowPath(arrow), branch);
        final branchChord = out
            ? frame.end - frame.junction
            : frame.junction - frame.end;
        final branchLength = branchChord.length;
        final v = _onAxis(out ? frame.end - target : target - frame.end);
        if (branchLength == 0 || v.length == 0) return arrow;
        // Clockwise as seen for more than 0, as y points down on the page.
        double pageAngle(Point2 from, Point2 to) =>
            math.atan2(from.cross(to), from.dot(to));
        var angle = pageAngle(branchChord, v);
        final atJunction = pageAngle(branchChord, frame.direction);
        if (snaps && angle.abs() < ArrowSnapping.straight) {
          angle = 0;
        } else if (snaps && (angle + atJunction).abs() < ArrowSnapping.arc) {
          angle = -atJunction;
        }
        angle = angle.clamp(-maxArrowAngle, maxArrowAngle);
        final runs = _turnedOnPage(branchChord.unit, angle);
        final reach = v.length / branchLength;
        final arc = defaultArrowReach(angle);
        final shaped = branch.copyWith(
          angle: -pageAngle(frame.direction, runs),
          reach: () =>
              snaps && (reach / arc - 1).abs() < ArrowSnapping.reach
              ? null
              : reach,
        );
        return out
            ? arrow.copyWith(branchOut: () => shaped)
            : arrow.copyWith(branchIn: () => shaped);
      case ArrowShapePart.tail || ArrowShapePart.head:
        final tail = handle.part == ArrowShapePart.tail;
        if (arrow.isAnchored) {
          return anchoredEndShaped(
                document,
                arrow,
                metrics,
                tail: tail,
                target: target,
                snaps: snaps,
                lastShaped: lastShaped,
                id: id,
              ) ??
              arrow;
        }
        final v = _onAxis(tail ? to - arrow.tail : arrow.head - to);
        if (v.length == 0) return arrow;
        final current = tail
            ? (lastShaped ?? arrow).tailAngle
            : (lastShaped ?? arrow).headAngle;
        var angle = angleOf(v);
        if (angle.abs() > maxArrowAngle) {
          angle = current < 0 ? -maxArrowAngle : maxArrowAngle;
        }
        final reach = v.length / length;
        final other = tail ? arrow.headAngle : arrow.tailAngle;
        if (snaps && angle.abs() < ArrowSnapping.straight) {
          angle = 0;
        } else if (snaps &&
            other != 0 &&
            (angle + other).abs() < ArrowSnapping.arc) {
          angle = -other;
        }
        final arc = defaultArrowReach(angle);
        final kept = snaps && (reach / arc - 1).abs() < ArrowSnapping.reach
            ? null
            : reach;
        return tail
            ? arrow.copyWith(tailAngle: angle, tailReach: () => kept)
            : arrow.copyWith(headAngle: angle, headReach: () => kept);
    }
  }

  /// [v] turned onto the nearest of level and upright, if it's within
  /// [ArrowSnapping.axis] of it and snapping is on, so a tangent can be
  /// drawn level or upright on the page.
  Point2 _onAxis(Point2 v) {
    if (!snaps || v.length == 0) return v;
    const quarter = math.pi / 2;
    final axis = (v.angle / quarter).round() * quarter;
    return (v.angle - axis).abs() < ArrowSnapping.axis
        ? unitAt(axis) * v.length
        : v;
  }

  /// How near the middle of the curve a branch's junction has to come,
  /// along it, to snap there.
  static const _junctionSnap = 0.2 * AcsStyle.bondLength;

  /// [v] turned by [angle] radians, clockwise as seen for more than 0, as y
  /// points down on the page.
  static Point2 _turnedOnPage(Point2 v, double angle) {
    final (c, s) = (math.cos(angle), math.sin(angle));
    return Point2(v.x * c - v.y * s, v.x * s + v.y * c);
  }

  /// How far along [line] the point on it nearest [target] is, and how far
  /// that is from [target], between [from] and [to] along it, or anywhere.
  static (double, double) _nearestAlong(
    ArrowPath line,
    Point2 target, [
    double from = 0,
    double? to,
  ]) {
    final points = line.points(from, to ?? line.length);
    var nearest = double.infinity;
    var along = from;
    var walked = from;
    for (var i = 0; i + 1 < points.length; i++) {
      final (a, b) = (points[i], points[i + 1]);
      final span = a.distanceTo(b);
      final t = span == 0
          ? 0.0
          : ((target - a).dot(b - a) / (span * span)).clamp(0.0, 1.0);
      final distance = target.distanceTo(a + (b - a) * t);
      if (distance < nearest) {
        nearest = distance;
        along = walked + span * t;
      }
      walked += span;
    }
    return (along, nearest);
  }

  /// How near the curve a dragged point has to stay to slide along it.
  static const _slideSnap = 0.3 * AcsStyle.bondLength;

  /// [arrow] with point [at] on its branch going out, for [branch] 0, or
  /// coming in, for 1, shaped by its [part]'s handle dragged to [target] on
  /// the page, as a point on the curve is ([_withArrowShaped]): the point
  /// slides along the branch as it was near it, unless snapping is off,
  /// and elsewhere moves, reshaping the branch, and its tangent's handles
  /// turn it and set its reach on that side.
  Arrow _withBranchPointShaped(
    Arrow arrow,
    ArrowShapePart part,
    int branch,
    int at,
    Point2 target,
  ) {
    final out = branch == 0;
    final shaped = _branchOf(arrow, branch);
    if (shaped == null) return arrow;
    final main = ArrowPath(arrow);
    Arrow reshaped(List<Point2> controls) => _withBranch(
      arrow,
      branch,
      branchWithControls(main, shaped, controls, out: out),
    );
    final controls = branchControls(main, shaped, out: out);
    final c = 3 * at + 3;
    final point = controls[c];
    if (part == ArrowShapePart.point) {
      if (snaps) {
        final track = branchPath(main, shaped, out: out);
        final (along, nearest) = _nearestAlong(track, target);
        if (nearest <= _slideSnap) {
          if (_slidControls(track, at, along) case final slid?) {
            return reshaped(slid);
          }
        }
      }
      final shift = target - point;
      for (final i in [c - 1, c, c + 1]) {
        controls[i] = controls[i] + shift;
      }
      return reshaped(controls);
    }
    final forward = part == ArrowShapePart.forward;
    final v = _onAxis(forward ? target - point : point - target);
    if (v.length == 0) return arrow;
    // Near the other side's reach, the tangent is as long both ways.
    final other =
        (forward ? point - controls[c - 1] : controls[c + 1] - point).length;
    final reach =
        snaps && other > 0 && (v.length / other - 1).abs() < ArrowSnapping.reach
        ? other
        : v.length;
    final d = v.unit;
    controls[c - 1] = point - d * (forward ? other : reach);
    controls[c + 1] = point + d * (forward ? reach : other);
    return reshaped(controls);
  }

  /// [track]'s controls with point [at] slid to [along] it, as
  /// [_slidAlong] slides one on the curve, or null when there's no room.
  static List<Point2>? _slidControls(ArrowPath track, int at, double along) {
    final nodes = track.nodeDistances;
    if (at + 2 >= nodes.length) return null;
    final (before, after) = (nodes[at], nodes[at + 2]);
    if (after - before < 1e-6) return null;
    final margin = 1e-3 * (after - before);
    along = along.clamp(before + margin, after - margin);
    final point = track.at(along);
    final d = track.directionAt(along);
    final c = 3 * at + 3;
    return [...track.controls]
      ..[c - 1] = point - d * ((along - before) / 3)
      ..[c] = point
      ..[c + 1] = point + d * ((after - along) / 3);
  }

  /// [line]'s controls without point [at], the pieces either side joined
  /// into one close to their shape, as undoing de Casteljau's split there
  /// would, taking how far along them the point was for where it split.
  static List<Point2> _withoutPoint(ArrowPath line, int at) {
    final controls = line.controls;
    final nodes = line.nodeDistances;
    final c = 3 * at + 3;
    final first = nodes[at + 1] - nodes[at];
    final second = nodes[at + 2] - nodes[at + 1];
    final t = first + second == 0
        ? 0.5
        : (first / (first + second)).clamp(0.05, 0.95);
    final (a, d) = (controls[c - 3], controls[c + 3]);
    return [
      ...controls.sublist(0, c - 2),
      a + (controls[c - 2] - a) * (1 / t),
      d + (controls[c + 2] - d) * (1 / (1 - t)),
      ...controls.sublist(c + 3),
    ];
  }

  /// [arrow] with the point at [slot] dragged to [target] past a junction,
  /// onto the line there nearest it, or null when its own line is nearer.
  /// A point on the curve can pass onto a branch whose junction lies
  /// between the points either side of it, and a branch's point nearest
  /// its junction onto the curve. It leaves its line joined up close to
  /// its shape ([_withoutPoint]) and splits the other where it comes
  /// nearest [target], so the other keeps its shape, sliding along it
  /// there within [_slideSnap] of it, and moving on to [target] further
  /// off, reshaping it, as a point does on its own line. Junctions stay
  /// where they were on the page.
  Arrow? _movedPastJunction(
    Arrow arrow,
    ({int? branch, int at}) slot,
    Point2 target,
  ) {
    if (arrow.kind != ArrowKind.reaction || !arrow.isBranched) return null;
    final main = ArrowPath(arrow);
    final own = switch (slot.branch) {
      null => main,
      final int branch => branchPath(
        main,
        _branchOf(arrow, branch)!,
        out: branch == 0,
      ),
    };
    final (_, ownDistance) = _nearestAlong(own, target);
    final ownNodes = own.nodeDistances;
    ({int? branch, ArrowPath line, double along, double distance})? nearest;
    void consider(int? branch, ArrowPath line, double from, double to) {
      final (along, distance) = _nearestAlong(line, target, from, to);
      if (distance < ownDistance &&
          distance < (nearest?.distance ?? double.infinity)) {
        nearest = (
          branch: branch,
          line: line,
          along: along,
          distance: distance,
        );
      }
    }

    if (slot.branch == null) {
      for (final (:out, :branch, :path) in arrowBranches(arrow, main)) {
        final junction = branch.junction.clamp(0.0, 1.0) * main.length;
        if (junction <= ownNodes[slot.at] ||
            junction >= ownNodes[slot.at + 2]) {
          continue;
        }
        final nodes = path.nodeDistances;
        if (out) {
          consider(0, path, 0, nodes[1]);
        } else {
          consider(1, path, nodes[nodes.length - 2], path.length);
        }
      }
    } else {
      final branch = _branchOf(arrow, slot.branch!)!;
      final out = slot.branch == 0;
      if (slot.at == (out ? 0 : branch.points.length - 1)) {
        final junction = branch.junction.clamp(0.0, 1.0) * main.length;
        final nodes = main.nodeDistances;
        var k = 0;
        while (k + 2 < nodes.length && nodes[k + 1] < junction) {
          k++;
        }
        consider(null, main, nodes[k], nodes[k + 1]);
      }
    }
    final onto = nearest;
    if (onto == null) return null;
    final left = _withoutPoint(own, slot.at);
    final (joined, at) = onto.line.splitAt(onto.along);
    if (onto.distance > _slideSnap) {
      final c = 3 * at + 3;
      final shift = target - joined[c];
      for (final i in [c - 1, c, c + 1]) {
        joined[i] = joined[i] + shift;
      }
    }
    final reshapedBranches = {?slot.branch: left, ?onto.branch: joined};
    var moved = arrow;
    // Against the curve as it was, which their shapes are relative to.
    for (final MapEntry(key: index, value: controls)
        in reshapedBranches.entries) {
      moved = _withBranch(
        moved,
        index,
        branchWithControls(
          main,
          _branchOf(arrow, index)!,
          controls,
          out: index == 0,
        ),
      );
    }
    moved = _withControls(moved, [
      for (final point in slot.branch == null ? left : joined)
        pageToModel(point),
    ]);
    final reshaped = ArrowPath(moved);
    if (reshaped.length == 0) return moved;
    for (final index in [0, 1]) {
      final branch = _branchOf(moved, index);
      if (branch == null) continue;
      final was = branchFrame(main, _branchOf(arrow, index)!).junction;
      final (along, _) = _nearestAlong(reshaped, was);
      moved = _withBranch(
        moved,
        index,
        branch.copyWith(junction: along / reshaped.length),
      );
    }
    return moved;
  }

  /// [arrow] with point [index] slid along [track], the curve as it was
  /// when the drag started, to where it comes nearest [target], or null
  /// when that's further than [_slideSnap]: kept between the points either
  /// side of it, its tangent along the curve there, reaching a third of
  /// the way to each, as a piece split there would, so the curve keeps
  /// close to its shape. On an arc, the point slides along the arc itself,
  /// so the arrow stays one ([arcPointShares]).
  static Arrow? _slidAlong(
    Arrow arrow,
    int index,
    Point2 target,
    ArrowPath track,
  ) {
    var (along, nearest) = _nearestAlong(track, target);
    if (nearest > _slideSnap) return null;
    final nodes = track.nodeDistances;
    if (index + 2 >= nodes.length) return null;
    final (before, after) = (nodes[index], nodes[index + 2]);
    if (after - before < 1e-6) return null;
    final margin = 1e-3 * (after - before);
    along = along.clamp(before + margin, after - margin);
    if (arcPointShares(arrow) case final shares? when track.length > 0) {
      final ends = [0.0, ...shares, 1.0];
      final gap = 1e-3 * (ends[index + 2] - ends[index]);
      // Along an arc, distance grows with the turn.
      final share = (along / track.length).clamp(
        ends[index] + gap,
        ends[index + 2] - gap,
      );
      return arcWithPointsAt(arrow, [...shares]..[index] = share);
    }
    final chord = arrow.head - arrow.tail;
    final length = chord.length;
    final pageChord = track.head.distanceTo(track.tail);
    if (length == 0 || pageChord == 0) return null;
    final at = pageToModel(track.at(along)) - arrow.tail;
    final d = track.directionAt(along);
    // Up on the page is up in molfile coordinates too, the other way.
    final v = Point2(d.x, -d.y);
    return arrow.copyWith(
      points: [...arrow.points]
        ..[index] = arrow.points[index].copyWith(
          along: chord.dot(at) / (length * length),
          across: chord.cross(at) / (length * length),
          angle: math.atan2(chord.cross(v), chord.dot(v)),
          backReach: (along - before) / 3 / pageChord,
          forwardReach: (after - along) / 3 / pageChord,
        ),
    );
  }

  /// Arrow [arrowId] turned into one of [kind], in one undo step. Only
  /// reaction arrows have branches, so another kind loses them. Its own
  /// kind chosen again points it the other way ([reverseArrow]), as
  /// choosing a double bond again moves its second line, where it can.
  void setArrowKind(int arrowId, ArrowKind kind) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null) return;
    if (arrow.kind == kind) {
      reverseArrow(arrowId);
      return;
    }
    final changed = kind == ArrowKind.reaction
        ? arrow.copyWith(kind: kind, otherBarb: false)
        : arrow.copyWith(
            kind: kind,
            otherBarb: false,
            branchOut: () => null,
            branchIn: () => null,
          );
    final before = _document;
    _document = _document.replaceArrow(arrowId, changed);
    _recordChangeFrom(before);
  }

  /// Whether arrow [arrowId] has a barb to put on the other side: only a
  /// fishhook has.
  bool canTurnArrowBarb(int arrowId) =>
      _document.arrows[arrowId]?.kind == ArrowKind.fishhook;

  /// Fishhook [arrowId]'s barb put on the other side ([Arrow.otherBarb]),
  /// in one undo step.
  void turnArrowBarb(int arrowId) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null || !canTurnArrowBarb(arrowId)) return;
    final before = _document;
    _document = _document.replaceArrow(
      arrowId,
      arrow.copyWith(otherBarb: !arrow.otherBarb),
    );
    _recordChangeFrom(before);
  }

  /// Whether arrow [arrowId] can have branches: only reaction arrows can.
  bool canBranchArrow(int arrowId) =>
      _document.arrows[arrowId]?.kind == ArrowKind.reaction;

  /// Arrow [arrowId] with a branch going [out] and one coming [into] it, or
  /// without, in one undo step. A branch it has already stays as it is,
  /// and a new one comes at the middle of its curve ([newArrowBranch]).
  void setArrowBranches(
    int arrowId, {
    required bool out,
    required bool into,
  }) {
    final arrow = _document.arrows[arrowId];
    if (arrow == null || !canBranchArrow(arrowId)) return;
    var branched = arrow.copyWith(
      branchOut: () => out ? arrow.branchOut : null,
      branchIn: () => into ? arrow.branchIn : null,
    );
    if (out && branched.branchOut == null) {
      final branch = newArrowBranch(branched, out: true);
      branched = branched.copyWith(branchOut: () => branch);
    }
    if (into && branched.branchIn == null) {
      final branch = newArrowBranch(branched, out: false);
      branched = branched.copyWith(branchIn: () => branch);
    }
    if (branched.branchOut == arrow.branchOut &&
        branched.branchIn == arrow.branchIn) {
      return;
    }
    final before = _document;
    _document = _document.replaceArrow(arrowId, branched);
    _recordChangeFrom(before);
  }

  void deleteArrow(int arrowId) {
    if (!_document.arrows.containsKey(arrowId)) return;
    final before = _document;
    _document = _document.removeArrow(arrowId);
    _clearHover();
    _recordChangeFrom(before);
  }

  /// The frame whose edges are at a point on the page, or null.
  int? frameAt(Point2 pagePosition) => frameUnder(_document, pagePosition);

  /// The frame under the current press, until the press turns into a
  /// drag, which moves it.
  int? get pressedFrameId {
    final gesture = _gesture;
    return gesture == null || gesture.isDragging ? null : gesture.frameId;
  }

  /// Frame [frameId]'s page on the page, for placing its popup.
  PageBox frameBoundsOf(int frameId) =>
      framePageBox(_document.frames[frameId]!);

  /// Adds a frame as [preset] has it, in one undo step, and returns its
  /// id. It goes around the selection, or else around whatever isn't
  /// inside a frame yet, its text area's top left corner at theirs, so
  /// what reaches past its right or bottom edge is what wouldn't fit
  /// beside the text in Word; when everything is framed already, beside
  /// the last frame; and for an empty drawing in the middle of the view.
  int addFrame(FramePreset preset) {
    final before = _document;
    final (document, id) = _document.addFrame(_placedFrame(preset));
    _document = document;
    _clearHover();
    _recordChangeFrom(before);
    return id;
  }

  Frame _placedFrame(FramePreset preset) {
    final selected = _selectedParts;
    final around = _isEmpty(selected) ? _unframedParts(_document) : selected;
    if (_boundsOf(_document, around) case final box?) {
      return FramePresets.at(
        preset,
        Point2(
          box.topLeft.x - preset.margins.left,
          box.topLeft.y - preset.margins.top,
        ),
      );
    }
    if (_document.frames.isNotEmpty) {
      final page = framePageBox(_document.frames.values.last);
      return FramePresets.at(
        preset,
        Point2(page.bottomRight.x + FrameLayout.gap, page.topLeft.y),
      );
    }
    final area = visiblePage;
    return FramePresets.placed(
      preset,
      area == null
          ? Point2(preset.width / 2, preset.height / 2)
          : (area.topLeft + area.bottomRight) * 0.5,
    );
  }

  /// Everything no frame holds yet.
  _Parts _unframedParts(Document document) {
    final all = _allOf(document);
    final framed = <int>{};
    final framedTexts = <int>{};
    final framedArrows = <int>{};
    for (final id in document.frames.keys) {
      final held = _frameContents(document, id);
      framed.addAll(held.atoms);
      framedTexts.addAll(held.texts);
      framedArrows.addAll(held.arrows);
    }
    return (
      atoms: all.atoms.difference(framed),
      texts: all.texts.difference(framedTexts),
      arrows: all.arrows.difference(framedArrows),
    );
  }

  /// Replaces frame [frameId] with [frame], as its popup's fields, cut
  /// toggle and Turn do, in one undo step.
  void updateFrame(int frameId, Frame frame) {
    if (!_document.frames.containsKey(frameId)) return;
    final before = _document;
    _document = _document.replaceFrame(frameId, frame);
    _recordChangeFrom(before);
  }

  void deleteFrame(int frameId) {
    if (!_document.frames.containsKey(frameId)) return;
    final before = _document;
    _document = _document.removeFrame(frameId);
    _selectedFrames = _selectedFrames.difference({frameId});
    _clearHover();
    _recordChangeFrom(before);
  }

  /// What frame [frameId] holds: the structures, free texts and arrows
  /// whose middles lie inside the edge exports cut at, with their groups.
  _Parts _frameContents(Document document, int frameId) {
    final box = frameCutBox(document.frames[frameId]!);
    final molecule = document.molecule;
    final atoms = <int>{};
    final seen = <int>{};
    for (final id in molecule.atoms.keys) {
      if (!seen.add(id)) continue;
      final structure = _structureOf(molecule, id);
      seen.addAll(structure);
      final bounds = _boundsOf(document, (
        atoms: structure,
        texts: const {},
        arrows: const {},
      ))!;
      if (boxContains(box, (bounds.topLeft + bounds.bottomRight) * 0.5)) {
        atoms.addAll(structure);
      }
    }
    final texts = <int>{};
    for (final id in document.texts.keys) {
      final bounds = _boundsOf(document, (
        atoms: const {},
        texts: {id},
        arrows: const {},
      ))!;
      if (boxContains(box, (bounds.topLeft + bounds.bottomRight) * 0.5)) {
        texts.add(id);
      }
    }
    final arrows = {
      for (final MapEntry(key: id, value: arrow) in document.arrows.entries)
        if (boxContains(box, modelToPage((arrow.tail + arrow.head) * 0.5)))
          id,
    };
    return _withGroups(document, (atoms: atoms, texts: texts, arrows: arrows));
  }

  /// [document] with the frames [frameIds] moved by [move], as the
  /// selection moves.
  static Document _withFramesMoved(
    Document document,
    Iterable<int> frameIds,
    Point2 Function(Point2) move,
  ) {
    var moved = document;
    for (final id in frameIds) {
      final frame = moved.frames[id]!;
      moved = moved.replaceFrame(
        id,
        frame.copyWith(topLeft: move(frame.topLeft)),
      );
    }
    return moved;
  }

  /// The handle of frame [frameId] within reach of [pagePosition], or null.
  FrameHandle? frameHandleOf(int frameId, Point2 pagePosition) {
    final frame = _document.frames[frameId];
    return frame == null
        ? null
        : frameHandleAt(frame, pagePosition, view.handleScale);
  }

  /// Starts dragging [handle] of frame [frameId], which resizes it.
  void startResizingFrame(int frameId, FrameHandle handle) {
    if (!_document.frames.containsKey(frameId)) return;
    cancelPreview();
    _preview = _FrameResize(_document, frameId, handle);
  }

  /// Resizes the frame so the handle follows the pointer at
  /// [pagePosition], snapping to named page sizes within
  /// [FrameLayout.snapPixels] on screen unless Shift is held.
  void resizeFrame(Point2 pagePosition) {
    if (_preview case _FrameResize(:final before, :final frameId, :final handle)) {
      _document = before.replaceFrame(
        frameId,
        frameResized(
          before.frames[frameId]!,
          handle,
          pagePosition,
          snapDistance: _snapDistance,
        ),
      );
    }
  }

  /// How near a dragged edge or margin snaps, in points: a fixed distance
  /// on screen, or nothing with Shift.
  double get _snapDistance =>
      snaps ? FrameLayout.snapPixels / view.pixelsPerPoint : 0;

  /// The margin of a frame whose dashed line is at [pagePosition], or
  /// null. The frame drawn last wins.
  ({int frameId, FrameSide side})? frameMarginUnder(Point2 pagePosition) {
    for (final MapEntry(key: id, value: frame)
        in _document.frames.entries.toList().reversed) {
      if (frameMarginAt(frame, pagePosition) case final side?) {
        return (frameId: id, side: side);
      }
    }
    return null;
  }

  /// Starts dragging frame [frameId]'s margin on [side].
  void startDraggingMargin(int frameId, FrameSide side) {
    if (!_document.frames.containsKey(frameId)) return;
    cancelPreview();
    _preview = _MarginDrag(_document, frameId, side);
  }

  /// Moves the margin so its line follows the pointer at [pagePosition],
  /// snapping to common margins and the opposite one within
  /// [FrameLayout.snapPixels] on screen unless Shift is held.
  void dragMargin(Point2 pagePosition) {
    if (_preview case _MarginDrag(:final before, :final frameId, :final side)) {
      _document = before.replaceFrame(
        frameId,
        frameWithMarginDragged(
          before.frames[frameId]!,
          side,
          pagePosition,
          snapDistance: _snapDistance,
        ),
      );
    }
  }

  /// Starts editing frame [frameId] in the Frame Size dialog: changes
  /// shown with [previewFrame] make no undo steps until [finishPreview]
  /// keeps them all as one, or [cancelPreview] puts the frame back.
  void startEditingFrame(int frameId) {
    if (!_document.frames.containsKey(frameId)) return;
    cancelPreview();
    _preview = _FrameEdit(_document, frameId);
  }

  void previewFrame(Frame frame) {
    if (_preview case _FrameEdit(:final before, :final frameId)) {
      _document = before.replaceFrame(frameId, frame);
    }
  }

  /// Whether a preview is under way: a frame's handle or margin dragged,
  /// the Frame Size dialog open, or a cycle's handle dragged.
  bool get hasPreview => _preview != null;

  /// Keeps what the preview shows, in one undo step, or none if nothing
  /// changed, as when a handle is pressed and let go.
  void finishPreview() {
    final preview = _preview;
    _preview = null;
    if (preview == null) return;
    if (preview is _CycleResize && _sameDrawing(preview.before, _document)) {
      _document = preview.before;
    }
    _recordChangeFrom(preview.before);
  }

  /// Puts the drawing back as it was before the preview. Undo, redo and
  /// Delete do this first, so what's only shown never gets into the
  /// history.
  void cancelPreview() {
    final preview = _preview;
    _preview = null;
    if (preview != null) _document = preview.before;
  }

  /// The bracket whose lines are at a point on the page, or null.
  int? bracketAt(Point2 pagePosition) =>
      bracketUnder(_document, pagePosition, metrics);

  /// The bracket under the current press, until the press turns into a
  /// drag, which moves what it encloses.
  int? get pressedBracketId {
    final gesture = _gesture;
    return gesture == null || gesture.isDragging ? null : gesture.bracketId;
  }

  /// The box around bracket [bracketId] on the page, for placing its popup.
  PageBox bracketBoundsOf(int bracketId) =>
      bracketFrame(_document, bracketId, metrics)!;

  /// Whether Add Brackets would add brackets: there's a selection with
  /// something to enclose besides texts at brackets.
  bool get canAddBrackets {
    if (_gesture != null) return false;
    final parts = _bracketableParts;
    return parts.atoms.isNotEmpty ||
        parts.texts.isNotEmpty ||
        parts.arrows.isNotEmpty;
  }

  /// The selection without texts at brackets, which stand outside them.
  _Parts get _bracketableParts {
    final selected = _selectedParts;
    return (
      atoms: selected.atoms,
      texts: {
        for (final id in selected.texts)
          if (_document.texts[id]!.onBracket == null) id,
      },
      arrows: selected.arrows,
    );
  }

  /// Puts square brackets around the selection, in one undo step: around
  /// the whole structures of its atoms when each is selected whole, so
  /// atoms drawn onto them later are enclosed too, or else around just the
  /// selected atoms, such as a polymer's repeating unit. When brackets
  /// around just that are there already, it turns them into the next
  /// shape instead, square to round to curly and back, so clicking again
  /// adds no second pair. The selection stays. Returns whether it changed
  /// anything.
  bool addBrackets() {
    if (!canAddBrackets) return false;
    final parts = _bracketableParts;
    final before = _document;
    final (document, id) = _document.addBracket(
      Bracket(
        atoms: parts.atoms,
        texts: parts.texts,
        arrows: parts.arrows,
        wholeStructures:
            _wholeStructures(_molecule, parts.atoms).length ==
            parts.atoms.length,
      ),
    );
    final enclosed = bracketItems(document, id);
    for (final MapEntry(key: existingId, value: bracket)
        in _document.brackets.entries) {
      final items = bracketItems(_document, existingId);
      if (_sameSet(items.atoms, enclosed.atoms) &&
          _sameSet(items.texts, enclosed.texts) &&
          _sameSet(items.arrows, enclosed.arrows)) {
        setBracketKind(existingId, _nextBracketKind[bracket.kind]!);
        return true;
      }
    }
    _document = document;
    _recordChangeFrom(before);
    return true;
  }

  static bool _sameSet(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);

  static const _nextBracketKind = {
    BracketKind.square: BracketKind.round,
    BracketKind.round: BracketKind.curly,
    BracketKind.curly: BracketKind.square,
  };

  void setBracketKind(int bracketId, BracketKind kind) {
    final bracket = _document.brackets[bracketId];
    if (bracket == null || bracket.kind == kind) return;
    final before = _document;
    _document = _document.replaceBracket(
      bracketId,
      bracket.copyWith(kind: kind),
    );
    _recordChangeFrom(before);
  }

  /// Whether bracket [bracketId] has a ‡ at its corner, marking what it
  /// encloses as a transition state.
  bool isTransitionState(int bracketId) =>
      transitionStateMarkOf(_document, bracketId) != null;

  /// Marks what bracket [bracketId] encloses as a transition state with a
  /// ‡ at its top corner, or takes the ‡ away, in one undo step.
  void toggleTransitionState(int bracketId) {
    final frame = bracketFrame(_document, bracketId, metrics);
    if (frame == null) return;
    final before = _document;
    if (transitionStateMarkOf(_document, bracketId) case final id?) {
      _document = _document.removeText(id);
    } else {
      // At the top end, so the layout puts it at the top corner.
      final (document, _) = _document.addText(
        TextItem(
          const [TextRun(transitionStateMark)],
          position: pageToModel(Point2(frame.bottomRight.x, frame.topLeft.y)),
          onBracket: bracketId,
        ),
      );
      _document = document;
    }
    _recordChangeFrom(before);
  }

  /// Adds [change] to the charge of what bracket [bracketId] encloses, in
  /// one undo step: the text at its corner that says it, such as − or 2+,
  /// is retyped, taken away at no charge, or added at the top corner after
  /// what stands there, such as a ‡. It's an ordinary text, as the ‡ is.
  void changeBracketCharge(int bracketId, int change) {
    final frame = bracketFrame(_document, bracketId, metrics);
    if (frame == null || change == 0) return;
    final before = _document;
    if (bracketChargeTextOf(_document, bracketId) case (
      final id,
      final charge,
    )?) {
      _document = charge + change == 0
          ? _document.removeText(id)
          : _document.replaceText(
              id,
              _document.texts[id]!.withRuns(
                bracketChargeRuns(charge + change),
              ),
            );
    } else {
      // Right of the others, as the row keeps the order they stand in.
      var right = frame.bottomRight.x;
      for (final MapEntry(key: id, value: text) in _document.texts.entries) {
        if (text.onBracket != bracketId) continue;
        right = math.max(right, metrics.textBox(id, text).$2.x);
      }
      final (document, _) = _document.addText(
        TextItem(
          bracketChargeRuns(change),
          position: pageToModel(
            Point2(right + AcsStyle.fontSize, frame.topLeft.y),
          ),
          onBracket: bracketId,
        ),
      );
      _document = document;
    }
    if (!_document.texts.containsKey(_hoveredTextId)) _hoveredTextId = null;
    _recordChangeFrom(before);
  }

  /// Deletes bracket [bracketId] with the texts at its corners, leaving
  /// what it enclosed.
  void deleteBracket(int bracketId) {
    if (!_document.brackets.containsKey(bracketId)) return;
    final before = _document;
    _document = _document.removeBracket(bracketId);
    _clearHover();
    _recordChangeFrom(before);
  }

  /// The warnings shown, including problems caused by the bond being
  /// drawn, matching [drawing] (see [_shownIn]).
  List<AtomWarning> get warnings {
    final pending = _pendingDocument();
    return _warningsOf(pending, shows: _shownIn(pending));
  }

  /// The molecule's warnings and those of the legend's definitions and
  /// formula captions, as far as [shows], or else [showWarnings],
  /// [showExportWarnings] and the hold on unfinished ones, show them.
  List<AtomWarning> _warningsOf(
    Document document, {
    bool Function(AtomWarning)? shows,
  }) => _allWarningsOf(document).where(shows ?? _shows).toList();

  List<AtomWarning> _allWarningsOf(Document document) => _allWarnings.of(
    document,
    spanWidth,
    () => List.unmodifiable([
      ...findWarnings(
        document.molecule,
        defined: readLegend(document, spanWidth).labels,
      ),
      ...legendWarnings(document, spanWidth),
      ...formulaWarnings(document),
    ]),
  );

  static final _allWarnings =
      LayoutCache<Document, SpanWidth, List<AtomWarning>>();

  /// How SMILES and molfile exports differ from the drawing, for Export As,
  /// even while the canvas doesn't show it.
  List<String> get exportWarnings {
    final (:molecule, :leftOpen) = fillInDefinitions(_document, spanWidth);
    return [
      ?definitionsLeftOpenNote(leftOpen),
      for (final warning in findWarnings(molecule, defined: legend.labels))
        if (warning.aboutExports || warning.lostInExports) warning.message,
      for (final warning in legendWarnings(_document, spanWidth))
        if (warning.aboutExports) warning.message,
      ?partialBondsLeftOut(molecule)?.message,
      ?dashedLinesLeftOut(molecule)?.message,
      ?depthBondsMadePlain(molecule)?.message,
    ];
  }

  /// The warnings whose highlight is under the pointer, the atom's or
  /// text's own or those that highlight the bond, with the atom's position or the point
  /// below the bond on the page ([pageBelowBond]), and the top of what they
  /// belong to, for a card that has to go above it. Null when there are
  /// none, while warnings are off and while the pointer is pressed.
  ({List<AtomWarning> warnings, Point2 anchor, double top, bool onAtom})?
  get hoveredWarnings {
    final atomId = _hoveredAtomId;
    final bondId = _hoveredBondId;
    final textId = _hoveredTextId;
    if (_gesture != null) return null;
    if (textId != null) {
      final warnings = [
        for (final warning in _warningsOf(_document))
          if (warning.textId == textId) warning,
      ];
      if (warnings.isEmpty) return null;
      final (topLeft, bottomRight) = metrics.textBox(
        textId,
        _document.texts[textId]!,
      );
      return (
        warnings: warnings,
        anchor: Point2((topLeft.x + bottomRight.x) / 2, bottomRight.y),
        top: topLeft.y,
        onAtom: false,
      );
    }
    if (atomId == null && bondId == null) return null;
    final warnings = [
      for (final warning in _warningsOf(_document))
        if (warning.textId == null &&
            (warning.bondIds.isEmpty
                ? warning.atomId == atomId
                : warning.bondIds.contains(bondId)))
          warning,
    ];
    if (warnings.isEmpty) return null;
    return (
      warnings: warnings,
      anchor: atomId != null ? pagePositionOf(atomId) : pageBelowBond(bondId!),
      top: atomId != null ? pagePositionOf(atomId).y : pageTopOfBond(bondId!),
      onAtom: atomId != null,
    );
  }

  bool get hasPress => _gesture != null;

  bool get isDragging => _gesture?.isDragging ?? false;

  /// Whether a drag from empty space is selecting what's inside its
  /// rectangle, which snaps nothing.
  bool get isSelectingByRectangle => _selectionBox != null;

  /// The atom under the current press, until the press turns into a drag.
  int? get pressedAtomId {
    final gesture = _gesture;
    return gesture == null || gesture.isDragging ? null : gesture.atomId;
  }

  /// The text under the current press, until the press turns into a drag,
  /// which moves it.
  int? get pressedTextId {
    final gesture = _gesture;
    return gesture == null || gesture.isDragging ? null : gesture.textId;
  }

  /// The bond under the current press, until the press turns into a drag.
  /// Moving away from an unselected bond ends the press.
  int? get pressedBondId {
    final gesture = _gesture;
    return gesture == null || gesture.isDragging ? null : gesture.bondId;
  }

  /// The atom whose charge is under the current press, until the press
  /// turns into a drag, which turns the charge around it.
  int? get pressedChargeAtomId {
    final gesture = _gesture;
    return gesture == null || gesture.isDragging ? null : gesture.chargeAtomId;
  }

  /// The electron pair or radical electron under the current press, until
  /// the press turns into a drag, which turns it around its atom.
  ElectronMarkRef? get pressedElectronMark {
    final gesture = _gesture;
    return gesture == null || gesture.isDragging ? null : gesture.electronMark;
  }

  /// Whether a click with the current press is about the selection: it only
  /// clears it, or, on its rotation handle, does nothing. Such a click opens
  /// no popup.
  bool get pressActsOnSelection {
    final gesture = _gesture;
    return gesture != null &&
        (gesture.clearedSelection ||
            gesture.extending ||
            gesture.kind != _PressKind.item);
  }

  /// Whether the current press is on empty canvas, outside the selection,
  /// where holding it still opens the popup with Paste.
  bool get pressIsOnEmptyCanvas {
    final gesture = _gesture;
    return gesture != null &&
        gesture.kind == _PressKind.item &&
        gesture.pressesNothing &&
        !gesture.extending;
  }

  /// Whether [pagePosition] is on the selection, its handle or empty space
  /// inside its box.
  bool isOnSelection(Point2 pagePosition) =>
      _selectionPartAt(pagePosition, _itemAt(pagePosition)) !=
      SelectionPart.none;

  /// Tracks the atom or bond under a pointer that isn't pressed, or none for
  /// null. Returns whether that changed.
  bool hover(Point2? pagePosition) {
    final rubbed = _rubTo(pagePosition);
    int? atomId;
    int? bondId;
    int? textId;
    int? arrowId;
    int? bracketId;
    int? frameId;
    ArrowEnd? arrowEnd;
    int? chargeAtomId;
    ElectronMarkRef? electronMark;
    _hoverPosition = pagePosition;
    List<int>? ring;
    ReactionCycle? cycle;
    var part = SelectionPart.none;
    if (pagePosition != null && _gesture == null) {
      final item = _itemAt(pagePosition);
      atomId = item.atomId;
      bondId = item.bondId;
      textId = item.textId;
      arrowId = item.arrowId;
      bracketId = item.bracketId;
      frameId = item.frameId;
      arrowEnd = item.arrowEnd;
      chargeAtomId = item.chargeAtomId;
      electronMark = item.electronMark;
      part = _selectionPartAt(pagePosition, item);
      if (part == SelectionPart.rotationHandle) {
        atomId = null;
        bondId = null;
        textId = null;
        arrowId = null;
        bracketId = null;
        frameId = null;
        arrowEnd = null;
        chargeAtomId = null;
        electronMark = null;
      } else if ((part == SelectionPart.none || _lightSelection) &&
          item.isNothing) {
        // Inside a selection, a click only clears it, so the ring's popup
        // isn't offered there, unless it's light.
        ring = ringAt(_molecule, pageToModel(pagePosition));
        if (ring == null) cycle = _cycleAt(pagePosition);
      }
    }
    if (atomId == _hoveredAtomId &&
        bondId == _hoveredBondId &&
        textId == _hoveredTextId &&
        arrowId == _hoveredArrowId &&
        bracketId == _hoveredBracketId &&
        frameId == _hoveredFrameId &&
        arrowEnd == _hoveredArrowEnd &&
        chargeAtomId == _hoveredChargeAtomId &&
        electronMark == _hoveredElectronMark &&
        part == _hoveredSelectionPart &&
        _sameRing(ring, _hoveredRing) &&
        cycle == _hoveredCycle) {
      return rubbed;
    }
    _hoveredSelectionPart = part;
    _hoveredAtomId = atomId;
    _hoveredBondId = bondId;
    _hoveredTextId = textId;
    _hoveredArrowId = arrowId;
    _hoveredBracketId = bracketId;
    _hoveredFrameId = frameId;
    _hoveredArrowEnd = arrowEnd;
    _hoveredChargeAtomId = chargeAtomId;
    _hoveredElectronMark = electronMark;
    _hoveredRing = ring;
    _hoveredCycle = cycle;
    return true;
  }

  static bool _sameRing(List<int>? a, List<int>? b) => a == null || b == null
      ? a == b
      : a.length == b.length && a.toSet().containsAll(b);

  /// The atoms of the ring whose inside is at a point on the page, away
  /// from its atoms and bonds, or null.
  List<int>? ringInsideAt(Point2 pagePosition) {
    if (!_itemAt(pagePosition).isNothing) return null;
    return ringAt(_molecule, pageToModel(pagePosition));
  }

  /// The reaction cycle whose band is at a point on the page, away from
  /// everything drawn and from the insides of rings, which keep their own
  /// popup, or null.
  ReactionCycle? cycleBandAt(Point2 pagePosition) {
    if (!_itemAt(pagePosition).isNothing) return null;
    if (ringAt(_molecule, pageToModel(pagePosition)) != null) return null;
    return _cycleAt(pagePosition);
  }

  ReactionCycle? _cycleAt(Point2 pagePosition) {
    if (_document.arrows.length < 2) return null;
    final cycles = reactionCycles(_document);
    if (cycles.isEmpty) return null;
    return cycleWithBandAt(_document, cycles, pagePosition, metrics);
  }

  /// What Select in [cycle]'s popup selects: its members, structures
  /// whole, and its arrows.
  ({Set<int> atoms, Set<int> texts, Set<int> arrows}) cycleItems(
    ReactionCycle cycle,
  ) => (
    atoms: {
      for (final ref in cycle.members)
        if (ref.atomId case final atomId?
            when _molecule.atoms.containsKey(atomId))
          ...structureOf(_molecule, atomId),
    },
    texts: {for (final ref in cycle.members) ?ref.textId},
    arrows: {...cycle.arrows},
  );

  /// Whether [cycle] is still in the drawing, as undo can take it apart.
  bool isCycle(ReactionCycle cycle) =>
      reactionCycles(_document).contains(cycle);

  /// Whether Make Round would change [cycle].
  bool canMakeRound(ReactionCycle cycle) =>
      _gesture == null &&
      _preview == null &&
      !identical(_rounded(_document, cycle), _document);

  /// Places [cycle]'s members evenly on a circle, in the order of its
  /// arrows, and makes its arrows arcs of that circle between them, in one
  /// undo step ([roundPlacement]). Members keep their orientation, and what
  /// belongs to them follows. Returns whether anything changed.
  bool makeRound(ReactionCycle cycle) {
    if (_gesture != null || _preview != null) return false;
    final before = _document;
    final rounded = _rounded(_document, cycle);
    if (identical(rounded, before)) return false;
    _document = rounded;
    _recordChangeFrom(before);
    return !identical(before, _document);
  }

  /// [document] with [cycle] made round, on a circle of [radius] when
  /// given, and laid out, or [document] itself when it's that already or
  /// can't be made so.
  Document _rounded(
    Document document,
    ReactionCycle cycle, {
    double? radius,
  }) {
    if (!reactionCycles(document).contains(cycle)) return document;
    final placement = roundPlacement(
      document,
      cycle,
      metrics,
      radius: radius,
    );
    if (placement == null) return document;
    var result = document;
    for (final (i, ref) in cycle.members.indexed) {
      final item = joinedItem(result, ref, metrics)!;
      final shift =
          pageToModel(placement.middles[i]) - pageToModel(item.middle);
      if (shift.length < 1e-12) continue;
      final parts = switch (ref.atomId) {
        final atomId? => (
          atoms: structureOf(document.molecule, atomId),
          texts: <int>{},
          arrows: <int>{},
        ),
        null => (atoms: <int>{}, texts: {ref.textId!}, arrows: <int>{}),
      };
      result = _transformed(result, parts, (point) => point + shift, 0);
    }
    // Other cycles running through the branches of arrows made arcs
    // here, and what those branches join, with the junction they meet at
    // and the way the curve runs there, so they move and turn with it,
    // keeping the branches' shape.
    final carriedAlong =
        <
          ({
            int arrow,
            bool out,
            Point2 junction,
            Point2 direction,
            List<ItemRef> members,
          })
        >[];
    final cycles = reactionCycles(document);
    for (final (i, id) in cycle.arrows.indexed) {
      if (!cycle.steps[i].alongCurve) continue;
      final arrow = document.arrows[id]!;
      if (!arrow.isBranched) continue;
      for (final other in cycles) {
        if (other == cycle) continue;
        final j = other.arrows.indexOf(id);
        if (j < 0 || other.steps[j].alongCurve) continue;
        final out = !other.steps[j].viaIn;
        final branch = out ? arrow.branchOut! : arrow.branchIn!;
        final frame = branchFrame(ArrowPath(arrow), branch);
        carriedAlong.add((
          arrow: id,
          out: out,
          junction: frame.junction,
          direction: frame.direction,
          members: [
            for (final ref in other.members)
              if (!cycle.members.contains(ref)) ref,
          ],
        ));
      }
      for (final (:out, :branch, path: _) in arrowBranches(arrow)) {
        final ref = switch (branch.joins) {
          ItemRef(:final atomId?)
              when document.molecule.atoms.containsKey(atomId) =>
            ItemRef.atom(
              structureOf(document.molecule, atomId).reduce(math.min),
            ),
          ItemRef(atomId: null) && final text => text,
          _ => null,
        };
        if (ref == null || cycle.members.contains(ref)) continue;
        final frame = branchFrame(ArrowPath(arrow), branch);
        carriedAlong.add((
          arrow: id,
          out: out,
          junction: frame.junction,
          direction: frame.direction,
          members: [ref],
        ));
      }
    }
    // The layout brings each branch's end to what it joins; here it's
    // made to run along the circle there. Coming in and going out through
    // both branches of one arrow, the circle runs through their junction
    // along the curve, so as arcs they lie on it.
    final centre =
        placement.middles.reduce((a, b) => a + b) *
        (1 / placement.middles.length);
    Document branchEndsBrought(Document document) {
      var result = document;
      for (final (i, id) in cycle.arrows.indexed) {
        final step = cycle.steps[i];
        final through = step.viaIn && step.viaOut;
        for (final (out, member) in [
          if (step.viaIn) (false, i),
          if (step.viaOut) (true, (i + 1) % cycle.length),
        ]) {
          final radial = placement.middles[member] - centre;
          result = withBranchEndAt(
            result,
            id,
            metrics,
            out: out,
            along: through
                ? null
                : Point2(-radial.y, radial.x).unit * placement.sweep.sign,
            arc: through,
          );
        }
      }
      return result;
    }

    // Captions follow first, as the arcs' ends keep clear of those they
    // cross, so a second Make Round finds nothing to change.
    result = laidOutAttachedTexts(branchEndsBrought(result), metrics);
    for (final (i, id) in cycle.arrows.indexed) {
      if (!cycle.steps[i].alongCurve) continue;
      final arrow = result.arrows[id]!;
      final arc = arcJoining(result, arrow, placement.sweep, metrics);
      if (arc != null) result = result.replaceArrow(id, arc);
    }
    final carried = <ItemRef>{};
    for (final joined in carriedAlong) {
      final arrow = result.arrows[joined.arrow]!;
      final branch = joined.out ? arrow.branchOut! : arrow.branchIn!;
      final frame = branchFrame(ArrowPath(arrow), branch);
      final turn = frame.direction.angle - joined.direction.angle;
      final (cos, sin) = (math.cos(turn), math.sin(turn));
      for (final ref in joined.members) {
        if (!carried.add(ref)) continue;
        final before = joinedItem(document, ref, metrics);
        final item = joinedItem(result, ref, metrics);
        if (before == null || item == null) continue;
        final v = before.middle - joined.junction;
        final to =
            frame.junction +
            Point2(cos * v.x - sin * v.y, sin * v.x + cos * v.y);
        final shift = pageToModel(to) - pageToModel(item.middle);
        if (shift.length < 1e-12) continue;
        final parts = switch (ref.atomId) {
          final atomId? => (
            atoms: structureOf(result.molecule, atomId),
            texts: <int>{},
            arrows: <int>{},
          ),
          null => (atoms: <int>{}, texts: {ref.textId!}, arrows: <int>{}),
        };
        result = _transformed(result, parts, (point) => point + shift, 0);
      }
    }
    // Again, once the members' captions have followed them.
    final laidOut = laidOutAttachedTexts(branchEndsBrought(result), metrics);
    return _sameDrawing(laidOut, document) ? document : laidOut;
  }

  /// The middle of [cycle]'s members and how far they stand from it, on
  /// the page, or null when one is gone.
  (Point2, double)? _circleOf(Document document, ReactionCycle cycle) {
    final middles = [
      for (final ref in cycle.members)
        if (joinedItem(document, ref, metrics) case final item?) item.middle,
    ];
    if (middles.length != cycle.length) return null;
    final centre = middles.reduce((a, b) => a + b) * (1 / middles.length);
    final radius =
        middles.map((m) => m.distanceTo(centre)).reduce((a, b) => a + b) /
        middles.length;
    return (centre, radius);
  }

  /// Where the handle that resizes round [cycle]'s circle is on the page:
  /// on the circle, straight out from its middle through [near], where
  /// its popup was opened in the band just inside it, so the handle is
  /// beside the click that opened it. Null when the cycle isn't round, as
  /// there's no circle to resize then.
  Point2? cycleRadiusHandle(ReactionCycle cycle, {required Point2 near}) {
    if (!isCycle(cycle) || canMakeRound(cycle)) return null;
    final circle = _circleOf(_document, cycle);
    if (circle == null) return null;
    final (centre, radius) = circle;
    final out = near - centre;
    if (out.length < 1e-9) return null;
    return centre + out.unit * radius;
  }

  /// Whether [pagePosition] is on [cycle]'s radius handle, placed by
  /// [near] as [cycleRadiusHandle] places it.
  bool isOnCycleRadiusHandle(
    ReactionCycle cycle,
    Point2 near,
    Point2 pagePosition,
  ) {
    final handle = cycleRadiusHandle(cycle, near: near);
    return handle != null &&
        handle.distanceTo(pagePosition) <= _arrowEndGrabRadius;
  }

  /// Starts resizing round [cycle]'s circle by its handle, placed by
  /// [near], pressed at [pagePosition].
  void startResizingCycle(
    ReactionCycle cycle,
    Point2 near,
    Point2 pagePosition,
  ) {
    final handle = cycleRadiusHandle(cycle, near: near);
    if (handle == null) return;
    cancelPreview();
    _preview = _CycleResize(_document, cycle, handle - pagePosition);
  }

  /// Resizes the circle so its handle follows the pointer at
  /// [pagePosition], in or out: the members keep their places round it,
  /// evenly spaced, and the arcs follow, never smaller than Make Round
  /// would let it be.
  void resizeCycle(Point2 pagePosition) {
    if (_preview case _CycleResize(:final before, :final cycle, :final grabbed)) {
      final circle = _circleOf(before, cycle);
      if (circle == null) return;
      final (centre, _) = circle;
      final radius = (pagePosition + grabbed).distanceTo(centre);
      _document = _rounded(before, cycle, radius: radius);
    }
  }

  /// Whether [a] and [b] draw the same within rounding: every atom, text
  /// and arrow where it was.
  static bool _sameDrawing(Document a, Document b) {
    bool near(Point2 p, Point2 q) => p.distanceTo(q) < 1e-6;
    if (a.molecule.atoms.length != b.molecule.atoms.length ||
        a.texts.length != b.texts.length ||
        a.arrows.length != b.arrows.length) {
      return false;
    }
    for (final MapEntry(key: id, value: atom) in a.molecule.atoms.entries) {
      final other = b.molecule.atoms[id];
      if (other == null || !near(atom.position, other.position)) return false;
    }
    for (final MapEntry(key: id, value: text) in a.texts.entries) {
      final other = b.texts[id];
      if (other == null || !near(text.position, other.position)) return false;
    }
    for (final MapEntry(key: id, value: arrow) in a.arrows.entries) {
      final other = b.arrows[id];
      if (other == null ||
          !near(arrow.tail, other.tail) ||
          !near(arrow.head, other.head) ||
          (arrow.tailAngle - other.tailAngle).abs() > 1e-6 ||
          (arrow.headAngle - other.headAngle).abs() > 1e-6 ||
          arrow.points.length != other.points.length ||
          arrow.branchOut != other.branchOut ||
          arrow.branchIn != other.branchIn) {
        return false;
      }
    }
    return true;
  }

  /// Whether [ring]'s double bonds can be moved round to another place. Not
  /// while it's drawn with a circle, which hides them.
  bool canRotateDoubleBonds(List<int> ring) =>
      isRing(_molecule, ring) &&
      !isRingCircled(ring) &&
      rotateDoubleBonds(_molecule, ring) != null;

  /// Whether [aromatiseRing] can make [ring] aromatic, as it is or with its
  /// double bonds arranged anew, by Hückel's rule.
  bool canAromatiseRing(List<int> ring) =>
      isRing(_molecule, ring) && aromatisedRing(_molecule, ring) != null;

  /// Whether [ring] is drawn with a circle instead of its double bonds.
  bool isRingCircled(List<int> ring) =>
      isRing(_molecule, ring) &&
      circledRings(
        _molecule,
        missingCharges: true,
      ).any((other) => _sameRing(other, ring));

  /// Makes [ring] aromatic, with alternating double bonds if it needs them,
  /// and draws it with a circle (see [aromatisedRing]). Rings fused with it
  /// stay as they are drawn.
  void aromatiseRing(List<int> ring) {
    if (!isRing(_molecule, ring)) return;
    final aromatised = aromatisedRing(_molecule, ring);
    if (aromatised == null) return;
    final before = _document;
    _molecule = aromatised;
    _recordChangeFrom(before);
  }

  /// Moves [ring]'s double bonds round, such as to benzene's other Kekulé
  /// structure. Returns whether they moved.
  bool rotateRingDoubleBonds(List<int> ring) {
    if (!isRing(_molecule, ring)) return false;
    final rotated = rotateDoubleBonds(_molecule, ring);
    if (rotated == null) return false;
    final before = _document;
    _molecule = rotated;
    _recordChangeFrom(before);
    return true;
  }

  /// The atom or bond at a point on the page, preferring charges, electron
  /// pairs and radical electrons, which count as their atom, and then
  /// atoms; both null for empty space.
  ({int? atomId, int? bondId}) itemAt(Point2 pagePosition) {
    final item = _itemAt(pagePosition);
    return (atomId: item.atomLikeId, bondId: item.bondId);
  }

  /// The charge, by its atom, or the electron pair or radical electron at a
  /// point on the page, where [itemAt] finds one; both null otherwise.
  ({int? chargeAtomId, ElectronMarkRef? electronMark}) markAt(
    Point2 pagePosition,
  ) {
    final item = _itemAt(pagePosition);
    return (chargeAtomId: item.chargeAtomId, electronMark: item.electronMark);
  }

  /// The box on the page of the charge of [chargeAtomId] or of the electron
  /// pair or radical electron [electronMark], as drawn, or null once it's
  /// gone.
  ({Point2 topLeft, Point2 bottomRight})? markBounds({
    int? chargeAtomId,
    ElectronMarkRef? electronMark,
  }) {
    final atomId = chargeAtomId ?? electronMark?.atomId;
    if (atomId == null || !_molecule.atoms.containsKey(atomId)) return null;
    final (:charge, :marks) = _marksOf(_molecule, atomId);
    if (chargeAtomId != null) {
      if (charge == null) return null;
      final shape = chargeShape(charge, spanWidth);
      return (topLeft: shape.topLeft, bottomRight: shape.bottomRight);
    }
    final index = electronMark!.index;
    if (marks == null || index >= marks.marks.length) return null;
    final shape = electronMarkShapes(marks, spanWidth)[index];
    return (topLeft: shape.topLeft, bottomRight: shape.bottomRight);
  }

  /// At most one of an atom, a bond, a text, a charge or an electron mark,
  /// a pair or a radical electron. A charge or mark right under the pointer
  /// wins over its atom, but the room around it, which makes the small mark
  /// easy to grab, only counts where there's no atom. Texts win over bonds,
  /// which they may be written across, and so do arrows and brackets.
  /// Frames come last, as everything is drawn over them.
  _Item _itemAt(Point2 pagePosition) {
    if (_markAt(pagePosition, HighlightLayout.padding) case final mark?) {
      return mark;
    }
    final position = pageToModel(pagePosition);
    if (_atomAt(position) case final id?) {
      return switch (_bondOverAtom(id, position, pagePosition)) {
        final bondId? => _Item(bondId: bondId),
        null => _Item(atomId: id),
      };
    }
    if (textAt(pagePosition) case final id?) return _Item(textId: id);
    if (_arrowAt(pagePosition) case (:final id, :final end)?) {
      return _Item(arrowId: id, arrowEnd: end);
    }
    if (bracketUnder(_document, pagePosition, metrics) case final id?) {
      return _Item(bracketId: id);
    }
    if (_markAt(pagePosition, _chargeGrabMargin) case final mark?) {
      return mark;
    }
    if (_bondAt(pagePosition) case final id?) return _Item(bondId: id);
    return _Item(frameId: frameUnder(_document, pagePosition));
  }

  static const _chargeGrabMargin =
      HighlightLayout.padding + AcsStyle.marginWidth;

  /// The length of the undo history when Delete or Backspace went down,
  /// while it's held, and where the pointer was last seen since.
  int? _rubbingBase;
  Point2? _rubbedFrom;

  /// While Delete or Backspace is held, [hover] deletes every atom, bond,
  /// charge, text and arrow the pointer passes over, like rubbing them out,
  /// in the undo step the key began, which [deleteHovered] may have started.
  /// Rings aren't rubbed out from inside, as passing through one would
  /// delete it all.
  void startRubbing() {
    _rubbingBase = _undoStack.length;
    _rubbedFrom = _hoverPosition;
  }

  void stopRubbing() {
    _rubbingBase = null;
    _rubbedFrom = null;
  }

  /// Rubs out what lies between where the pointer was and [pagePosition],
  /// checked every [_rubStep] points, as the pointer may skip over a bond
  /// between two events. Returns whether anything went.
  bool _rubTo(Point2? pagePosition) {
    final base = _rubbingBase;
    if (base == null || _gesture != null) return false;
    final from = _rubbedFrom ?? pagePosition;
    _rubbedFrom = pagePosition;
    if (from == null || pagePosition == null) return false;
    final distance = (pagePosition - from).length;
    final steps = math.max(1, (distance / _rubStep).ceil());
    var rubbed = false;
    for (var i = 1; i <= steps; i++) {
      final point = from + (pagePosition - from) * (i / steps);
      while (_rubAt(point)) {
        rubbed = true;
      }
    }
    if (_undoStack.length > base + 1) {
      _undoStack.removeRange(base + 1, _undoStack.length);
    }
    return rubbed;
  }

  static const _rubStep = 2.0;

  bool _rubAt(Point2 pagePosition) {
    final item = _itemAt(pagePosition);
    if (item.chargeAtomId case final atomId?) {
      setCharge(atomId, 0);
    } else if (item.electronMark case final mark?) {
      removeElectronMark(mark);
    } else if (item.atomId case final atomId?) {
      deleteAtom(atomId);
    } else if (item.textId case final textId?) {
      deleteText(textId);
    } else if (item.arrowId case final arrowId?) {
      deleteArrow(arrowId);
    } else if (item.bracketId case final bracketId?) {
      deleteBracket(bracketId);
    } else if (item.bondId case final bondId?) {
      deleteBond(bondId);
    } else if (item.frameId case final frameId?) {
      deleteFrame(frameId);
    } else {
      return false;
    }
    _dropLightSelection();
    return true;
  }

  /// Deletes the selection, or the atom, bond, charge or electron pair
  /// under the pointer, which wins over a light selection. Returns whether
  /// there was one.
  bool deleteHovered() {
    if (!_pointerWinsOverSelection && deleteSelection()) return true;
    _dropLightSelection();
    if (_hoveredTextId case final textId?) {
      deleteText(textId);
      return true;
    }
    if (_hoveredArrowId case final arrowId?) {
      deleteArrow(arrowId);
      return true;
    }
    if (_hoveredBracketId case final bracketId?) {
      deleteBracket(bracketId);
      return true;
    }
    if (_hoveredFrameId case final frameId?) {
      deleteFrame(frameId);
      return true;
    }
    if (_hoveredChargeAtomId case final atomId?) {
      setCharge(atomId, 0);
      _clearHover();
      return true;
    }
    if (_hoveredElectronMark case final mark?) {
      removeElectronMark(mark);
      _clearHover();
      return true;
    }
    if (_hoveredAtomId case final atomId?) {
      deleteAtom(atomId);
      return true;
    }
    if (_hoveredBondId case final bondId?) {
      deleteBond(bondId);
      return true;
    }
    if (_hoveredRing case final ring?) {
      deleteRing(ring);
      return true;
    }
    return false;
  }

  /// Changes the atom under the pointer to the element [symbol], as typing it
  /// as the atom's label would. Returns whether there was an atom.
  bool setHoveredElement(String symbol) {
    final atomId = _hoveredAtomLikeId;
    if (atomId == null) return false;
    _dropLightSelection();
    _setElement({atomId}, symbol);
    return true;
  }

  /// Changes every selected atom to the element [symbol], as typing it as
  /// each one's label would, in one undo step. Returns whether anything was
  /// selected.
  bool setSelectedElement(String symbol) {
    final ids = _pointerWinsOverSelection ? const <int>{} : selectedAtomIds;
    if (ids.isEmpty) return false;
    _setElement(ids, symbol);
    return true;
  }

  /// Whether the pointer is over an atom, its charge or one of its
  /// electron pairs or radical electrons.
  bool get isOverAtom => _hoveredAtomLikeId != null;

  /// The atom under the pointer itself, not counting its marks.
  int? get hoveredAtomId => _hoveredAtomId;

  /// Changes atom [atomId] to the element [symbol], as typing it as its
  /// label would, in one undo step. Returns whether the atom exists.
  bool setElementOf(int atomId, String symbol) {
    if (!_molecule.atoms.containsKey(atomId)) return false;
    _dropLightSelection();
    _setElement({atomId}, symbol);
    return true;
  }

  /// The atom under the pointer, or the one whose charge, electron pair or
  /// radical electron is, which count as it for keys and popups.
  int? get _hoveredAtomLikeId =>
      _hoveredAtomId ?? _hoveredChargeAtomId ?? _hoveredElectronMark?.atomId;

  /// Whether [setSelectedElement] or [setHoveredElement] would change any
  /// atom now.
  bool get hasElementTarget =>
      (!_pointerWinsOverSelection && selectedAtomIds.isNotEmpty) ||
      _hoveredAtomLikeId != null;

  /// Replaces the last element key's change with the label [label], such as
  /// Br after B, in its undo step, if nothing else has changed since and it
  /// changed the atoms that [setSelectedElement] or [setHoveredElement]
  /// would change now. Returns whether it did.
  bool combineElement(String label) {
    final step = _elementStep;
    final hovered = _hoveredAtomLikeId;
    final selected = _pointerWinsOverSelection
        ? const <int>{}
        : selectedAtomIds;
    final ids = selected.isNotEmpty ? selected : {?hovered};
    if (step == null ||
        !identical(step.after, _document) ||
        ids.length != step.atomIds.length ||
        !ids.containsAll(step.atomIds)) {
      return false;
    }
    if (!identical(step.before, step.after)) {
      if (_undoStack.isEmpty || !identical(_undoStack.last, step.before)) {
        return false;
      }
      _undoStack.removeLast();
    }
    _document = step.before;
    _setElement(ids, label);
    return true;
  }

  void _setElement(Set<int> ids, String label) {
    final before = _document;
    for (final id in ids) {
      _applyLabel(id, label, keepCharge: true);
    }
    _recordChangeFrom(before);
    _elementStep = (atomIds: ids, before: before, after: _document);
  }

  /// The atoms the last element key changed, and the drawing before and
  /// after, so [combineElement] can make a two-letter label of it.
  ({Set<int> atomIds, Document before, Document after})? _elementStep;

  /// Adds [change] to the charge of the atom under the pointer, or of the
  /// charge under it, or else to the charge at the corner of the bracket
  /// under it, or whose charge is under it. Returns whether there was one.
  bool changeHoveredCharge(int change) {
    final atomId = _hoveredAtomLikeId;
    if (atomId == null) {
      final text = _document.texts[_hoveredTextId];
      final bracketId = text != null && bracketChargeOf(text) != null
          ? text.onBracket
          : _hoveredBracketId;
      if (bracketId == null || _gesture != null) return false;
      _dropLightSelection();
      changeBracketCharge(bracketId, change);
      return true;
    }
    _dropLightSelection();
    setCharge(atomId, _molecule.atoms[atomId]!.charge + change);
    if (_molecule.atoms[atomId]!.charge == 0) _hoveredChargeAtomId = null;
    return true;
  }

  /// Adds an electron pair to the atom under the pointer, or to the one
  /// whose charge, electron pair or radical electron is under it. Returns
  /// whether there was one.
  bool addHoveredElectronPair() {
    final atomId = _hoveredAtomLikeId;
    if (atomId == null) return false;
    _dropLightSelection();
    addElectronPair(atomId);
    return true;
  }

  /// Adds an electron pair beside [atomId], placed by itself in the open
  /// angles between its bonds and the pairs it has.
  void addElectronPair(int atomId) {
    if (!_molecule.atoms.containsKey(atomId)) return;
    final before = _document;
    _molecule = _withElectronPairs(_molecule, atomId, (pairs) => [
      ...pairs,
      const ElectronPair(),
    ]);
    _recordChangeFrom(before);
  }

  /// Takes pair [index] off [atomId].
  void removeElectronPair(int atomId, int index) {
    final pairs = _molecule.atoms[atomId]?.electronPairs.length ?? 0;
    if (index < 0 || index >= pairs) return;
    final before = _document;
    _molecule = _withElectronPairs(_molecule, atomId, (pairs) => [
      for (final (i, pair) in pairs.indexed)
        if (i != index) pair,
    ]);
    _recordChangeFrom(before);
  }

  static Molecule _withElectronPairs(
    Molecule molecule,
    int atomId,
    List<ElectronPair> Function(List<ElectronPair> pairs) change,
  ) {
    final atom = molecule.atoms[atomId]!;
    return molecule.replaceAtom(
      atomId,
      _copyAtom(
        atom,
        chargeAngle: atom.chargeAngle,
        electronPairs: change(atom.electronPairs),
      ),
    );
  }

  /// Adds a radical electron to the atom under the pointer, or to the one
  /// whose charge, electron pair or radical electron is under it, as
  /// [addRadical]. Returns whether there was one.
  bool addHoveredRadical() {
    final atomId = _hoveredAtomLikeId;
    if (atomId == null) return false;
    _dropLightSelection();
    addRadical(atomId);
    return true;
  }

  /// Gives [atomId] a radical electron, a dot placed by itself in the open
  /// angles between its bonds: one makes the atom a doublet, a second a
  /// triplet, and a triplet stays as it is.
  void addRadical(int atomId) {
    if (!_molecule.atoms.containsKey(atomId)) return;
    final before = _document;
    _molecule = _withOneMoreElectron(_molecule, atomId);
    _recordChangeFrom(before);
  }

  static Molecule _withOneMoreElectron(Molecule molecule, int atomId) {
    final atom = molecule.atoms[atomId]!;
    final radical = switch (atom.radical) {
      Radical.none => Radical.doublet,
      Radical.doublet => Radical.triplet,
      Radical.singlet || Radical.triplet => atom.radical,
    };
    if (radical == atom.radical) return molecule;
    return _withRadical(molecule, atomId, radical, atom.radicalAngles);
  }

  /// Takes dot [index] of [atomId]'s radical away: a triplet becomes a
  /// doublet, keeping the other dot where it is, and a doublet, or a
  /// singlet, whose pair is one dot here, none.
  void removeRadicalElectron(int atomId, int index) {
    final atom = _molecule.atoms[atomId];
    if (atom == null || atom.radical == Radical.none) return;
    final dots = atom.radical == Radical.triplet ? 2 : 1;
    if (index < 0 || index >= dots) return;
    final before = _document;
    _molecule = _withRadical(
      _molecule,
      atomId,
      atom.radical == Radical.triplet ? Radical.doublet : Radical.none,
      [
        for (final (i, angle) in atom.radicalAngles.indexed)
          if (i != index) angle,
      ],
    );
    _recordChangeFrom(before);
  }

  /// Takes the electron pair or radical electron [mark] off its atom.
  void removeElectronMark(ElectronMarkRef mark) {
    final (:atomId, :index) = mark;
    final atom = _molecule.atoms[atomId];
    if (atom == null) return;
    final pairs = atom.electronPairs.length;
    if (index < pairs) {
      removeElectronPair(atomId, index);
    } else {
      removeRadicalElectron(atomId, index - pairs);
    }
  }

  /// An atom without a radical forgets where its dots were turned to.
  static Molecule _withRadical(
    Molecule molecule,
    int atomId,
    Radical radical,
    List<double?> angles,
  ) {
    final atom = molecule.atoms[atomId]!;
    return molecule.replaceAtom(
      atomId,
      _copyAtom(
        atom,
        chargeAngle: atom.chargeAngle,
        radical: radical,
        radicalAngles: radical == Radical.none ? const [] : angles,
      ),
    );
  }

  /// Hydrogens that aren't fixed follow the charge, as in CH₃ becoming CH₂⁺
  /// in a chain. A neutral atom forgets where its charge was turned to.
  void setCharge(int atomId, int charge) {
    if (!_molecule.atoms.containsKey(atomId)) return;
    final before = _document;
    _molecule = _withCharge(_molecule, atomId, charge);
    _recordChangeFrom(before);
  }

  static Molecule _withCharge(Molecule molecule, int atomId, int charge) {
    final atom = molecule.atoms[atomId]!;
    if (atom.charge == charge) return molecule;
    return molecule.replaceAtom(
      atomId,
      _copyAtom(
        atom,
        charge: charge,
        chargeAngle: charge == 0 ? null : atom.chargeAngle,
      ),
    );
  }

  /// Takes [chargeAngle] as given, so null forgets where the charge was
  /// turned to. Electron pairs, the radical and where its dots were turned
  /// to stay as they are unless [electronPairs], [radical] or
  /// [radicalAngles] says.
  static Atom _copyAtom(
    Atom atom, {
    int? charge,
    double? chargeAngle,
    Point2? position,
    List<ElectronPair>? electronPairs,
    Radical? radical,
    List<double?>? radicalAngles,
    bool? hydrogensFirst,
  }) => Atom(
    atom.element,
    position: position ?? atom.position,
    charge: charge ?? atom.charge,
    isotope: atom.isotope,
    radical: radical ?? atom.radical,
    explicitHydrogens: atom.explicitHydrogens,
    alias: atom.alias,
    chargeAngle: chargeAngle,
    electronPairs: electronPairs ?? atom.electronPairs,
    radicalAngles: radicalAngles ?? atom.radicalAngles,
    hydrogensFirst: hydrogensFirst ?? atom.hydrogensFirst,
  );

  /// Deletes an atom with its bonds. Neighbours left without bonds stay, for
  /// example as CH4, because they may be what the user wants to keep.
  void deleteAtom(int atomId) {
    if (!_molecule.atoms.containsKey(atomId)) return;
    final before = _document;
    _molecule = _molecule.removeAtom(atomId);
    _clearHover();
    _recordChangeFrom(before);
  }

  /// Deletes a bond. An end left as a lone unlabelled carbon goes too, so no
  /// stray CH4 appears where the bond was.
  void deleteBond(int bondId) {
    final bond = _molecule.bonds[bondId];
    if (bond == null) return;
    final before = _document;
    var molecule = _molecule.removeBond(bondId);
    for (final atomId in [bond.begin, bond.end]) {
      if (molecule.bondIdsOf(atomId).isEmpty &&
          _isPlainCarbon(molecule.atoms[atomId]!)) {
        molecule = molecule.removeAtom(atomId);
      }
    }
    _molecule = molecule;
    _clearHover();
    _recordChangeFrom(before);
  }

  /// Also makes a wedge, hash or wavy bond plain. [dashedLines] of a
  /// double or triple bond's lines are drawn dashed, as forming or breaking
  /// in a transition state.
  void setBondOrder(int bondId, BondOrder order, {int dashedLines = 0}) {
    if (!_molecule.bonds.containsKey(bondId)) return;
    final before = _document;
    _molecule = _withOrder(_molecule, bondId, order, dashedLines: dashedLines);
    _recordChangeFrom(before);
  }

  /// Makes a bond a single bond with [stereo]. Choosing the wedge, hash or
  /// perspective bond it already is turns it around, so its narrow end
  /// moves to the other atom; wavy and bold bonds look the same both ways,
  /// so they stay.
  void setBondStereo(int bondId, BondStereo stereo) {
    final bond = _molecule.bonds[bondId];
    if (bond == null) return;
    final unchanged = bond.order == BondOrder.single && bond.stereo == stereo;
    if (unchanged && !_hasDirection(stereo) && !bond.delocalised) return;
    final before = _document;
    _molecule = _molecule.replaceBond(
      bondId,
      unchanged
          ? Bond(bond.end, bond.begin, stereo: stereo)
          : Bond(bond.begin, bond.end, stereo: stereo),
    );
    _recordChangeFrom(before);
  }

  /// Whether [bondId] is drawn delocalised, in a ring with a circle or
  /// along a curve.
  bool isDelocalised(int bondId) =>
      _molecule.bonds[bondId]?.delocalised == true &&
      delocalisedBonds(_molecule).contains(bondId);

  /// Whether [bondId] is in a conjugated system, so [setDelocalised] can
  /// draw it delocalised.
  bool canDelocalise(int bondId) =>
      conjugatedBonds(_molecule).contains(bondId);

  /// Draws [bondId], and only it, delocalised, or as its order says again.
  void setDelocalised(int bondId, bool delocalised) =>
      _setDelocalised([bondId], delocalised);

  void _setDelocalised(Iterable<int> bondIds, bool delocalised) {
    final before = _document;
    _molecule = delocalised
        ? delocalise(_molecule, bondIds)
        : localise(_molecule, bondIds);
    _recordChangeFrom(before);
  }

  /// The selected bonds, both of whose atoms are selected, that are in a
  /// conjugated system.
  Set<int> get _selectedConjugatedBonds {
    final atoms = selectedAtomIds;
    if (atoms.length < 2) return const {};
    final conjugated = conjugatedBonds(_molecule);
    return {
      for (final id in conjugated)
        if (atoms.contains(_molecule.bonds[id]!.begin) &&
            atoms.contains(_molecule.bonds[id]!.end))
          id,
    };
  }

  /// Whether the selection holds conjugated bonds that aren't drawn
  /// delocalised yet, for Delocalise in its popup.
  bool get canDelocaliseSelection {
    if (_gesture != null) return false;
    final delocalised = delocalisedBonds(_molecule);
    return _selectedConjugatedBonds.any((id) => !delocalised.contains(id));
  }

  /// Whether the selection holds conjugated bonds, all drawn delocalised,
  /// so its popup marks its delocalised picture, which then localises them.
  bool get isSelectionDelocalised {
    final bonds = _selectedConjugatedBonds;
    return bonds.isNotEmpty && delocalisedBonds(_molecule).containsAll(bonds);
  }

  /// Draws the selection's conjugated bonds delocalised, in one undo step,
  /// or as their orders say again.
  void setSelectionDelocalised(bool delocalised) =>
      _setDelocalised(_selectedConjugatedBonds, delocalised);

  /// Whether [bondId] is a double bond drawn with its second line to one
  /// side, which [switchDoubleBondSide] can move to the other.
  bool canSwitchDoubleBondSide(int bondId) =>
      drawnDoubleBondSide(_molecule, bondId) != null;

  /// The next way to dash the lines of a double or triple bond that has
  /// dashed lines already, for choosing its picture in the popup again: a
  /// double bond's other line, and for a triple bond the other outer line,
  /// then both outer lines, then all three, then one again.
  void cycleDashedLines(int bondId) {
    final bond = _molecule.bonds[bondId];
    final side = dashedLineSide(_molecule, bondId);
    if (bond == null || side == null) return;
    final other = side == DoubleBondSide.left
        ? DoubleBondSide.right
        : DoubleBondSide.left;
    final (dashedLines, nextSide) = switch (bond) {
      Bond(order: BondOrder.double) => (1, other),
      Bond(dashedLines: 1, doubleBondSide: null) => (1, other),
      Bond(dashedLines: 1) => (2, null),
      Bond(dashedLines: 2) => (3, null),
      _ => (1, null),
    };
    final before = _document;
    _molecule = _molecule.replaceBond(
      bondId,
      Bond(
        bond.begin,
        bond.end,
        order: bond.order,
        doubleBondSide: nextSide,
        dashedLines: dashedLines,
      ),
    );
    _recordChangeFrom(before);
  }

  /// Moves a double bond's second line to the other side and keeps it there,
  /// even when the bonds around it change.
  void switchDoubleBondSide(int bondId) {
    final side = drawnDoubleBondSide(_molecule, bondId);
    if (side == null) return;
    final bond = _molecule.bonds[bondId]!;
    final before = _document;
    _molecule = _molecule.replaceBond(
      bondId,
      Bond(
        bond.begin,
        bond.end,
        order: bond.order,
        doubleBondSide: side == DoubleBondSide.left
            ? DoubleBondSide.right
            : DoubleBondSide.left,
        delocalised: bond.delocalised,
        dashedLines: bond.dashedLines,
      ),
    );
    _recordChangeFrom(before);
  }

  /// Whether a bond crossing [bondId] is drawn in front of it.
  bool canBringBondToFront(int bondId) =>
      _crossing(bondId, inFront: true).isNotEmpty;

  /// Whether [bondId] is drawn in front of a bond crossing it.
  bool canMoveBondToBack(int bondId) =>
      _crossing(bondId, inFront: false).isNotEmpty;

  Iterable<int> _crossing(int bondId, {required bool inFront}) {
    if (!_molecule.bonds.containsKey(bondId)) return const [];
    final ids = _molecule.bonds.keys.toList();
    final index = ids.indexOf(bondId);
    return [
      for (final (i, other) in ids.indexed)
        if (i != index &&
            (i > index) == inFront &&
            bondsCross(_molecule, bondId, other))
          other,
    ];
  }

  /// Draws [bondId] in front of every bond it crosses.
  void bringBondToFront(int bondId) {
    if (!canBringBondToFront(bondId)) return;
    final before = _document;
    _molecule = _molecule.moveBondToEnd(bondId);
    _recordChangeFrom(before);
  }

  /// Draws [bondId] behind every bond it crosses.
  void moveBondToBack(int bondId) {
    if (!canMoveBondToBack(bondId)) return;
    final before = _document;
    _molecule = _molecule.moveBondToStart(bondId);
    _recordChangeFrom(before);
  }

  Point2 pageMidpointOf(int bondId) {
    final bond = _molecule.bonds[bondId]!;
    final begin = _molecule.atoms[bond.begin]!.position;
    final end = _molecule.atoms[bond.end]!.position;
    return modelToPage(Point2((begin.x + end.x) / 2, (begin.y + end.y) / 2));
  }

  /// Below the middle of bond [bondId], level with its lower end, where
  /// popups and warnings for it go, so they don't cover a slanted bond.
  Point2 pageBelowBond(int bondId) {
    final bond = _molecule.bonds[bondId]!;
    final middle = pageMidpointOf(bondId);
    return Point2(
      middle.x,
      math.max(pagePositionOf(bond.begin).y, pagePositionOf(bond.end).y),
    );
  }

  /// The page y of bond [bondId]'s upper end, which popups and warnings
  /// for it keep clear of when they go above it.
  double pageTopOfBond(int bondId) {
    final bond = _molecule.bonds[bondId]!;
    return math.min(pagePositionOf(bond.begin).y, pagePositionOf(bond.end).y);
  }

  Point2 pagePositionOf(int atomId) =>
      modelToPage(_molecule.atoms[atomId]!.position);

  /// Where atom [atomId] is drawn on the page, also while a drag moves it.
  Point2 shownPagePositionOf(int atomId) => modelToPage(
    (_pendingDocument().molecule.atoms[atomId] ?? _molecule.atoms[atomId]!)
        .position,
  );

  /// Whether a press at [pagePosition] would be on atom [atomId], as while
  /// its label's popup is open, where pressing it drags it.
  bool isOnAtom(int atomId, Point2 pagePosition) =>
      _itemAt(pagePosition).atomId == atomId;

  /// Starts moving atom [atomId] alone from [pagePosition], as dragging a
  /// selection of only it would, for a drag while its label's popup is
  /// open. [move] and [release] go on with it, and the release drops it as
  /// a dropped selection, snapping and merging; it's selected meanwhile, so
  /// clear the selection after.
  void startMovingAtom(int atomId, Point2 pagePosition) {
    select(atoms: {atomId});
    press(pagePosition);
  }

  /// The part of the label centred on the atom: the element symbol, or the
  /// letter of free text that sits on it, such as the "C" of "COOH" with its
  /// bond on the left.
  String labelLead(int atomId) => fullLabel(_molecule, atomId).lead.text;

  /// The label as text that typing it would give the atom again, such as
  /// "C", "OMe" or "NH4+", even for atoms drawn without one: free text as
  /// it's kept, and an element's symbol with its mass number, and with its
  /// hydrogens only where they're fixed, as in "CH3" on a carbon with two
  /// bonds or "NH0", so editing shows that they are. Hydrogens the bonds
  /// imply are left out, as they change with the bonds, so a carbon in a
  /// chain reads "C" while it's drawn CH₂.
  String labelText(int atomId) => withCharge(
    _labelTextWithoutCharge(atomId),
    _molecule.atoms[atomId]!.charge,
  );

  String _labelTextWithoutCharge(int atomId) {
    final atom = _molecule.atoms[atomId]!;
    if (atom.alias case final alias?) return alias;
    final symbol = switch ((atom.element.symbol, atom.isotope)) {
      (final symbol, null) => symbol,
      ('H', 2) => 'D',
      ('H', 3) => 'T',
      (final symbol, final isotope) => '$isotope$symbol',
    };
    final hydrogens = switch (atom.explicitHydrogens) {
      null => '',
      1 => 'H',
      final count => 'H$count',
    };
    return atom.hydrogensFirst && hydrogens.isNotEmpty
        ? '$hydrogens$symbol'
        : '$symbol$hydrogens';
  }

  /// Changes an atom to match a typed label. An element, optionally with
  /// hydrogens and a charge, such as "O", "NH2" or "NH4+", replaces the
  /// element; hydrogens that match what it implies stay implicit, so they
  /// adjust when bonds change later. Any other text, such as "COOH", becomes
  /// the atom's alias and keeps its element for exports. A charge alone,
  /// such as "+", keeps the rest of the label. Text without a charge makes
  /// the atom neutral, because the label shows the charge for editing.
  /// [chargeChange] is added to the typed charge in the same undo step, for
  /// the charge buttons next to the label, [addElectronPair] adds a pair in
  /// it, for the electron pair button, and [addRadical] a radical electron,
  /// as [Editor.addRadical], for the radical button. Returns false, changing
  /// nothing, for empty text.
  bool setAtomLabel(
    int atomId,
    String text, {
    int chargeChange = 0,
    bool addElectronPair = false,
    bool addRadical = false,
  }) {
    final before = _document;
    final applied = _applyLabel(atomId, text);
    if (applied && chargeChange != 0) {
      final charge = _molecule.atoms[atomId]!.charge + chargeChange;
      _molecule = _withCharge(_molecule, atomId, charge);
    }
    if (applied && addElectronPair) {
      _molecule = _withElectronPairs(_molecule, atomId, (pairs) => [
        ...pairs,
        const ElectronPair(),
      ]);
    }
    if (applied && addRadical) {
      _molecule = _withOneMoreElectron(_molecule, atomId);
    }
    _recordChangeFrom(before);
    return applied;
  }

  /// Whether [text], typed as a label, names a group ChemKova knows, such
  /// as OMe or CH2OH, rather than an element or other free text. Typed on
  /// [atomId], Ac, Pr, Ts and Ar name the element when the atom is set to it.
  bool isGroupLabel(String text, {int? atomId}) {
    final typed = readLabel(text);
    final atom = atomId == null ? null : _molecule.atoms[atomId];
    return typed.rest.isNotEmpty &&
        parseAtomLabel(typed.rest) == null &&
        (atom == null || !_keepsElement(atom, typed.rest)) &&
        findAbbreviation(typed.rest, charge: typed.charge) != null;
  }

  /// Whether [label], such as Ac, stays the element [atom] already is,
  /// rather than becoming the group, as the atom's popup set it.
  static bool _keepsElement(Atom atom, String label) =>
      ambiguousLabels.containsKey(label) &&
      atom.alias == null &&
      atom.element.symbol == label;

  /// Sets whether [atomId], labelled with [label] such as Ac, is the group,
  /// acetyl, or the element, actinium, keeping its charge, in one undo step.
  void setLabelReading(int atomId, String label, {required bool element}) {
    final atom = _molecule.atoms[atomId];
    if (atom == null || !ambiguousLabels.containsKey(label)) return;
    // The reading it has already is nothing to undo.
    if (element ? _keepsElement(atom, label) : atom.alias == label) return;
    final before = _document;
    final molecule = _molecule;
    _molecule = _molecule.replaceAtom(
      atomId,
      element
          ? Atom(
              ChemicalElement.parse(label),
              position: atom.position,
              charge: atom.charge,
              radical: atom.radical,
              chargeAngle: atom.chargeAngle,
              electronPairs: atom.electronPairs,
              radicalAngles: atom.radicalAngles,
            )
          : Atom(
              atom.element,
              position: atom.position,
              charge: atom.charge,
              radical: atom.radical,
              alias: label,
              chargeAngle: atom.chargeAngle,
              electronPairs: atom.electronPairs,
              radicalAngles: atom.radicalAngles,
            ),
    );
    _molecule = _withRoomForLabel(molecule, _molecule, atomId);
    _recordChangeFrom(before);
  }

  /// A bond that goes off past a label's end, such as a link's in a chain,
  /// like CO2, starts at the label's far letter, so what comes after it
  /// moves along as the label grows or shrinks, keeping that bond's length
  /// and angle. A ring through the label can't move apart, so there the
  /// bond changes instead.
  ///
  /// Other bonds keep their atoms where they are. Only where too little of
  /// a bond would show, as level past the raised number of R¹² or the state
  /// of LₙPd⁽ᴵᴵ⁾ ([crowdedRoom]), what's beyond the bond moves out or in
  /// along it by as much as the label needs more or less that way than
  /// before.
  Molecule _withRoomForLabel(Molecule before, Molecule after, int atomId) {
    var result = after;
    final at = modelToPage(after.atoms[atomId]!.position);
    // Only while the far bond goes on past the far letter does it start
    // there ([goesPastFarLetter]), so only then does what's beyond it move
    // along: a steep one is drawn from the atom, and moved, it would only
    // be longer than the other bonds.
    if (farBond(before, atomId) case final bondId?) {
      final other = before.bonds[bondId]!.otherAtom(atomId);
      final offset = farLabelOffset(before, atomId, spanWidth);
      if (goesPastFarLetter(
        at,
        modelToPage(before.atoms[other]!.position),
        offset,
      )) {
        result = _movedBy(
          result,
          _beyond(result, atomId, other),
          Point2(-offset, 0),
        );
      }
    }
    if (farBond(result, atomId) case final bondId?) {
      final other = result.bonds[bondId]!.otherAtom(atomId);
      final offset = farLabelOffset(result, atomId, spanWidth);
      if (goesPastFarLetter(
        at,
        modelToPage(result.atoms[other]!.position) + Point2(offset, 0),
        offset,
      )) {
        result = _movedBy(
          result,
          _beyond(result, atomId, other),
          Point2(offset, 0),
        );
      }
    }
    final moves = <(Set<int>, Point2)>[];
    for (final bondId in after.bondIdsOf(atomId)) {
      final other = after.bonds[bondId]!.otherAtom(atomId);
      final towards = modelToPage(after.atoms[other]!.position) - at;
      if (towards.length == 0) continue;
      final crowded =
          crowdedRoom(after, bondId, atomId, towards, spanWidth) -
          crowdedRoom(before, bondId, atomId, towards, spanWidth);
      if (crowded.abs() < 1e-6) continue;
      // The smaller side moves, so an O typed at the end of Os=O moves
      // rather than the rest of OsO₄.
      final far = _beyond(after, atomId, other);
      final near = _beyond(after, other, atomId);
      if (near.isNotEmpty && (far.isEmpty || near.length < far.length)) {
        moves.add((near, towards.unit * -crowded));
      } else {
        moves.add((far, towards.unit * crowded));
      }
    }
    for (final (side, move) in moves) {
      result = _movedBy(result, side, move);
    }
    return result;
  }

  /// A bond drawn out from a label past its end, such as a second bond
  /// from COOH, starts at the label's far letter, as it would had it been
  /// there when the label was typed, so its new atom moves along and the
  /// bond keeps its length. Any other bond gets only what's missing for
  /// enough of it to show ([crowdedRoom]), and gives the bonds it mirrors,
  /// top to bottom or left to right, the same, so they come out alike
  /// whichever was drawn first.
  ///
  /// A bond drawn out the other way, off to the left of HOOC, turns the
  /// label round to COOH, as typed, which makes the bond it had its far
  /// bond: the label moves back by its far letter's offset with the new
  /// atom, so it reads on up to that bond instead of lying over it.
  Molecule _withRoomForNewBonds(Molecule before, Molecule after) {
    var result = after;
    for (final MapEntry(key: bondId, value: bond) in after.bonds.entries) {
      if (before.bonds.containsKey(bondId)) continue;
      for (final atomId in [bond.begin, bond.end]) {
        final other = bond.otherAtom(atomId);
        if (!before.atoms.containsKey(atomId) ||
            before.atoms.containsKey(other)) {
          continue;
        }
        final towards =
            modelToPage(result.atoms[other]!.position) -
            modelToPage(result.atoms[atomId]!.position);
        final shift = farBond(result, atomId) == bondId
            ? farLabelOffset(result, atomId, spanWidth)
            : 0.0;
        if (shift != 0 &&
            goesPastFarLetter(
              modelToPage(result.atoms[atomId]!.position),
              modelToPage(result.atoms[other]!.position) + Point2(shift, 0),
              shift,
            )) {
          result = _movedBy(
            result,
            _beyond(result, atomId, other),
            Point2(shift, 0),
          );
        }
        final crowded = crowdedRoom(
          result,
          bondId,
          atomId,
          towards,
          spanWidth,
        );
        if (crowded > 0) {
          result = _movedBy(
            result,
            _beyond(result, atomId, other),
            towards.unit * crowded,
          );
        }
        // A bond the new one mirrors gets the length both need, as the new
        // one does, so they come out alike whichever was drawn first.
        for (final partner in before.bondIdsOf(atomId)) {
          if (partner == bondId || !result.bonds.containsKey(partner)) continue;
          final end = result.bonds[partner]!.otherAtom(atomId);
          final way =
              modelToPage(result.atoms[end]!.position) -
              modelToPage(result.atoms[atomId]!.position);
          if (way.length == 0) continue;
          final more =
              crowdedRoom(result, partner, atomId, way, spanWidth) -
              crowdedRoom(before, partner, atomId, way, spanWidth);
          if (more < 1e-6) continue;
          result = _movedBy(
            result,
            _beyond(result, atomId, end),
            way.unit * more,
          );
        }
        // The new bond can turn the label round to read as typed, as HOOC
        // with a bond drawn off to its left turns to COOH, over the bond it
        // had. That bond now starts at the far letter, so the label moves
        // back with the new atom, as if drawn from the new atom on, and
        // what was beyond the old bond stays.
        final far = farBond(result, atomId);
        if (far == null ||
            far == bondId ||
            !before.bonds.containsKey(far) ||
            farBond(before, atomId) == far) {
          continue;
        }
        final onward = result.bonds[far]!.otherAtom(atomId);
        final offset = farLabelOffset(result, atomId, spanWidth);
        final side = _beyond(result, onward, atomId);
        if (offset != 0 &&
            side.isNotEmpty &&
            goesPastFarLetter(
              modelToPage(result.atoms[atomId]!.position),
              modelToPage(result.atoms[onward]!.position) + Point2(offset, 0),
              offset,
            )) {
          result = _movedBy(result, side, Point2(-offset, 0));
        }
      }
    }
    return result;
  }

  /// [after] with the bonds that stayed as they were given the room they
  /// need now that a bond beside them was moved, deleted or dragged there:
  /// bonds of a label that mirror each other are lengthened equally
  /// ([crowdedRoom]), so a bond gets longer when an atom is dragged to
  /// where its bond mirrors it, as when a bond is drawn there, and gives
  /// back what it got when the bond it mirrored goes. Only room a bond
  /// shows is taken away, so one drawn longer by hand isn't shortened
  /// further.
  Molecule _withRoomForMirrors(Molecule before, Molecule after) {
    if (identical(before, after)) return after;
    Point2? wayOf(Molecule molecule, Bond bond) {
      final begin = molecule.atoms[bond.begin];
      final end = molecule.atoms[bond.end];
      return begin == null || end == null
          ? null
          : end.position - begin.position;
    }

    String lettersOf(Molecule molecule, int id) {
      final letters = [
        for (final span in fullLabel(molecule, id).spans) ...span.text.split(''),
      ]..sort();
      return letters.join();
    }

    // A label that changed has made its own room ([_withRoomForLabel]).
    bool sameLabel(int id) {
      final was = before.atoms[id];
      final now = after.atoms[id]!;
      if (was == null) return false;
      if (identical(was, now)) return true;
      return was.alias == now.alias &&
          was.element == now.element &&
          was.charge == now.charge &&
          lettersOf(before, id) == lettersOf(after, id);
    }

    bool makesRoom(Atom atom) =>
        atom.alias != null || atom.element.symbol != 'C';
    final changed = <int, bool>{};
    bool changedAround(int id) => changed.putIfAbsent(id, () {
      final was = before.bondIdsOf(id);
      final now = after.bondIdsOf(id);
      if (was.length != now.length) return true;
      for (final bondId in now) {
        if (!before.bonds.containsKey(bondId)) return true;
        final from = wayOf(before, before.bonds[bondId]!);
        final to = wayOf(after, after.bonds[bondId]!);
        if (from == null || to == null || from.distanceTo(to) > 1e-9) {
          return true;
        }
      }
      return false;
    });

    var result = after;
    for (final MapEntry(key: bondId, value: bond) in after.bonds.entries) {
      final old = before.bonds[bondId];
      if (old == null || old.begin != bond.begin || old.end != bond.end) {
        continue;
      }
      // Bonds between bare carbons need no room, and a drag asks this with
      // every frame.
      if (!makesRoom(after.atoms[bond.begin]!) &&
          !makesRoom(after.atoms[bond.end]!)) {
        continue;
      }
      final from = wayOf(before, old);
      final to = wayOf(after, bond);
      if (from == null || to == null || from.distanceTo(to) > 1e-9) continue;
      if (!changedAround(bond.begin) && !changedAround(bond.end)) continue;
      if (!sameLabel(bond.begin) || !sameLabel(bond.end)) continue;
      final along =
          modelToPage(result.atoms[bond.end]!.position) -
          modelToPage(result.atoms[bond.begin]!.position);
      if (along.length == 0) continue;
      final needed = crowdedRoom(result, bondId, bond.begin, along, spanWidth);
      final more =
          needed - crowdedRoom(before, bondId, bond.begin, along, spanWidth);
      final by = more > 0
          ? more
          : -math.min(
              -more,
              math.max(0.0, along.length - AcsStyle.bondLength - needed),
            );
      if (by.abs() < 1e-6) continue;
      // The smaller side moves, as for a typed label.
      final far = _beyond(result, bond.begin, bond.end);
      final near = _beyond(result, bond.end, bond.begin);
      if (near.isNotEmpty && (far.isEmpty || near.length < far.length)) {
        result = _movedBy(result, near, along.unit * -by);
      } else if (far.isNotEmpty) {
        result = _movedBy(result, far, along.unit * by);
      }
    }
    return result;
  }

  /// [turned], [before] with [atoms] turned by the rotation handle, with
  /// the room labels make along their bonds ([_withRoomForLabel]) made again
  /// for the bonds' new directions, live while it's turned, so what's
  /// dropped is what was seen: a bond that starts at a label's far letter,
  /// as CO₂'s onward bond, starts there only while it goes on past it, and
  /// a bond past a metal's state or R¹²'s raised number gets the room it
  /// needs that way. Only the room a bond showed is taken away, so one drawn
  /// before labels made room isn't shortened.
  Molecule _withLabelRoomTurned(
    Molecule before,
    Molecule turned,
    Set<int> atoms,
    Point2 Function(Point2) move,
  ) {
    bool makesRoom(Atom atom) =>
        atom.alias != null || atom.element.symbol != 'C';
    final bondIds = [
      for (final MapEntry(key: id, value: bond) in before.bonds.entries)
        if (atoms.contains(bond.begin) &&
            atoms.contains(bond.end) &&
            (makesRoom(before.atoms[bond.begin]!) ||
                makesRoom(before.atoms[bond.end]!)))
          id,
    ];
    if (bondIds.isEmpty) return turned;
    final kept = _roomsShown[before];
    final shown = kept != null && kept.$1 == spanWidth
        ? kept.$2
        : (_roomsShown[before] = (spanWidth, <int, Point2>{})).$2;
    final bare = _withSidesMoved(turned, atoms, {
      for (final id in bondIds)
        id: () {
          final from = before.atoms[before.bonds[id]!.begin]!.position;
          final room = shown.putIfAbsent(
            id,
            () => pageShiftToModel(_labelRoomOf(before, id)),
          );
          return move(from) - move(from + room);
        }(),
    });
    return _withSidesMoved(bare, atoms, {
      for (final id in bondIds)
        id: pageShiftToModel(_labelRoomOf(bare, id, needed: true)),
    });
  }

  /// The room each bond of the molecule a turn starts from shows, in molfile
  /// units ([_labelRoomOf]), the same in every frame of the turn, kept with
  /// the label widths it was measured with.
  final _roomsShown = Expando<(SpanWidth, Map<int, Point2>)>();

  /// The room labels make along bond [bondId], from its begin to its end on
  /// the page: what it shows, or what it [needed] at its direction. A bond
  /// starting at a label's far letter has that letter's offset across, and
  /// any other the room [crowdedRoom] gives it, of which it
  /// shows what it's longer than the ACS length.
  Point2 _labelRoomOf(Molecule molecule, int bondId, {bool needed = false}) {
    final bond = molecule.bonds[bondId]!;
    final from = modelToPage(molecule.atoms[bond.begin]!.position);
    final to = modelToPage(molecule.atoms[bond.end]!.position);
    var room = const Point2(0, 0);
    for (final (atomId, at, other, sign) in [
      (bond.begin, from, to, 1.0),
      (bond.end, to, from, -1.0),
    ]) {
      if (farBond(molecule, atomId) != bondId) continue;
      final offset = farLabelOffset(molecule, atomId, spanWidth);
      final shifted = needed ? other + Point2(offset, 0) : other;
      if (goesPastFarLetter(at, shifted, offset)) {
        room = room + Point2(offset * sign, 0);
      }
    }
    final rest = needed ? to - from : to - from - room;
    if (rest.length == 0) return room;
    final along = crowdedRoom(molecule, bondId, bond.begin, rest, spanWidth);
    final shown = needed
        ? along
        : math.min(along, math.max(0.0, rest.length - AcsStyle.bondLength));
    return room + rest.unit * shown;
  }

  /// [molecule] with what's beyond each bond moved by its shift, in molfile
  /// units from its begin to its end: the smaller of its two sides that lies
  /// all in [atoms], as for a typed label, so nothing outside what's turned
  /// moves. A bond in a ring has no side to move.
  static Molecule _withSidesMoved(
    Molecule molecule,
    Set<int> atoms,
    Map<int, Point2> shifts,
  ) {
    final by = <int, Point2>{};
    for (final MapEntry(key: bondId, value: shift) in shifts.entries) {
      if (shift.length < 1e-9) continue;
      final bond = molecule.bonds[bondId]!;
      final ends = _beyond(molecule, bond.begin, bond.end);
      final begins = _beyond(molecule, bond.end, bond.begin);
      bool movable(Set<int> side) =>
          side.isNotEmpty && atoms.containsAll(side);
      final (side, signed) =
          movable(ends) && (!movable(begins) || ends.length <= begins.length)
          ? (ends, shift)
          : movable(begins)
          ? (begins, shift * -1)
          : (const <int>{}, shift);
      for (final id in side) {
        by[id] = (by[id] ?? const Point2(0, 0)) + signed;
      }
    }
    if (by.isEmpty) return molecule;
    return molecule.replaceAtoms({
      for (final MapEntry(key: id, value: shift) in by.entries)
        id: _copyAtom(
          molecule.atoms[id]!,
          chargeAngle: molecule.atoms[id]!.chargeAngle,
          position: molecule.atoms[id]!.position + shift,
        ),
    });
  }

  /// [molecule] with the atoms of [side] moved by [shift], in points on the
  /// page.
  static Molecule _movedBy(Molecule molecule, Set<int> side, Point2 shift) {
    final by = pageShiftToModel(shift);
    var result = molecule;
    for (final id in side) {
      final atom = result.atoms[id]!;
      result = result.replaceAtom(
        id,
        _copyAtom(
          atom,
          chargeAngle: atom.chargeAngle,
          position: atom.position + by,
        ),
      );
    }
    return result;
  }

  /// The atoms reachable from [start] without passing [atomId], or none if
  /// that leads back to [atomId] another way, as in a ring.
  static Set<int> _beyond(Molecule molecule, int atomId, int start) {
    final seen = {start};
    final queue = [start];
    while (queue.isNotEmpty) {
      final at = queue.removeLast();
      for (final bondId in molecule.bondIdsOf(at)) {
        final next = molecule.bonds[bondId]!.otherAtom(at);
        if (next == atomId) {
          if (at != start) return const {};
          continue;
        }
        if (seen.add(next)) queue.add(next);
      }
    }
    return seen;
  }

  /// Applies [text] as the atom's label and draws the group it names as
  /// its atoms, as exports expand it, in one undo step. Returns false,
  /// changing nothing, unless [text] names a group ChemKova knows.
  bool expandLabel(int atomId, String text) {
    if (!_molecule.atoms.containsKey(atomId) ||
        !isGroupLabel(text, atomId: atomId)) {
      return false;
    }
    final before = _document;
    _applyLabel(atomId, text);
    _molecule = _severalDrawnOutAt(_molecule, atomId);
    _molecule = expandAbbreviation(
      _molecule,
      atomId,
      onwardOffset: onwardOffsets(_molecule, spanWidth)(atomId),
    )!;
    _clearHover();
    _recordChangeFrom(before);
    return true;
  }

  /// [molecule] with several of a placeholder bonded to [atomId], as the
  /// R_2 on CO2, drawn out as an atom each, so the group is read with a
  /// bond for each, as exports read it: there CO2 is the ester's link.
  static Molecule _severalDrawnOutAt(Molecule molecule, int atomId) {
    final beside = {
      for (final bondId in molecule.bondIdsOf(atomId))
        molecule.bonds[bondId]!.otherAtom(atomId),
    };
    return drawOutSeveral(
      molecule,
      except: {
        for (final id in molecule.atoms.keys)
          if (!beside.contains(id)) id,
      },
    );
  }

  /// Draws every atom labelled with [group]'s label, either way round, out
  /// as [group]'s atoms, in one undo step, as Draw It Out in a warning does
  /// with a drawing's own definition of a group. Returns whether there was
  /// one.
  bool drawOut(Abbreviation group) {
    final labels = {group.name, group.reversed};
    final before = _document;
    var molecule = _molecule;
    for (final MapEntry(key: id, value: atom) in _molecule.atoms.entries) {
      if (atom.charge != 0 || !labels.contains(atom.alias)) continue;
      molecule = expandAbbreviation(
            _severalDrawnOutAt(molecule, id),
            id,
            as: group,
          ) ??
          molecule;
    }
    if (identical(molecule, _molecule)) return false;
    _molecule = molecule;
    _clearHover();
    _recordChangeFrom(before);
    return true;
  }

  /// The R-group definitions written beside the drawing.
  Legend get legend => readLegend(_document, spanWidth);

  /// The placeholder [text] names typed on [atomId], such as R^1 or free
  /// text ChemKova doesn't know (see `findAliasPlaceholders`), and how many
  /// of it, 2 for R_2, or the atom's own while [text] is empty, or null if
  /// it names none. Atoms in the legend's fragments count as none, as
  /// they're only definitions.
  ({String label, int count})? _placeholderTyped(int atomId, String text) {
    final atom = _molecule.atoms[atomId];
    if (atom == null) return null;
    final typed = readLabel(text);
    final rest = typed.rest;
    if (parseAtomLabel(rest) != null) return null;
    final found = rest.isEmpty
        ? findAliasPlaceholders(atom.alias, charge: atom.charge)
        : findAliasPlaceholders(rest, charge: typed.charge);
    if (found == null || _keepsElement(atom, rest)) return null;
    if (legend.fragmentAtomIds.contains(atomId)) return null;
    return (label: found.placeholder.label, count: found.count);
  }

  /// Whether [text], typed on [atomId], names a placeholder, such as R^1, Ar
  /// or Pol, for which Add Definition or Expand shows. Ar set to argon
  /// doesn't.
  bool isPlaceholderLabel(int atomId, String text) =>
      _placeholderTyped(atomId, text) != null;

  /// What the placeholder [text] typed on [atomId] can be expanded to, in
  /// the legend's order, or none. Several of it, as in R_2, have none, as
  /// one bond can't take two of them: [expandSeveral] draws them out first.
  List<DefinitionOption> definitionOptions(int atomId, String text) {
    final typed = _placeholderTyped(atomId, text);
    if (typed == null || typed.count > 1) return const [];
    final bonds = _molecule.bondIdsOf(atomId).length;
    return legend.optionsFor(typed.label, bonds: math.max(1, bonds));
  }

  /// A button's name for [option], such as Me or C₆H₅.
  String definitionName(DefinitionOption option) =>
      optionName(_molecule, option, spanWidth);

  /// Applies [text] as the label of [atomId] and puts [option] of its
  /// definition in for it, in one undo step: a label as if typed, or a
  /// fragment with its attachment bond laid onto the atom's bond. Once no
  /// atom outside the legend has the placeholder any more, its definitions
  /// go too. Returns false, changing nothing, unless it could.
  bool expandPlaceholder(int atomId, String text, DefinitionOption option) {
    final typed = _placeholderTyped(atomId, text);
    if (typed == null || typed.count > 1) return false;
    final before = _document;
    final legendBefore = legend;
    _applyLabel(atomId, text);
    switch (option) {
      case LabelOption(label: final written):
        _applyLabel(atomId, written);
      case FragmentOption():
        final expanded = expandFragment(_molecule, atomId, option);
        if (expanded == null) {
          _document = before;
          return false;
        }
        _molecule = expanded;
    }
    _removeUnusedDefinitions(legendBefore);
    _clearHover();
    _recordChangeFrom(before);
    return true;
  }

  /// Whether [text], typed on [atomId], names several of a placeholder at
  /// the end of one bond, as R_2, which [expandSeveral] draws out, as the
  /// core's `severalAt` counts them.
  bool canExpandSeveral(int atomId, String text) {
    final typed = _placeholderTyped(atomId, text);
    return typed != null &&
        typed.count > 1 &&
        typed.count <= mostSeveral &&
        _molecule.bondIdsOf(atomId).length == 1;
  }

  /// Applies [text] as the label of [atomId] and draws the several of a
  /// placeholder it names as that many atoms, each on a bond of its own
  /// like the one it had, as two R for R_2, in one undo step. They share
  /// the room between the bonds beside it evenly, or lie 120° apart at an
  /// atom with no other bond. Its definitions stay, as each still has the
  /// placeholder, and a charge stays on the first, so the drawing's charge
  /// is the same. Returns false, changing nothing, unless
  /// [canExpandSeveral].
  bool expandSeveral(int atomId, String text) {
    if (!canExpandSeveral(atomId, text)) return false;
    final typed = _placeholderTyped(atomId, text)!;
    final before = _document;
    _applyLabel(atomId, text);
    final charge = _molecule.atoms[atomId]!.charge;
    // As a carbon it gives back the room its label took, and each atom
    // takes its own once it's in place, as the room depends on the angle.
    _applyLabel(atomId, 'C', keepCharge: true);
    final bond = _molecule.bonds[_molecule.bondIdsOf(atomId).single]!;
    final centreId = bond.otherAtom(atomId);
    final places = severalPlaces(_molecule, atomId, typed.count);
    final carbon = _molecule.atoms[atomId]!;
    final ids = [atomId];
    _molecule = _molecule.replaceAtom(atomId, carbon.movedTo(places.first));
    for (final place in places.skip(1)) {
      final (withAtom, id) = _molecule.addAtom(
        Atom(carbon.element, position: place),
      );
      _molecule = withAtom.addBond(bond.between(centreId, id, from: atomId)).$1;
      ids.add(id);
    }
    for (final id in ids) {
      _applyLabel(id, withCharge(typed.label, id == atomId ? charge : 0));
    }
    _clearHover();
    _recordChangeFrom(before);
    return true;
  }

  /// Takes out the definitions of [legend] whose placeholders no atom
  /// outside the legend's fragments has any more, with their fragments.
  void _removeUnusedDefinitions(Legend legend) {
    final inFragments = legend.fragmentAtomIds;
    final used = {
      for (final MapEntry(key: id, value: atom) in _molecule.atoms.entries)
        if (!inFragments.contains(id)) ?placeholderOf(atom)?.label,
    };
    for (final definition in legend.definitions) {
      if (definition.labels.any(used.contains)) continue;
      _document = _document.removeText(definition.textId);
      for (final option in definition.options) {
        if (option is! FragmentOption) continue;
        for (final id in option.atomIds) {
          _molecule = _molecule.removeAtom(id);
        }
      }
    }
  }

  /// Applies [text] as the label of [atomId] and, if it names a
  /// placeholder, writes the start of its definition below the drawing, or
  /// below the definitions already there: its label and an equals sign,
  /// such as R¹ =, followed by a carbon with an attachment point for each
  /// of the placeholder's bonds, at least one, to draw the fragment on
  /// from, in one undo step. Two lie on the text's line, with the carbon
  /// between them, as a linker is drawn; more lie evenly around it. Returns
  /// where it went on the page, so it can be brought into view, or null,
  /// changing nothing, unless [text] names a placeholder.
  PageBox? addDefinition(int atomId, String text) {
    final label = _placeholderTyped(atomId, text)?.label;
    if (label == null) return null;
    final before = _document;
    final definitions = legend.definitions;
    _applyLabel(atomId, text);
    final placeholder = placeholderNamed(label);
    final spans = [...placeholderSpans(placeholder), const LabelSpan(' =')];
    final width = spans.fold(0.0, (sum, span) => sum + spanWidth(span));
    final double left;
    final double line;
    final legendBox = _boundsOf(_document, (
      atoms: {
        for (final definition in definitions)
          for (final option in definition.options)
            if (option is FragmentOption) ...option.atomIds,
      },
      texts: {for (final definition in definitions) definition.textId},
      arrows: const <int>{},
    ));
    if (legendBox == null) {
      final drawing = drawingBounds;
      left = drawing?.topLeft.x ?? 0;
      line =
          (drawing?.bottomRight.y ?? 0) +
          _drawingToDefinition +
          AcsStyle.fontSize / 2;
    } else {
      left = [
        for (final definition in definitions)
          metrics
              .textBox(definition.textId, _document.texts[definition.textId]!)
              .$1
              .x,
      ].reduce(math.min);
      line =
          legendBox.bottomRight.y + _betweenDefinitions + AcsStyle.fontSize / 2;
    }
    final (withText, _) = _document.addText(
      TextItem(
        definitionTextRuns(placeholder),
        position: pageToModel(Point2(left + width / 2, line)),
      ),
    );
    _document = withText;
    final pointAt = Point2(left + width + AcsStyle.bondLength / 2, line);
    final bonds = math.max(1, _molecule.bondIdsOf(atomId).length);
    const step = AcsStyle.bondLength;
    final carbonAt = bonds == 2
        ? pointAt + Point2(step * math.sqrt(3) / 2, -step / 2)
        : pointAt + const Point2(step, 0);
    final otherPoints = [
      if (bonds == 2)
        pointAt + Point2(step * math.sqrt(3), 0)
      else
        for (var i = 1; i < bonds; i++)
          carbonAt +
              Point2(
                step * math.cos(math.pi + 2 * math.pi * i / bonds),
                step * math.sin(math.pi + 2 * math.pi * i / bonds),
              ),
    ];
    final carbon = ChemicalElement.parse('C');
    Atom pointAtom(Point2 page) =>
        Atom(carbon, alias: attachmentPointAlias, position: pageToModel(page));
    final (withPoint, pointId) = _molecule.addAtom(pointAtom(pointAt));
    final (withCarbon, carbonId) = withPoint.addAtom(
      Atom(carbon, position: pageToModel(carbonAt)),
    );
    var molecule = withCarbon.addBond(Bond(pointId, carbonId)).$1;
    for (final page in otherPoints) {
      final (added, id) = molecule.addAtom(pointAtom(page));
      molecule = added.addBond(Bond(carbonId, id)).$1;
    }
    _molecule = molecule;
    _clearHover();
    _recordChangeFrom(before);
    final placed = [carbonAt, ...otherPoints];
    return (
      topLeft: Point2(
        left,
        math.min(line - step, placed.map((p) => p.y).reduce(math.min)),
      ),
      bottomRight: Point2(
        placed.map((p) => p.x).reduce(math.max) + step / 2,
        math.max(line + step, placed.map((p) => p.y).reduce(math.max)),
      ),
    );
  }

  /// The room above a new definition's text: below the drawing, and below
  /// the definitions there already, with their fragments.
  static const _drawingToDefinition = AcsStyle.bondLength;
  static const _betweenDefinitions = AcsStyle.bondLength / 2;

  /// With [keepCharge], the atom keeps its charge whatever [text] says, as
  /// when a key changes only its element.
  bool _applyLabel(int atomId, String text, {bool keepCharge = false}) {
    final before = _molecule;
    final applied = _applyLabelOnly(atomId, text, keepCharge: keepCharge);
    if (applied) _molecule = _withRoomForLabel(before, _molecule, atomId);
    return applied;
  }

  bool _applyLabelOnly(int atomId, String text, {required bool keepCharge}) {
    final atom = _molecule.atoms[atomId];
    if (atom == null || text.trim().isEmpty) return false;

    final typed = readLabel(text);
    final charge = keepCharge ? atom.charge : typed.charge;
    if (typed.rest.isEmpty) {
      _molecule = _withCharge(_molecule, atomId, charge);
      return true;
    }
    // Only marks that aren't drawn, as in {}.
    if (labelScripts(typed.rest).isEmpty) return false;
    // The field shows a methyl's Me while Bond Ends writes it so, and
    // confirming it unchanged keeps it a carbon rather than free text.
    final rest =
        typed.rest == 'Me' && charge == 0 && shownAsMe(_molecule, atomId)
        ? 'CH3'
        : typed.rest;
    final chargeAngle = charge == 0 ? null : atom.chargeAngle;
    final label =
        parseAtomLabel(rest) ??
        (_keepsElement(atom, rest)
            ? (
                element: atom.element,
                hydrogens: null,
                hydrogensFirst: false,
                isotope: null,
              )
            : null);
    // The label says all there is about the atom, so one without a mass
    // number, or free text, takes an isotope away.
    final Atom changed;
    if (label == null) {
      changed = Atom(
        atom.element,
        position: atom.position,
        charge: charge,
        radical: atom.radical,
        alias: rest,
        chargeAngle: chargeAngle,
        electronPairs: atom.electronPairs,
        radicalAngles: atom.radicalAngles,
        // Free text reflected the other way round stays so when it's
        // typed again or changed, while an element's side, which says
        // where its hydrogens were typed, means nothing for free text.
        hydrogensFirst: atom.alias != null && atom.hydrogensFirst,
      );
    } else {
      // Where the bonds decide the side, the typed order only says what's
      // drawn, so confirming HO unchanged keeps the atom as it was.
      // Neither does a label that writes no hydrogens say a side, so O
      // typed over water written H₂O keeps them first.
      final saysSide =
          bondsPutHydrogensFirst(_molecule, atomId) == null &&
          (label.hydrogens != null ||
              atom.alias != null ||
              label.element != atom.element);
      final hydrogensFirst = saysSide
          ? label.hydrogensFirst
          : atom.hydrogensFirst;
      final implicitAtom = Atom(
        label.element,
        position: atom.position,
        charge: charge,
        isotope: label.isotope,
        radical: atom.radical,
        chargeAngle: chargeAngle,
        electronPairs: atom.electronPairs,
        radicalAngles: atom.radicalAngles,
        hydrogensFirst: hydrogensFirst,
      );
      final implicit = _molecule.replaceAtom(atomId, implicitAtom);
      final hydrogens = label.hydrogens;
      final explicitHydrogens =
          hydrogens == null || hydrogens == implicit.hydrogenCount(atomId)
          ? null
          : hydrogens;
      changed = explicitHydrogens == null
          ? implicitAtom
          : Atom(
              label.element,
              position: atom.position,
              charge: charge,
              isotope: implicitAtom.isotope,
              radical: atom.radical,
              explicitHydrogens: explicitHydrogens,
              chargeAngle: chargeAngle,
              electronPairs: atom.electronPairs,
              radicalAngles: atom.radicalAngles,
              hydrogensFirst: hydrogensFirst,
            );
    }
    if (!_sameAtom(atom, changed)) {
      _molecule = _molecule.replaceAtom(atomId, changed);
    }
    return true;
  }

  static bool _sameAtom(Atom a, Atom b) =>
      a.element == b.element &&
      a.charge == b.charge &&
      a.isotope == b.isotope &&
      a.radical == b.radical &&
      a.explicitHydrogens == b.explicitHydrogens &&
      a.alias == b.alias &&
      a.chargeAngle == b.chargeAngle &&
      _samePairs(a.electronPairs, b.electronPairs) &&
      _sameAngles(a.radicalAngles, b.radicalAngles) &&
      a.hydrogensFirst == b.hydrogensFirst;

  static bool _samePairs(List<ElectronPair> a, List<ElectronPair> b) =>
      a.length == b.length &&
      a.indexed.every((pair) => b[pair.$1] == pair.$2);

  static bool _sameAngles(List<double?> a, List<double?> b) =>
      a.length == b.length &&
      a.indexed.every((angle) => b[angle.$1] == angle.$2);

  /// A press on the selection moves it, and one on its rotation handle
  /// turns it. Any other press clears it, unless [extendsSelection], and a
  /// click then does nothing else, while a drag draws as usual. A light
  /// selection, which a template just placed, is cleared by a press on it
  /// too, and a click on its atoms, bonds or ring does what it would
  /// without it, while a drag from it still moves it, except from an
  /// arrow's end, which stretches it. With [arrowEndsFirst], the ends of
  /// that arrow win over whatever else is there, such as the atom or mark
  /// an anchored end sits beside, as they do while its popup is open.
  void press(Point2 pagePosition, {int? arrowEndsFirst}) {
    stopRubbing();
    _clearHover();
    final position = pageToModel(pagePosition);
    final end = arrowEndsFirst == null
        ? null
        : _arrowEndNear([arrowEndsFirst], pagePosition);
    final item = end != null
        ? _Item(arrowId: end.id, arrowEnd: end.end)
        : _itemAt(pagePosition);
    final _Item(
      :atomId,
      :bondId,
      :textId,
      :arrowId,
      :chargeAtomId,
      :electronMark,
    ) = item;
    final part = _selectionPartAt(pagePosition, item);
    final light =
        _lightSelection &&
        !extendsSelection &&
        part != SelectionPart.rotationHandle;
    final lightParts =
        light && part == SelectionPart.body && item.arrowEnd == null
        ? _selectedParts
        : null;
    if (!light && _pressOnSelection(part, position, item)) return;
    // A click on a handle of a placed arrow opens its popup, as one on its
    // line does, though handles don't count as the selection.
    final onLightHandle =
        light && item.arrowEnd != null && _selectedArrows.contains(arrowId);
    final extending = extendsSelection;
    // A press on an arrow's end keeps the selection, as the end dropped
    // beside a selected item joins everything selected, which then stays
    // in view, while a light selection goes as for any press on it.
    final keeps = item.arrowEnd != null && !light;
    final cleared = !extending && !keeps && clearSelection();
    final onLight =
        onLightHandle ||
        (light &&
            part == SelectionPart.body &&
            (!item.isNothing || ringAt(_molecule, position) != null));
    final clearedSelection = cleared && !onLight;
    if (chargeAtomId != null || electronMark != null) {
      _gesture = _Gesture(
        position,
        null,
        null,
        chargeAtomId: chargeAtomId,
        electronMark: electronMark,
        clearedSelection: clearedSelection,
        extending: extending,
      );
      return;
    }
    _gesture = _Gesture(
      position,
      atomId,
      bondId,
      textId: textId,
      arrowId: arrowId,
      arrowEnd: item.arrowEnd,
      bracketId: item.bracketId,
      frameId: item.frameId,
      clearedSelection: clearedSelection,
      extending: extending,
      dragMoves: lightParts ?? _dragMovesFrom(item, position, extending),
      keepsSelection: lightParts != null,
      carriesDefinition:
          lightParts == null &&
          textId != null &&
          _fragmentsOfDefinition(textId) != null,
    );
  }

  /// Starts turning or moving the selection for a press on [part] of it.
  /// Returns whether it did.
  bool _pressOnSelection(SelectionPart part, Point2 position, _Item item) {
    final _Item(:atomId, :bondId, :textId, :arrowId) = item;
    switch (part) {
      case SelectionPart.rotationHandle:
        _gesture = _Gesture(
          position,
          null,
          null,
          kind: _PressKind.rotationHandle,
          centre: _selectionCentre(),
        );
        return true;
      case SelectionPart.body:
        _gesture = _Gesture(
          position,
          atomId,
          bondId,
          textId: textId,
          arrowId: arrowId,
          frameId: item.frameId,
          kind: _PressKind.selection,
          extending: extendsSelection,
        );
        return true;
      case SelectionPart.none:
        return false;
    }
  }

  /// What a drag from [item] moves as one: the whole structure of a bond
  /// or of the ring whose inside is at [position], or what a bracket
  /// encloses, with every group it's in, or a text or an arrow's body
  /// with its group, and a definition's text with its fragments, even
  /// without any, so it lines up with the other definitions. Null for a
  /// text or arrow moving alone, and for everything else. With Shift
  /// ([extending]), a drag from a bond moves its structure freely, one
  /// from a coefficient, a joined plus or a joined arrow still takes its
  /// whole reaction, and one from a definition's text its fragments, only
  /// placed freely, as Shift turns snapping off and holding first is what
  /// moves them alone; one from anything else does what it would without the
  /// structure, such as selecting from inside a ring, as from empty space.
  _Parts? _dragMovesFrom(_Item item, Point2 position, bool extending) {
    final atomId = switch (item) {
      _Item(:final bondId?) => _molecule.bonds[bondId]!.begin,
      _ when item.isNothing && !extending =>
        ringAt(_molecule, position)?.first,
      _ => null,
    };
    if (atomId != null) {
      return _withGroups(_document, (
        atoms: {atomId},
        texts: const {},
        arrows: const {},
      ));
    }
    if (item.bracketId case final bracketId? when !extending) {
      return _withGroups(_document, bracketItems(_document, bracketId));
    }
    if (_reactionMovedBy(item) case final reaction?) {
      return _withGroups(_document, reaction);
    }
    final fragments = switch (item.textId) {
      final textId? => _fragmentsOfDefinition(textId),
      null => null,
    };
    if (extending && fragments == null) return null;
    final _Parts? alone = switch (item) {
      _Item(:final textId?) => (
        atoms: fragments ?? {},
        texts: {textId},
        arrows: {},
      ),
      _Item(:final arrowId?, arrowEnd: null) => (
        atoms: {},
        texts: {},
        arrows: {arrowId},
      ),
      _ => null,
    };
    if (alone == null) return null;
    final grouped = _withGroups(_document, alone);
    return fragments != null || _itemCount(_document, grouped) > 1
        ? grouped
        : null;
  }

  /// What a drag from a coefficient, a reaction plus or an arrow joined to
  /// something takes along, so everything stays joined: its whole reaction
  /// ([reactionParts]), with a coefficient's structure, for a plus only
  /// what's joined through pluses, as the arrows joined to that stretch
  /// and turn by their layout to stay joined, or null for
  /// anything else, such as a caption, which moves alone so it can come
  /// free or go elsewhere in its stack, or a reagent's sign, which moves
  /// alone as texts on arrows do. Holding it first moves it alone (see
  /// [liftPress]); Shift only turns the move's snapping off.
  _Parts? _reactionMovedBy(_Item item) {
    if (item.textId case final textId?) {
      final text = _document.texts[textId]!;
      if (text.coefficientOf?.textId case final namedId?
          when _document.texts[namedId]?.onArrow == null &&
              _document.texts.containsKey(namedId)) {
        return reactionParts(_document, textIds: {namedId, textId});
      }
      if (text.coefficientOf?.atomId case final atomId?
          when _molecule.atoms.containsKey(atomId)) {
        return reactionParts(
          _document,
          atomIds: {atomId},
          textIds: {textId},
        );
      }
      if (isReactionPlus(text) &&
          !isReagentSign(_document, text) &&
          (text.plusAfter != null || text.plusBefore != null)) {
        return reactionParts(
          _document,
          textIds: {textId},
          throughArrows: false,
        );
      }
      return null;
    }
    if (item.arrowId case final arrowId? when item.arrowEnd == null) {
      final arrow = _document.arrows[arrowId]!;
      if (arrowItems(arrow).isNotEmpty || arrow.isAnchored) {
        // An anchored arrow takes its structures along, with their
        // reactions.
        return reactionParts(
          _document,
          atomIds: anchoredAtoms(_molecule, arrow),
          arrowIds: {arrowId},
        );
      }
    }
    return null;
  }

  /// The atoms of the fragments that belong to text [textId], which move
  /// with it, as they belong to it only while they sit after it on its
  /// line, or null when it isn't a definition.
  Set<int>? _fragmentsOfDefinition(int textId) {
    for (final definition in readLegend(_document, spanWidth).definitions) {
      if (definition.textId == textId) {
        return {
          for (final option in definition.options)
            if (option is FragmentOption) ...option.atomIds,
        };
      }
    }
    return null;
  }

  /// Lifts what the current press is on once it's been held, before the
  /// pointer moves: a text, an arrow, a bracket or empty canvas. It's shown
  /// lifted, and a drag from a text or an arrow then moves it alone,
  /// without its group, a definition's fragments or the reaction it's in,
  /// while one from a bracket moves what it encloses and one from empty
  /// canvas selects, as without holding. Letting go is left to the canvas,
  /// which opens its popup.
  void liftPress() {
    final gesture = _gesture;
    if (gesture == null ||
        gesture.isDragging ||
        gesture.kind != _PressKind.item) {
      return;
    }
    gesture.lifted = true;
  }

  /// Starts moving [atomIds] from [pagePosition] as a selection that lasts
  /// only while they're dragged, so they snap and merge as it does: for an
  /// atom, a bond or a ring picked up by holding it.
  void startMoving(Set<int> atomIds, Point2 pagePosition) => _startMoving((
    atoms: atomIds,
    texts: const {},
    arrows: const {},
  ), pagePosition);

  /// With [keepsSelection], [parts] were a light selection, which stays
  /// selected, and light, once dropped.
  void _startMoving(
    _Parts parts,
    Point2 pagePosition, {
    bool keepsSelection = false,
    bool carriesDefinition = false,
    Set<int> frames = const {},
  }) {
    _clearHover();
    _select(parts, frames: frames);
    _lightSelection = keepsSelection;
    _gesture = _Gesture(
      pageToModel(pagePosition),
      null,
      null,
      kind: _PressKind.selection,
      selectedWhileDragged: !keepsSelection,
      carriesDefinition: carriesDefinition,
    )..lastPosition = pagePosition;
  }

  void move(Point2 pagePosition) {
    final gesture = _gesture;
    if (gesture == null) return;
    gesture.lastPosition = pagePosition;
    final position = pageToModel(pagePosition);
    if (!gesture.isDragging &&
        position.distanceTo(gesture.pressedAt) < _dragThreshold) {
      return;
    }
    // A frame moves alone, as a page laid over the drawing; Select takes
    // what it holds along.
    if (gesture.frameId case final frameId?
        when gesture.kind == _PressKind.item) {
      _startMoving(
        _nothing,
        modelToPage(gesture.pressedAt),
        frames: {frameId},
      );
      _gesture!
        ..lastPosition = pagePosition
        ..current = position;
      return;
    }
    if (gesture.dragMoves case final parts?
        when gesture.kind == _PressKind.item &&
            !(gesture.lifted && gesture.bracketId == null)) {
      _startMoving(
        parts,
        modelToPage(gesture.pressedAt),
        keepsSelection: gesture.keepsSelection,
        carriesDefinition: gesture.carriesDefinition,
      );
      _gesture!
        ..lastPosition = pagePosition
        ..current = position;
      return;
    }
    // From empty space, a drag selects what it encloses; only one from an
    // atom draws a bond, and one from a text or arrow moves it.
    if (gesture.kind != _PressKind.item ||
        gesture.pressesNothing ||
        gesture.textId != null ||
        gesture.arrowId != null ||
        gesture.bracketId != null) {
      gesture.current = position;
      return;
    }
    if (gesture.chargeAtomId case final atomId?) {
      final aim = chargeAim(
        _marksOf(_molecule, atomId).charge!,
        spanWidth,
        modelToPage(position),
        snaps: snaps,
      );
      _dragMark(
        gesture,
        atomId,
        _automaticChargeCentre(atomId),
        position,
        aim: aim == null ? null : pageToModel(aim),
      );
      return;
    }
    if (gesture.electronMark case final mark?) {
      final marks = _marksOf(_molecule, mark.atomId).marks!;
      final aim = electronMarkAim(
        marks,
        spanWidth,
        modelToPage(position),
        single: marks.marks[mark.index].single,
        snaps: snaps,
      );
      _dragMark(
        gesture,
        mark.atomId,
        _automaticElectronMarkCentre(mark),
        position,
        aim: aim == null ? null : pageToModel(aim),
      );
      return;
    }
    if (gesture.bondId != null) {
      _gesture = null;
      return;
    }

    // Only the atom's own spot, not its label: a lone carbon's CH₄ reaches
    // over where a bond to the right ends, and its hydrogens move once
    // there's a bond.
    if (gesture.atomId case final startId?
        when (gesture.end != null || gesture.withdrawn) &&
            position.distanceTo(_molecule.atoms[startId]!.position) <=
                _atomHitRadius) {
      gesture
        ..end = null
        ..endAtomId = null
        ..withdrawn = true;
      return;
    }
    final targetId = _atomAt(position, excluding: gesture.atomId);
    if (targetId != null) {
      gesture
        ..end = _molecule.atoms[targetId]!.position
        ..endAtomId = targetId;
      return;
    }
    final start = _startOf(gesture);
    final pointing = (position - start).angle;
    final angle = snaps
        ? (pointing / _angleStep).round() * _angleStep
        : pointing;
    final end = start + unitAt(angle) * modelBondLength;
    final snappedId = snaps ? _atomAt(end, excluding: gesture.atomId) : null;
    gesture
      ..end = snappedId == null ? end : _molecule.atoms[snappedId]!.position
      ..endAtomId = snappedId;
  }

  void release(Point2 pagePosition) {
    move(pagePosition);
    final gesture = _gesture;
    _gesture = null;
    if (gesture == null) return;

    final before = _document;
    final current = gesture.current;
    if (gesture.kind != _PressKind.item) {
      if (current != null) {
        final moved = _withSelectionTransformed(_document, gesture);
        final selected = _selectedIn(moved.molecule);
        final landings = gesture.carriesDefinition
            ? const <int, int>{}
            : _landings(moved.molecule, selected);
        _document = moved.withMolecule(_merged(moved.molecule, landings));
        _selection = {
          ...selected.difference(landings.keys.toSet()),
          ...landings.values,
        };
        if (gesture.selectedWhileDragged) _select(_nothing);
        _recordChangeFrom(before);
      } else if (gesture.kind == _PressKind.selection) {
        if (gesture.extending && !gesture.selectedWhileDragged) {
          _toggleSelected(gesture.item);
        } else {
          _select(_nothing);
        }
      }
      return;
    }
    // A bracket's or frame's popup opens on a click, and a drag from it
    // moves what it encloses, as the selection; Shift+click on a frame
    // adds it to the selection, as it's an item of its own.
    if (gesture.bracketId != null) return;
    if (gesture.frameId != null) {
      if (!gesture.isDragging && gesture.extending) {
        _toggleSelected(gesture.item);
      }
      return;
    }
    if (gesture.textId != null || gesture.arrowId != null) {
      if (current != null) {
        _document = gesture.textId != null
            ? _withTextMoved(_document, gesture)
            : _withArrowChanged(_document, gesture);
        _recordChangeFrom(before);
      } else if (gesture.extending) {
        _toggleSelected(gesture.item);
      }
      return;
    }
    if (current != null) {
      _select(
        _enclosed(_document, gesture, current),
        frames: _framesEnclosed(_document, gesture, current),
      );
      return;
    }
    if (!gesture.isDragging && gesture.extending) {
      _toggleSelected(gesture.item);
      return;
    }
    if (gesture.clearedSelection && !gesture.isDragging) return;
    final end = gesture.end;
    final atomId = gesture.atomId;
    final bondId = gesture.bondId;
    if (gesture.chargeAtomId != null) {
      _molecule = _pendingCharge(_molecule, gesture);
    } else if (gesture.electronMark != null) {
      _molecule = _pendingElectronMark(_molecule, gesture);
    } else if (end != null) {
      _molecule = _withBond(gesture, end);
    } else if (gesture.withdrawn) {
      return;
    } else if (atomId != null) {
      _extendFrom(atomId);
    } else if (bondId != null) {
      _cycleOrder(bondId);
    } else if (ringAt(_molecule, gesture.pressedAt) == null &&
        _cycleAt(modelToPage(gesture.pressedAt)) == null) {
      // A click inside a ring, or in a cycle's band, opens its popup
      // instead.
      _molecule = _molecule.addAtom(_newCarbon(gesture.pressedAt)).$1;
    }
    _recordChangeFrom(before);
  }

  void cancel() {
    if (_beforeTemplate != null) {
      _endTemplateDrag();
      _templateDragCancelled = true;
      return;
    }
    if (_gesture?.selectedWhileDragged ?? false) _select(_nothing);
    _gesture = null;
  }

  /// Replaces the drawing, for example with an opened file, and starts a new
  /// undo history.
  void load(Document document) {
    _restore(document);
    _select(_nothing);
    settleWarnings();
    _undoStack.clear();
    _redoStack.clear();
  }

  /// Every drawing in the undo history, oldest first, with the current one at
  /// [historyIndex]. Undo steps back through it and redo forward.
  List<Document> get history => [
    ..._undoStack,
    _document,
    ..._redoStack.reversed,
  ];

  int get historyIndex => _undoStack.length;

  /// Replaces the drawing and its undo history with what [history] and
  /// [historyIndex] gave, such as when ChemKova reopens its last session.
  void loadHistory(List<Document> history, int index) {
    RangeError.checkValidIndex(index, history);
    load(history[index]);
    _undoStack.addAll(history.take(index));
    _redoStack.addAll(history.skip(index + 1).toList().reversed);
    _dropOldestSteps();
  }

  /// Places an unsaturated ring of [size] at the pointer: sharing the atom
  /// or bond under it, or around it in empty space. It's selected, as a
  /// light selection, so it's moved, turned and mirrored as any selection
  /// is. Returns whether the pointer is over the drawing.
  bool placeRingAtPointer(int size) =>
      placeRingTemplateAtPointer(RingTemplate(size, unsaturated: true));

  /// Places [template] at the pointer, as [placeRingAtPointer] places a
  /// ring, for a number key chosen for it.
  bool placeRingTemplateAtPointer(RingTemplate template) {
    final pagePosition = _hoverPosition;
    if (pagePosition == null || _gesture != null) return false;
    _placeRing(template, _ringTargetAt(pagePosition, template));
    return true;
  }

  /// Places [template], such as a custom one chosen for a number key,
  /// centred on the pointer, snapping and merging as one dragged there and
  /// dropped does, selected lightly. Returns whether the pointer is over
  /// the drawing.
  bool placeTemplateAtPointer(Document template) {
    final pagePosition = _hoverPosition;
    if (pagePosition == null || _gesture != null || template.isEmpty) {
      return false;
    }
    dragTemplate(template, pagePosition);
    final placed = dropTemplate();
    _hoverPosition = pagePosition;
    return placed;
  }

  /// The rotation handle turns in steps of this much while it snaps.
  static const turnStep = math.pi / 12;

  /// Places [template] on its own for a ring chosen without saying where:
  /// around [pagePosition], such as the middle of the page in view, or in the
  /// row of an item there, as [paste] places a copy.
  void addRingAt(RingTemplate template, Point2 pagePosition) {
    final reach =
        modelToPage(Point2(template.radius, 0)).x + bareAtomHalfSize;
    final spot = _spotFor(pagePosition, Point2(reach, reach));
    _placeRing(
      template,
      RingTarget.space(pageToModel(spot.middle)),
      spot: spot,
    );
  }

  /// Where the middle of something [halfSize] around it goes when it's
  /// pasted at [pointer], or placed from a panel, for which that's the
  /// middle of the page in view: there, unless it belongs in a row, as a
  /// scheme reads on. With [pointer] over an item, to the right of one at its
  /// height and close to it, or where it would overlap one, it goes to that
  /// item's right instead ([_besideInRow]). A structure pasted beside an
  /// arrow goes where it's written on it, on the side [pointer] is on
  /// ([_besideArrow]), and so does one pasted over what's written there.
  /// Ahead of an arrow's free end, or over the arrow itself, it goes to that
  /// end ([_atFreeEnd]), and close below an item, it's centred under it
  /// ([_below]). This only finds the place: what's put there is then joined,
  /// or written on its arrow, as anything dropped there is
  /// ([_settleChangeFrom]), so nothing joins here that wouldn't there.
  /// [anchor] is the point it lines up with others by, from its middle, and
  /// with [keepInView] it's kept on the page in view, except beside or below
  /// others, which the UI then brings into view. In page coordinates.
  _Spot _spotFor(
    Point2 pointer,
    Point2 halfSize, {
    Point2 anchor = const Point2(0, 0),
    bool keepInView = false,
    bool isStructure = true,
  }) {
    final (:items, :others) = _rowItems(_document);
    PageBox around(Point2 middle) =>
        (topLeft: middle - halfSize, bottomRight: middle + halfSize);
    var spot = pointer;
    if (visiblePage case final area? when keepInView) {
      spot = pointer + shiftIntoView(around(pointer), area);
    }
    final placed = around(spot);
    final isClear =
        !others.any((box) => _boxesOverlap(box, placed)) &&
        !items.any((item) => item.boxes.any((b) => _boxesOverlap(b, placed)));

    _RowItem? over;
    var overSize = double.infinity;
    for (final item in items) {
      for (final box in item.boxes) {
        // The smallest wins, as one box can lie within another.
        final size = box.bottomRight - box.topLeft;
        if (_boxDistance(box, pointer) == 0 && size.x * size.y < overSize) {
          over = item;
          overSize = size.x * size.y;
        }
      }
    }
    if (over == null || over.arrowId != null) {
      // On the arrow's own line, rather than what's written on it.
      final arrowId = over?.arrowId;
      final onLine =
          arrowId != null && _isOnArrow(_document.arrows[arrowId]!, pointer);
      if (isStructure && !onLine) {
        if (_besideArrow(pointer, halfSize) case final beside?) return beside;
      }
      final end = _atFreeEnd(pointer, halfSize, anchor, ofArrow: arrowId);
      if (end != null) return end;
    }
    if (over != null) return _besideInRow(over, halfSize, anchor);

    // Further out than the copy is wide, it's meant to be on its own.
    final reach = math.max(2 * halfSize.x, _rowGap);
    _RowItem? before;
    for (final item in items) {
      // An upright arrow makes no row: to its right is beside it.
      final size = item.body.bottomRight - item.body.topLeft;
      if (item.arrowId != null && size.y > size.x) continue;
      final gap = pointer.x - halfSize.x - item.right;
      if (pointer.x > item.right &&
          gap < reach &&
          inOneRow(item.body, around(pointer)) &&
          (before == null || item.right > before.right)) {
        before = item;
      }
    }
    if (before != null) return _besideInRow(before, halfSize, anchor);
    if (_below(pointer, halfSize, anchor) case final below?) return below;
    if (isClear) return (middle: spot, besideArrow: false);

    _RowItem? nearest;
    var distance = double.infinity;
    for (final item in items) {
      for (final box in item.boxes) {
        if (!_boxesOverlap(box, placed)) continue;
        final away = _boxDistance(box, pointer);
        if (away < distance) {
          nearest = item;
          distance = away;
        }
      }
    }
    return nearest == null
        ? (middle: spot, besideArrow: false)
        : _besideInRow(nearest, halfSize, anchor);
  }

  /// Where something goes to be joined by a free end of an arrow or of one
  /// of its branches ([freeEndsOf]), the one nearest to [pointer]: on the
  /// line on from that end, where a dragged item snaps to
  /// ([aheadOfFreeEnd]), and further out where the arrow or what's written
  /// on it is in the way. An end counts with [pointer] ahead of it, where
  /// what's dropped joins it ([isAheadOf]), no further to the side than the
  /// copy reaches, or past an arrow's own end with the copy reaching where
  /// one dropped could be joined ([reachesAheadOf]): left at the pointer
  /// there, it was joined off the arrow's line or not by a few points, or
  /// sent beside the arrow where it touched it. For [ofArrow], the arrow pasted over, it's the nearer
  /// end of its own, or that of the branch [pointer] is on. Null where
  /// there's none, something else stands there, or snapping is off.
  _Spot? _atFreeEnd(
    Point2 pointer,
    Point2 halfSize,
    Point2 anchor, {
    int? ofArrow,
  }) {
    if (!snaps) return null;
    final own = (topLeft: halfSize * -1, bottomRight: halfSize);
    double extent(Point2 d) => d.x.abs() * halfSize.x + d.y.abs() * halfSize.y;
    ({int arrowId, FreeEnd free})? nearest;
    var distance = double.infinity;
    for (final MapEntry(key: id, value: arrow) in _document.arrows.entries) {
      if (ofArrow != null && id != ofArrow) continue;
      final pointedAt = ofArrow == null ? null : _branchUnder(arrow, pointer);
      final ends = freeEndsOf(_molecule, arrow);
      // The head first, which wins over a tail as near.
      for (final free in [
        ...ends.where((free) => free.which == ArrowEnd.head),
        ...ends.where((free) => free.which != ArrowEnd.head),
      ]) {
        final out = pointer - free.at;
        if (ofArrow != null) {
          if (free.which.isBranch
              ? free.which != pointedAt
              : pointedAt != null) {
            continue;
          }
        } else {
          final side = free.d.perpendicular;
          final onItsLine =
              out.dot(free.d) >= 0 &&
              out.dot(free.d) - extent(free.d) <= JoinedArrowLayout.reach &&
              out.dot(side).abs() <= math.max(extent(side), _rowGap);
          final joinsThere =
              !free.which.isBranch &&
              out.dot(free.d) >= 0 &&
              reachesAheadOf(free, (
                topLeft: pointer - halfSize,
                bottomRight: pointer + halfSize,
              ));
          if (!onItsLine && !joinsThere && !isAheadOf(free, pointer)) continue;
        }
        if (out.length < distance - 1e-6) {
          nearest = (arrowId: id, free: free);
          distance = out.length;
        }
      }
    }
    if (nearest == null) return null;
    final (:arrowId, :free) = nearest;
    final d = free.d;
    final (:items, :others) = _rowItems(_document);
    bool isFree(Point2 middle, {bool ofAll = true}) {
      final box = (topLeft: middle - halfSize, bottomRight: middle + halfSize);
      return !items
              .where((item) => ofAll || item.arrowId == arrowId)
              .any((item) => item.boxes.any((b) => _boxesOverlap(b, box))) &&
          !(ofAll && others.any((other) => _boxesOverlap(other, box)));
    }

    final onLine =
        aheadOfFreeEnd(
          free,
          exitDistance(own, anchor, d * -1),
          reactionGap(_document, metrics),
        ) -
        anchor;
    Point2? middle;
    // A branch's end comes to what it joins, so there a wide structure goes
    // straight away from the arrow first.
    final frame = arrowFrame(_document.arrows[arrowId]!);
    if (frame != null && free.which.isBranch) {
      final away = frame.n * d.dot(frame.n).sign;
      final onward = frame.d * d.dot(frame.d).sign;
      // At least as far along the arrow as away from it, if that's clear, as
      // the branch, an arc to its middle, would else bend back into it.
      for (final isArc in [true, false]) {
        for (var i = 0; i < 100 && middle == null; i++) {
          var tried = onLine + away * (i * _rowGap / 4);
          final chord = tried + anchor - free.from;
          final short = chord.dot(away) - chord.dot(onward);
          if (isArc && short > 0) tried = tried + onward * short;
          if (isFree(tried)) middle = tried;
        }
      }
    }
    if (middle == null) {
      middle = onLine;
      for (var i = 0; i < 100 && !isFree(middle!, ofAll: false); i++) {
        middle = middle + d * (_rowGap / 4);
      }
      if (!isFree(middle!)) return null;
    }
    return (middle: middle, besideArrow: false);
  }

  /// The branch of [arrow] whose line [pointer] is on, or null, as on the
  /// arrow's own line, which wins where they meet.
  static ArrowEnd? _branchUnder(Arrow arrow, Point2 pointer) {
    final main = ArrowPath(arrow);
    final reach = arrowBandWidth(arrow) / 2;
    if (_nearestAlong(main, pointer).$2 <= reach) return null;
    for (final (:out, branch: _, :path) in arrowBranches(arrow, main)) {
      if (_nearestAlong(path, pointer).$2 <= reach) {
        return out ? ArrowEnd.branchOut : ArrowEnd.branchIn;
      }
    }
    return null;
  }

  /// Boxes along [arrow]'s band ([arrowPieces]), short ones, as the box
  /// around a whole arrow holds much that's empty where it slants, bends or
  /// branches.
  static List<PageBox> _arrowBoxes(Arrow arrow) {
    final reach = arrowBandWidth(arrow) / 2;
    final around = Point2(reach, reach);
    return [
      for (final (from, to) in arrowPieces(arrow))
        for (
          var i = 0, steps = math.max(
            1,
            (from.distanceTo(to) / (_rowGap / 4)).ceil(),
          );
          i < steps;
          i++
        )
          if ((
                from + (to - from) * (i / steps),
                from + (to - from) * ((i + 1) / steps),
              )
              case (final a, final b))
            (
              topLeft: Point2(math.min(a.x, b.x), math.min(a.y, b.y)) - around,
              bottomRight:
                  Point2(math.max(a.x, b.x), math.max(a.y, b.y)) + around,
            ),
    ];
  }

  /// Where something goes with [pointer] close below an item: centred under
  /// it, as high as [pointer] but at least [_rowGap] below it and what
  /// belongs to it. Null when there's no item above, by the test for rows
  /// turned to columns, or something else is in the way.
  _Spot? _below(Point2 pointer, Point2 halfSize, Point2 anchor) {
    final (:items, :others) = _rowItems(_document);
    final around = (
      topLeft: pointer - halfSize,
      bottomRight: pointer + halfSize,
    );
    final reach = math.max(2 * halfSize.y, 2 * _rowGap);
    _RowItem? above;
    var bottom = double.negativeInfinity;
    for (final item in items) {
      if (item.arrowId != null) continue;
      final end = item.boxes.map((box) => box.bottomRight.y).reduce(math.max);
      if (pointer.y > end &&
          end > bottom &&
          pointer.y - halfSize.y - end < reach &&
          inOneRow(_transposed(item.body), _transposed(around))) {
        above = item;
        bottom = end;
      }
    }
    if (above == null) return null;
    final middle = Point2(
      _middleOf(above.body).x - anchor.x,
      math.max(pointer.y, bottom + _rowGap + halfSize.y),
    );
    final box = (topLeft: middle - halfSize, bottomRight: middle + halfSize);
    final isClear = ![
      ...others,
      for (final item in items) ...item.boxes,
    ].any((other) => _boxesOverlap(other, box));
    return isClear ? (middle: middle, besideArrow: false) : null;
  }

  /// How close a pasted structure's near side comes to an arrow, or to what's
  /// written on it, for it to be written there with the pointer further out
  /// than a text would be, as in the middle of a wide structure.
  static const _pastedArrowReach = 0.5 * AcsStyle.bondLength;

  /// Where a structure [halfSize] around its middle goes to be written on
  /// the arrow [pointer] is beside, on that side of it: where a text at
  /// [pointer] would be written on it ([arrowSideTarget]), or where the
  /// structure's near side comes close to it, closer than one dropped has
  /// to. Null on the arrow's own line, beside none, or with snapping off.
  /// The layout then puts it in its place.
  _Spot? _besideArrow(Point2 pointer, Point2 halfSize) {
    if (!snaps) return null;
    final target =
        arrowSideTarget(_document, pointer, metrics) ??
        arrowSideTarget(
          _document,
          pointer,
          metrics,
          half: halfSize,
          reach: _pastedArrowReach,
        );
    if (target == null) return null;
    final (arrowId, distance) = target;
    final arrow = _document.arrows[arrowId]!;
    final line = arrowBandWidth(arrow) / 2;
    if (distance <= line) return null;
    final frame = arrowFrame(arrow)!;
    final across = (pointer - frame.middle).dot(frame.n);
    // Clear of the line, so it doesn't join a free end there instead.
    final clear =
        frame.n.x.abs() * halfSize.x +
        frame.n.y.abs() * halfSize.y +
        line +
        ArrowTextLayout.gap;
    final out = math.max(0.0, clear - distance) * across.sign;
    return (middle: pointer + frame.n * out, besideArrow: true);
  }

  /// Between an item and one placed to its right.
  static const _rowGap = AcsStyle.bondLength;

  /// The middle of something [halfSize] around it, lined up by [anchor] from
  /// its middle, in the first gap to the right of [item] that's wide enough,
  /// or else at the end of its row.
  _Spot _besideInRow(_RowItem item, Point2 halfSize, Point2 anchor) {
    final y = _middleOf(item.body).y - anchor.y;
    final (:items, :others) = _rowItems(_document);
    final inTheWay = [
      for (final box in [
        ...others,
        for (final other in items) ...other.boxes,
        for (final id in _document.brackets.keys)
          if (bracketFrame(_document, id, metrics) case final frame?)
            (topLeft: frame.topLeft, bottomRight: frame.bottomRight),
      ])
        if (box.topLeft.y < y + halfSize.y &&
            box.bottomRight.y > y - halfSize.y)
          box,
    ]..sort((a, b) => a.topLeft.x.compareTo(b.topLeft.x));
    var left = item.right + _rowGap;
    for (final box in inTheWay) {
      if (box.bottomRight.x + _rowGap <= left) continue;
      if (box.topLeft.x >= left + 2 * halfSize.x + _rowGap) break;
      left = box.bottomRight.x + _rowGap;
    }
    return (middle: Point2(left + halfSize.x, y), besideArrow: false);
  }

  static Point2 _middleOf(PageBox box) => (box.topLeft + box.bottomRight) * 0.5;

  static bool _boxesOverlap(PageBox a, PageBox b) =>
      a.topLeft.x < b.bottomRight.x &&
      b.topLeft.x < a.bottomRight.x &&
      a.topLeft.y < b.bottomRight.y &&
      b.topLeft.y < a.bottomRight.y;

  /// How far [point] is from [box], 0 inside it.
  static double _boxDistance(PageBox box, Point2 point) => Point2(
    math.max(0, math.max(box.topLeft.x - point.x, point.x - box.bottomRight.x)),
    math.max(0, math.max(box.topLeft.y - point.y, point.y - box.bottomRight.y)),
  ).length;

  /// What stands in [document]'s rows: structures, free texts and pluses, as
  /// arrows and pluses take them ([joinableItems]), lined up by their
  /// letters as those do, and arrows, by their own lines. Each has the boxes
  /// of what belongs to it: its captions or number ([captionBoxes]), or
  /// what's written on an arrow ([arrowBlockBoxes]). The boxes of arrows
  /// anchored to parts of structures, and of any text none of the items
  /// holds, such as one at brackets around several structures, are
  /// [others], as nothing lines up with those. Boxes have the highlight's
  /// padding, as the box a copy is placed by has.
  ({List<_RowItem> items, List<PageBox> others}) _rowItems(Document document) {
    const padding = Point2(HighlightLayout.padding, HighlightLayout.padding);
    PageBox padded(PageBox box) =>
        (topLeft: box.topLeft - padding, bottomRight: box.bottomRight + padding);
    _RowItem item(ItemRef? ref, int? arrowId, PageBox body, List<PageBox> boxes) =>
        (
          ref: ref,
          arrowId: arrowId,
          body: body,
          boxes: boxes,
          right: boxes.map((box) => box.bottomRight.x).reduce(math.max),
        );
    final items = <_RowItem>[];
    final others = <PageBox>[];
    for (final joined in joinableItems(document, metrics, withPluses: true)) {
      final atoms = switch (joined.ref.atomId) {
        final atomId? => _structureOf(document.molecule, atomId),
        null => const <int>{},
      };
      items.add(
        item(joined.ref, null, joined.letters, [
          padded(joined.box),
          ...captionBoxes(
            document,
            atoms,
            {?joined.ref.textId},
            metrics,
          ).map(padded),
        ]),
      );
    }
    for (final MapEntry(key: id, value: arrow) in document.arrows.entries) {
      if (arrow.isAnchored) {
        others.addAll(_arrowBoxes(arrow));
        continue;
      }
      final (topLeft, bottomRight) = arrowBounds(
        arrow.isBranched
            ? arrow.copyWith(branchOut: () => null, branchIn: () => null)
            : arrow,
      );
      items.add(
        item(null, id, (topLeft: topLeft, bottomRight: bottomRight), [
          ..._arrowBoxes(arrow),
          ...arrowBlockBoxes(document, id, metrics).map(padded),
        ]),
      );
    }
    final held = [for (final item in items) ...item.boxes];
    for (final MapEntry(key: id, value: text) in document.texts.entries) {
      final (topLeft, bottomRight) = metrics.textBox(id, text);
      if (!held.any(
        (box) =>
            box.topLeft.x <= topLeft.x &&
            box.topLeft.y <= topLeft.y &&
            box.bottomRight.x >= bottomRight.x &&
            box.bottomRight.y >= bottomRight.y,
      )) {
        others.add(padded((topLeft: topLeft, bottomRight: bottomRight)));
      }
    }
    return (items: items, others: others);
  }

  /// Adds [template] at [target] in one undo step and selects all of it,
  /// atoms it shares included, as a light selection. A regular ring
  /// becomes [_placedRing].
  /// With [spot], it's only written on an arrow where that says so.
  void _placeRing(RingTemplate template, RingTarget target, {_Spot? spot}) {
    final previous = _document;
    final before = _molecule;
    _molecule = addRing(before, template, target, widthOf: spanWidth);
    final atoms = _placedAtoms(before, _molecule, target);
    _clearHoverIds();
    _recordChangeFrom(previous, attaches: spot?.besideArrow ?? true);
    _selectPlaced((atoms: atoms, texts: const {}, arrows: const {}));
    final ring = template.conformation != null || atoms.isEmpty
        ? null
        : ringAt(_molecule, _centroid(_molecule, atoms));
    _placedRing = ring == null || ring.length != template.size ? null : ring;
  }

  /// The atoms of a ring [after] gained over [before] at [target]: its new
  /// atoms and those it bonded to or was placed on.
  static Set<int> _placedAtoms(
    Molecule before,
    Molecule after,
    RingTarget target,
  ) => {
    for (final id in after.atoms.keys)
      if (!before.atoms.containsKey(id)) id,
    for (final MapEntry(key: id, value: bond) in after.bonds.entries)
      if (!before.bonds.containsKey(id)) ...[bond.begin, bond.end],
    ?target.atomId,
    if (before.bonds[target.bondId] case final bond?) ...[
      bond.begin,
      bond.end,
    ],
  };

  static Point2 _centroid(Molecule molecule, Set<int> atomIds) {
    var sum = const Point2(0, 0);
    for (final id in atomIds) {
      sum = sum + molecule.atoms[id]!.position;
    }
    return sum * (1 / atomIds.length);
  }

  /// Keeps [_hoverPosition], so a key pressed again finds the pointer.
  void _clearHoverIds() {
    final position = _hoverPosition;
    _clearHover();
    _hoverPosition = position;
  }

  /// Shows [template] where dropping it at [pagePosition] would put it, or
  /// nothing for null, such as when the drag leaves the canvas.
  void dragRing(RingTemplate template, Point2? pagePosition) {
    _ringDrag = pagePosition == null
        ? null
        : (template: template, pagePosition: pagePosition);
    _clearHover();
  }

  /// Adds the ring being dragged, selected as a light selection. Returns
  /// whether there was one.
  bool dropRing() {
    final drag = _ringDrag;
    if (drag == null) return false;
    _ringDrag = null;
    _placeRing(drag.template, _ringTargetAt(drag.pagePosition, drag.template));
    return true;
  }

  /// Places [template], such as a custom one clicked in the panel, as
  /// [paste] places a copy at [pagePosition], such as the middle of the page
  /// in view, so it covers nothing, selected lightly, as a placed ring is.
  /// Returns whether anything was added.
  bool addTemplateAt(Document template, Point2 pagePosition) {
    if (!paste(template, at: pagePosition)) return false;
    _lightSelection = true;
    _placedRing = null;
    return true;
  }

  /// Places an atom on its own labelled [label], as typing it would label
  /// it, such as a group from the panel's Groups tab: at [pagePosition], or
  /// with [findRoom] where [paste] would place it, as a clicked template
  /// goes. It's then a light selection, added in one undo step. Returns
  /// whether the label could be applied.
  bool placeLabel(String label, Point2 pagePosition, {bool findRoom = false}) {
    if (_gesture != null) return false;
    final before = _document;
    const half = Point2(AcsStyle.bondLength, AcsStyle.bondLength / 2);
    final spot = findRoom ? _spotFor(pagePosition, half) : null;
    final at = spot?.middle ?? pagePosition;
    final (molecule, atomId) = _molecule.addAtom(
      Atom(ChemicalElement.parse('C'), position: pageToModel(at)),
    );
    _molecule = molecule;
    if (!_applyLabel(atomId, label)) {
      _document = before;
      return false;
    }
    _select((atoms: {atomId}, texts: const {}, arrows: const {}));
    _lightSelection = true;
    _placedRing = null;
    _clearHoverIds();
    _recordChangeFrom(before, attaches: spot?.besideArrow ?? true);
    return true;
  }

  /// Moves [template] to [pagePosition], centred on it at first, and on as
  /// a dragged selection moves, snapping as one does, or takes it out for
  /// null, such as when the drag leaves the canvas.
  void dragTemplate(Document template, Point2? pagePosition) {
    if (pagePosition == null) {
      _endTemplateDrag();
      _templateDragCancelled = false;
      return;
    }
    if (_templateDragCancelled || template.isEmpty) return;
    if (_beforeTemplate == null) {
      if (_gesture != null) return;
      final bounds = _boundsWithFrames(
        template,
        _allOf(template),
        template.frames.keys,
      );
      // Brackets alone enclose nothing to place.
      if (bounds == null) return;
      final middle = (bounds.topLeft + bounds.bottomRight) * 0.5;
      final before = _document;
      final (:document, :parts, :frames) = _withPart(
        before,
        template,
        pageShiftToModel(pagePosition - middle),
      );
      _document = document;
      _beforeTemplate = before;
      _placedRing = null;
      _startMoving(parts, pagePosition, keepsSelection: true, frames: frames);
      _gesture!.current = pageToModel(pagePosition);
    }
    move(pagePosition);
  }

  /// Takes the template being dragged out of the drawing again.
  void _endTemplateDrag() {
    final before = _beforeTemplate;
    if (before == null) return;
    _beforeTemplate = null;
    _document = before;
    _gesture = null;
    _select(_nothing);
  }

  /// Drops the template being dragged as a dragged selection is dropped,
  /// merging atoms that land on atoms, adding it in one undo step, and
  /// keeps it selected lightly. Returns whether there was one.
  bool dropTemplate() {
    _templateDragCancelled = false;
    final before = _beforeTemplate;
    final position = _gesture?.lastPosition;
    if (before == null || position == null) return false;
    _beforeTemplate = null;
    final added = _document;
    release(position);
    if (_undoStack.isNotEmpty && identical(_undoStack.last, added)) {
      _undoStack[_undoStack.length - 1] = before;
    }
    _clearHoverIds();
    return true;
  }

  Molecule _withDraggedRing(
    Molecule molecule,
    ({RingTemplate template, Point2 pagePosition}) drag,
  ) => addRing(
    molecule,
    drag.template,
    _ringTargetAt(drag.pagePosition, drag.template),
    widthOf: spanWidth,
  );

  /// The atom or bond under the pointer, or else what [template] around it
  /// comes close to, so it joins the drawing at the usual angles and bond
  /// lengths. A conformation goes around the pointer, sharing at most an
  /// atom. Without [snaps], it goes around the pointer, joining only atoms
  /// its corners land right on. In space, it stays on the page in view, as
  /// a dragged selection does.
  RingTarget _ringTargetAt(
    Point2 pagePosition,
    RingTemplate template, {
    double rotation = 0,
  }) {
    final position = pageToModel(pagePosition);
    final RingTarget target;
    if (!snaps) {
      target = RingTarget.space(position);
    } else if (template.conformation != null) {
      target = snapConformationTarget(
        _molecule,
        template,
        position,
        rotation: rotation,
        atomId: itemAt(pagePosition).atomId,
      );
    } else {
      final (:atomId, :bondId) = itemAt(pagePosition);
      if (atomId != null) return RingTarget.atom(atomId);
      if (bondId != null) return RingTarget.bond(bondId, side: position);
      target = snapRingTarget(
        _molecule,
        template.size,
        position,
        rotation: rotation,
      );
    }
    final centre = target.centre;
    final area = visiblePage;
    if (centre == null ||
        area == null ||
        target.atomId != null ||
        target.bondId != null) {
      return target;
    }
    final page = modelToPage(centre);
    final reach =
        modelToPage(Point2(template.radius, 0)).x + bareAtomHalfSize;
    final shift = shiftIntoView((
      topLeft: page - Point2(reach, reach),
      bottomRight: page + Point2(reach, reach),
    ), area);
    return RingTarget.space(pageToModel(page + shift));
  }

  /// Whether none of [ring]'s bonds is double.
  bool isRingSaturated(List<int> ring) =>
      isRing(_molecule, ring) && isSaturatedRing(_molecule, ring);

  /// Whether [ring] has room for more double bonds than it has.
  bool canUnsaturateRing(List<int> ring) =>
      isRing(_molecule, ring) &&
      !identical(unsaturateRing(_molecule, ring), _molecule);

  /// Makes [ring]'s double bonds single, or gives it as many alternating
  /// double bonds as fit.
  /// A ring drawn with a circle shows its double bonds again for
  /// Unsaturate.
  void setRingSaturated(List<int> ring, bool saturated) {
    if (!isRing(_molecule, ring)) return;
    final before = _document;
    if (isRingCircled(ring)) {
      // A carbon Aromatise left a hydrogen short for the charge it lacks
      // gets it back, as in cyclopentadiene.
      final missing = chargesMissing(_molecule);
      for (final id in ring) {
        final atom = _molecule.atoms[id]!;
        if (!missing.containsKey(id) ||
            atom.explicitHydrogens == null ||
            atom.radical != Radical.none) {
          continue;
        }
        _molecule = _molecule.replaceAtom(
          id,
          Atom(
            atom.element,
            position: atom.position,
            isotope: atom.isotope,
            alias: atom.alias,
            chargeAngle: atom.chargeAngle,
            electronPairs: atom.electronPairs,
            hydrogensFirst: atom.hydrogensFirst,
          ),
        );
      }
      _molecule = localise(_molecule, ringBonds(_molecule, ring));
      if (!saturated) {
        _recordChangeFrom(before);
        return;
      }
    }
    _molecule = saturated
        ? saturateRing(_molecule, ring)
        : unsaturateRing(_molecule, ring);
    _recordChangeFrom(before);
  }

  /// Deletes [ring], keeping what other rings share with it. Atoms it
  /// leaves as lone unlabelled carbons go too, as when deleting a bond.
  void deleteRing(List<int> ring) {
    if (!isRing(_molecule, ring)) return;
    final before = _document;
    _molecule = removeRing(_molecule, ring, _isPlainCarbon);
    _clearHover();
    _recordChangeFrom(before);
  }

  /// The selected atoms that are still in the drawing.
  Set<int> get selectedAtomIds => _selectedIn(_molecule);

  /// The selected texts that are still in the drawing.
  Set<int> get selectedTextIds => _selectedTextsIn(_document);

  /// The selected arrows that are still in the drawing.
  Set<int> get selectedArrowIds => _selectedArrowsIn(_document);

  /// The selected frames that are still in the drawing. Frames are
  /// selected beside the other items, by Select in their popup, a
  /// rectangle around them or Shift+click, and move with the selection,
  /// but stay put when it's turned or mirrored.
  Set<int> get selectedFrameIds => _selectedFramesIn(_document);

  bool get hasSelection =>
      !_isEmpty(_selectedParts) || selectedFrameIds.isNotEmpty;

  static bool _isEmpty(_Parts parts) =>
      parts.atoms.isEmpty && parts.texts.isEmpty && parts.arrows.isEmpty;

  _Parts get _selectedParts => _selectedPartsIn(_document);

  _Parts _selectedPartsIn(Document document) => (
    atoms: _selectedIn(document.molecule),
    texts: _selectedTextsIn(document),
    arrows: _selectedArrowsIn(document),
  );

  Set<int> _selectedIn(Molecule molecule) => {
    for (final id in _selection)
      if (molecule.atoms.containsKey(id)) id,
  };

  Set<int> _selectedTextsIn(Document document) => {
    for (final id in _selectedTexts)
      if (document.texts.containsKey(id)) id,
  };

  Set<int> _selectedArrowsIn(Document document) => {
    for (final id in _selectedArrows)
      if (document.arrows.containsKey(id)) id,
  };

  Set<int> _selectedFramesIn(Document document) => {
    for (final id in _selectedFrames)
      if (document.frames.containsKey(id)) id,
  };

  void _select(_Parts parts, {Set<int> frames = const {}}) {
    _selection = parts.atoms;
    _selectedTexts = parts.texts;
    _selectedArrows = parts.arrows;
    _selectedFrames = frames;
    _lightSelection = false;
  }

  /// Whether keys that act on the selection or else what's under the
  /// pointer act on what's under the pointer, as they do over a light
  /// selection, so a key over one atom of a ring just placed changes only
  /// that atom.
  bool get _pointerWinsOverSelection =>
      _lightSelection &&
      (_hoveredAtomId != null ||
          _hoveredBondId != null ||
          _hoveredChargeAtomId != null ||
          _hoveredElectronMark != null ||
          _hoveredTextId != null ||
          _hoveredArrowId != null ||
          _hoveredBracketId != null ||
          _hoveredFrameId != null ||
          _hoveredRing != null);

  /// Clears a light selection, for a key that acts on what's under the
  /// pointer instead, as drawing on from it would.
  void _dropLightSelection() {
    if (_lightSelection) _select(_nothing);
  }

  /// The ring [_placedRing] while it's still exactly the light selection.
  List<int>? get _placedRingSelected {
    final ring = _placedRing;
    if (ring == null ||
        !_lightSelection ||
        !isRing(_molecule, ring) ||
        _selectedParts.texts.isNotEmpty ||
        _selectedParts.arrows.isNotEmpty ||
        selectedFrameIds.isNotEmpty) {
      return null;
    }
    final selected = selectedAtomIds;
    return selected.length == ring.length && selected.containsAll(ring)
        ? ring
        : null;
  }

  /// Selects what a template just placed, as a light selection.
  void _selectPlaced(_Parts parts) {
    _select(parts);
    _lightSelection = true;
  }

  static const _Parts _nothing = (atoms: {}, texts: {}, arrows: {});

  /// The atoms connected to [atomId] by bonds, partial ones included, as a
  /// transition state or hydrogen-bonded pair is drawn as one structure.
  static Set<int> _structureOf(Molecule molecule, int atomId) =>
      structureOf(molecule, atomId);

  /// [atoms] with the rest of their structures.
  static Set<int> _wholeStructures(Molecule molecule, Iterable<int> atoms) {
    final found = <int>{};
    for (final id in atoms) {
      if (molecule.atoms.containsKey(id) && !found.contains(id)) {
        found.addAll(_structureOf(molecule, id));
      }
    }
    return found;
  }

  /// How many items [parts] holds: structures, texts and arrows.
  static int _itemCount(Document document, _Parts parts) {
    final seen = <int>{};
    var structures = 0;
    for (final id in parts.atoms) {
      if (seen.contains(id)) continue;
      seen.addAll(_structureOf(document.molecule, id));
      structures++;
    }
    return structures + parts.texts.length + parts.arrows.length;
  }

  /// What [group] holds in [document]: the whole structures of its atoms
  /// still drawn, and its texts and arrows still there.
  static _Parts _membersOf(Document document, ItemGroup group) => (
    atoms: _wholeStructures(document.molecule, group.atoms),
    texts: {
      for (final id in group.texts)
        if (document.texts.containsKey(id)) id,
    },
    arrows: {
      for (final id in group.arrows)
        if (document.arrows.containsKey(id)) id,
    },
  );

  static bool _overlap(_Parts a, _Parts b) =>
      a.atoms.any(b.atoms.contains) ||
      a.texts.any(b.texts.contains) ||
      a.arrows.any(b.arrows.contains);

  /// The groups of [document] that [parts] has a share in.
  static List<ItemGroup> _groupsTouching(Document document, _Parts parts) {
    final whole = (
      atoms: _wholeStructures(document.molecule, parts.atoms),
      texts: parts.texts,
      arrows: parts.arrows,
    );
    return [
      for (final group in document.groups)
        if (_overlap(_membersOf(document, group), whole)) group,
    ];
  }

  /// [parts] with the whole structures of its atoms, and every group they
  /// share in, whole too, and the groups those share in, and so on.
  static _Parts _withGroups(Document document, _Parts parts) {
    var atoms = _wholeStructures(document.molecule, parts.atoms);
    final texts = {...parts.texts};
    final arrows = {...parts.arrows};
    final pending = [...document.groups];
    var added = true;
    while (added) {
      added = false;
      for (final group in [...pending]) {
        final members = _membersOf(document, group);
        if (!_overlap(members, (atoms: atoms, texts: texts, arrows: arrows))) {
          continue;
        }
        pending.remove(group);
        atoms = {...atoms, ...members.atoms};
        texts.addAll(members.texts);
        arrows.addAll(members.arrows);
        added = true;
      }
    }
    return (atoms: atoms, texts: texts, arrows: arrows);
  }

  /// [document] without ids of deleted items in its groups, so an atom that
  /// gets a deleted one's id doesn't join its group, and without groups left
  /// with fewer than two items. The document itself when that's all of them.
  static Document _withLiveGroups(Document document) {
    if (document.groups.isEmpty) return document;
    var changed = false;
    final live = <ItemGroup>[];
    for (final group in document.groups) {
      final members = _membersOf(document, group);
      if (_itemCount(document, members) < 2) {
        changed = true;
        continue;
      }
      final atoms = {
        for (final id in group.atoms)
          if (document.molecule.atoms.containsKey(id)) id,
      };
      if (atoms.length == group.atoms.length &&
          members.texts.length == group.texts.length &&
          members.arrows.length == group.arrows.length) {
        live.add(group);
        continue;
      }
      changed = true;
      live.add(
        ItemGroup(atoms: atoms, texts: members.texts, arrows: members.arrows),
      );
    }
    return changed ? document.withGroups(live) : document;
  }

  /// Whether Group would join something: the selection holds two items or
  /// more, counting a structure partly selected as a whole, and a group as
  /// one item, and isn't just one group already.
  bool get canGroupSelection {
    if (_gesture != null || !hasSelection) return false;
    final grouped = _withGroups(_document, _selectedParts);
    return _itemCount(_document, grouped) - _groupedItemsSaved(grouped) > 1;
  }

  /// How many fewer items [parts] counts as with its groups as one each.
  int _groupedItemsSaved(_Parts parts) => [
    for (final group in _groupsTouching(_document, parts))
      _itemCount(_document, _membersOf(_document, group)) - 1,
  ].fold(0, (sum, saved) => sum + saved);

  /// Joins the selection's items, with the whole structures of its atoms and
  /// the groups they're in, into one group, which then moves as one item, in
  /// one undo step. Selects all of it. Returns whether it grouped.
  bool groupSelection() {
    if (!canGroupSelection) return false;
    final selected = _selectedParts;
    final grouped = _withGroups(_document, selected);
    final before = _document;
    final merged = _groupsTouching(_document, grouped).toSet();
    _document = _document.withGroups([
      for (final group in _document.groups)
        if (!merged.contains(group)) group,
      ItemGroup(
        atoms: grouped.atoms,
        texts: grouped.texts,
        arrows: grouped.arrows,
      ),
    ]);
    _select(grouped);
    _recordChangeFrom(before);
    return true;
  }

  /// One atom of each structure the selection has a share in that could
  /// take a formula caption: not in the legend, and not showing its
  /// formula already.
  List<int> get _structuresWithoutFormula {
    if (_gesture != null || !hasSelection) return const [];
    final molecule = _molecule;
    final done = <int>{
      ...legend.fragmentAtomIds,
      for (final text in _document.texts.values)
        if (text.captionOf case final atomId?
            when text.showsFormula && molecule.atoms.containsKey(atomId))
          ...structureOf(molecule, atomId),
    };
    final found = <int>[];
    for (final id in _selectedParts.atoms) {
      if (!molecule.atoms.containsKey(id) || done.contains(id)) continue;
      final structure = structureOf(molecule, id);
      done.addAll(structure);
      found.add(structure.reduce(math.min));
    }
    return found;
  }

  /// Whether Add Formula would add a formula caption.
  bool get canAddFormula => _structuresWithoutFormula.isNotEmpty;

  /// Adds a caption with the molecular formula and molar mass under each
  /// structure the selection has a share in, after its other captions, in
  /// one undo step. They're worked out again whenever the structure
  /// changes. Returns whether it added any.
  bool addFormula() {
    final atomIds = _structuresWithoutFormula;
    if (atomIds.isEmpty) return false;
    final before = _document;
    final molecule = _molecule;
    for (final atomId in atomIds) {
      final atoms = structureOf(molecule, atomId);
      final positions = [
        for (final id in atoms) molecule.atoms[id]!.position,
        for (final text in _document.texts.values)
          if (atoms.contains(text.captionOf)) text.position,
      ];
      // Below everything else, so it's stacked last; the layout centres it.
      final lowest = positions.map((point) => point.y).reduce(math.min);
      final (document, _) = _document.addText(
        TextItem(
          formulaCaptionRuns(molecularFormula(molecule, atoms)),
          position: Point2(molecule.atoms[atomId]!.position.x, lowest - 1),
          captionOf: atomId,
          showsFormula: true,
        ),
      );
      _document = document;
    }
    _recordChangeFrom(before);
    return true;
  }

  /// One atom of each structure the selection has a share in that has no
  /// compound number yet, not counting the legend's fragments.
  List<int> get _structuresWithoutNumber {
    if (_gesture != null || !hasSelection) return const [];
    final molecule = _molecule;
    final done = <int>{...legend.fragmentAtomIds};
    final found = <int>[];
    for (final id in _selectedParts.atoms) {
      if (!molecule.atoms.containsKey(id) || done.contains(id)) continue;
      final structure = structureOf(molecule, id);
      done.addAll(structure);
      if (hasCompoundNumber(_document, id)) continue;
      found.add(structure.reduce(math.min));
    }
    return found;
  }

  /// The selected texts that can take a compound number, such as NADH on
  /// an arrow, not counting definitions, in reading order.
  List<int> get _textsWithoutNumber {
    if (_gesture != null || !hasSelection) return const [];
    final selected = _selectedParts.texts;
    if (selected.isEmpty) return const [];
    final definitions = {
      for (final definition in legend.definitions) definition.textId,
    };
    final found = [
      for (final id in selected)
        if (!definitions.contains(id) && canTakeNumber(_document, id)) id,
    ];
    // Top to bottom, each line left to right; y is up in molfile
    // coordinates.
    found.sort((a, b) {
      final pa = _document.texts[a]!.position;
      final pb = _document.texts[b]!.position;
      final byHeight = pb.y.compareTo(pa.y);
      return byHeight != 0 ? byHeight : pa.x.compareTo(pb.x);
    });
    return found;
  }

  /// Whether Add Number would add a compound number.
  bool get canAddNumber =>
      _structuresWithoutNumber.isNotEmpty || _textsWithoutNumber.isNotEmpty;

  /// Adds a bold compound number under each structure the selection has a
  /// share in that has none, above its other captions, and under each
  /// selected text that can take one, such as NADH on an arrow, in one undo
  /// step: the number of the same compound elsewhere in the drawing, or
  /// the next free one. With [roman], the numbers are Roman numerals, as
  /// for intermediates, counted apart from whole numbers. Returns whether
  /// it added any.
  bool addNumber({bool roman = false}) {
    final atomIds = _structuresWithoutNumber;
    final textIds = _textsWithoutNumber;
    if (atomIds.isEmpty && textIds.isEmpty) return false;
    final before = _document;
    _document = withCompoundNumbers(
      _document,
      atomIds,
      textIds: textIds,
      roman: roman,
    );
    _recordChangeFrom(before);
    return true;
  }

  /// Whether text [textId] can take a compound number from its popup.
  bool canAddNumberTo(int textId) =>
      _gesture == null &&
      canTakeNumber(_document, textId) &&
      !legend.definitions.any((definition) => definition.textId == textId);

  /// Adds a bold compound number under text [textId], such as NADH on an
  /// arrow, as Add Number does for a selection, a Roman numeral with
  /// [roman]. Returns whether it did.
  bool addNumberTo(int textId, {bool roman = false}) {
    if (!canAddNumberTo(textId)) return false;
    final before = _document;
    _document = withCompoundNumbers(
      _document,
      const [],
      textIds: [textId],
      roman: roman,
    );
    _recordChangeFrom(before);
    return true;
  }

  /// The compound number under the pointer, or null when there's none.
  int? get _hoveredNumberId {
    final textId = _hoveredTextId;
    if (textId == null || _gesture != null) return null;
    final text = _document.texts[textId];
    return text != null && compoundNumber(text) != null ? textId : null;
  }

  /// Whether the pointer is over a compound number, which digit keys then
  /// retype ([typeOnHoveredNumber]).
  bool get isOverNumber => _hoveredNumberId != null;

  /// Retypes the compound number under the pointer as [digit], or, when
  /// [continues] and nothing has changed since the last digit on it, adds
  /// [digit] to the digits typed so far, up to three, in their undo step.
  /// A number doesn't start with 0, so a first 0 changes nothing. Keeps
  /// the number's style, and a Roman number stays Roman, so 13 makes it
  /// XIII; 50, 100 and 500 change nothing there, as a lone L, C or D reads
  /// as a letter. Returns whether the pointer was over a number.
  bool typeOnHoveredNumber(int digit, {required bool continues}) {
    final textId = _hoveredNumberId;
    if (textId == null) return false;
    final step = _numberStep;
    final extending =
        continues &&
        step != null &&
        step.textId == textId &&
        identical(step.after, _document) &&
        step.digits.length < 3;
    final digits = '${extending ? step.digits : ''}$digit';
    if (digits == '0') return true;
    final roman = compoundNumber(_document.texts[textId]!)!.roman;
    final written = roman ? romanNumeral(int.parse(digits)) : digits;
    if (roman && romanValue(written) == null) return true;
    if (extending) {
      if (!identical(step.before, step.after)) {
        if (_undoStack.isEmpty || !identical(_undoStack.last, step.before)) {
          return true;
        }
        _undoStack.removeLast();
      }
      _document = step.before;
    }
    final before = _document;
    final text = _document.texts[textId]!;
    final first = text.runs.firstOrNull;
    _document = _document.replaceText(
      textId,
      text.withRuns([
        TextRun(
          written,
          bold: first?.bold ?? false,
          italic: first?.italic ?? false,
          smallCaps: first?.smallCaps ?? false,
        ),
      ]),
    );
    _recordChangeFrom(before);
    _numberStep = (
      textId: textId,
      digits: digits,
      before: before,
      after: _document,
    );
    return true;
  }

  /// The number the last digit key retyped, the digits typed on it so far,
  /// and the drawing before and after, so [typeOnHoveredNumber] can add
  /// the next digit.
  ({int textId, String digits, Document before, Document after})?
  _numberStep;

  /// Whether the selection has a share in a group.
  bool get canUngroupSelection =>
      _gesture == null &&
      hasSelection &&
      _groupsTouching(_document, _selectedParts).isNotEmpty;

  /// Splits every group the selection has a share in into its items again,
  /// in one undo step. Returns whether it ungrouped.
  bool ungroupSelection() {
    if (!canUngroupSelection) return false;
    final split = _groupsTouching(_document, _selectedParts).toSet();
    final before = _document;
    _document = _document.withGroups([
      for (final group in _document.groups)
        if (!split.contains(group)) group,
    ]);
    _recordChangeFrom(before);
    return true;
  }

  /// The selected atoms as a group of their own, for Save as Group…, with an
  /// attachment point in place of the atom beyond the one bond joining them
  /// to the rest of their structure, or why they can't be one.
  ({Molecule? group, String? problem}) get selectionAsGroup {
    final atoms = _selectedParts.atoms;
    if (atoms.isEmpty) {
      return (group: null, problem: 'Select the atoms of the group.');
    }
    final crossing = [
      for (final bond in _molecule.bonds.values)
        if (atoms.contains(bond.begin) != atoms.contains(bond.end)) bond,
    ];
    if (crossing.length != 1) {
      return (
        group: null,
        problem: crossing.isEmpty
            ? 'It\'s bonded to nothing outside it, so there\'s nowhere to '
                  'attach it. Select part of a structure joined to the rest '
                  'by one bond.'
            : 'It\'s joined to the rest by ${crossing.length} bonds, but a '
                  'group is bonded through one.',
      );
    }
    final bond = crossing.single;
    if (bond.order != BondOrder.single) {
      return (
        group: null,
        problem: 'It\'s joined to the rest by a multiple bond, but a group '
            'is bonded through a single one.',
      );
    }
    final beyond = atoms.contains(bond.begin) ? bond.end : bond.begin;
    var group = _molecule;
    for (final id in _molecule.atoms.keys) {
      if (id != beyond && !atoms.contains(id)) group = group.removeAtom(id);
    }
    group = group.replaceAtom(
      beyond,
      Atom(
        ChemicalElement.parse('C'),
        position: _molecule.atoms[beyond]!.position,
        alias: attachmentPointAlias,
      ),
    );
    return (group: group, problem: drawnGroupProblem(group));
  }

  /// The selected atoms with the bonds between them, and the selected texts
  /// and arrows, for copying, or null when nothing is selected. Bonds keep
  /// their order, so the copy's crossings keep which bond is in front.
  /// Captions copied with part of their structure stay its captions, texts
  /// on arrows copied with their arrow stay on it, and the others are free.
  /// Arrows join the structures copied with them, and brackets come along
  /// when all they enclose does, with the texts at their corners.
  Document? get selectedPart {
    final parts = _selectedParts;
    final frames = selectedFrameIds;
    if (_isEmpty(parts) && frames.isEmpty) return null;
    final ids = parts.atoms;
    int? copiedAtom(int? atomId) {
      if (atomId == null || ids.contains(atomId)) return atomId;
      if (!_molecule.atoms.containsKey(atomId)) return null;
      final left = _structureOf(_molecule, atomId).where(ids.contains);
      return left.isEmpty ? null : left.reduce(math.min);
    }

    final brackets = {
      for (final MapEntry(key: id, value: bracket)
          in _document.brackets.entries)
        if (_encloses(parts, bracketItems(_document, id)))
          id: bracket.copyWith(
            atoms: bracket.atoms.where(ids.contains).toSet(),
            texts: bracket.texts.where(parts.texts.contains).toSet(),
            arrows: bracket.arrows.where(parts.arrows.contains).toSet(),
          ),
    };

    ItemRef? copiedItem(ItemRef? ref) => switch (ref) {
      ItemRef(atomId: final atomId?) => switch (copiedAtom(atomId)) {
        final id? => ItemRef.atom(id),
        null => null,
      },
      ItemRef(textId: final textId?) when parts.texts.contains(textId) =>
        ref,
      _ => null,
    };

    TextItem copied(TextItem text) {
      if (text.plusAfter != null || text.plusBefore != null) {
        return text.joiningPlus(
          copiedItem(text.plusAfter),
          copiedItem(text.plusBefore),
        );
      }
      if (text.numberOf case final namedId?) {
        return parts.texts.contains(namedId) ? text : text.numbering(null);
      }
      if (text.onArrow case final arrowId?) {
        return parts.arrows.contains(arrowId) ? text : text.writtenOn(null);
      }
      if (text.onBracket case final bracketId?) {
        return brackets.containsKey(bracketId) ? text : text.atBracket(null);
      }
      if (text.coefficientOf case final item?) {
        return text.coefficientFor(copiedItem(item));
      }
      final atomId = text.captionOf;
      if (atomId == null || ids.contains(atomId)) return text;
      return text.captioning(copiedAtom(atomId));
    }

    // Parts left out of the copy leave their ends anchored to nothing.
    final copiedAtoms = {for (final id in ids) id: id};
    final copiedBonds = {
      for (final MapEntry(key: id, value: bond) in _molecule.bonds.entries)
        if (ids.contains(bond.begin) && ids.contains(bond.end)) id: id,
    };
    Arrow copiedArrow(Arrow arrow) {
      final branched = branchJoining(
        branchJoining(arrow, copiedItem(arrow.branchOut?.joins), out: true),
        copiedItem(arrow.branchIn?.joins),
        out: false,
      );
      return branched
          .joiningItems(
            [for (final ref in arrow.fromItems) ?copiedItem(ref)],
            [for (final ref in arrow.toItems) ?copiedItem(ref)],
          )
          .withReagents({for (final id in arrow.reagents) ?copiedAtom(id)})
          .anchoring(
            _partMapped(arrow.tailPart, copiedAtoms, copiedBonds),
            _partMapped(arrow.headPart, copiedAtoms, copiedBonds),
          );
    }

    return _withLiveGroups(
      Document(
        molecule: Molecule(
          atoms: {for (final id in ids) id: _molecule.atoms[id]!},
          bonds: {
            for (final MapEntry(key: id, value: bond)
                in _molecule.bonds.entries)
              if (ids.contains(bond.begin) && ids.contains(bond.end)) id: bond,
          },
        ),
        texts: {for (final id in parts.texts) id: copied(_document.texts[id]!)},
        arrows: {
          for (final id in parts.arrows) id: copiedArrow(_document.arrows[id]!),
        },
        groups: [
          for (final group in _document.groups)
            ItemGroup(
              atoms: group.atoms.where(ids.contains).toSet(),
              texts: group.texts.where(parts.texts.contains).toSet(),
              arrows: group.arrows.where(parts.arrows.contains).toSet(),
            ),
        ],
        brackets: brackets,
        frames: {for (final id in frames) id: _document.frames[id]!},
      ),
    );
  }

  /// Whether [parts] holds all of [items], which hold something.
  static bool _encloses(_Parts parts, _Parts items) =>
      (items.atoms.isNotEmpty ||
          items.texts.isNotEmpty ||
          items.arrows.isNotEmpty) &&
      parts.atoms.containsAll(items.atoms) &&
      parts.texts.containsAll(items.texts) &&
      parts.arrows.containsAll(items.arrows);

  static _Parts _allOf(Document document) => (
    atoms: document.molecule.atoms.keys.toSet(),
    texts: document.texts.keys.toSet(),
    arrows: document.arrows.keys.toSet(),
  );

  /// Adds [part], such as one copied, and selects it instead of what was
  /// selected, so it can be moved, turned or deleted at once. Its middle
  /// goes to [at], such as where a popup was opened, or else to the
  /// pointer, kept on the page in view, or else to the middle of the view.
  /// Over an item, close to its right or where it would overlap one, it goes
  /// to the item's right instead, level with it, as [_spotFor] finds it, so
  /// it merges with nothing and covers nothing until it's dragged onto the
  /// drawing.
  /// Returns whether anything was added.
  bool paste(Document part, {Point2? at}) {
    if (part.isEmpty || _gesture != null) return false;
    final bounds = _boundsWithFrames(part, _allOf(part), part.frames.keys)!;
    final middle = (bounds.topLeft + bounds.bottomRight) * 0.5;
    final halfSize = (bounds.bottomRight - bounds.topLeft) * 0.5;
    final placed = at ?? _hoverPosition;
    final area = visiblePage;
    final pointer =
        placed ??
        (area == null ? middle : (area.topLeft + area.bottomRight) * 0.5);
    // Copied frames are placed by their pages, and else what's copied lines
    // up by its items without their captions.
    final copied = _rowItems(part).items;
    final spot = _spotFor(
      pointer,
      halfSize,
      anchor: part.frames.isNotEmpty || copied.isEmpty
          ? const Point2(0, 0)
          : _middleOf(copied.map((item) => item.body).reduce(boxAround)) -
                middle,
      keepInView: placed != null,
      isStructure:
          part.frames.isEmpty &&
          copied.length == 1 &&
          copied.single.ref?.atomId != null,
    );
    final shift = spot.middle - middle;
    final before = _document;
    final added = _withPart(_document, part, pageShiftToModel(shift));
    _document = added.document;
    _select(added.parts, frames: added.frames);
    _clearHoverIds();
    _recordChangeFrom(before, attaches: spot.besideArrow);
    return true;
  }

  /// Adds [text], such as part of a text copied from its field or from
  /// another program, as a new text read as if it had been typed, and
  /// selects it, placed as [paste] places a copied drawing. Returns its id,
  /// or null when nothing was added, as for text without letters.
  int? pasteText(String text, {Point2? at}) {
    final typed = StyledText.plain(
      text
          .replaceAll('\r\n', '\n')
          .replaceAll('\r', '\n')
          .replaceAll('\t', ' ')
          .trim(),
    );
    final runs = typed.formatted.toRuns();
    if (isBlankText(runs)) return null;
    final (part, _) = Document().addText(
      TextItem(runs, position: const Point2(0, 0), typed: typed.toRuns()),
    );
    if (!paste(part, at: at)) return null;
    return selectedTextIds.single;
  }

  /// [part] with its atoms and bonds given the ids [atomIds] and [bondIds]
  /// map them to, or null when one of them isn't there.
  static ArrowPart? _partMapped(
    ArrowPart? part,
    Map<int, int> atomIds,
    Map<int, int> bondIds,
  ) {
    if (part == null) return null;
    int? atom(int? id) => id == null ? null : atomIds[id];
    return switch (part.kind) {
      ArrowPartKind.atom => switch (atom(part.atomId)) {
        final id? => ArrowPart.atom(id),
        null => null,
      },
      ArrowPartKind.charge => switch (atom(part.atomId)) {
        final id? => ArrowPart.charge(id),
        null => null,
      },
      ArrowPartKind.electron => switch (atom(part.atomId)) {
        final id? => ArrowPart.electron(id, part.index!),
        null => null,
      },
      ArrowPartKind.bond => switch (bondIds[part.bondId]) {
        final id? => ArrowPart.bond(id),
        null => null,
      },
      ArrowPartKind.newBond => switch ((
        atom(part.atomId),
        atom(part.otherAtomId),
      )) {
        (final a?, final b?) => ArrowPart.newBond(a, b),
        _ => null,
      },
    };
  }

  /// [document] with [part] added, shifted by [delta] in model coordinates,
  /// with new ids, and what it became.
  ({Document document, _Parts parts, Set<int> frames}) _withPart(
    Document document,
    Document part,
    Point2 delta,
  ) {
    var molecule = document.molecule;
    final ids = <int, int>{};
    for (final MapEntry(key: id, value: atom) in part.molecule.atoms.entries) {
      final int newId;
      (molecule, newId) = molecule.addAtom(
        _copyAtom(
          atom,
          position: atom.position + delta,
          chargeAngle: atom.chargeAngle,
        ),
      );
      ids[id] = newId;
    }
    final bondIds = <int, int>{};
    for (final MapEntry(key: bondId, value: bond)
        in part.molecule.bonds.entries) {
      final int newBondId;
      (molecule, newBondId) = molecule.addBond(
        Bond(
          ids[bond.begin]!,
          ids[bond.end]!,
          order: bond.order,
          stereo: bond.stereo,
          doubleBondSide: bond.doubleBondSide,
          delocalised: bond.delocalised,
          dashedLines: bond.dashedLines,
        ),
      );
      bondIds[bondId] = newBondId;
    }
    ItemRef? pastedAtom(ItemRef? ref) => switch (ids[ref?.atomId]) {
      final id? => ItemRef.atom(id),
      null => null,
    };
    document = document.withMolecule(molecule);
    final arrowIds = <int, int>{};
    for (final MapEntry(key: id, value: arrow) in part.arrows.entries) {
      final int newId;
      (document, newId) = document.addArrow(
        arrow
            .copyWith(tail: arrow.tail + delta, head: arrow.head + delta)
            .joiningItems(
              [for (final ref in arrow.fromItems) ?pastedAtom(ref)],
              [for (final ref in arrow.toItems) ?pastedAtom(ref)],
            )
            .withReagents({for (final id in arrow.reagents) ?ids[id]})
            .anchoring(
              _partMapped(arrow.tailPart, ids, bondIds),
              _partMapped(arrow.headPart, ids, bondIds),
            ),
      );
      arrowIds[id] = newId;
    }
    final textIds = <int, int>{};
    ItemRef? pasted(ItemRef? ref) => switch (ref) {
      ItemRef(textId: final textId?) => switch (textIds[textId]) {
        final id? => ItemRef.text(id),
        null => null,
      },
      _ => pastedAtom(ref),
    };
    for (final MapEntry(key: id, value: text) in part.texts.entries) {
      final moved = text.movedTo(text.position + delta);
      final int newId;
      (document, newId) = document.addText(switch (text) {
        TextItem(onArrow: final arrowId?) => moved.writtenOn(arrowIds[arrowId]),
        TextItem(captionOf: final atomId?) => moved.captioning(ids[atomId]),
        TextItem(coefficientOf: final item?) => moved.coefficientFor(
          pastedAtom(item),
        ),
        TextItem(onBracket: _?) => moved.atBracket(null),
        TextItem(numberOf: _?) => moved.numbering(null),
        _ when text.plusAfter != null || text.plusBefore != null =>
          moved.joiningPlus(null, null),
        _ => moved,
      });
      textIds[id] = newId;
    }
    for (final MapEntry(key: id, value: text) in part.texts.entries) {
      if (text.levelWith case final target?
          when text.captionOf != null && textIds.containsKey(target)) {
        final newId = textIds[id]!;
        document = document.replaceText(
          newId,
          document.texts[newId]!.levelingWith(textIds[target]),
        );
      }
    }
    Set<int> mapped(Set<int> old, Map<int, int> newIds) => {
      for (final id in old) ?newIds[id],
    };
    final bracketIds = <int, int>{};
    for (final MapEntry(key: id, value: bracket) in part.brackets.entries) {
      final int newId;
      (document, newId) = document.addBracket(
        bracket.copyWith(
          atoms: mapped(bracket.atoms, ids),
          texts: mapped(bracket.texts, textIds),
          arrows: mapped(bracket.arrows, arrowIds),
        ),
      );
      bracketIds[id] = newId;
    }
    for (final MapEntry(key: id, value: text) in part.texts.entries) {
      final newId = textIds[id]!;
      if (bracketIds[text.onBracket] case final bracketId?) {
        document = document.replaceText(
          newId,
          document.texts[newId]!.atBracket(bracketId),
        );
      }
      if (textIds[text.numberOf] case final namedId?) {
        document = document.replaceText(
          newId,
          document.texts[newId]!.numbering(namedId),
        );
      }
      if (textIds[text.coefficientOf?.textId] case final namedId?) {
        document = document.replaceText(
          newId,
          document.texts[newId]!.coefficientFor(ItemRef.text(namedId)),
        );
      }
      if (text.plusAfter != null || text.plusBefore != null) {
        document = document.replaceText(
          newId,
          document.texts[newId]!.joiningPlus(
            pasted(text.plusAfter),
            pasted(text.plusBefore),
          ),
        );
      }
    }
    for (final MapEntry(key: id, value: arrow) in part.arrows.entries) {
      if (arrowItems(arrow).every((ref) => ref.textId == null)) continue;
      final newId = arrowIds[id]!;
      document = document.replaceArrow(
        newId,
        document.arrows[newId]!.joiningItems(
          [for (final ref in arrow.fromItems) ?pasted(ref)],
          [for (final ref in arrow.toItems) ?pasted(ref)],
        ),
      );
    }
    // Branches join the copies too, or nothing where what they joined
    // wasn't copied: with the ids they came with, they'd join whatever has
    // those ids here, such as the originals the copy was made from.
    for (final MapEntry(key: id, value: arrow) in part.arrows.entries) {
      if (arrow.branchOut?.joins == null && arrow.branchIn?.joins == null) {
        continue;
      }
      final newId = arrowIds[id]!;
      document = document.replaceArrow(
        newId,
        branchJoining(
          branchJoining(
            document.arrows[newId]!,
            pasted(arrow.branchOut?.joins),
            out: true,
          ),
          pasted(arrow.branchIn?.joins),
          out: false,
        ),
      );
    }
    final frameIds = <int>{};
    for (final frame in part.frames.values) {
      final int newId;
      (document, newId) = document.addFrame(
        frame.copyWith(topLeft: frame.topLeft + delta),
      );
      frameIds.add(newId);
    }
    return (
      document: document.withGroups([
        ...document.groups,
        for (final group in part.groups)
          ItemGroup(
            atoms: mapped(group.atoms, ids),
            texts: mapped(group.texts, textIds),
            arrows: mapped(group.arrows, arrowIds),
          ),
      ]),
      parts: (
        atoms: ids.values.toSet(),
        texts: textIds.values.toSet(),
        arrows: arrowIds.values.toSet(),
      ),
      frames: frameIds,
    );
  }

  /// Selects everything. Returns whether there's anything.
  bool selectAll() {
    _select(_allOf(_document), frames: _document.frames.keys.toSet());
    _clearHoverIds();
    return hasSelection;
  }

  /// Selects just these, as Select in an atom's, bond's, ring's, arrow's,
  /// text's or frame's popup does, leaving out any that are gone.
  void select({
    Set<int> atoms = const {},
    Set<int> texts = const {},
    Set<int> arrows = const {},
    Set<int> frames = const {},
  }) {
    _select(
      (atoms: {...atoms}, texts: {...texts}, arrows: {...arrows}),
      frames: {...frames},
    );
    _clearHoverIds();
  }

  /// Selects frame [frameId] with what it holds, as Select in its popup
  /// does, so Align lines the content up on the frame.
  void selectFrameWithContents(int frameId) {
    if (!_document.frames.containsKey(frameId)) return;
    _select(_frameContents(_document, frameId), frames: {frameId});
    _clearHoverIds();
  }

  /// Returns whether anything was selected.
  bool clearSelection() {
    final hadSelection = hasSelection;
    _select(_nothing);
    _hoveredSelectionPart = SelectionPart.none;
    return hadSelection;
  }

  /// Deletes the selected atoms with their bonds, and the selected texts and
  /// arrows. Neighbours outside the selection stay, as when deleting a
  /// single atom. A ring just placed is deleted as its popup's trash can
  /// deletes it, keeping what it shares with other rings. Returns whether
  /// anything was selected.
  ///
  /// A drag going on ends first, as what it moves or turns is gone after:
  /// a template being dragged is taken out again, which is all there is
  /// to delete then.
  bool deleteSelection() {
    if (_beforeTemplate != null) {
      cancel();
      return true;
    }
    if (_gesture != null) cancel();
    cancelPreview();
    final parts = _selectedParts;
    final frames = selectedFrameIds;
    if (_isEmpty(parts) && frames.isEmpty) return false;
    if (_placedRingSelected case final ring?) {
      _select(_nothing);
      deleteRing(ring);
      return true;
    }
    final before = _document;
    for (final id in parts.atoms) {
      _molecule = _molecule.removeAtom(id);
    }
    for (final id in parts.texts) {
      _document = _document.removeText(id);
    }
    for (final id in parts.arrows) {
      _document = _document.removeArrow(id);
    }
    for (final id in frames) {
      _document = _document.removeFrame(id);
    }
    _select(_nothing);
    _clearHover();
    _recordChangeFrom(before);
    return true;
  }

  /// The box around the selection on the page, with the atoms' labels and
  /// charges, the brackets around what it holds and the pages of its
  /// frames, or null when nothing is selected.
  ({Point2 topLeft, Point2 bottomRight})? get selectionBounds =>
      _boundsWithFrames(_document, _selectedParts, selectedFrameIds);

  /// [selectionBounds] with the captions of the structures the selection
  /// has a share in and the numbers of its texts, which the selection's
  /// popup keeps clear of, so a number or formula added from it shows.
  ({Point2 topLeft, Point2 bottomRight})? get selectionPopupBounds {
    final bounds = selectionBounds;
    if (bounds == null) return null;
    final parts = _selectedParts;
    final document = _pendingDocument();
    final molecule = document.molecule;
    final structures = <int>{};
    for (final id in parts.atoms) {
      if (molecule.atoms.containsKey(id) && !structures.contains(id)) {
        structures.addAll(structureOf(molecule, id));
      }
    }
    final captions = {
      for (final MapEntry(key: id, value: text) in document.texts.entries)
        if (!parts.texts.contains(id) &&
            (structures.contains(text.captionOf) ||
                parts.texts.contains(text.numberOf)))
          id,
    };
    if (captions.isEmpty) return bounds;
    final around = _boundsOf(
      document,
      (atoms: const {}, texts: captions, arrows: const {}),
    )!;
    return boxAround(bounds, around);
  }

  /// [parts]' box on the page with the pages of [frameIds], or null when
  /// there's nothing.
  PageBox? _boundsWithFrames(
    Document document,
    _Parts parts,
    Iterable<int> frameIds,
  ) {
    var bounds = _boundsOf(document, parts);
    for (final id in frameIds) {
      final page = framePageBox(document.frames[id]!);
      bounds = bounds == null ? page : boxAround(bounds, page);
    }
    return bounds;
  }

  /// [parts]' box on the page, with charges unless [withCharges] is false,
  /// and the highlight's padding. Without charges, it also leaves out
  /// subscripts' drop below labels, and takes a text as its first line of
  /// letters ([textRowBox]), so its middle is where joined arrows and
  /// pluses line up a row: through the middle of the letters of CH₄ or
  /// Na⁺, with a text's lower lines hanging below.
  ({Point2 topLeft, Point2 bottomRight})? _boundsOf(
    Document document,
    _Parts parts, {
    bool withCharges = true,
  }) {
    if (_isEmpty(parts)) return null;
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    void include((Point2, Point2) box) {
      final (topLeft, bottomRight) = box;
      left = math.min(left, topLeft.x);
      top = math.min(top, topLeft.y);
      right = math.max(right, bottomRight.x);
      bottom = math.max(bottom, bottomRight.y);
    }

    for (final id in parts.atoms) {
      final (:topLeft, :bottomRight) = atomBox(
        document.molecule,
        id,
        metrics,
        withCharges: withCharges,
        withSubscripts: withCharges,
      );
      include((topLeft, bottomRight));
    }
    for (final id in parts.texts) {
      final text = document.texts[id]!;
      include(
        withCharges
            ? metrics.textBox(id, text)
            : textRowBox(id, text, metrics),
      );
    }
    for (final id in parts.arrows) {
      include(arrowBounds(document.arrows[id]!));
    }
    for (final id in document.brackets.keys) {
      if (!_encloses(parts, bracketItems(document, id))) continue;
      final frame = bracketFrame(document, id, metrics)!;
      include((frame.topLeft, frame.bottomRight));
    }
    const padding = HighlightLayout.padding;
    return (
      topLeft: Point2(left - padding, top - padding),
      bottomRight: Point2(right + padding, bottom + padding),
    );
  }

  /// How far above the selection its rotation handle sits, and how close to
  /// it a press grabs it, in points: anywhere on its white disc and a little
  /// around it, before anything else there. Both shrink as the handle does
  /// when zoomed in ([CanvasView.handleScale]).
  double get _handleDistance =>
      (RotationHandleOp.discRadius + 1.5) * view.handleScale;
  double get rotationHandleGrabRadius =>
      (RotationHandleOp.discRadius + 0.5) * view.handleScale;

  /// How far above the selection the rotation handle's disc reaches, in
  /// points at full handle size.
  static const rotationHandleRoom = 2 * RotationHandleOp.discRadius + 1.5;

  /// Where the selection's rotation handle is while nothing is pressed, in
  /// page coordinates, so the canvas can name it in a tooltip.
  Point2? get restingRotationHandle => _gesture == null
      ? _rotationHandleOf(_document, _selectedParts)?.centre
      : null;

  /// Above the selection, or where that's off the page in view, such as at
  /// its top edge, to its right, its left or below it: centred on it above
  /// or below, and level with its middle beside it, as the popup below it
  /// could hide it there. Only selections with atoms or arrows have one,
  /// because texts stay upright and turning them alone would only move them
  /// about.
  RotationHandleOp? _rotationHandleOf(Document document, _Parts parts) {
    if (parts.atoms.isEmpty && parts.arrows.isEmpty) return null;
    final (:topLeft, :bottomRight) = _boundsOf(document, parts)!;
    final middle = (topLeft + bottomRight) * 0.5;
    final places = [
      Point2(middle.x, topLeft.y - _handleDistance),
      Point2(bottomRight.x + _handleDistance, middle.y),
      Point2(topLeft.x - _handleDistance, middle.y),
      Point2(middle.x, bottomRight.y + _handleDistance),
    ];
    final area = visiblePage;
    final radius = RotationHandleOp.radius * view.handleScale;
    bool inView(Point2 place) =>
        area == null ||
        (place.x >= area.topLeft.x + radius &&
            place.y >= area.topLeft.y + radius &&
            place.x <= area.bottomRight.x - radius &&
            place.y <= area.bottomRight.y - radius);
    return RotationHandleOp(
      places.firstWhere(inView, orElse: () => places.first),
    );
  }

  /// The middle of what turns and reflects of the selection, in molfile
  /// coordinates. Its frames stay as they are then, so they don't count.
  Point2? _selectionCentre() {
    final bounds = _boundsOf(_document, _selectedParts);
    if (bounds == null) return null;
    return pageToModel((bounds.topLeft + bounds.bottomRight) * 0.5);
  }

  /// Selected atoms, bonds, texts and arrows count as the selection, and so
  /// does empty space inside its box, so it can be dragged from anywhere
  /// inside. Charges don't, so they can still be dragged around their atoms,
  /// and nor do the ends of arrows, so they can still be stretched.
  SelectionPart _selectionPartAt(Point2 pagePosition, _Item item) {
    final parts = _selectedParts;
    final bounds = selectionBounds;
    if (bounds == null) return SelectionPart.none;
    final handle = _rotationHandleOf(_document, parts);
    if (handle != null &&
        pagePosition.distanceTo(handle.centre) <= rotationHandleGrabRadius) {
      return SelectionPart.rotationHandle;
    }
    if (item.chargeAtomId != null ||
        item.electronMark != null ||
        item.arrowEnd != null) {
      return SelectionPart.none;
    }
    final bool onSelection;
    if (item.atomId case final atomId?) {
      onSelection = parts.atoms.contains(atomId);
    } else if (item.bondId case final bondId?) {
      final bond = _molecule.bonds[bondId]!;
      onSelection =
          parts.atoms.contains(bond.begin) && parts.atoms.contains(bond.end);
    } else if (item.textId case final textId?) {
      onSelection = parts.texts.contains(textId);
    } else if (item.arrowId case final arrowId?) {
      onSelection = parts.arrows.contains(arrowId);
    } else if (item.frameId case final frameId?) {
      onSelection = selectedFrameIds.contains(frameId);
    } else {
      onSelection =
          pagePosition.x >= bounds.topLeft.x &&
          pagePosition.x <= bounds.bottomRight.x &&
          pagePosition.y >= bounds.topLeft.y &&
          pagePosition.y <= bounds.bottomRight.y;
    }
    return onSelection ? SelectionPart.body : SelectionPart.none;
  }

  /// The atoms inside the rectangle with corners [a] and [b], in molfile
  /// coordinates.
  static Set<int> _atomsIn(Molecule molecule, Point2 a, Point2 b) => {
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      if (_inside(atom.position, a, b)) id,
  };

  static bool _inside(Point2 point, Point2 a, Point2 b) =>
      _between(point.x, a.x, b.x) && _between(point.y, a.y, b.y);

  static bool _between(double value, double a, double b) =>
      value >= math.min(a, b) && value <= math.max(a, b);

  /// The texts whose middle is inside the rectangle with corners [a] and
  /// [b], in molfile coordinates, as atoms count by their centre.
  Set<int> _textsIn(Document document, Point2 a, Point2 b) => {
    for (final MapEntry(key: id, value: text) in document.texts.entries)
      if (metrics.textBox(id, text) case (
        final topLeft,
        final bottomRight,
      ))
        if (_inside(pageToModel((topLeft + bottomRight) * 0.5), a, b)) id,
  };

  /// The arrows whose middle, on a bent one the middle of its curve, is
  /// inside the rectangle with corners [a] and [b], in molfile coordinates.
  static Set<int> _arrowsIn(Document document, Point2 a, Point2 b) => {
    for (final MapEntry(key: id, value: arrow) in document.arrows.entries)
      if (_inside(pageToModel(ArrowPath(arrow).middle), a, b)) id,
  };

  /// What the rectangle [gesture] drags to [current] selects: what's
  /// inside, and with [_Gesture.extending] what's selected already.
  _Parts _enclosed(Document document, _Gesture gesture, Point2 current) {
    final a = gesture.pressedAt;
    final kept = gesture.extending ? _selectedPartsIn(document) : _nothing;
    return (
      atoms: {...kept.atoms, ..._atomsIn(document.molecule, a, current)},
      texts: {...kept.texts, ..._textsIn(document, a, current)},
      arrows: {...kept.arrows, ..._arrowsIn(document, a, current)},
    );
  }

  /// The frames whose pages lie inside the rectangle being dragged, with
  /// the selected ones kept when the drag extends the selection.
  Set<int> _framesEnclosed(
    Document document,
    _Gesture gesture,
    Point2 current,
  ) {
    final a = modelToPage(gesture.pressedAt);
    final b = modelToPage(current);
    final left = math.min(a.x, b.x);
    final top = math.min(a.y, b.y);
    final right = math.max(a.x, b.x);
    final bottom = math.max(a.y, b.y);
    return {
      if (gesture.extending) ..._selectedFramesIn(document),
      for (final MapEntry(key: id, value: frame) in document.frames.entries)
        if (framePageBox(frame) case (:final topLeft, :final bottomRight)
            when topLeft.x >= left &&
                topLeft.y >= top &&
                bottomRight.x <= right &&
                bottomRight.y <= bottom)
          id,
    };
  }

  /// Adds what [item] is, both atoms of a bond, to the selection, or takes
  /// it out when it's all selected. While the selection holds a whole
  /// structure, an atom or bond of a structure with nothing selected yet
  /// adds all of that structure, so an ion pair drawn apart is selected in
  /// two clicks.
  void _toggleSelected(_Item item) {
    final parts = _selectedParts;
    _lightSelection = false;
    Set<int> toggled(Set<int> selected, Set<int> ids) =>
        selected.containsAll(ids)
        ? selected.difference(ids)
        : {...selected, ...ids};
    if (item.textId case final id? when _document.texts.containsKey(id)) {
      _selectedTexts = toggled(parts.texts, {id});
      return;
    }
    if (item.arrowId case final id? when _document.arrows.containsKey(id)) {
      _selectedArrows = toggled(parts.arrows, {id});
      return;
    }
    if (item.frameId case final id? when _document.frames.containsKey(id)) {
      _selectedFrames = toggled(selectedFrameIds, {id});
      return;
    }
    final atomId = item.atomLikeId;
    final bond = _molecule.bonds[item.bondId];
    final ids = {
      if (atomId != null && _molecule.atoms.containsKey(atomId)) atomId,
      if (atomId == null && bond != null) ...[bond.begin, bond.end],
    };
    if (ids.isEmpty) return;
    final structure = _structureOf(_molecule, ids.first);
    final holdsWhole = parts.atoms.any(
      (id) => _structureOf(_molecule, id).every(parts.atoms.contains),
    );
    if (holdsWhole && !structure.any(parts.atoms.contains)) {
      _selection = {...parts.atoms, ...structure};
      return;
    }
    _selection = toggled(parts.atoms, ids);
  }

  /// The rectangle being dragged to select, from where it was pressed to
  /// where the pointer is, if any.
  (Point2, Point2)? get _selectionBox {
    final gesture = _gesture;
    final current = gesture?.current;
    return gesture != null &&
            current != null &&
            gesture.kind == _PressKind.item &&
            gesture.pressesNothing
        ? (gesture.pressedAt, current)
        : null;
  }

  /// What's shown as selected: the selection, or while a rectangle is
  /// dragged, what it would select.
  _Parts _shownSelection(Document document) => switch (_selectionBox) {
    null => _selectedPartsIn(document),
    final box => _enclosed(document, _gesture!, box.$2),
  };

  /// The frames shown as selected, as [_shownSelection].
  Set<int> _shownFrames(Document document) => switch (_selectionBox) {
    null => _selectedFramesIn(document),
    final box => _framesEnclosed(document, _gesture!, box.$2),
  };

  /// Highlights the selection, or what the rectangle being dragged would
  /// select, and draws the rotation handle.
  List<DrawOp> _selectionOps(Document document) {
    final molecule = document.molecule;
    final gesture = _gesture;
    final current = gesture?.current;
    final box = _selectionBox;
    final parts = _shownSelection(document);
    final selected = parts.atoms;
    final frames = _shownFrames(document);
    final ops = <DrawOp>[
      // A selected frame shows a band along the edge exports cut at, and
      // handles at its page's corners and edges, which resize it.
      for (final id in frames) ...[
        for (final (from, to) in boxSides(frameCutBox(document.frames[id]!)))
          SelectedBondOp(from, to, FrameLayout.bandWidth),
        if (gesture == null)
          for (final handle in FrameHandle.values)
            FrameHandleOp(handle.on(framePageBox(document.frames[id]!))),
      ],
      for (final id in selected)
        SelectedAtomOp(atomHighlight(molecule, id).frame),
      for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
        if (selected.contains(bond.begin) && selected.contains(bond.end))
          _selectedBond(molecule, id),
      for (final id in parts.texts)
        SelectedTextOp(metrics.text(id, document.texts[id]!)),
      for (final id in parts.arrows)
        if (document.arrows[id] case final arrow?)
          for (final (from, to) in arrowPieces(arrow))
            SelectedBondOp(from, to, arrowBandWidth(arrow)),
    ];
    if (gesture != null &&
        current != null &&
        box == null &&
        !gesture.carriesDefinition) {
      for (final target in _landings(molecule, selected).values) {
        ops.add(atomHighlight(molecule, target));
      }
    }
    if (box != null) {
      final a = modelToPage(box.$1);
      final b = modelToPage(box.$2);
      ops.add(
        SelectionBoxOp(
          Point2(math.min(a.x, b.x), math.min(a.y, b.y)),
          Point2(math.max(a.x, b.x), math.max(a.y, b.y)),
        ),
      );
    } else if (gesture?.kind == _PressKind.rotationHandle) {
      // Where it was before the drag, turned with the selection, so it
      // stays under the pointer.
      final (:move, :turn) = _selectionTransform(gesture!);
      final handle = _rotationHandleOf(_document, _selectedParts)!;
      ops.add(
        RotationHandleOp(
          modelToPage(move(pageToModel(handle.centre))),
          // Page y points down, so the turn goes the other way there.
          angle: -turn,
        ),
      );
    } else if (_rotationHandleOf(document, parts) case final handle?
        // A ring, bond or atom selected only while it's dragged has none,
        // as they'd be gone before they could be used.
        when !(gesture?.selectedWhileDragged ?? false)) {
      final turn = gesture == null ? 0.0 : _selectionTransform(gesture).turn;
      ops.add(RotationHandleOp(handle.centre, angle: -turn));
    }
    return ops;
  }

  /// The atoms outside the selection that selected atoms of [moved] landed
  /// on, close enough to merge when dropped: for each selected atom the
  /// nearest, and each only once, to the closest.
  static Map<int, int> _landings(Molecule moved, Set<int> selected) {
    if (selected.length == moved.atoms.length) return const {};
    final candidates = <({int id, int target, double distance})>[];
    for (final id in selected) {
      final position = moved.atoms[id]!.position;
      for (final MapEntry(key: target, value: atom) in moved.atoms.entries) {
        if (selected.contains(target)) continue;
        final distance = atom.position.distanceTo(position);
        if (distance <= mergeDistance) {
          candidates.add((id: id, target: target, distance: distance));
        }
      }
    }
    candidates.sort((a, b) => a.distance.compareTo(b.distance));
    final landings = <int, int>{};
    final taken = <int>{};
    for (final (:id, :target, distance: _) in candidates) {
      if (landings.containsKey(id) || !taken.add(target)) continue;
      landings[id] = target;
    }
    return landings;
  }

  /// Merges each landed atom into the one it landed on, which keeps its
  /// place, and its element and label unless it's a plain carbon and the
  /// landed one isn't, as when an OH is dropped onto a chain end. Bonds move
  /// over to it, keeping their direction for wedges, except ones that would
  /// join it to itself or double a bond it has.
  static Molecule _merged(Molecule molecule, Map<int, int> landings) {
    var result = molecule;
    for (final MapEntry(key: id, value: target) in landings.entries) {
      final atom = result.atoms[id]!;
      final kept = result.atoms[target]!;
      if (_isPlainCarbon(kept) && !_isPlainCarbon(atom)) {
        result = result.replaceAtom(
          target,
          _copyAtom(
            atom,
            position: kept.position,
            chargeAngle: atom.chargeAngle,
          ),
        );
      }
      final bonds = [
        for (final bondId in result.bondIdsOf(id)) result.bonds[bondId]!,
      ];
      result = result.removeAtom(id);
      for (final bond in bonds) {
        final other = bond.otherAtom(id);
        if (other == target || _bonded(result, target, other)) continue;
        final (begin, end) = bond.begin == id
            ? (target, other)
            : (other, target);
        result = result
            .addBond(
              Bond(
                begin,
                end,
                order: bond.order,
                stereo: bond.stereo,
                doubleBondSide: bond.doubleBondSide,
                delocalised: bond.delocalised,
                dashedLines: bond.dashedLines,
              ),
            )
            .$1;
      }
    }
    return result;
  }

  static bool _bonded(Molecule molecule, int a, int b) =>
      molecule.bondIdsOf(a).any((id) => molecule.bonds[id]!.otherAtom(a) == b);

  /// From atom to atom, even at labels, so the band runs into the label's
  /// highlight without a gap.
  SelectedBondOp _selectedBond(Molecule molecule, int bondId) {
    final (from, to) = bondEnds(molecule, bondId, spanWidth);
    return SelectedBondOp(from, to, HighlightLayout.bandWidth);
  }

  /// Texts dragged without atoms or arrows attach where they're dropped, as
  /// a single text does, arrows dragged without atoms join the structures
  /// where they're dropped, their branches too, and structures dragged
  /// whole are written on an arrow they're dropped beside, as texts are,
  /// or come off one ([withStructuresAttachedWhereDropped]). Structures
  /// and free texts dragged join the arrows and pluses they're dropped
  /// beside ([_withJoiningMoved]). A selection of one arrow alone moves as
  /// that arrow held and dragged does ([_withArrowMovedAlone]).
  Document _withSelectionTransformed(Document document, _Gesture gesture) {
    final parts = _selectedPartsIn(document);
    if (gesture.kind != _PressKind.rotationHandle &&
        parts.atoms.isEmpty &&
        parts.texts.isEmpty &&
        parts.arrows.length == 1 &&
        _selectedFramesIn(document).isEmpty) {
      if (gesture.current case final current?) {
        return _withArrowMovedAlone(
          document,
          parts.arrows.single,
          current - gesture.pressedAt,
        );
      }
    }
    final (:move, :turn) = _selectionTransform(gesture);
    var moved = _transformed(document, parts, move, turn);
    if (gesture.kind == _PressKind.rotationHandle) {
      return moved.withMolecule(
        _withLabelRoomTurned(
          document.molecule,
          moved.molecule,
          parts.atoms,
          move,
        ),
      );
    }
    moved = _withFramesMoved(moved, _selectedFramesIn(document), move);
    if (gesture.carriesDefinition && snaps) {
      if (_carriedDefinition(document) case final textId?) {
        moved = withDefinitionLaidOut(moved, textId, parts.atoms, spanWidth);
      }
    }
    moved = _withStructuresAttached(moved, parts.atoms);
    final attached = parts.atoms.isNotEmpty
        ? moved
        : parts.arrows.isNotEmpty
        ? withBranchesJoinedWhereDropped(
            _withArrowsJoined(moved, parts.arrows),
            parts.arrows,
            metrics,
            joins: snaps,
            excluded: readLegend(moved, spanWidth).fragmentAtomIds,
          )
        : withTextsAttachedWhereDropped(
            moved,
            parts.texts,
            metrics,
            attaches: snaps,
          );
    return _withSelectionSpaced(
      document,
      _withJoiningMoved(document, attached, parts),
      parts,
    );
  }

  /// [document], with [parts] moved in it from [before], its items joined
  /// to each other by pluses and arrows spaced to the gap of the reaction
  /// that stays, once a plus or an arrow joins one of them to it, so a
  /// selection dropped into a reaction takes its spacing ([reactionGap]):
  /// from the item that joins, each next one goes along the line between
  /// their middles, its gap at a plus that gap, or at an arrow, which
  /// keeps its length, that gap at either end. Unless snapping is off.
  Document _withSelectionSpaced(
    Document before,
    Document document,
    _Parts parts,
  ) {
    if (!snaps) return document;
    final joins = _newJoins(before, document);
    if (joins.arrows.isEmpty && joins.pluses.isEmpty) return document;
    bool? moves(ItemRef? ref) => ref == null
        ? null
        : movesWith(document, ref, parts.atoms, parts.texts);
    final joined = [
      for (final id in joins.arrows)
        (document.arrows[id]!.from, document.arrows[id]!.to),
      for (final id in joins.pluses)
        (document.texts[id]!.plusAfter, document.texts[id]!.plusBefore),
    ];
    (ItemRef, ItemRef)? entry;
    for (final (a, b) in joined) {
      if (moves(a) == true && moves(b) == false) entry = (a!, b!);
      if (moves(b) == true && moves(a) == false) entry = (b!, a!);
      if (entry != null) break;
    }
    if (entry == null) return document;
    final (start, staying) = entry;
    final gap = reactionGap(before, metrics)(staying);

    // Pluses and arrows joining two moved items, with how far apart along
    // their line each would hold its two items' boxes beyond the gaps.
    final links = <(ItemRef, ItemRef, double Function(Point2))>[];
    for (final MapEntry(key: id, value: text) in document.texts.entries) {
      if (!isReactionPlus(text)) continue;
      final (a, b) = (text.plusAfter, text.plusBefore);
      if (moves(a) != true || moves(b) != true) continue;
      final (topLeft, bottomRight) = metrics.textBox(id, text);
      final half = (bottomRight - topLeft) * 0.5;
      links.add((
        a!,
        b!,
        (u) => 2 * (gap + u.x.abs() * half.x + u.y.abs() * half.y),
      ));
    }
    for (final arrow in document.arrows.values) {
      // An end joining several items as one is placed by its first.
      if (moves(arrow.from) != true || moves(arrow.to) != true) continue;
      final length = modelToPage(arrow.tail).distanceTo(
        modelToPage(arrow.head),
      );
      links.add((arrow.from!, arrow.to!, (_) => 2 * gap + length));
    }
    if (links.isEmpty) return document;

    final items = _selectionItems();
    _Parts? partsOf(ItemRef ref) {
      final atoms = ref.atomId == null
          ? const <int>{}
          : structureOf(document.molecule, ref.atomId!);
      for (final item in items) {
        if (item.texts.contains(ref.textId) ||
            atoms.any(item.atoms.contains)) {
          return item;
        }
      }
      return null;
    }

    final origin = pageToModel(const Point2(0, 0));
    var result = document;
    final placed = <ItemRef>[start];
    bool isPlaced(ItemRef ref) =>
        placed.any((other) => sameItem(document, other, ref));
    for (var grew = true; grew;) {
      grew = false;
      for (final (a, b, between) in links) {
        final ItemRef from;
        final ItemRef to;
        if (isPlaced(a) && !isPlaced(b)) {
          (from, to) = (a, b);
        } else if (isPlaced(b) && !isPlaced(a)) {
          (from, to) = (b, a);
        } else {
          continue;
        }
        placed.add(to);
        grew = true;
        final fixed = joinedItem(result, from, metrics);
        final moved = joinedItem(result, to, metrics);
        final toParts = partsOf(to);
        if (fixed == null || moved == null || toParts == null) continue;
        final apart = moved.middle - fixed.middle;
        if (apart.length < 1e-9) continue;
        final u = apart.unit;
        final target =
            exitDistance(fixed.box, fixed.middle, u) +
            between(u) +
            exitDistance(moved.box, moved.middle, u * -1);
        final shift = pageToModel(u * (target - apart.dot(u))) - origin;
        result = _transformed(result, toParts, (point) => point + shift, 0);
      }
    }
    return result;
  }

  /// [document], a change from [before] moving [parts], with the free
  /// ends of arrows and free sides of pluses joining what they come up to,
  /// unless snapping is off: arrows and pluses that stay join structures,
  /// moved whole, and free texts among [parts], and those among [parts],
  /// or carried along by an item they join that moves, join items that
  /// stay. Found where everything goes once laid out.
  Document _withJoiningMoved(
    Document before,
    Document document,
    _Parts parts,
  ) {
    if (!snaps ||
        (document.arrows.isEmpty && document.texts.isEmpty) ||
        (parts.atoms.isEmpty && parts.texts.isEmpty && parts.arrows.isEmpty)) {
      return document;
    }
    final laidOut = laidOutAttachedTexts(
      withPlusesCarried(before, document, metrics),
      metrics,
    );
    final fragments = readLegend(document, spanWidth).fragmentAtomIds;
    final arrowsJoined = withArrowsJoiningMoved(
      document,
      laidOut,
      parts.atoms,
      parts.texts,
      metrics,
      movedArrows: parts.arrows,
      excluded: fragments,
    );
    return withPlusesJoiningMoved(
      arrowsJoined,
      laidOut,
      parts.atoms,
      parts.texts,
      metrics,
      skippedAtoms: fragments,
    );
  }

  /// [document] with arrows [arrowIds] joining the structures at their
  /// ends, unless snapping is off, as with Shift, and the legend's
  /// fragments joining none. An end dropped beside one of [selected] joins
  /// them all as one.
  Document _withArrowsJoined(
    Document document,
    Iterable<int> arrowIds, {
    ({Set<int> atoms, Set<int> texts})? selected,
  }) => withArrowsJoinedWhereDropped(
    document,
    arrowIds,
    metrics,
    joins: snaps,
    excluded: readLegend(document, spanWidth).fragmentAtomIds,
    selected: selected ?? const (atoms: {}, texts: {}),
  );

  /// [document] with arrow [_Gesture.arrowId] moved by the drag, or with
  /// the end [_Gesture.arrowEnd] dragged, pointing from the other end in a
  /// 15° step, as bonds being drawn do, unless snapping is off, and never
  /// shorter than [ArrowLayout.minLength] along its line. It stays on the
  /// page in view.
  Document _withArrowChanged(Document document, _Gesture gesture) {
    final id = gesture.arrowId!;
    final arrow = document.arrows[id];
    final current = gesture.current;
    if (arrow == null || current == null) return document;
    final offset = current - gesture.pressedAt;
    if (gesture.arrowEnd case ArrowEnd.branchOut || ArrowEnd.branchIn) {
      final out = gesture.arrowEnd == ArrowEnd.branchOut;
      return withBranchJoinedWhereDropped(
        document.replaceArrow(
          id,
          _withBranchEndMoved(
            arrow,
            out: out,
            by: modelToPage(offset) - modelToPage(const Point2(0, 0)),
          ),
        ),
        id,
        metrics,
        out: out,
        joins: snaps,
        excluded: readLegend(document, spanWidth).fragmentAtomIds,
      );
    }
    final end = gesture.arrowEnd;
    if (end == null) return _withArrowMovedAlone(document, id, offset);
    final (fixed, moved) = end == ArrowEnd.head
        ? (arrow.tail, arrow.head + offset)
        : (arrow.head, arrow.tail + offset);
    if (snaps) {
      final part = arrowPartAt(
        document,
        modelToPage(moved),
        metrics,
        head: end == ArrowEnd.head,
        tailPart: arrow.tailPart,
        skipped: readLegend(document, spanWidth).fragmentAtomIds,
      );
      // Dropped on a part, the end anchors to it, and the layout puts it
      // beside the part.
      if (part != null) {
        return document.replaceArrow(
          id,
          end == ArrowEnd.head
              ? arrow
                    .copyWith(head: moved)
                    .anchoring(arrow.tailPart, part)
                    .joiningItems(arrow.fromItems, const [])
              : arrow
                    .copyWith(tail: moved)
                    .anchoring(part, arrow.headPart)
                    .joiningItems(const [], arrow.toItems),
        );
      }
    }
    final pointing = moved - fixed;
    final angle = snaps
        ? (pointing.angle / _angleStep).round() * _angleStep
        : pointing.angle;
    // A curve is longer than the line between its ends.
    final path = ArrowPath(arrow);
    final ratio = path.length == 0
        ? 1.0
        : path.tail.distanceTo(path.head) / path.length;
    final minimum = pageToModel(Point2(ArrowLayout.minLength * ratio, 0)).x;
    var placed =
        fixed +
        unitAt(angle) * math.max(minimum, pointing.dot(unitAt(angle)));
    if (visiblePage case final area?) {
      final page = modelToPage(placed);
      final shift = shiftIntoView((topLeft: page, bottomRight: page), area);
      placed = pageToModel(page + shift);
    }
    final changed = end == ArrowEnd.head
        ? arrow.copyWith(head: placed).anchoring(arrow.tailPart, null)
        : arrow.copyWith(tail: placed).anchoring(null, arrow.headPart);
    final parts = _selectedPartsIn(document);
    // Stretching one end keeps what the other joins, or that it joins
    // nothing, as it stays, also with Shift.
    return withArrowsJoinedWhereDropped(
      document.replaceArrow(id, changed),
      [id],
      metrics,
      joins: snaps,
      excluded: readLegend(document, spanWidth).fragmentAtomIds,
      selected: (atoms: parts.atoms, texts: parts.texts),
      keepsFrom: end == ArrowEnd.head,
      keepsTo: end == ArrowEnd.tail,
    );
  }

  /// [document] with arrow [id] moved alone by [offset], as when it's held
  /// and dragged, or dragged as all a selection holds, kept on the page in
  /// view: its ends anchor to the parts they're dropped on, or else it
  /// joins and turns to what's around its middle ([_arrowAround]), and its
  /// branches let go and join what their free ends are dropped at. With
  /// snapping off, as with Shift, it goes just where it's dropped, as it
  /// is: anchored to nothing, so the layout doesn't pull it back, keeping
  /// its curve and joining nothing.
  Document _withArrowMovedAlone(Document document, int id, Point2 offset) {
    final arrow = document.arrows[id]!;
    var moved = arrow.copyWith(
      tail: arrow.tail + offset,
      head: arrow.head + offset,
    );
    if (visiblePage case final area?) {
      final (topLeft, bottomRight) = arrowBounds(moved);
      final shift = pageShiftToModel(
        shiftIntoView((topLeft: topLeft, bottomRight: bottomRight), area),
      );
      moved = moved.copyWith(
        tail: moved.tail + shift,
        head: moved.head + shift,
      );
    }
    final skipped = readLegend(document, spanWidth).fragmentAtomIds;
    final Arrow placed;
    if (!snaps) {
      placed = moved.anchoring(null, null).joining(null, null);
    } else {
      final tailPart = arrowPartAt(
        document,
        modelToPage(moved.tail),
        metrics,
        head: false,
        skipped: skipped,
      );
      final headPart = arrowPartAt(
        document,
        modelToPage(moved.head),
        metrics,
        head: true,
        tailPart: tailPart,
        skipped: skipped,
      );
      if (tailPart != null || headPart != null) {
        placed = moved
            .anchoring(tailPart, headPart)
            .joiningItems(
              tailPart == null ? moved.fromItems : const [],
              headPart == null ? moved.toItems : const [],
            );
      } else {
        final free = moved.anchoring(null, null);
        final page = ArrowPath(free);
        placed =
            _arrowAround(document, free, (page.tail + page.head) * 0.5) ??
            free.joining(null, null);
      }
    }
    return withBranchesJoinedWhereDropped(
      document.replaceArrow(id, placed),
      [id],
      metrics,
      joins: snaps,
      excluded: skipped,
    );
  }

  /// [arrow] with the free end of its branch going [out], or coming in,
  /// moved [by] on the page, pointing from its junction in a 15° step on
  /// the page unless snapping is off, and never closer to it than
  /// [_minBranchLength]. An arc stays an arc; any other branch keeps its
  /// angle at the free end from the line between its ends.
  Arrow _withBranchEndMoved(
    Arrow arrow, {
    required bool out,
    required Point2 by,
  }) {
    final branch = out ? arrow.branchOut : arrow.branchIn;
    if (branch == null) return arrow;
    final frame = branchFrame(ArrowPath(arrow), branch);
    final pointing = frame.end + by - frame.junction;
    if (pointing.length == 0) return arrow;
    final angle = snaps
        ? (pointing.angle / _angleStep).round() * _angleStep
        : pointing.angle;
    final u = unitAt(angle);
    final end =
        frame.junction + u * math.max(_minBranchLength, pointing.dot(u));
    final moved = branchEndingAt(ArrowPath(arrow), branch, end, out: out);
    return out
        ? arrow.copyWith(branchOut: () => moved)
        : arrow.copyWith(branchIn: () => moved);
  }

  /// The shortest a branch's free end is dragged from its junction.
  static const _minBranchLength = 0.5 * AcsStyle.bondLength;

  /// [arrow] joined to what's around [at], its middle, as a plus there
  /// would join it, and turned to suit, keeping its length and curve:
  /// between two items ([pairAround]), from the one before to the one
  /// after, on the line between their middles; beside a single item, the
  /// nearest ([nearestAround]) within [joinReach] of its nearer end, by the
  /// atom nearest it, pointing away from it, or at it when it comes after
  /// [at] in reading order: across beside its box or down above or below
  /// it ([squareBeside]), else across, down or at 45° ([sideDirection]).
  /// Null when nothing is near. The legend's fragments join none. An end
  /// beside a selected item joins everything selected as one, such as an
  /// ion pair drawn apart, as an end dropped beside one does.
  Arrow? _arrowAround(Document document, Arrow arrow, Point2 at) {
    final length = modelToPage(arrow.tail).distanceTo(modelToPage(arrow.head));
    final fragments = readLegend(document, spanWidth).fragmentAtomIds;
    final near = itemsNear(
      document,
      at,
      metrics,
      skippedAtoms: fragments,
      withPluses: true,
    );
    Arrow along(Point2 centre, Point2 u) {
      final half = u * (length / 2);
      return arrow.copyWith(
        tail: pageToModel(centre - half),
        head: pageToModel(centre + half),
      );
    }

    final parts = _selectedPartsIn(document);
    final selected = selectedJoinable(
      document,
      joinableItems(
        document,
        metrics,
        skippedAtoms: fragments,
        withPluses: true,
      ),
      (atoms: parts.atoms, texts: parts.texts),
    );
    List<ItemRef> joined(ItemRef? ref, List<ItemRef> not) => ref == null
        ? const []
        : holdsItem(document, selected, ref)
        ? allSelected(document, selected, not)
        : [ref];

    final pair = pairAround(document, near, at, metrics);
    final pluses =
        pair != null &&
        _isPlusRef(document, pair.$1.item.ref) &&
        _isPlusRef(document, pair.$2.item.ref);
    if (!pluses) {
      if (_plusAbove(document, at, length) case (final plus, final u)?) {
        final from = readsBefore(plus.middle, at);
        final centre = plus.middle + u * (at - plus.middle).dot(u);
        final items = joined(plus.ref, const []);
        return along(centre, from ? u : u * -1).joiningItems(
          from ? items : const [],
          from ? const [] : items,
        );
      }
    }
    if (pair case (final first, final second)?) {
      final u = (second.item.middle - first.item.middle).unit;
      final centre = first.item.middle + u * (at - first.item.middle).dot(u);
      final from = joined(first.item.ref, const []);
      return along(centre, u).joiningItems(from, joined(second.item.ref, from));
    }
    // Straight below, above or level with an item's box says that item,
    // over another nearer by a corner, as under the left item of A + B
    // where the right one's label hangs lower.
    final reach = joinReach + length / 2;
    final beside =
        nearestAround([
          for (final n in near)
            if (squareBeside(n.item.box, at) != null) n,
        ], reach: reach) ??
        nearestAround(near, reach: reach);
    if (beside == null) return null;
    final square = squareBeside(beside.item.box, at);
    final before = square?.before ?? readsBefore(beside.point, at);
    final u =
        square?.direction ??
        sideDirection(
          before ? at - beside.point : beside.point - at,
          placed: true,
        );
    final items = joined(beside.anchor, const []);
    return along(at, u).joiningItems(
      before ? items : const [],
      before ? const [] : items,
    );
  }

  bool _isPlusRef(Document document, ItemRef ref) =>
      switch (document.texts[ref.textId]) {
        final text? => isReactionPlus(text),
        null => false,
      };

  /// The reaction plus joining two items that [at] stands square below or
  /// above, between the facing edges of those items' boxes along their
  /// row, with an arrow [length] long centred on [at] reaching no further
  /// than [betweenReach] from the plus's box, as standing under it says
  /// what's meant across a wider space, as between two items, so a
  /// structure beside the plus, nearer by its corner, doesn't take the
  /// arrow when it's placed further down. The way from the plus to
  /// [at] square to the row. So A pressed under the + of A + B leaves the
  /// plus even where the structures beside it are nearer, as reactions
  /// are drawn with the arrow from the + between what reacts together.
  (JoinedItem, Point2)? _plusAbove(
    Document document,
    Point2 at,
    double length,
  ) {
    (JoinedItem, Point2)? found;
    var nearest = double.infinity;
    double extent(JoinedItem item, Point2 d) {
      final half = (item.box.bottomRight - item.box.topLeft) * 0.5;
      return d.x.abs() * half.x + d.y.abs() * half.y;
    }

    for (final MapEntry(key: id, value: text) in document.texts.entries) {
      if (!isReactionPlus(text) || isReagentSign(document, text)) continue;
      final first = joinedItem(document, text.plusAfter, metrics);
      final second = joinedItem(document, text.plusBefore, metrics);
      final plus = joinedItem(document, ItemRef.text(id), metrics);
      if (first == null || second == null || plus == null) continue;
      final row = second.middle - first.middle;
      if (row.length < 1e-9) continue;
      final u = row.unit;
      final offset = at - plus.middle;
      final across = offset.dot(u);
      if (across < (first.middle - plus.middle).dot(u) + extent(first, u) ||
          across > (second.middle - plus.middle).dot(u) - extent(second, u)) {
        continue;
      }
      var n = u.perpendicular;
      if (offset.dot(n) < 0) n = n * -1;
      final away = offset.dot(n) - extent(plus, n);
      if (away <= 0 || away - length / 2 > betweenReach || away >= nearest) {
        continue;
      }
      nearest = away;
      found = (plus, n);
    }
    return found;
  }

  /// [document] with text [_Gesture.textId] moved by the drag, lined up
  /// with what a plus joins it to as a dragged selection is, and kept on
  /// the page in view. A definition's text, such as R¹ =, snaps before an
  /// attachment point it comes to, its own fragment's or any other, as Add
  /// Definition places it ([definitionTextSnapShift]), so a legend can be
  /// put together from any text and any fragment.
  Document _withTextMoved(Document document, _Gesture gesture) {
    final id = gesture.textId!;
    final text = document.texts[id];
    final current = gesture.current;
    if (text == null || current == null) return document;
    final offset = current - gesture.pressedAt;
    var position = text.position + offset;
    if (snaps) {
      Point2 placed(Point2 point) => point + offset;
      final toPoint = definitionTextSnapShift(
        document,
        id,
        text.movedTo(position),
        spanWidth,
        reach: snapDistance * AcsStyle.bondLength / modelBondLength,
      );
      final round = roundCycleShift(
        document,
        placed,
        const {},
        {id},
        snapDistance,
        metrics,
      );
      if (toPoint != null) {
        position =
            position + pageShiftToModel(toPoint);
      } else if (combinedSnap([
            ...round.snaps,
            ...joinedArrowShift(
              document,
              placed,
              const {},
              {id},
              snapDistance,
              metrics,
              skippedArrows: round.arrows,
            ),
            ...joinedPlusShift(
              document,
              placed,
              const {},
              {id},
              snapDistance,
              metrics,
            ),
            ...freeArrowEndShift(
              document,
              placed,
              const {},
              {id},
              snapDistance,
              metrics,
            ),
            ...freePlusSideShift(
              document,
              placed,
              const {},
              {id},
              snapDistance,
              metrics,
            ),
          ], snapDistance)
          case final shift?) {
        position = position + shift;
      }
    }
    if (visiblePage case final area?) {
      final (topLeft, bottomRight) = metrics.textBox(
        id,
        text.movedTo(position),
      );
      const padding = Point2(HighlightLayout.padding, HighlightLayout.padding);
      final shift = shiftIntoView((
        topLeft: topLeft - padding,
        bottomRight: bottomRight + padding,
      ), area);
      position =
          position + pageShiftToModel(shift);
    }
    return _withJoiningMoved(
      document,
      withTextsAttachedWhereDropped(
        document.replaceText(id, text.movedTo(position)),
        [id],
        metrics,
        attaches: snaps,
      ),
      (atoms: const {}, texts: {id}, arrows: const {}),
    );
  }

  /// How [gesture] moves the selected atoms, in molfile coordinates, and
  /// how far it turns them, counterclockwise in radians. The rotation handle
  /// turns in steps of [turnStep]. A dragged selection snaps as ring
  /// templates do, keeping bond lengths and
  /// angles: onto a bond outside it that one of its bonds comes near, or
  /// else so that its atom nearest to an atom outside it lands on it, or
  /// else so that a bond joining it to the rest gets the usual length and
  /// angle. It
  /// stays on the page in view. Without [snaps], it neither snaps nor turns
  /// in steps.
  ///
  /// The last one is kept while nothing it's worked out from changes
  /// ([_pendingInputs]), as a frame asks for it for the drawing and again
  /// for the selection's handle.
  ({Point2 Function(Point2) move, double turn}) _selectionTransform(
    _Gesture gesture,
  ) {
    final inputs = _pendingInputs;
    if (_transformKept case (inputs: final kept, :final transform)
        when identical(gesture, _gesture) && _sameInputs(kept, inputs)) {
      return transform;
    }
    final transform = _selectionTransformOf(gesture);
    if (identical(gesture, _gesture)) {
      _transformKept = (inputs: inputs, transform: transform);
    }
    return transform;
  }

  ({
    List<Object?> inputs,
    ({Point2 Function(Point2) move, double turn}) transform,
  })?
  _transformKept;

  static bool _sameInputs(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  ({Point2 Function(Point2) move, double turn}) _selectionTransformOf(
    _Gesture gesture,
  ) {
    final current = gesture.current;
    if (current == null || gesture.kind == _PressKind.item) {
      return (move: (point) => point, turn: 0);
    }
    if (gesture.kind == _PressKind.rotationHandle) {
      final centre = gesture.centre!;
      final angle =
          (current - centre).angle - (gesture.pressedAt - centre).angle;
      final turn = snaps
          ? (angle / turnStep).round() * turnStep
          : angle;
      return _keptInView((
        move: (point) => _turned(point, centre, turn),
        turn: turn,
      ));
    }
    final offset = current - gesture.pressedAt;
    Point2 placed(Point2 point) => point + offset;
    if (!snaps) return _keptInView((move: placed, turn: 0));
    if (_legendShift(gesture, placed) case final shift?) {
      return _keptInView((move: (point) => placed(point) + shift, turn: 0));
    }
    if (_bondSnap(placed) case final snap?) return _keptInView(snap);
    final selected = selectedAtomIds;
    final snap =
        snapShift(_molecule, [
          for (final id in selected) placed(_molecule.atoms[id]!.position),
        ], excluding: selected) ??
        _attachmentShift(placed, selected) ??
        _joinedShift(placed, selected) ??
        const Point2(0, 0);
    return _keptInView((move: (point) => placed(point) + snap, turn: 0));
  }

  /// How far to shift the selection, once [placed], in molfile
  /// coordinates, so a structure or text lines up with what an arrow or
  /// plus joins it to, or with an arrow or plus it comes beside and would
  /// join, whichever is nearest, carried onto the line of another snap
  /// that crosses it, so it lines up with both, or null.
  Point2? _joinedShift(Point2 Function(Point2) placed, Set<int> atoms) {
    final texts = selectedTextIds;
    final fragments = _document.arrows.isEmpty && _document.texts.isEmpty
        ? const <int>{}
        : readLegend(_document, spanWidth).fragmentAtomIds;
    final round = roundCycleShift(
      _document,
      placed,
      atoms,
      texts,
      snapDistance,
      metrics,
    );
    return combinedSnap([
      ...round.snaps,
      ...joinedArrowShift(
        _document,
        placed,
        atoms,
        texts,
        snapDistance,
        metrics,
        skippedArrows: round.arrows,
      ),
      ...joinedPlusShift(
        _document,
        placed,
        atoms,
        texts,
        snapDistance,
        metrics,
      ),
      ...freeArrowEndShift(
        _document,
        placed,
        atoms,
        texts,
        snapDistance,
        metrics,
        movedArrows: selectedArrowIds,
        excluded: fragments,
      ),
      ...freePlusSideShift(
        _document,
        placed,
        atoms,
        texts,
        snapDistance,
        metrics,
        skippedAtoms: fragments,
      ),
    ], snapDistance);
  }

  /// The selected text that's a definition in [document], carried with its
  /// fragments, or null.
  int? _carriedDefinition(Document document) {
    final legend = readLegend(document, spanWidth);
    return _selectedTexts
        .where((id) => legend.definitions.any((it) => it.textId == id))
        .firstOrNull;
  }

  /// How far to shift the selection, once [placed], in molfile
  /// coordinates, for the legend: a definition carried with its fragments
  /// lines up with the other definitions, even when that's no shift, as it
  /// snaps onto nothing else, and a fragment dragged alone snaps into place
  /// after a definition's text or another of its fragments. Null for
  /// anything else, and for a fragment with no such place nearby.
  Point2? _legendShift(_Gesture gesture, Point2 Function(Point2) placed) {
    final reach = snapDistance * AcsStyle.bondLength / modelBondLength;
    Point2 toModel(Point2 shift) => pageShiftToModel(shift);
    if (gesture.carriesDefinition) {
      final textId = _carriedDefinition(_document);
      if (textId == null) return const Point2(0, 0);
      final from = gesture.pressedAt;
      return toModel(
        definitionSnapShift(
          _document,
          textId,
          modelToPage(placed(from)) - modelToPage(from),
          spanWidth,
          reach: reach,
        ),
      );
    }
    if (_selectedTexts.isNotEmpty || _selectedArrows.isNotEmpty) return null;
    final selected = selectedAtomIds;
    final shift = fragmentSnapShift(
      _document,
      selected,
      {
        for (final id in selected)
          id: modelToPage(placed(_molecule.atoms[id]!.position)),
      },
      spanWidth,
      reach: reach,
    );
    return shift == null ? null : toModel(shift);
  }

  /// How far to shift the selection, once [placed], so a bond joining it to
  /// an atom outside it gets the usual length and points in a 15° step from
  /// that atom's other bonds, as a bond being drawn does: the bond whose end
  /// comes nearest to such a place, within [snapDistance]. Null when none
  /// does.
  Point2? _attachmentShift(Point2 Function(Point2) placed, Set<int> selected) {
    Point2? shift;
    var nearest = snapDistance;
    // Only bonds out of the selection ask for it, which a drag of whole
    // structures has none of.
    Molecule? moved;
    Molecule here() => moved ??= _molecule.replaceAtoms({
      for (final id in selected)
        if (_molecule.atoms[id] case final atom?)
          id: _copyAtom(
            atom,
            chargeAngle: atom.chargeAngle,
            position: placed(atom.position),
          ),
    });
    for (final MapEntry(key: bondId, value: bond) in _molecule.bonds.entries) {
      final beginSelected = selected.contains(bond.begin);
      if (beginSelected == selected.contains(bond.end)) continue;
      final (inside, outside) = beginSelected
          ? (bond.begin, bond.end)
          : (bond.end, bond.begin);
      final anchor = _molecule.atoms[outside]!.position;
      final end = placed(_molecule.atoms[inside]!.position);
      final pointing = end - anchor;
      if (pointing.length == 0) continue;
      // Measured from a bond that stays, so the angles fit drawings that
      // aren't lined up with the page, such as ones from molfiles. A metal
      // written with its ligands or state is measured from the page, as
      // its label lies along it: from another of its bonds, two bonds
      // placed a little off by hand kept each other off, at 32° and −28°,
      // and so at different lengths, as the label reaches less far along
      // the steeper one.
      final reference =
          placeholderOf(_molecule.atoms[outside]!)?.kind ==
              PlaceholderKind.metal
          ? 0.0
          : _neighbours(outside)
                    .where((id) => !selected.contains(id))
                    .map((id) => (_molecule.atoms[id]!.position - anchor).angle)
                    .firstOrNull ??
                0.0;
      final angle =
          reference +
          ((pointing.angle - reference) / _angleStep).round() * _angleStep;
      // A label at either end gets what's missing for enough of the bond
      // to show. Judged where the selection is now, as a label is written
      // the way its bonds lean.
      final along = modelToPage(unitAt(angle)) - modelToPage(const Point2(0, 0));
      final room = pageToModel(
        Point2(
          crowdedRoom(here(), bondId, outside, along, spanWidth),
          0,
        ),
      ).x;
      final target = anchor + unitAt(angle) * (modelBondLength + room);
      final distance = target.distanceTo(end);
      if (distance < nearest) {
        nearest = distance;
        shift = target - end;
      }
    }
    return shift;
  }

  /// Where the selection, once [placed], goes to lay one of its bonds onto
  /// a bond outside it whose atoms its ends both come near, as a ring
  /// template fuses onto a bond, and how much that turns it: the
  /// nearest such pair, or null when there's none.
  ({Point2 Function(Point2) move, double turn})? _bondSnap(
    Point2 Function(Point2) placed,
  ) {
    final selected = selectedAtomIds;
    Point2 at(int id) => _molecule.atoms[id]!.position;
    ({Point2 from, Point2 to, Point2 onto, Point2 ontoEnd})? best;
    var bestDistance = double.infinity;
    for (final bond in _molecule.bonds.values) {
      if (!selected.contains(bond.begin) || !selected.contains(bond.end)) {
        continue;
      }
      final from = placed(at(bond.begin));
      final to = placed(at(bond.end));
      for (final other in _molecule.bonds.values) {
        if (selected.contains(other.begin) || selected.contains(other.end)) {
          continue;
        }
        for (final (onto, ontoEnd) in [
          (at(other.begin), at(other.end)),
          (at(other.end), at(other.begin)),
        ]) {
          final near = from.distanceTo(onto);
          final far = to.distanceTo(ontoEnd);
          if (near < snapDistance &&
              far < snapDistance &&
              near + far < bestDistance) {
            bestDistance = near + far;
            best = (from: from, to: to, onto: onto, ontoEnd: ontoEnd);
          }
        }
      }
    }
    if (best == null) return null;
    final turn = (best.ontoEnd - best.onto).angle - (best.to - best.from).angle;
    final shift = best.onto - best.from;
    return (
      move: (point) => _turned(placed(point), best!.from, turn) + shift,
      turn: turn,
    );
  }

  /// [placement] shifted as little as needed to keep the selection on the
  /// page in view. The rotation handle moves aside at the edges instead.
  ({Point2 Function(Point2) move, double turn}) _keptInView(
    ({Point2 Function(Point2) move, double turn}) placement,
  ) {
    final area = visiblePage;
    final parts = _selectedParts;
    final bounds = area == null
        ? null
        : _boundsOf(
            _transformed(_document, parts, placement.move, placement.turn),
            parts,
          );
    if (area == null || bounds == null) return placement;
    final shift = shiftIntoView(bounds, area);
    if (shift.x == 0 && shift.y == 0) return placement;
    final delta = pageShiftToModel(shift);
    return (
      move: (point) => placement.move(point) + delta,
      turn: placement.turn,
    );
  }

  static Point2 _turned(Point2 point, Point2 centre, double angle) {
    final d = point - centre;
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    return Point2(
      centre.x + d.x * cos - d.y * sin,
      centre.y + d.x * sin + d.y * cos,
    );
  }

  /// Charges turned by hand turn with their atoms; ones placed automatically
  /// find their place again. Texts stay upright, so only their places move;
  /// arrows turn. When [move] [reflects] left to right, charges and the
  /// second lines of double bonds are mirrored with it, and so is the side
  /// a label is written to where its bonds leave that open
  /// ([Atom.hydrogensFirst]): hydrogens, as H₂O for OH₂, a group, as MeO
  /// for OMe, and a metal's ligands, as PdLₙ for LₙPd. Where the bonds
  /// decide, they're reflected too, so the label follows them anyway.
  Document _transformed(
    Document document,
    _Parts parts,
    Point2 Function(Point2) move,
    double turn, {
    bool reflects = false,
  }) {
    final molecule = document.molecule;
    var result = molecule.replaceAtoms({
      for (final id in parts.atoms)
        if (molecule.atoms[id] case final atom?)
          id: _copyAtom(
            atom,
            position: move(atom.position),
            chargeAngle: _turnedAngle(
              atom.chargeAngle,
              turn,
              reflects: reflects,
            ),
            electronPairs: [
              for (final pair in atom.electronPairs)
                ElectronPair(
                  angle: _turnedAngle(pair.angle, turn, reflects: reflects),
                ),
            ],
            radicalAngles: [
              for (final angle in atom.radicalAngles)
                _turnedAngle(angle, turn, reflects: reflects),
            ],
            hydrogensFirst: reflects ? !atom.hydrogensFirst : null,
          ),
    });
    if (reflects) {
      for (final MapEntry(key: id, value: bond) in molecule.bonds.entries) {
        final side = bond.doubleBondSide;
        if (side == null ||
            !parts.atoms.contains(bond.begin) ||
            !parts.atoms.contains(bond.end)) {
          continue;
        }
        result = result.replaceBond(
          id,
          Bond(
            bond.begin,
            bond.end,
            order: bond.order,
            stereo: bond.stereo,
            doubleBondSide: side == DoubleBondSide.left
                ? DoubleBondSide.right
                : DoubleBondSide.left,
            delocalised: bond.delocalised,
            dashedLines: bond.dashedLines,
          ),
        );
      }
    }
    var moved = document.withMolecule(result);
    for (final id in parts.texts) {
      final text = moved.texts[id]!;
      moved = moved.replaceText(id, text.movedTo(move(text.position)));
    }
    // Arrows anchored only to structures that move go with them, so an
    // end anchored to nothing keeps its place beside them.
    final arrowIds = {
      ...parts.arrows,
      for (final MapEntry(key: id, value: arrow) in document.arrows.entries)
        if (anchoredAtoms(molecule, arrow) case final atoms
            when atoms.isNotEmpty && parts.atoms.containsAll(atoms))
          id,
    };
    for (final id in arrowIds) {
      final arrow = moved.arrows[id]!;
      moved = moved.replaceArrow(
        id,
        (reflects ? arrow.reflectedShape : arrow).copyWith(
          tail: move(arrow.tail),
          head: move(arrow.head),
        ),
      );
    }
    return withJoinedArrowsFacing(moved, parts.arrows, metrics);
  }

  /// [degrees] turned by [turn] radians, between -180 and 180, in whole
  /// degrees like charges dragged by hand.
  /// Where a charge or electron pair placed by hand at [angle] goes when its
  /// atom turns by [turn], mirrored left to right first if [reflects]; null
  /// stays null, as the mark is placed by itself.
  static double? _turnedAngle(
    double? angle,
    double turn, {
    required bool reflects,
  }) => switch (angle) {
    null => null,
    final angle when reflects => _degrees(180 - angle, turn),
    final angle => _degrees(angle, turn),
  };

  static double _degrees(double degrees, double turn) {
    final turned = (degrees + turn * 180 / math.pi) % 360;
    return (turned > 180 ? turned - 360 : turned).roundToDouble();
  }

  /// Whether Reflect in the selection's popup can reflect it: only
  /// selections with atoms or arrows, as texts stay readable, so reflecting
  /// them alone would only move them about.
  bool get canReflectSelection =>
      _gesture == null && _rotationHandleOf(_document, _selectedParts) != null;

  /// Reflects the selection left to right across the middle of its box, in
  /// one undo step, keeping it on the page in view. Wedges and hashes stay
  /// as they are, so stereocentres invert and it becomes its mirror image,
  /// as reflecting it in a mirror would, and labels make the room their
  /// bonds need that way round. A single atom is reflected where it
  /// is rather than across its label's box, so its bonds stay as they are
  /// and only its label switches sides. Returns whether it reflected.
  bool reflectSelection() {
    if (!canReflectSelection) return false;
    final only =
        _selectedParts.atoms.length == 1 &&
            _selectedParts.texts.isEmpty &&
            _selectedParts.arrows.isEmpty
        ? _molecule.atoms[_selectedParts.atoms.single]
        : null;
    final mirror = (only?.position ?? _selectionCentre()!).x * 2;
    final placement = _keptInView((
      move: (point) => Point2(mirror - point.x, point.y),
      turn: 0,
    ));
    final selected = _selectedParts;
    // Texts on a mirrored arrow are mirrored with it, so those above it stay
    // above, where carrying them along would take them to its other side.
    final parts = (
      atoms: selected.atoms,
      texts: {
        ...selected.texts,
        for (final MapEntry(key: id, value: text) in _document.texts.entries)
          if (selected.arrows.contains(text.onArrow)) id,
      },
      arrows: selected.arrows,
    );
    final before = _document;
    // Labels make room along their bonds for the bonds' new directions, as
    // when the selection is turned: mirrored, a bond that went down from R¹²
    // goes past its raised number.
    final reflected = _transformed(
      _document,
      parts,
      placement.move,
      0,
      reflects: true,
    );
    _document = _withReagentsMirrored(
      reflected.withMolecule(
        _withLabelRoomTurned(
          before.molecule,
          reflected.molecule,
          parts.atoms,
          placement.move,
        ),
      ),
      selected.arrows,
      placement.move,
      parts.atoms,
    );
    _recordChangeFrom(before);
    return true;
  }

  /// [document] with the reagents on arrows [arrowIds], but for structures
  /// among [moved], each moved so the middle of its box is where [move]
  /// takes it, without reflecting the structure itself: so a reagent above
  /// a mirrored arrow stays above, as its texts do, where carrying it
  /// along would turn it to the other side, while its drawing keeps its
  /// stereochemistry.
  Document _withReagentsMirrored(
    Document document,
    Set<int> arrowIds,
    Point2 Function(Point2) move,
    Set<int> moved,
  ) {
    var result = document;
    final seen = <int>{...moved};
    for (final id in arrowIds) {
      for (final atomId in document.arrows[id]?.reagents ?? const <int>{}) {
        if (seen.contains(atomId) ||
            !document.molecule.atoms.containsKey(atomId)) {
          continue;
        }
        final atoms = _structureOf(document.molecule, atomId);
        seen.addAll(atoms);
        if (atoms.any(moved.contains)) continue;
        final box = structureBounds(result, atoms, metrics);
        final centre = pageToModel((box.topLeft + box.bottomRight) * 0.5);
        result = movedStructure(result, atoms, move(centre) - centre);
      }
    }
    return result;
  }

  /// The items the selection has a share in, each with what moves with it
  /// as one: a structure, partly selected or not, a free text or an arrow,
  /// a group with all it holds, a definition with its fragments, and
  /// brackets with all they enclose when the selection reaches beyond
  /// them; a selection within one pair of brackets lines up what's inside.
  /// Captions, texts on arrows, texts at brackets, structures written on
  /// arrows as reagents with their signs, reaction pluses and arrows that
  /// join anything, even at one end, and arrows anchored to parts of
  /// structures are left out, as they're laid out from what they belong
  /// to and follow it.
  List<_Parts> _selectionItems([_Parts? within]) {
    if (within == null && !hasSelection) return const [];
    final document = _document;
    final molecule = document.molecule;
    final definitions = readLegend(document, spanWidth).definitions;
    final selected = within ?? _selectedParts;
    final bracketed = [
      for (final id in document.brackets.keys)
        if (bracketItems(document, id) case final items)
          (
            id,
            (
              atoms: _wholeStructures(molecule, items.atoms),
              texts: items.texts,
              arrows: items.arrows,
            ),
          ),
    ];
    final asOne = <int>{};
    var parts = (
      atoms: _wholeStructures(molecule, selected.atoms),
      texts: selected.texts,
      arrows: selected.arrows,
    );
    while (true) {
      final grouped = _withGroups(document, parts);
      final atoms = {...grouped.atoms};
      final texts = {...grouped.texts};
      final arrows = {...grouped.arrows};
      for (final (id, enclosed) in bracketed) {
        if (asOne.contains(id) ||
            !_overlap(enclosed, grouped) ||
            _within(grouped, enclosed)) {
          continue;
        }
        asOne.add(id);
        atoms.addAll(enclosed.atoms);
        texts.addAll(enclosed.texts);
        arrows.addAll(enclosed.arrows);
      }
      for (final definition in definitions) {
        final fragments = {
          for (final option in definition.options)
            if (option is FragmentOption) ...option.atomIds,
        };
        if (texts.contains(definition.textId) ||
            fragments.any(atoms.contains)) {
          texts.add(definition.textId);
          atoms.addAll(fragments);
        }
      }
      final grown =
          atoms.length > parts.atoms.length ||
          texts.length > parts.texts.length ||
          arrows.length > parts.arrows.length;
      parts = (atoms: atoms, texts: texts, arrows: arrows);
      if (!grown) break;
    }

    // Each unit, a structure by its lowest atom id, a text or an arrow,
    // points to another of its item until one points to itself.
    final owner = <Object, Object>{};
    Object find(Object unit) {
      var at = unit;
      while (owner[at] != at) {
        at = owner[at]!;
      }
      return at;
    }

    void join(Object a, Object b) => owner[find(a)] = find(b);
    // Reagents stand where their arrows put them.
    final reagents = reagentAtoms(document);
    final structureOf = <int, int>{};
    for (final id in parts.atoms) {
      if (structureOf.containsKey(id) || reagents.contains(id)) continue;
      final structure = _structureOf(molecule, id);
      final key = structure.reduce(math.min);
      for (final atom in structure) {
        structureOf[atom] = key;
      }
      owner[('structure', key)] = ('structure', key);
    }
    final texts = {
      for (final id in parts.texts)
        if (document.texts[id] case final text?
            when text.captionOf == null &&
                text.coefficientOf == null &&
                text.onArrow == null &&
                text.onBracket == null &&
                text.numberOf == null &&
                text.plusAfter == null &&
                text.plusBefore == null)
          id,
    };
    final arrows = {
      for (final id in parts.arrows)
        if (document.arrows[id] case final arrow?
            when arrow.fromItems.isEmpty &&
                arrow.toItems.isEmpty &&
                !arrow.isAnchored)
          id,
    };
    for (final id in texts) {
      owner[('text', id)] = ('text', id);
    }
    for (final id in arrows) {
      owner[('arrow', id)] = ('arrow', id);
    }
    void joinAll(Iterable<Object> units) {
      final present = units.where(owner.containsKey).toList();
      for (final unit in present.skip(1)) {
        join(unit, present.first);
      }
    }

    for (final group in document.groups) {
      final members = _membersOf(document, group);
      joinAll([
        for (final id in members.atoms)
          if (structureOf[id] case final key?) ('structure', key),
        for (final id in members.texts) ('text', id),
        for (final id in members.arrows) ('arrow', id),
      ]);
    }
    for (final definition in definitions) {
      joinAll([
        ('text', definition.textId),
        for (final option in definition.options)
          if (option is FragmentOption)
            for (final id in option.atomIds)
              if (structureOf[id] case final key?) ('structure', key),
      ]);
    }

    final unitsOf = <int, List<Object>>{};
    for (final (id, enclosed) in bracketed) {
      if (!asOne.contains(id)) continue;
      joinAll(
        unitsOf[id] = [
          for (final atom in enclosed.atoms)
            if (structureOf[atom] case final key?) ('structure', key),
          for (final text in enclosed.texts) ('text', text),
          for (final arrow in enclosed.arrows) ('arrow', arrow),
        ],
      );
    }

    final items = <Object, _Parts>{};
    _Parts itemOf(Object unit) =>
        items[find(unit)] ??= (atoms: {}, texts: {}, arrows: {});
    for (final id in parts.atoms) {
      if (structureOf[id] case final key?) {
        itemOf(('structure', key)).atoms.add(id);
      }
    }
    for (final id in texts) {
      itemOf(('text', id)).texts.add(id);
    }
    for (final id in arrows) {
      itemOf(('arrow', id)).arrows.add(id);
    }
    // Texts at brackets and coefficients aren't items, but count in the
    // box of what they belong to.
    for (final MapEntry(key: id, value: text) in document.texts.entries) {
      if (structureOf[text.coefficientOf?.atomId] case final key?) {
        itemOf(('structure', key)).texts.add(id);
        continue;
      }
      if (text.coefficientOf?.textId case final namedId?
          when owner.containsKey(('text', namedId))) {
        itemOf(('text', namedId)).texts.add(id);
        continue;
      }
      final units = unitsOf[text.onBracket]?.where(owner.containsKey);
      if (units == null || units.isEmpty) continue;
      itemOf(units.first).texts.add(id);
    }
    return items.values.toList();
  }

  /// Whether all of [parts] lies within [enclosed].
  static bool _within(_Parts parts, _Parts enclosed) =>
      enclosed.atoms.containsAll(parts.atoms) &&
      enclosed.texts.containsAll(parts.texts) &&
      enclosed.arrows.containsAll(parts.arrows);

  /// The box around the selected frames' text areas, inside their margins,
  /// which Align and Distribute work against instead of the box around the
  /// items, as a page is what the items are to be laid out on; null when no
  /// frame is selected. The frames themselves stay where they are.
  PageBox? get _selectedFrameBox {
    PageBox? box;
    for (final id in selectedFrameIds) {
      final area = frameTextBox(_document.frames[id]!);
      box = box == null ? area : boxAround(box, area);
    }
    return box;
  }

  /// Whether Align in the selection's popup applies: the selection has a
  /// share in two items or more, as [_selectionItems] counts them, or in
  /// one item with a frame to line it up against.
  bool get canAlignSelection =>
      _gesture == null &&
      _selectionItems().length >= (selectedFrameIds.isEmpty ? 2 : 1);

  /// Whether Distribute applies, which needs three items or more, as the
  /// outermost two stay where they are, or two with a frame, whose margins
  /// stay instead.
  bool get canDistributeSelection =>
      _gesture == null &&
      _selectionItems().length >= (selectedFrameIds.isEmpty ? 3 : 2);

  /// Lines up the items the selection has a share in, by their boxes, a
  /// structure's with its labels and charges but without its captions,
  /// along an edge or the middle of the box around them all, or of the
  /// selected frames' text areas ([_selectedFrameBox]), in one undo step.
  /// Middles leave charges and subscripts out, as joined arrows and pluses
  /// do, so Na, Na⁺ and CH₄ stand level. What belongs to an item follows
  /// it. Returns whether anything moved.
  bool alignSelection(ItemAlignment alignment) {
    if (!canAlignSelection) return false;
    final centred =
        alignment == ItemAlignment.centre || alignment == ItemAlignment.middle;
    final items = [
      for (final parts in _selectionItems())
        for (final item
            in centred
                ? _levelledWithin(
                    parts,
                    vertical: alignment == ItemAlignment.middle,
                  )
                : [parts])
          (item, _boundsOf(_document, item, withCharges: !centred)!),
    ];
    final frame = _selectedFrameBox;
    final left =
        frame?.topLeft.x ??
        items.map((item) => item.$2.topLeft.x).reduce(math.min);
    final top =
        frame?.topLeft.y ??
        items.map((item) => item.$2.topLeft.y).reduce(math.min);
    final right =
        frame?.bottomRight.x ??
        items.map((item) => item.$2.bottomRight.x).reduce(math.max);
    final bottom =
        frame?.bottomRight.y ??
        items.map((item) => item.$2.bottomRight.y).reduce(math.max);
    return _moveItems([
      for (final (parts, (:topLeft, :bottomRight)) in items)
        (
          parts,
          switch (alignment) {
            ItemAlignment.left => Point2(left - topLeft.x, 0),
            ItemAlignment.centre => Point2(
              (left + right - topLeft.x - bottomRight.x) / 2,
              0,
            ),
            ItemAlignment.right => Point2(right - bottomRight.x, 0),
            ItemAlignment.top => Point2(0, top - topLeft.y),
            ItemAlignment.middle => Point2(
              0,
              (top + bottom - topLeft.y - bottomRight.y) / 2,
            ),
            ItemAlignment.bottom => Point2(0, bottom - bottomRight.y),
          },
        ),
    ]);
  }

  /// [parts] as Centre and Middle take it: what a pair of brackets
  /// encloses, one item from outside, goes as the items inside when those
  /// stand side by side along the line they're lined up on, so Middle
  /// levels a row of resonance forms in a brace with what's beside it and
  /// the arrows joining them all come out level; the brackets follow.
  /// Inside items that overlap that way, such as forms one above the other
  /// for Middle, stay one item, as they would be put onto one another.
  /// The edges keep the brackets' box, as the brackets are the edge seen.
  List<_Parts> _levelledWithin(_Parts parts, {required bool vertical}) {
    for (final id in _document.brackets.keys) {
      final enclosed = bracketItems(_document, id);
      // Arrows joining what's inside aren't items, so they're left out.
      if (enclosed.atoms.isEmpty && enclosed.texts.isEmpty ||
          !parts.atoms.containsAll(enclosed.atoms) ||
          !parts.texts.containsAll(enclosed.texts)) {
        continue;
      }
      final inside = _selectionItems((
        atoms: _wholeStructures(_document.molecule, enclosed.atoms),
        texts: enclosed.texts,
        arrows: enclosed.arrows,
      ));
      if (inside.length < 2) continue;
      // Only when the item is these brackets' contents and nothing more,
      // texts at the brackets aside, which follow them.
      final covered = (
        atoms: {for (final item in inside) ...item.atoms},
        texts: {for (final item in inside) ...item.texts},
        arrows: {for (final item in inside) ...item.arrows},
      );
      final rest = parts.texts.difference(covered.texts);
      if (!covered.atoms.containsAll(parts.atoms) ||
          !covered.arrows.containsAll(parts.arrows) ||
          rest.any((text) => _document.texts[text]?.onBracket != id)) {
        continue;
      }
      final spans = [
        for (final item in inside)
          if (_boundsOf(_document, item) case (
            :final topLeft,
            :final bottomRight,
          ))
            vertical ? (topLeft.x, bottomRight.x) : (topLeft.y, bottomRight.y),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      var apart = true;
      for (var i = 1; i < spans.length; i++) {
        if (spans[i].$1 < spans[i - 1].$2) apart = false;
      }
      if (apart) return inside;
    }
    return [parts];
  }

  /// Spaces the items the selection has a share in evenly across or down
  /// the page, in one undo step, row by row (or column by column): items
  /// whose boxes overlap across by at least half the smaller one's are in
  /// one row, as captions share a line, so the rows of a rectangle of
  /// reactions don't mix. When no two items share a row, as in a staircase,
  /// they're all one row. In each row of two items or more, in their order
  /// by their middles, the first and last stay and the others move so every
  /// gap is equal, with the pluses and arrows joining the row's items, and
  /// arrows joined at one end, counted as blocks of their own width and
  /// length between them, so both sides of a plus count as gaps. Those
  /// follow what they join, and arrows across the row, or between the
  /// items of a staircase, are left out. Items an arrow's end joins as one
  /// are one item ([_joinedAsOne]). Pressing it again changes nothing, as
  /// rows and what counts in them depend only on where the items lie
  /// across the axis, which it doesn't move. With a
  /// frame selected, each row is spread across its text area instead
  /// ([_selectedFrameBox]): the margins stay and the gaps at them are
  /// equal to the rest, or nothing where arrows share the row's length, so
  /// a reaction reaches from margin to margin.
  /// Returns whether anything moved.
  bool distributeSelection({required bool horizontally}) {
    if (!canDistributeSelection) return false;
    final frame = _selectedFrameBox;
    double start(PageBox box) =>
        horizontally ? box.topLeft.x : box.topLeft.y;
    double end(PageBox box) =>
        horizontally ? box.bottomRight.x : box.bottomRight.y;
    double middle(PageBox box) => (start(box) + end(box)) / 2;
    bool level(PageBox a, PageBox b) => horizontally
        ? inOneRow(a, b)
        : inOneRow(_transposed(a), _transposed(b));
    const padding = Point2(HighlightLayout.padding, HighlightLayout.padding);

    final items = <({_Parts parts, PageBox box})>[];
    for (final parts in _joinedAsOne(_selectionItems())) {
      final (:topLeft, :bottomRight) = _boundsOf(_document, parts)!;
      items.add((
        parts: parts,
        box: (topLeft: topLeft + padding, bottomRight: bottomRight - padding),
      ));
    }
    final row = List.generate(items.length, (i) => i);
    int rowOf(int i) => row[i] == i ? i : row[i] = rowOf(row[i]);
    for (var i = 0; i < items.length; i++) {
      for (var j = i + 1; j < items.length; j++) {
        if (level(items[i].box, items[j].box)) row[rowOf(j)] = rowOf(i);
      }
    }
    final staircase =
        List.generate(items.length, rowOf).toSet().length == items.length;
    int rowOfItem(int i) => staircase ? 0 : rowOf(i);

    int? itemOf(ItemRef ref) {
      for (final (i, item) in items.indexed) {
        if (item.parts.atoms.contains(ref.atomId) ||
            item.parts.texts.contains(ref.textId)) {
          return i;
        }
      }
      return null;
    }

    // The item all of [refs] are part of, as what an end joins as one is
    // one item.
    int? itemJoining(List<ItemRef> refs) {
      final found = {for (final ref in refs) itemOf(ref)};
      return found.length == 1 ? found.single : null;
    }

    // The row the pluses and arrows joining [refs] belong to, if all they
    // join is level, in one row by overlap: never the staircase's one row,
    // so an arrow across the axis is left out whichever way it points
    // once its items are spread. Judged by the arrow's direction, a level
    // reaction spread down the page came out as a V, whose arrows then
    // counted as down the column, so a second click spread it again.
    int? rowJoining(List<ItemRef> refs) {
      final rows = {
        for (final ref in refs)
          if (itemOf(ref) case final i?) rowOf(i) else -1,
      };
      return rows.length == 1 && !rows.contains(-1) ? rows.single : null;
    }

    final axis = horizontally ? const Point2(1, 0) : const Point2(0, 1);
    double along(Point2 point) => horizontally ? point.x : point.y;
    final gapOf = reactionGap(_document, metrics);

    // Pluses and arrows between the row's items, which follow them: a plus
    // with its box, an arrow joining one item at each end with the least
    // length its texts and reagents need and where its ends sit beside the
    // items once the layout puts them the reaction's gap from what's
    // drawn, and any other arrow with its box.
    final followers = <_DistributedFollower>[];
    for (final MapEntry(key: id, value: text) in _document.texts.entries) {
      if (!isReactionPlus(text) || isReagentSign(_document, text)) continue;
      final refs = [?text.plusAfter, ?text.plusBefore];
      if (refs.isEmpty) continue;
      if (rowJoining(refs) case final row?) {
        final (topLeft, bottomRight) = metrics.textBox(id, text);
        followers.add((
          row: row,
          box: (topLeft: topLeft, bottomRight: bottomRight),
          min: null,
          gap: null,
          before: null,
          after: null,
        ));
      }
    }
    for (final MapEntry(key: id, value: arrow) in _document.arrows.entries) {
      if (arrow.fromItems.isEmpty && arrow.toItems.isEmpty) continue;
      final row = rowJoining([...arrow.fromItems, ...arrow.toItems]);
      if (row == null) continue;
      final (topLeft, bottomRight) = arrowBounds(arrow);
      final box = (topLeft: topLeft, bottomRight: bottomRight);
      if ((itemJoining(arrow.fromItems), itemJoining(arrow.toItems))
          case (final fromItem?, final toItem?) when fromItem != toItem) {
        final fromFirst =
            middle(items[fromItem].box) <= middle(items[toItem].box);
        final (left, right) = fromFirst
            ? (fromItem, toItem)
            : (toItem, fromItem);
        final (leftRefs, rightRefs) = fromFirst
            ? (arrow.fromItems, arrow.toItems)
            : (arrow.toItems, arrow.fromItems);
        final gap = gapOf(arrow.from!);
        final leftEnd = joinedEndAt(
          _document,
          leftRefs,
          axis,
          metrics,
          gap,
          apart: rightRefs,
        );
        final rightEnd = joinedEndAt(
          _document,
          rightRefs,
          axis * -1,
          metrics,
          gap,
          apart: leftRefs,
        );
        if (leftEnd != null && rightEnd != null) {
          followers.add((
            row: row,
            box: box,
            min: arrowNeededLength(_document, id, metrics),
            gap: gap,
            before: along(leftEnd) - end(items[left].box),
            after: start(items[right].box) - along(rightEnd),
          ));
          continue;
        }
      }
      followers.add((
        row: row,
        box: box,
        min: null,
        gap: null,
        before: null,
        after: null,
      ));
    }

    final moves = <(_Parts, Point2)>[];
    for (final rowId in {for (var i = 0; i < items.length; i++) rowOfItem(i)}) {
      final blocks = <_DistributedBlock>[
        for (final (i, item) in items.indexed)
          if (rowOfItem(i) == rowId)
            (
              parts: item.parts,
              box: item.box,
              min: null,
              gap: null,
              before: null,
              after: null,
            ),
        for (final follower in followers)
          if (follower.row == rowId)
            (
              parts: null,
              box: follower.box,
              min: follower.min,
              gap: follower.gap,
              before: follower.before,
              after: follower.after,
            ),
      ]..sort((a, b) => middle(a.box).compareTo(middle(b.box)));
      final int first;
      final int last;
      if (frame == null) {
        first = blocks.indexWhere((block) => block.parts != null);
        last = blocks.lastIndexWhere((block) => block.parts != null);
      } else {
        // The frame's margins stand in for the outermost items, at either
        // end whatever lies outside them, so that's pulled in.
        _DistributedBlock edge(double at) {
          final point = horizontally ? Point2(at, 0) : Point2(0, at);
          return (
            parts: null,
            box: (topLeft: point, bottomRight: point),
            min: null,
            gap: null,
            before: null,
            after: null,
          );
        }

        blocks
          ..insert(0, edge(start(frame)))
          ..add(edge(end(frame)));
        first = 0;
        last = blocks.length - 1;
      }
      if (last - first < 2) continue;
      final spaced = blocks.sublist(first, last + 1);
      double sizeOf(_DistributedBlock block) =>
          end(block.box) - start(block.box);
      final span = end(spaced.last.box) - start(spaced.first.box);
      final joints = spaced.length - 1;
      // Beside an arrow sharing the row's length, the gap is where its end
      // sits; elsewhere the row's spacing decides.
      var gaps = <double?>[
        for (var k = 0; k < joints; k++)
          spaced[k].after ?? spaced[k + 1].before,
      ];
      final fixed = spaced
          .where((block) => block.min == null)
          .fold(0.0, (sum, block) => sum + sizeOf(block));
      final flexible = [
        for (final (k, block) in spaced.indexed)
          if (block.min != null) k,
      ];
      final lengths = <int, double>{};
      double free;
      if (flexible.isEmpty) {
        free = (span - fixed) / joints;
      } else {
        // Every other gap is the reaction's, and the arrows share the
        // rest: equally, or each at least what its texts need. Where even
        // that doesn't fit, they get that and every gap shrinks alike. A
        // frame's margins get no gap, so the reaction reaches them.
        if (frame != null) {
          gaps[0] = 0;
          gaps[joints - 1] = 0;
        }
        free = spaced[flexible.first].gap!;
        final available =
            span - fixed - gaps.fold(0.0, (sum, gap) => sum + (gap ?? free));
        final least = flexible.fold(0.0, (sum, k) => sum + spaced[k].min!);
        if (least > available + 1e-9) {
          for (final k in flexible) {
            lengths[k] = spaced[k].min!;
          }
          gaps = [
            for (var k = 0; k < joints; k++)
              if (frame != null && (k == 0 || k == joints - 1)) 0 else null,
          ];
          free = (span - fixed - least) / (frame == null ? joints : joints - 2);
        } else {
          var remaining = available;
          var rest = flexible;
          while (rest.isNotEmpty) {
            final share = remaining / rest.length;
            final over = [
              for (final k in rest)
                if (spaced[k].min! > share) k,
            ];
            if (over.isEmpty) {
              for (final k in rest) {
                lengths[k] = share;
              }
              break;
            }
            for (final k in over) {
              lengths[k] = spaced[k].min!;
              remaining -= spaced[k].min!;
            }
            rest = [
              for (final k in rest)
                if (!over.contains(k)) k,
            ];
          }
        }
      }
      var cursor = end(spaced.first.box);
      for (var k = 1; k < spaced.length - 1; k++) {
        cursor += gaps[k - 1] ?? free;
        final block = spaced[k];
        if (block.parts case final parts?) {
          final shift = cursor - start(block.box);
          moves.add((
            parts,
            horizontally ? Point2(shift, 0) : Point2(0, shift),
          ));
        }
        cursor += lengths[k] ?? sizeOf(block);
      }
    }
    return _moveItems(moves);
  }

  /// [items] with those an arrow's end joins as one, such as a substrate
  /// and the nucleophile that attacks it, merged into one: the arrow is
  /// laid out from the box around them all and its reaction moves them
  /// together, so spacing them apart would break it. An end joining
  /// anything that isn't among [items] merges nothing.
  List<_Parts> _joinedAsOne(List<_Parts> items) {
    final group = List.generate(items.length, (i) => i);
    int groupOf(int i) => group[i] == i ? i : group[i] = groupOf(group[i]);
    int? itemOf(ItemRef ref) {
      for (final (i, item) in items.indexed) {
        if (item.atoms.contains(ref.atomId) ||
            item.texts.contains(ref.textId)) {
          return i;
        }
      }
      return null;
    }

    for (final arrow in _document.arrows.values) {
      for (final refs in [arrow.fromItems, arrow.toItems]) {
        if (refs.length < 2) continue;
        final found = [for (final ref in refs) itemOf(ref)];
        if (found.contains(null)) continue;
        for (final i in found) {
          group[groupOf(i!)] = groupOf(found.first!);
        }
      }
    }
    final merged = <int, _Parts>{};
    for (final (i, item) in items.indexed) {
      final root = groupOf(i);
      final other = merged[root];
      merged[root] = other == null
          ? item
          : (
              atoms: {...other.atoms, ...item.atoms},
              texts: {...other.texts, ...item.texts},
              arrows: {...other.arrows, ...item.arrows},
            );
    }
    return merged.values.toList();
  }

  /// [box] with x and y swapped, so a test across rows tests across
  /// columns.
  static Box _transposed(PageBox box) => (
    topLeft: Point2(box.topLeft.y, box.topLeft.x),
    bottomRight: Point2(box.bottomRight.y, box.bottomRight.x),
  );

  /// Moves each item by its shift on the page, in one undo step. Returns
  /// whether anything moved.
  bool _moveItems(List<(_Parts, Point2)> moves) {
    final before = _document;
    for (final (parts, pageShift) in moves) {
      if (pageShift.length < 1e-9) continue;
      final shift = pageShiftToModel(pageShift);
      _document = _transformed(_document, parts, (point) => point + shift, 0);
    }
    _recordChangeFrom(before);
    return !identical(before, _document);
  }

  /// Moves the selection by [pageOffset], such as a point for each press of
  /// an arrow key, keeping it on the page in view. Presses in a row are one
  /// undo step. Returns whether anything is selected.
  bool nudgeSelection(Point2 pageOffset) {
    if (_gesture != null || !hasSelection) return false;
    final offset = pageShiftToModel(pageOffset);
    _stepSelection((point) => point + offset);
    return true;
  }

  /// Applies a nudge of the selection, kept on the page in view, joining
  /// the undo step of the one before it. Selected atoms that land on others
  /// merge with them, as when the selection is dropped.
  void _stepSelection(Point2 Function(Point2) move) {
    final last = _selectionStep;
    final continues =
        last != null &&
        identical(last.after, _document) &&
        _sameInputs(last.selected, _selectionSets);
    final before = _document;
    if (continues) {
      _document = last.unmerged;
      _selection = last.unmergedSelection;
      // Undoing back to the nudge leaves later steps to redo, which
      // nudging on replaces as any other change does.
      _redoStack.clear();
    }
    final placement = _keptInView((move: move, turn: 0));
    final moved = _withFramesMoved(
      _transformed(_document, _selectedParts, placement.move, placement.turn),
      selectedFrameIds,
      placement.move,
    );
    final selected = _selectedIn(moved.molecule);
    final landings = _landings(moved.molecule, selected);
    _document = moved.withMolecule(_merged(moved.molecule, landings));
    _selection = {
      ...selected.difference(landings.keys.toSet()),
      ...landings.values,
    };
    if (continues && _undoStack.isNotEmpty) {
      // The step the first nudge recorded goes on, so what belongs to the
      // selection follows from where that began.
      _settleChangeFrom(_undoStack.last);
    } else {
      _recordChangeFrom(before);
    }
    _selectionStep = (
      after: _document,
      unmerged: moved,
      unmergedSelection: selected,
      selected: _selectionSets,
    );
  }

  List<Set<int>> get _selectionSets => [
    _selection,
    _selectedTexts,
    _selectedArrows,
    _selectedFrames,
  ];

  /// The drawing with what's being dragged where it would go, and the
  /// captions it moves along under their structures.
  ///
  /// The screen asks for it several times a frame, for the drawing, the
  /// warnings and what's highlighted, so the last one is kept until
  /// something it's made from ([_pendingInputs]) changes.
  Document _pendingDocument() {
    final inputs = _pendingInputs;
    final turn = _turnStep();
    if (_pendingKept case (inputs: final kept, :final pending, turn: final was)
        when _sameInputs(kept, inputs) ||
            turn != null &&
                was == turn &&
                _sameInputs(
                  kept.sublist(_pointerInputs),
                  inputs.sublist(_pointerInputs),
                )) {
      // A turn snaps in steps, so most moves of the pointer turn it as far
      // as the frame before: that drawing stays, and what's drawn from it.
      _pendingKept = (inputs: inputs, pending: pending, turn: turn);
      return pending;
    }
    final pending = laidOutAttachedTexts(
      withPlusesCarried(
        _document,
        _withArrowFollowersCarried(_document, _pendingWithoutCaptions()),
        metrics,
      ),
      metrics,
    );
    _pendingKept = (inputs: inputs, pending: pending, turn: turn);
    return pending;
  }

  ({List<Object?> inputs, Document pending, Object? turn})? _pendingKept;

  /// While the rotation handle turns the selection, how it's placed: the
  /// turn and where two points go, which say all the move does, or null
  /// otherwise.
  Object? _turnStep() {
    final gesture = _gesture;
    if (gesture == null ||
        gesture.kind != _PressKind.rotationHandle ||
        gesture.current == null) {
      return null;
    }
    final (:move, :turn) = _selectionTransform(gesture);
    final a = move(const Point2(0, 0));
    final b = move(const Point2(1, 0));
    return (turn, a.x, a.y, b.x, b.y);
  }

  /// How many of [_pendingInputs] come first and only say where the pointer
  /// is, which a turn snapped to the same step doesn't depend on.
  static const _pointerInputs = 2;

  /// Everything [_pendingDocument] depends on besides the code: the
  /// drawing, what's being dragged and how far, the selection it moves,
  /// and the settings that decide where things snap and how large they
  /// are. Compared by identity, so anything added here that changes makes
  /// the pending drawing afresh, and anything left out would leave it
  /// stale: a field [_pendingWithoutCaptions] comes to read belongs here.
  List<Object?> get _pendingInputs {
    final gesture = _gesture;
    final page = visiblePage;
    return [
      gesture?.current,
      gesture?.lastPosition,
      _document,
      gesture,
      gesture?.lifted,
      gesture?.markAngle,
      gesture?.markAutomatic,
      gesture?.end,
      gesture?.endAtomId,
      gesture?.withdrawn,
      _shaping,
      _joining,
      _preview,
      _ringDrag,
      _beforeTemplate,
      _hoveredSelectionPart,
      _hoveredAtomId,
      _hoveredBondId,
      _hoveredTextId,
      _hoveredArrowId,
      _hoveredBracketId,
      _hoveredFrameId,
      _hoveredArrowEnd,
      _hoveredChargeAtomId,
      _hoveredElectronMark,
      _hoveredRing,
      _hoveredCycle,
      _hoverPosition,
      _selection,
      _selectedTexts,
      _selectedArrows,
      _selectedFrames,
      _lightSelection,
      _snaps,
      extendsSelection,
      page?.topLeft.x,
      page?.topLeft.y,
      page?.bottomRight.x,
      page?.bottomRight.y,
      view.zoom,
      view.handleScale,
      spanWidth,
      _circledCharges,
      _electronPairLines,
      bondEndLabels,
      groupsVersion,
    ];
  }

  Document _pendingWithoutCaptions() {
    if (_handledArrow case (:final arrowId, :final arrow)?
        when _document.arrows.containsKey(arrowId)) {
      return _document.replaceArrow(arrowId, arrow);
    }
    if (_ringDrag case final drag?) {
      // Joined as dropping it will join it, so what it joins shows first.
      final molecule = _withDraggedRing(_molecule, drag);
      return _withJoiningMoved(_document, _document.withMolecule(molecule), (
        atoms: {
          for (final id in molecule.atoms.keys)
            if (!_molecule.atoms.containsKey(id)) id,
        },
        texts: const {},
        arrows: const {},
      ));
    }
    final gesture = _gesture;
    if (gesture == null) return _document;
    if (gesture.kind != _PressKind.item) {
      return _withSelectionTransformed(_document, gesture);
    }
    if (gesture.textId != null) return _withTextMoved(_document, gesture);
    if (gesture.arrowId != null) return _withArrowChanged(_document, gesture);
    if (gesture.chargeAtomId != null) {
      return _document.withMolecule(_pendingCharge(_molecule, gesture));
    }
    if (gesture.electronMark != null) {
      return _document.withMolecule(_pendingElectronMark(_molecule, gesture));
    }
    final end = gesture.end;
    // With the room the bond gets once it's dropped, so a bond dragged from
    // COOH, CO₂ or a metal's label looks as it will and doesn't jump.
    return end == null
        ? _document
        : _document.withMolecule(
            _withRoomForNewBonds(_molecule, _withBond(gesture, end)),
          );
  }

  /// Turns the charge, electron pair or radical electron of [atomId] that
  /// [gesture] drags towards the pointer at [position], in molfile
  /// coordinates, or snaps it back to [automatic], the page centre where
  /// it's placed by itself, unless [snaps] is off. Beside a label of
  /// several parts it goes to [aim] on the label's outline instead of
  /// towards the pointer ([electronMarkAim], [chargeAim]), which already
  /// snaps above and below the letters.
  void _dragMark(
    _Gesture gesture,
    int atomId,
    Point2 automatic,
    Point2 position, {
    Point2? aim,
  }) {
    final atomPosition = _molecule.atoms[atomId]!.position;
    final suggested = pageToModel(automatic);
    final offset = position - atomPosition;
    final towards = aim == null ? offset : aim - atomPosition;
    // The mark keeps its distance from the atom, so a pointer swung around
    // in a wider circle snaps by its direction alone.
    final turn =
        (towards.angle - (suggested - atomPosition).angle).abs() %
        (2 * math.pi);
    final fromSuggested = math.min(turn, 2 * math.pi - turn);
    final toSuggested =
        snaps &&
        (suggested.distanceTo(position) <= _markSnapDistance ||
            (offset.length > _markSnapDistance &&
                fromSuggested <= _markSnapTurn));
    // Level or upright wins over the suggested place when the pointer is
    // nearer to it, as that place is often a few degrees off, as between
    // the uneven bonds of Hg(OAc)2, and its wider pull would swallow it.
    double? axis;
    if (snaps && towards.length > 0) {
      const quarter = math.pi / 2;
      final quarters = (towards.angle / quarter).round();
      final nearest = quarters * quarter;
      final fromAxis = (towards.angle - nearest).abs();
      // Along a label, above and below belong to its letters.
      if (fromAxis <= _markAxisTurn &&
          (aim == null || quarters.isEven) &&
          (!toSuggested || fromAxis < fromSuggested - 1e-9)) {
        axis = nearest;
      }
    }
    gesture.markAutomatic = toSuggested && axis == null;
    if (towards.length > 0) {
      // Whole degrees keep files tidy, and finer steps can't be seen,
      // except along a label, where a degree at its far end is a point.
      final exact = (axis ?? towards.angle) * 180 / math.pi;
      final degrees = aim == null || axis != null
          ? exact.roundToDouble()
          : (exact * 100).roundToDouble() / 100;
      // + 0.0 turns -0 into 0, so a mark snapped to the right saves as 0.
      gesture.markAngle = degrees == -180 ? 180 : degrees + 0.0;
    }
  }

  /// Where the charge or electron mark [gesture] drags, placed at [current],
  /// goes: null for its automatic place, the angle it was turned to, or
  /// [current] where the drag changes nothing.
  static double? _draggedAngle(_Gesture gesture, double? current) =>
      gesture.markAutomatic ? null : (gesture.markAngle ?? current);

  /// [molecule] with the charge turned to where [gesture] dragged it, or
  /// placed automatically again where it snapped back to its suggested
  /// place.
  static Molecule _pendingCharge(Molecule molecule, _Gesture gesture) {
    final atomId = gesture.chargeAtomId!;
    final atom = molecule.atoms[atomId]!;
    final angle = _draggedAngle(gesture, atom.chargeAngle);
    if (angle == atom.chargeAngle) return molecule;
    return molecule.replaceAtom(atomId, _copyAtom(atom, chargeAngle: angle));
  }

  /// [molecule] with the electron pair or radical electron turned to where
  /// [gesture] dragged it, or placed automatically again, as
  /// [_pendingCharge].
  static Molecule _pendingElectronMark(Molecule molecule, _Gesture gesture) {
    final (:atomId, :index) = gesture.electronMark!;
    final atom = molecule.atoms[atomId]!;
    if (index >= atom.electronPairs.length) {
      final dot = index - atom.electronPairs.length;
      final angles = [
        ...atom.radicalAngles,
        for (var i = atom.radicalAngles.length; i <= dot; i++) null,
      ];
      final angle = _draggedAngle(gesture, angles[dot]);
      if (angle == angles[dot]) return molecule;
      angles[dot] = angle;
      return molecule.replaceAtom(
        atomId,
        _copyAtom(atom, chargeAngle: atom.chargeAngle, radicalAngles: angles),
      );
    }
    final pair = atom.electronPairs[index];
    final angle = _draggedAngle(gesture, pair.angle);
    if (angle == pair.angle) return molecule;
    return _withElectronPairs(molecule, atomId, (pairs) => [
      for (final (i, other) in pairs.indexed)
        i == index ? ElectronPair(angle: angle) : other,
    ]);
  }

  /// How near the pointer brings a dragged charge or electron mark to where
  /// it's placed automatically for it to snap there, in molfile units:
  /// about a third of a bond, so it's easy to hit but still lets the mark
  /// sit close beside it.
  static const _markSnapDistance = 0.35 * modelBondLength;

  /// How near in direction from its atom the pointer brings a dragged charge
  /// or electron mark to where it's placed automatically for it to snap
  /// there, when the pointer is further out than the mark.
  static const _markSnapTurn = 20 * math.pi / 180;

  /// How near straight beside, above or below its atom the pointer brings a
  /// dragged charge or electron mark for it to snap there: wide enough that
  /// the jump can be seen.
  static const _markAxisTurn = 10 * math.pi / 180;

  /// The page centre of [atomId]'s charge where ChemKova places it by
  /// itself: at the upper right clear of the bonds, or inside the curve or
  /// circle of its delocalised bonds.
  Point2 _automaticChargeCentre(int atomId) {
    final molecule = _molecule.replaceAtom(
      atomId,
      _copyAtom(_molecule.atoms[atomId]!),
    );
    return chargeShape(_marksOf(molecule, atomId).charge!, spanWidth).centre;
  }

  /// The page centre of the electron pair or radical electron [mark] where
  /// ChemKova places it by itself, in the open angles between its atom's
  /// bonds, which doesn't depend on where the other marks were dragged.
  Point2 _automaticElectronMarkCentre(ElectronMarkRef mark) {
    final (:atomId, :index) = mark;
    final marks = _marksOf(_molecule, atomId).marks!.allAutomatic;
    return electronMarkShapes(marks, spanWidth)[index].centre;
  }

  /// The charge, electron pairs and radical electrons of [atomId] in
  /// [molecule], as drawn, for hit testing and for where they're placed by
  /// themselves.
  ({ChargeOp? charge, ElectronMarksOp? marks}) _marksOf(
    Molecule molecule,
    int atomId,
  ) {
    final label = atomLabel(molecule, atomId);
    final charge = chargeOf(
      molecule,
      atomId,
      label,
      circled: circledCharges,
      electronPairLines: electronPairLines,
    );
    return (
      charge: charge,
      marks: electronMarksOf(
        molecule,
        atomId,
        label,
        charge: charge,
        lines: electronPairLines,
      ),
    );
  }

  Point2 _startOf(_Gesture gesture) => switch (gesture.atomId) {
    final id? => _molecule.atoms[id]!.position,
    null => gesture.pressedAt,
  };

  Molecule _withBond(_Gesture gesture, Point2 end) {
    final (withBegin, beginId) = _atomFor(
      _molecule,
      gesture.atomId,
      gesture.pressedAt,
    );
    final (withEnd, endId) = _atomFor(withBegin, gesture.endAtomId, end);
    return _connect(withEnd, beginId, endId);
  }

  void _extendFrom(int atomId) {
    final end =
        _molecule.atoms[atomId]!.position +
        _freeDirection(atomId) * modelBondLength;
    final existing = _atomAt(end, excluding: atomId);
    final (withEnd, endId) = _atomFor(_molecule, existing, end);
    _molecule = _connect(withEnd, atomId, endId);
  }

  /// Clicking a wedge, hash or perspective bond turns it around, the most
  /// common fix, as users often draw it from the wrong atom. Wavy, bold
  /// and unwedged hashed bonds look the same both ways, and partial bonds
  /// and dashed lines of double and triple bonds
  /// are chosen on purpose, so clicking them changes nothing,
  /// and so does clicking a delocalised bond, whose order isn't shown.
  /// Bond orders are in the popup, which makes such a bond plain.
  void _cycleOrder(int bondId) {
    final bond = _molecule.bonds[bondId]!;
    if (bond.order.isPartial || bond.dashedLines > 0 || isDelocalised(bondId)) {
      return;
    }
    if (bond.order == BondOrder.single && bond.stereo != BondStereo.none) {
      if (_hasDirection(bond.stereo)) {
        _molecule = _molecule.replaceBond(
          bondId,
          Bond(bond.end, bond.begin, stereo: bond.stereo),
        );
      }
      return;
    }
    const orders = [BondOrder.single, BondOrder.double, BondOrder.triple];
    _molecule = _withOrder(
      _molecule,
      bondId,
      orders[(orders.indexOf(bond.order) + 1) % orders.length],
    );
  }

  static bool _hasDirection(BondStereo stereo) =>
      stereo == BondStereo.wedge ||
      stereo == BondStereo.hash ||
      stereo == BondStereo.perspective;

  /// A delocalised bond is drawn as its order again, even the order it
  /// has.
  static Molecule _withOrder(
    Molecule molecule,
    int bondId,
    BondOrder order, {
    int dashedLines = 0,
  }) {
    final bond = molecule.bonds[bondId]!;
    final dashed = order.value > 1 ? dashedLines.clamp(0, order.value) : 0;
    if (bond.order == order &&
        bond.dashedLines == dashed &&
        bond.stereo == BondStereo.none &&
        !bond.delocalised) {
      return molecule;
    }
    return molecule.replaceBond(
      bondId,
      Bond(
        bond.begin,
        bond.end,
        order: order,
        // Dashing a double bond's line leaves it on its side.
        doubleBondSide: bond.order == order ? bond.doubleBondSide : null,
        dashedLines: dashed,
      ),
    );
  }

  static bool _isPlainCarbon(Atom atom) =>
      atom.element.atomicNumber == 6 &&
      atom.charge == 0 &&
      atom.isotope == null &&
      atom.radical == Radical.none &&
      atom.explicitHydrogens == null &&
      atom.alias == null;

  /// Up and to the right from a lone atom, a zigzag from a chain end, and the
  /// middle of the widest gap between bonds otherwise.
  Point2 _freeDirection(int atomId) {
    final centre = _molecule.atoms[atomId]!.position;
    final neighbours = _neighbours(atomId);
    final drawn = drawnNeighbours(_molecule, atomId, spanWidth);
    // An attachment point leads on to the right, as after a definition's
    // text.
    if (neighbours.isEmpty) {
      return isAttachmentPoint(_molecule.atoms[atomId]!)
          ? unitAt(0)
          : unitAt(math.pi / 6);
    }

    if (neighbours.length == 1) {
      final neighbourId = neighbours.single;
      final back = (drawn.values.single - centre).angle;
      final a = unitAt(back + 2 * math.pi / 3);
      final b = unitAt(back - 2 * math.pi / 3);
      final previous = _incomingDirection(neighbourId, atomId);
      if (previous != null) return a.dot(previous) >= b.dot(previous) ? a : b;
      // Level with the neighbour, the three atoms make a zigzag lying flat,
      // as when a lone bond is clicked at its first atom.
      final neighbourY = unitAt(back).y;
      final aLevel = (a.y - neighbourY).abs();
      final bLevel = (b.y - neighbourY).abs();
      if ((aLevel - bLevel).abs() > 1e-9) return aLevel < bLevel ? a : b;
      if ((a.x - b.x).abs() > 1e-9) return a.x > b.x ? a : b;
      return a.y > b.y ? a : b;
    }

    final angles = [
      for (final at in drawn.values) (at - centre).angle,
    ]..sort();
    var gapStart = angles.last;
    var widestGap = angles.first + 2 * math.pi - angles.last;
    for (var i = 1; i < angles.length; i++) {
      final gap = angles[i] - angles[i - 1];
      if (gap > widestGap) {
        widestGap = gap;
        gapStart = angles[i - 1];
      }
    }
    return unitAt(gapStart + widestGap / 2);
  }

  /// The direction of a bond leading into [atomId] from somewhere other than
  /// [excluding], as it's drawn ([drawnNeighbours]). A new bond parallel to
  /// it continues a zigzag.
  Point2? _incomingDirection(int atomId, int excluding) {
    final drawn = drawnNeighbours(_molecule, atomId, spanWidth);
    for (final bondId in _molecule.bondIdsOf(atomId)) {
      if (_molecule.bonds[bondId]!.otherAtom(atomId) == excluding) continue;
      return _molecule.atoms[atomId]!.position - drawn[bondId]!;
    }
    return null;
  }

  List<int> _neighbours(int atomId) => [
    for (final bondId in _molecule.bondIdsOf(atomId))
      _molecule.bonds[bondId]!.otherAtom(atomId),
  ];

  /// Hits an atom near its centre or anywhere on its label, so a click on the
  /// "H₄" of "CH₄" doesn't place a second atom on top of it.
  int? _atomAt(Point2 position, {int? excluding}) {
    final pagePosition = modelToPage(position);
    int? nearest;
    var nearestDistance = double.infinity;
    for (final MapEntry(key: id, value: atom) in _molecule.atoms.entries) {
      if (id == excluding) continue;
      final distance = atom.position.distanceTo(position);
      final hit = distance <= _atomHitRadius || _isOnLabel(id, pagePosition);
      if (hit && distance < nearestDistance) {
        nearest = id;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  bool _isOnLabel(
    int atomId,
    Point2 pagePosition, {
    double margin = AcsStyle.marginWidth,
  }) {
    final label = atomLabel(_molecule, atomId);
    if (label == null) return false;
    final (topLeft, bottomRight) = estimateLabelBounds(label);
    return _withinBox(topLeft, bottomRight, pagePosition, margin);
  }

  /// The charge, electron pair or radical electron nearest [pagePosition]
  /// within [margin] of it, as an item, measured with [spanWidth] as it's
  /// drawn, since the charge follows its label's width. The nearest wins, measured to its box and then to its
  /// middle, so the margins of marks crowded round a bare atom, which
  /// overlap, don't hide the mark right under the pointer.
  _Item? _markAt(Point2 pagePosition, double margin) {
    _Item? nearest;
    var nearestDistance = (box: double.infinity, centre: double.infinity);
    void consider(_Item item, Point2 topLeft, Point2 bottomRight) {
      if (!_withinBox(topLeft, bottomRight, pagePosition, margin)) return;
      final box = _distanceToBox(topLeft, bottomRight, pagePosition);
      final centre = pagePosition.distanceTo((topLeft + bottomRight) * 0.5);
      if (box < nearestDistance.box ||
          (box == nearestDistance.box && centre < nearestDistance.centre)) {
        nearest = item;
        nearestDistance = (box: box, centre: centre);
      }
    }

    for (final id in _molecule.atoms.keys) {
      final (:charge, :marks) = _marksOf(_molecule, id);
      if (charge != null) {
        final shape = chargeShape(charge, spanWidth);
        consider(_Item(chargeAtomId: id), shape.topLeft, shape.bottomRight);
      }
      if (marks == null) continue;
      for (final (index, shape)
          in electronMarkShapes(marks, spanWidth).indexed) {
        consider(
          _Item(electronMark: (atomId: id, index: index)),
          shape.topLeft,
          shape.bottomRight,
        );
      }
    }
    return nearest;
  }

  /// How far [position] lies outside the box from [topLeft] to
  /// [bottomRight], or 0 inside it.
  static double _distanceToBox(
    Point2 topLeft,
    Point2 bottomRight,
    Point2 position,
  ) {
    final dx = math.max(
      0.0,
      math.max(topLeft.x - position.x, position.x - bottomRight.x),
    );
    final dy = math.max(
      0.0,
      math.max(topLeft.y - position.y, position.y - bottomRight.y),
    );
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Whether [position] lies within [margin] of the box from [topLeft] to
  /// [bottomRight].
  static bool _withinBox(
    Point2 topLeft,
    Point2 bottomRight,
    Point2 position,
    double margin,
  ) =>
      position.x >= topLeft.x - margin &&
      position.x <= bottomRight.x + margin &&
      position.y >= topLeft.y - margin &&
      position.y <= bottomRight.y + margin;

  /// The bond nearest [pagePosition] within [_bondHitDistance] of its lines
  /// as drawn ([distanceToDrawnBond]).
  int? _bondAt(Point2 pagePosition) {
    // Only bonds whose box comes near need their lines worked out.
    const reach =
        _bondHitDistance + AcsStyle.bondSpacing + AcsStyle.bondLength;
    final position = pageToModel(pagePosition);
    const modelReach = reach * modelBondLength / AcsStyle.bondLength;
    int? nearest;
    var nearestDistance = _bondHitDistance;
    for (final MapEntry(key: id, value: bond) in _molecule.bonds.entries) {
      final a = _molecule.atoms[bond.begin]!.position;
      final b = _molecule.atoms[bond.end]!.position;
      if (position.x < math.min(a.x, b.x) - modelReach ||
          position.x > math.max(a.x, b.x) + modelReach ||
          position.y < math.min(a.y, b.y) - modelReach ||
          position.y > math.max(a.y, b.y) + modelReach) {
        continue;
      }
      final distance =
          distanceToDrawnBond(_molecule, id, pagePosition, spanWidth);
      if (distance <= nearestDistance) {
        nearest = id;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  /// A bond hit near atom [atomId], outside its core and its label's
  /// letters, that runs alongside the pointer rather than off behind the
  /// atom, so the bond's line wins there over the atom's wider hit area.
  int? _bondOverAtom(int atomId, Point2 position, Point2 pagePosition) {
    final atom = _molecule.atoms[atomId]!;
    if (atom.position.distanceTo(position) <= _atomCoreRadius ||
        _isOnLabel(atomId, pagePosition, margin: 0)) {
      return null;
    }
    final bondId = _bondAt(pagePosition);
    if (bondId == null) return null;
    final bond = _molecule.bonds[bondId]!;
    final a = _molecule.atoms[bond.begin]!.position;
    final b = _molecule.atoms[bond.end]!.position;
    final along = (position - a).dot(b - a) / (b - a).dot(b - a);
    return along > 0 && along < 1 ? bondId : null;
  }

  static Atom _newCarbon(Point2 position) => Atom(_carbon, position: position);

  static (Molecule, int) _atomFor(
    Molecule molecule,
    int? existing,
    Point2 position,
  ) => existing != null
      ? (molecule, existing)
      : molecule.addAtom(_newCarbon(position));

  static Molecule _connect(Molecule molecule, int a, int b) =>
      a == b || _bonded(molecule, a, b)
      ? molecule
      : molecule.addBond(Bond(a, b)).$1;
}

/// What a shaping handle of an arrow shapes: the tangent at its tail or
/// head, or a point added on it, by the point itself or its tangent's end
/// back towards the tail or on towards the head, or a branch, by its
/// junction, which slides along the curve, or its tangent at its free end.
enum ArrowShapePart { tail, head, point, back, forward, junction, branchEnd }

/// A shaping handle of an arrow: what it shapes, for a point's handles
/// which point, and for a branch's 0 for the one going out and 1 for the
/// one coming in.
typedef ArrowShapeHandle = ({ArrowShapePart part, int index});

/// A handle for joining items to an arrow's tail, or its head for [head]:
/// the + beside the end's handle for a null [member], or the handle at the
/// middle of the item [member] among the several the end joins.
typedef ArrowJoinHandle = ({bool head, int? member});

/// Where the handles for joining items to an arrow's end sit.
abstract final class JoinHandleLayout {
  /// From an end's handle to the + beside it, square to the arrow, before
  /// the handles shrink when zoomed in.
  static const offset = 3 * ArrowHandleOp.radius;

  /// How far from the pointer an item's drawn parts may be for the item to
  /// join when a handle is dropped.
  static const reach = AcsStyle.bondLength;
}

/// Which part of the selection is at a point.
enum SelectionPart { none, body, rotationHandle }

/// Atoms, texts and arrows, such as what's selected. A bond counts when both
/// its atoms do.
typedef _Parts = ({Set<int> atoms, Set<int> texts, Set<int> arrows});

/// Where something placed goes: its middle on the page, and whether it's
/// put beside an arrow to be written on it, as one dropped there is.
typedef _Spot = ({Point2 middle, bool besideArrow});

/// An item as it stands in a row: a structure or text by its [ref], or an
/// arrow, the box it lines up by, the boxes of it and all that belongs to
/// it, and how far right those reach.
typedef _RowItem = ({
  ItemRef? ref,
  int? arrowId,
  PageBox body,
  List<PageBox> boxes,
  double right,
});

/// A block Distribute spaces along a row: an item with its [parts], or a
/// plus or an arrow between items, which follows them. An arrow joining
/// one item at each end shares the row's length with the others, with the
/// least length its texts need ([min]), its reaction's gap ([gap]) and how
/// far its ends sit from the items' boxes ([before] and [after]).
typedef _DistributedBlock = ({
  _Parts? parts,
  PageBox box,
  double? min,
  double? gap,
  double? before,
  double? after,
});

/// A plus or an arrow Distribute spaces in its [row], as a
/// [_DistributedBlock] without parts.
typedef _DistributedFollower = ({
  int row,
  PageBox box,
  double? min,
  double? gap,
  double? before,
  double? after,
});

typedef _Joins = ({Set<int> arrows, Set<int> pluses});

/// Where Align in the selection's popup lines items up: on an edge or the
/// middle of the box around them all.
enum ItemAlignment { left, centre, right, top, middle, bottom }

/// What's at a point: at most one of these isn't null, except [arrowEnd],
/// the end of [arrowId] when it's that.
final class _Item {
  const _Item({
    this.atomId,
    this.bondId,
    this.textId,
    this.arrowId,
    this.arrowEnd,
    this.bracketId,
    this.frameId,
    this.chargeAtomId,
    this.electronMark,
  });

  final int? atomId;
  final int? bondId;
  final int? textId;
  final int? arrowId;
  final ArrowEnd? arrowEnd;
  final int? bracketId;
  final int? frameId;
  final int? chargeAtomId;
  final ElectronMarkRef? electronMark;

  /// The atom, or the one whose charge, electron pair or radical electron
  /// it is.
  int? get atomLikeId => atomId ?? chargeAtomId ?? electronMark?.atomId;

  bool get isNothing =>
      atomId == null &&
      bondId == null &&
      textId == null &&
      arrowId == null &&
      bracketId == null &&
      frameId == null &&
      chargeAtomId == null &&
      electronMark == null;
}

/// One of an atom's electron marks: mark [index] of atom [atomId], among
/// its electron pairs and then its radical's electrons, as
/// `ElectronMarksOp.marks` lists them.
typedef ElectronMarkRef = ({int atomId, int index});

enum _PressKind {
  /// On an atom, bond or charge, or on empty space.
  item,

  /// On the selection, which a drag moves.
  selection,

  /// On the selection's rotation handle.
  rotationHandle,
}

/// What a preview changes, with the drawing [before] it.
sealed class _Preview {
  const _Preview(this.before);

  final Document before;
}

final class _FrameResize extends _Preview {
  const _FrameResize(super.before, this.frameId, this.handle);

  final int frameId;
  final FrameHandle handle;
}

final class _MarginDrag extends _Preview {
  const _MarginDrag(super.before, this.frameId, this.side);

  final int frameId;
  final FrameSide side;
}

final class _FrameEdit extends _Preview {
  const _FrameEdit(super.before, this.frameId);

  final int frameId;
}

/// A round cycle's circle resized by its handle, pressed [grabbed] away
/// from the handle's centre.
final class _CycleResize extends _Preview {
  const _CycleResize(super.before, this.cycle, this.grabbed);

  final ReactionCycle cycle;
  final Point2 grabbed;
}

final class _Gesture {
  _Gesture(
    this.pressedAt,
    this.atomId,
    this.bondId, {
    this.textId,
    this.arrowId,
    this.arrowEnd,
    this.bracketId,
    this.frameId,
    this.chargeAtomId,
    this.electronMark,
    this.kind = _PressKind.item,
    this.clearedSelection = false,
    this.extending = false,
    this.centre,
    this.dragMoves,
    this.keepsSelection = false,
    this.selectedWhileDragged = false,
    this.carriesDefinition = false,
  });

  final Point2 pressedAt;
  final int? atomId;
  final int? bondId;
  final int? textId;
  final int? arrowId;

  /// The end of [arrowId] pressed, which a drag stretches, or null for its
  /// body, which a drag moves.
  final ArrowEnd? arrowEnd;

  /// The bracket pressed, whose popup a click opens.
  final int? bracketId;

  /// The frame pressed, whose popup a click opens and a drag moves alone.
  final int? frameId;
  final _PressKind kind;

  /// Whether the press cleared a selection, so a click does nothing else.
  final bool clearedSelection;

  /// Whether the press adds to the selection, as [Editor.extendsSelection].
  final bool extending;

  /// What a [_PressKind.rotationHandle] press turns the selection around.
  final Point2? centre;

  /// What a drag from the press moves, as [Editor._dragMovesFrom] finds it,
  /// or the light selection the press cleared.
  final _Parts? dragMoves;

  /// Whether [dragMoves] is a light selection, which stays selected once
  /// it's dropped.
  final bool keepsSelection;

  /// Whether the selection being moved is selected only while it's
  /// dragged, such as a ring dragged from its inside.
  final bool selectedWhileDragged;

  /// Whether a drag moves a definition's text with its fragments, which
  /// neither snap nor merge with atoms they come near, so a legend dropped
  /// beside the structure stays apart from it.
  final bool carriesDefinition;

  /// Whether the press was held before moving (see [Editor.liftPress]).
  bool lifted = false;

  /// Where the pointer is, once a drag selects, moves or turns.
  Point2? current;

  /// Where the pointer last moved to, on the page, so the gesture can be
  /// updated when [Editor.snaps] changes.
  Point2? lastPosition;

  bool get pressesNothing =>
      atomId == null &&
      bondId == null &&
      textId == null &&
      arrowId == null &&
      bracketId == null &&
      frameId == null &&
      chargeAtomId == null &&
      electronMark == null;

  /// What was pressed, as the selection toggles it.
  _Item get item => _Item(
    atomId: atomId,
    bondId: bondId,
    textId: textId,
    arrowId: arrowId,
    bracketId: bracketId,
    frameId: frameId,
    chargeAtomId: chargeAtomId,
    electronMark: electronMark,
  );

  /// The arrow being moved or stretched, which keeps its highlight and
  /// handles meanwhile.
  int? get draggedArrowId =>
      kind == _PressKind.item && current != null ? arrowId : null;

  /// The text being moved, which keeps its highlight meanwhile.
  int? get draggedTextId =>
      kind == _PressKind.item && current != null ? textId : null;

  bool get isDragging => end != null || markAngle != null || current != null;

  /// The atom whose charge is pressed, to turn it around the atom.
  final int? chargeAtomId;

  /// The electron pair or radical electron pressed, to turn it around its
  /// atom.
  final ElectronMarkRef? electronMark;

  /// Where the charge or electron mark has been dragged to, as in
  /// [Atom.chargeAngle].
  double? markAngle;

  /// Whether the charge or electron mark has been dragged back onto where
  /// it's placed automatically.
  bool markAutomatic = false;

  /// Set once the pointer has moved far enough to draw a bond.
  Point2? end;
  int? endAtomId;

  /// Whether a bond being drawn was dragged back onto its start atom, which
  /// takes it away, so letting go there draws nothing rather than clicking.
  bool withdrawn = false;
}
