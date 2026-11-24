import 'dart:math' as math;

import 'package:covalence_core/covalence_core.dart';

import 'acs_style.dart';
import 'atom_label.dart';
import 'charge_layout.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'renderer.dart';
import 'ring_template.dart';
import 'snapping.dart';
import 'view.dart';
import 'warnings.dart';

/// Draws atoms and bonds from press, move and release events, so mouse, pen
/// and touch all work the same way. Event positions are page coordinates.
final class Editor {
  static const _atomHitRadius = 0.3 * modelBondLength;
  static const _bondHitDistance = 0.2 * modelBondLength;
  static const _dragThreshold = 0.25 * modelBondLength;

  /// Bonds being drawn, and ones joining a dragged selection to the rest,
  /// point in steps of 15°, as in ChemDraw: the 30° of chains and six-rings
  /// and the 45° and 90° between them.
  static const _angleStep = math.pi / 12;
  static final _carbon = ChemicalElement.parse('C');

  Molecule get molecule => _molecule;
  var _molecule = Molecule();
  _Gesture? _gesture;
  int? _hoveredAtomId;
  int? _hoveredBondId;

  /// The atom whose charge is under the pointer.
  int? _hoveredChargeAtomId;

  /// The atoms of the ring whose inside is under the pointer, away from its
  /// atoms and bonds.
  List<int>? _hoveredRing;

  /// Where the pointer is, for keys that place something there.
  Point2? _hoverPosition;

  /// The ring a key placed last, so pressing it again can switch variants.
  _PlacedRing? _lastRing;

  /// While the key that placed [_lastRing] is held, the ring follows the
  /// pointer, so it can be put where it fits before letting go.
  bool _ringKeyHeld = false;

  /// The ring being dragged onto the drawing, shown where it would go.
  ({RingTemplate template, Point2 pagePosition})? _ringDrag;

  /// How the mouse wheel turned the ring being dragged, kept while the drag
  /// leaves the canvas and comes back, until [startRingDrag].
  double _ringDragRotation = 0;
  int _ringDragShift = 0;

  /// The selected atoms. A bond counts as selected when both its atoms are.
  var _selection = <int>{};

  /// What the last wheel turn or arrow key nudge of the selection made, and
  /// the point a turn turned around, so further ones join its undo step and
  /// turns keep that point.
  ({Molecule after, Point2? centre})? _selectionStep;

  SelectionPart _hoveredSelectionPart = SelectionPart.none;

  /// Whether what's drawn or placed snaps: bonds being drawn to 15° steps
  /// and onto atoms where they end, templates and dragged selections onto
  /// atoms and bonds, and the rotation handle to steps of [ringTurnStep].
  /// The UI turns this off while Shift is held. Changing it updates a bond
  /// being drawn, a selection being dragged and a ring held by its key at
  /// once.
  bool get snaps => _snaps;
  var _snaps = true;

  set snaps(bool snaps) {
    if (snaps == _snaps) return;
    _snaps = snaps;
    if (_gesture?.lastPosition case final position?) move(position);
    if (_gesture == null && _ringKeyHeld) {
      if (_hoverPosition case final position?) _moveHeldRing(position);
    }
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

  /// The box around the whole drawing, labels included, or null when it's
  /// empty, for showing all of it.
  PageBox? get drawingBounds =>
      _boundsOf(_molecule, _molecule.atoms.keys.toSet());

  /// The part of the selection under the pointer, or being dragged, for the
  /// pointer's shape.
  SelectionPart get hoveredSelectionPart => switch (_gesture?.kind) {
    _PressKind.selection => SelectionPart.body,
    _PressKind.rotationHandle => SelectionPart.rotationHandle,
    _PressKind.item || null => _hoveredSelectionPart,
  };

  /// Earlier drawings, most recent last. Molecules are immutable, so keeping
  /// them is cheap and needs no undo code for each kind of edit.
  final _undoStack = <Molecule>[];
  final _redoStack = <Molecule>[];

  bool get canUndo => _undoStack.isNotEmpty;

  bool get canRedo => _redoStack.isNotEmpty;

  /// Also drops the bond being dragged, if any.
  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_molecule);
    _restore(_undoStack.removeLast());
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_molecule);
    _restore(_redoStack.removeLast());
  }

  /// Takes back the last change without offering it for redo, as if it never
  /// happened, but only if it was made to [before]. Returns whether it did.
  bool revertTo(Molecule before) {
    if (_undoStack.isEmpty || !identical(_undoStack.last, before)) {
      return false;
    }
    _restore(_undoStack.removeLast());
    return true;
  }

  /// Keeps the selection, so undoing a move leaves the same atoms selected
  /// where they were; atoms that undo removes drop out of it.
  void _restore(Molecule molecule) {
    _molecule = molecule;
    _gesture = null;
    _ringDrag = null;
    _ringKeyHeld = false;
    _clearHover();
  }

  void _clearHover() {
    _hoveredSelectionPart = SelectionPart.none;
    _hoveredAtomId = null;
    _hoveredBondId = null;
    _hoveredChargeAtomId = null;
    _hoveredRing = null;
    _hoverPosition = null;
  }

  void _recordChangeFrom(Molecule before) {
    if (identical(before, _molecule)) return;
    _undoStack.add(before);
    _redoStack.clear();
  }

  /// When false, [drawing] leaves out the red warning highlights.
  bool showWarnings = true;

  /// Draws charges in circles, on screen and in [exportDrawing].
  bool circledCharges = false;

  /// What exports show: the drawing without highlights or warnings.
  List<DrawOp> get exportDrawing =>
      renderMolecule(_molecule, circledCharges: circledCharges);

  /// The atom, bond or charge under the pointer is highlighted behind
  /// everything else, and a charge keeps its highlight while it's dragged.
  /// An atom drawn without a label shows its label instead, on the same
  /// highlight.
  List<DrawOp> get drawing => highlighting(
    atomId: _hoveredAtomId,
    bondId: _hoveredBondId,
    chargeAtomId: _hoveredChargeAtomId ?? _gesture?.chargeAtomId,
    ring: _gesture == null && _ringDrag == null ? _hoveredRing : null,
  );

  /// [drawing] with [atomId], [bondId] or the charge of [chargeAtomId]
  /// highlighted instead of what's under the pointer, such as while its
  /// popup is open.
  List<DrawOp> highlighting({
    int? atomId,
    int? bondId,
    int? chargeAtomId,
    List<int>? ring,
  }) {
    final previewLabel = atomId != null && atomLabel(_molecule, atomId) == null
        ? fullLabel(_molecule, atomId)
        : null;
    final pending = _pendingMolecule();
    final ops = [
      for (final op in _render(pending))
        // A charge beside a bare atom moves out of the way of its preview.
        if (op is ChargeOp && previewLabel != null && op.atomId == atomId)
          op.withLabel(previewLabel)
        else
          op,
    ];
    return [
      ..._selectionOps(pending),
      if (ring != null && isRing(_molecule, ring))
        ringHighlight(_molecule, ring),
      if (atomId != null && previewLabel == null)
        atomHighlight(_molecule, atomId),
      if (bondId != null) bondHighlight(_molecule, bondId),
      for (final op in ops)
        if (op is ChargeOp && op.atomId == chargeAtomId) ChargeHighlightOp(op),
      ...ops,
      if (previewLabel != null) HoverLabelOp(previewLabel),
    ];
  }

  List<DrawOp> _render(Molecule molecule, {int? editedAtomId}) => [
    for (final op in renderMolecule(
      molecule,
      editedAtomId: editedAtomId,
      circledCharges: circledCharges,
    ))
      if (showWarnings || op is! WarningOp) op,
  ];

  /// [drawing] while [atomId]'s label is typed in a field on top, with
  /// [text] typed so far. It's drawn exactly like hovering over the atom,
  /// with the label the text would give, so nothing changes until the text
  /// does. The field shows only its caret and selection.
  List<DrawOp> editingLabelOf(int atomId, String text) {
    final (:label, :molecule) = _typedLabel(atomId, text);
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
    );
    return [
      if (drawnBefore || !typed)
        AtomHighlightOp(AtomFrame(label.anchor, shown)),
      ..._render(_pendingMolecule(), editedAtomId: atomId),
      if (typed) drawnBefore ? label : HoverLabelOp(label),
      ?charge,
    ];
  }

  /// The label [atomId] would get if [text] were applied, laid out as it
  /// would be drawn; no spans for empty text. Applies it to the current
  /// molecule and puts that back, so the preview can't differ from Enter.
  LabelOp labelWhileTyping(int atomId, String text) =>
      _typedLabel(atomId, text).label;

  /// [labelWhileTyping], with the molecule the text would give, or null for
  /// empty text.
  ({LabelOp label, Molecule? molecule}) _typedLabel(int atomId, String text) {
    final saved = _molecule;
    try {
      if (!_applyLabel(atomId, text)) {
        return (
          label: LabelOp(pagePositionOf(atomId), const []),
          molecule: null,
        );
      }
      final label = fullLabel(
        _molecule,
        atomId,
        writtenCount: writtenHydrogenCount(splitCharge(text).rest),
      );
      return (label: label, molecule: _molecule);
    } finally {
      _molecule = saved;
    }
  }

  /// Includes problems caused by the bond being drawn, matching [drawing].
  List<AtomWarning> get warnings => findWarnings(_pendingMolecule());

  bool get hasPress => _gesture != null;

  bool get isDragging => _gesture?.isDragging ?? false;

  /// The atom under the current press, until the press turns into a drag.
  int? get pressedAtomId {
    final gesture = _gesture;
    return gesture == null || gesture.isDragging ? null : gesture.atomId;
  }

  /// The bond under the current press, until the press turns into a drag.
  /// Moving away from an unselected bond ends the press.
  int? get pressedBondId {
    final gesture = _gesture;
    return gesture == null || gesture.isDragging ? null : gesture.bondId;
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
  bool isOnSelection(Point2 pagePosition) {
    final (:atomId, :bondId, :chargeAtomId) = _itemAt(pagePosition);
    return _selectionPartAt(pagePosition, atomId, bondId, chargeAtomId) !=
        SelectionPart.none;
  }

  /// Tracks the atom or bond under a pointer that isn't pressed, or none for
  /// null. Returns whether that changed.
  bool hover(Point2? pagePosition) {
    int? atomId;
    int? bondId;
    int? chargeAtomId;
    _hoverPosition = pagePosition;
    if (_ringKeyHeld && pagePosition != null && _gesture == null) {
      return _moveHeldRing(pagePosition);
    }
    List<int>? ring;
    var part = SelectionPart.none;
    if (pagePosition != null && _gesture == null) {
      (:atomId, :bondId, :chargeAtomId) = _itemAt(pagePosition);
      part = _selectionPartAt(pagePosition, atomId, bondId, chargeAtomId);
      if (part == SelectionPart.rotationHandle) {
        atomId = null;
        bondId = null;
        chargeAtomId = null;
      } else if (part == SelectionPart.none &&
          atomId == null &&
          bondId == null &&
          chargeAtomId == null) {
        // Inside a selection, a click only clears it, so the ring's popup
        // isn't offered there.
        ring = ringAt(_molecule, pageToModel(pagePosition));
      }
    }
    if (atomId == _hoveredAtomId &&
        bondId == _hoveredBondId &&
        chargeAtomId == _hoveredChargeAtomId &&
        part == _hoveredSelectionPart &&
        _sameRing(ring, _hoveredRing)) {
      return false;
    }
    _hoveredSelectionPart = part;
    _hoveredAtomId = atomId;
    _hoveredBondId = bondId;
    _hoveredChargeAtomId = chargeAtomId;
    _hoveredRing = ring;
    return true;
  }

  static bool _sameRing(List<int>? a, List<int>? b) => a == null || b == null
      ? a == b
      : a.length == b.length && a.toSet().containsAll(b);

  /// The atoms of the ring whose inside is at a point on the page, away
  /// from its atoms and bonds, or null.
  List<int>? ringInsideAt(Point2 pagePosition) {
    final (:atomId, :bondId) = itemAt(pagePosition);
    if (atomId != null || bondId != null) return null;
    return ringAt(_molecule, pageToModel(pagePosition));
  }

  /// Whether [ring]'s double bonds can be moved round to another place.
  bool canRotateDoubleBonds(List<int> ring) =>
      isRing(_molecule, ring) && rotateDoubleBonds(_molecule, ring) != null;

  /// Moves [ring]'s double bonds round, such as to benzene's other Kekulé
  /// structure. Returns whether they moved.
  bool rotateRingDoubleBonds(List<int> ring) {
    if (!isRing(_molecule, ring)) return false;
    final rotated = rotateDoubleBonds(_molecule, ring);
    if (rotated == null) return false;
    final before = _molecule;
    _molecule = rotated;
    _recordChangeFrom(before);
    return true;
  }

  /// The atom or bond at a point on the page, preferring charges, which
  /// count as their atom, and then atoms; both null for empty space.
  ({int? atomId, int? bondId}) itemAt(Point2 pagePosition) {
    final (:atomId, :bondId, :chargeAtomId) = _itemAt(pagePosition);
    return (atomId: chargeAtomId ?? atomId, bondId: bondId);
  }

  /// At most one of an atom, a bond or a charge. A charge right under the
  /// pointer wins over its atom, but the room around it, which makes the
  /// small sign easy to grab, only counts where there's no atom.
  ({int? atomId, int? bondId, int? chargeAtomId}) _itemAt(Point2 pagePosition) {
    if (_chargeAt(pagePosition, HighlightLayout.padding) case final id?) {
      return (atomId: null, bondId: null, chargeAtomId: id);
    }
    final position = pageToModel(pagePosition);
    if (_atomAt(position) case final id?) {
      return (atomId: id, bondId: null, chargeAtomId: null);
    }
    if (_chargeAt(pagePosition, _chargeGrabMargin) case final id?) {
      return (atomId: null, bondId: null, chargeAtomId: id);
    }
    return (atomId: null, bondId: _bondAt(position), chargeAtomId: null);
  }

  static const _chargeGrabMargin =
      HighlightLayout.padding + AcsStyle.marginWidth;

  /// Deletes the atom, bond or charge under the pointer. Returns whether
  /// there was one.
  bool deleteHovered() {
    if (deleteSelection()) return true;
    if (_hoveredChargeAtomId case final atomId?) {
      setCharge(atomId, 0);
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
    final atomId = _hoveredAtomId ?? _hoveredChargeAtomId;
    if (atomId == null) return false;
    final before = _molecule;
    _applyLabel(atomId, symbol, keepCharge: true);
    _recordChangeFrom(before);
    return true;
  }

  /// Changes every selected atom to the element [symbol], as typing it as
  /// each one's label would, in one undo step. Returns whether anything was
  /// selected.
  bool setSelectedElement(String symbol) {
    final ids = selectedAtomIds;
    if (ids.isEmpty) return false;
    final before = _molecule;
    for (final id in ids) {
      _applyLabel(id, symbol, keepCharge: true);
    }
    _recordChangeFrom(before);
    return true;
  }

  /// Adds [change] to the charge of the atom under the pointer, or of the
  /// charge under it. Returns whether there was one.
  bool changeHoveredCharge(int change) {
    final atomId = _hoveredAtomId ?? _hoveredChargeAtomId;
    if (atomId == null) return false;
    setCharge(atomId, _molecule.atoms[atomId]!.charge + change);
    if (_molecule.atoms[atomId]!.charge == 0) _hoveredChargeAtomId = null;
    return true;
  }

  /// Hydrogens that aren't fixed follow the charge, as in CH₃ becoming CH₂⁺
  /// in a chain. A neutral atom forgets where its charge was turned to.
  void setCharge(int atomId, int charge) {
    if (!_molecule.atoms.containsKey(atomId)) return;
    final before = _molecule;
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
  /// turned to.
  static Atom _copyAtom(
    Atom atom, {
    int? charge,
    double? chargeAngle,
    Point2? position,
  }) => Atom(
    atom.element,
    position: position ?? atom.position,
    charge: charge ?? atom.charge,
    isotope: atom.isotope,
    radical: atom.radical,
    explicitHydrogens: atom.explicitHydrogens,
    alias: atom.alias,
    chargeAngle: chargeAngle,
  );

  /// Deletes an atom with its bonds. Neighbours left without bonds stay, for
  /// example as CH4, because they may be what the user wants to keep.
  void deleteAtom(int atomId) {
    if (!_molecule.atoms.containsKey(atomId)) return;
    final before = _molecule;
    _molecule = _molecule.removeAtom(atomId);
    _clearHover();
    _recordChangeFrom(before);
  }

  /// Deletes a bond. An end left as a lone unlabelled carbon goes too, so no
  /// stray CH4 appears where the bond was.
  void deleteBond(int bondId) {
    final bond = _molecule.bonds[bondId];
    if (bond == null) return;
    final before = _molecule;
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

  /// Also makes a wedge, hash or wavy bond plain.
  void setBondOrder(int bondId, BondOrder order) {
    if (!_molecule.bonds.containsKey(bondId)) return;
    final before = _molecule;
    _molecule = _withOrder(_molecule, bondId, order);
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
    if (unchanged && !_hasDirection(stereo)) return;
    final before = _molecule;
    _molecule = _molecule.replaceBond(
      bondId,
      unchanged
          ? Bond(bond.end, bond.begin, stereo: stereo)
          : Bond(bond.begin, bond.end, stereo: stereo),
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
    final before = _molecule;
    _molecule = _molecule.moveBondToEnd(bondId);
    _recordChangeFrom(before);
  }

  /// Draws [bondId] behind every bond it crosses.
  void moveBondToBack(int bondId) {
    if (!canMoveBondToBack(bondId)) return;
    final before = _molecule;
    _molecule = _molecule.moveBondToStart(bondId);
    _recordChangeFrom(before);
  }

  Point2 pageMidpointOf(int bondId) {
    final bond = _molecule.bonds[bondId]!;
    final begin = _molecule.atoms[bond.begin]!.position;
    final end = _molecule.atoms[bond.end]!.position;
    return modelToPage(Point2((begin.x + end.x) / 2, (begin.y + end.y) / 2));
  }

  Point2 pagePositionOf(int atomId) =>
      modelToPage(_molecule.atoms[atomId]!.position);

  /// The part of the label centred on the atom: the element symbol, or the
  /// letter of free text that sits on it, such as the "C" of "COOH" with its
  /// bond on the left.
  String labelLead(int atomId) => fullLabel(_molecule, atomId).lead.text;

  /// The label as typed text, such as "CH2" or "NH4+", even for atoms drawn
  /// without one. Hydrogens fixed at zero read "H0", although the drawing
  /// leaves them out, so editing shows that they're fixed.
  String labelText(int atomId) => withCharge(
    _labelTextWithoutCharge(atomId),
    _molecule.atoms[atomId]!.charge,
  );

  String _labelTextWithoutCharge(int atomId) {
    final text = fullLabel(
      _molecule,
      atomId,
    ).spans.map((span) => span.text).join();
    final atom = _molecule.atoms[atomId]!;
    return atom.explicitHydrogens == 0 && atom.alias == null
        ? '${text}H0'
        : text;
  }

  /// Changes an atom to match a typed label. An element, optionally with
  /// hydrogens and a charge, such as "O", "NH2" or "NH4+", replaces the
  /// element; hydrogens that match what it implies stay implicit, so they
  /// adjust when bonds change later. Any other text, such as "COOH", becomes
  /// the atom's alias and keeps its element for exports. A charge alone,
  /// such as "+", keeps the rest of the label. Text without a charge makes
  /// the atom neutral, because the label shows the charge for editing.
  /// [chargeChange] is added to the typed charge in the same undo step, for
  /// the charge buttons next to the label. Returns false, changing nothing,
  /// for empty text.
  bool setAtomLabel(int atomId, String text, {int chargeChange = 0}) {
    final before = _molecule;
    final applied = _applyLabel(atomId, text);
    if (applied && chargeChange != 0) {
      final charge = _molecule.atoms[atomId]!.charge + chargeChange;
      _molecule = _withCharge(_molecule, atomId, charge);
    }
    _recordChangeFrom(before);
    return applied;
  }

  /// With [keepCharge], the atom keeps its charge whatever [text] says, as
  /// when a key changes only its element.
  bool _applyLabel(int atomId, String text, {bool keepCharge = false}) {
    final atom = _molecule.atoms[atomId];
    if (atom == null || text.trim().isEmpty) return false;

    final typed = splitCharge(text);
    final charge = keepCharge ? atom.charge : typed.charge;
    if (typed.rest.isEmpty) {
      _molecule = _withCharge(_molecule, atomId, charge);
      return true;
    }
    final chargeAngle = charge == 0 ? null : atom.chargeAngle;
    final label = parseAtomLabel(typed.rest);
    final Atom changed;
    if (label == null) {
      changed = Atom(
        atom.element,
        position: atom.position,
        charge: charge,
        isotope: atom.isotope,
        radical: atom.radical,
        alias: typed.rest,
        chargeAngle: chargeAngle,
      );
    } else {
      final implicitAtom = Atom(
        label.element,
        position: atom.position,
        charge: charge,
        isotope: label.element == atom.element ? atom.isotope : null,
        radical: atom.radical,
        chargeAngle: chargeAngle,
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
      a.chargeAngle == b.chargeAngle;

  /// A press on the selection moves it, and one on its rotation handle
  /// turns it. Any other press clears it, unless [extendsSelection], and a
  /// click then does nothing else, while a drag draws as usual.
  void press(Point2 pagePosition) {
    _clearHover();
    _ringKeyHeld = false;
    final position = pageToModel(pagePosition);
    final (:atomId, :bondId, :chargeAtomId) = _itemAt(pagePosition);
    switch (_selectionPartAt(pagePosition, atomId, bondId, chargeAtomId)) {
      case SelectionPart.rotationHandle:
        _gesture = _Gesture(
          position,
          null,
          null,
          kind: _PressKind.rotationHandle,
          centre: _selectionCentre(),
        );
        return;
      case SelectionPart.body:
        _gesture = _Gesture(
          position,
          atomId,
          bondId,
          kind: _PressKind.selection,
          extending: extendsSelection,
        );
        return;
      case SelectionPart.none:
    }
    final extending = extendsSelection;
    final clearedSelection = !extending && clearSelection();
    if (chargeAtomId != null) {
      _gesture = _Gesture(
        position,
        null,
        null,
        chargeAtomId: chargeAtomId,
        clearedSelection: clearedSelection,
        extending: extending,
      );
      return;
    }
    _gesture = _Gesture(
      position,
      atomId,
      bondId,
      clearedSelection: clearedSelection,
      extending: extending,
    );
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
    // From empty space, a drag selects what it encloses; only one from an
    // atom draws a bond.
    if (gesture.kind != _PressKind.item || gesture.pressesNothing) {
      gesture.current = position;
      return;
    }
    if (gesture.chargeAtomId case final atomId?) {
      final offset = position - _molecule.atoms[atomId]!.position;
      if (offset.length > 0) {
        // Whole degrees keep files tidy, and finer steps can't be seen.
        gesture.chargeAngle = (offset.angle * 180 / math.pi).roundToDouble();
      }
      return;
    }
    if (gesture.bondId != null) {
      _gesture = null;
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

    final before = _molecule;
    final current = gesture.current;
    if (gesture.kind != _PressKind.item) {
      if (current != null) {
        final moved = _withSelectionTransformed(_molecule, gesture);
        final selected = _selectedIn(moved);
        final landings = _landings(moved, selected);
        _molecule = _merged(moved, landings);
        _selection = {
          ...selected.difference(landings.keys.toSet()),
          ...landings.values,
        };
        _recordChangeFrom(before);
      } else if (gesture.kind == _PressKind.selection) {
        if (gesture.extending) {
          _toggleSelected(gesture.atomId, gesture.bondId);
        } else {
          _selection = {};
        }
      }
      return;
    }
    if (current != null) {
      _selection = _enclosed(_molecule, gesture, current);
      return;
    }
    if (!gesture.isDragging && gesture.extending) {
      _toggleSelected(gesture.atomId ?? gesture.chargeAtomId, gesture.bondId);
      return;
    }
    if (gesture.clearedSelection && !gesture.isDragging) return;
    final end = gesture.end;
    final atomId = gesture.atomId;
    final bondId = gesture.bondId;
    if (gesture.chargeAtomId != null) {
      _molecule = _pendingCharge(_molecule, gesture);
    } else if (end != null) {
      _molecule = _withBond(gesture, end);
    } else if (atomId != null) {
      _extendFrom(atomId);
    } else if (bondId != null) {
      _cycleOrder(bondId);
    } else if (ringAt(_molecule, gesture.pressedAt) == null) {
      // A click inside a ring opens the ring's popup instead.
      _molecule = _molecule.addAtom(_newCarbon(gesture.pressedAt)).$1;
    }
    _recordChangeFrom(before);
  }

  void cancel() => _gesture = null;

  /// Replaces the drawing, for example with an opened file, and starts a new
  /// undo history.
  void load(Molecule molecule) {
    _restore(molecule);
    _selection = {};
    _undoStack.clear();
    _redoStack.clear();
  }

  /// Every drawing in the undo history, oldest first, with the current one at
  /// [historyIndex]. Undo steps back through it and redo forward.
  List<Molecule> get history => [
    ..._undoStack,
    _molecule,
    ..._redoStack.reversed,
  ];

  int get historyIndex => _undoStack.length;

  /// Replaces the drawing and its undo history with what [history] and
  /// [historyIndex] gave, such as when Covalence reopens its last session.
  void loadHistory(List<Molecule> history, int index) {
    RangeError.checkValidIndex(index, history);
    load(history[index]);
    _undoStack.addAll(history.take(index));
    _redoStack.addAll(history.skip(index + 1).toList().reversed);
  }

  /// Places [template]'s key ring at the pointer: sharing the atom or bond
  /// under it, or around it in empty space. Pressing the same key again
  /// before anything else changes steps through its variants, each a step
  /// of its own: the unsaturated ring, the other ways its double bonds fit,
  /// at most [maxDoubleBondVariants] of them, and back to saturated.
  /// Returns whether the pointer is over the drawing.
  bool placeRingAtPointer(int size) {
    final pagePosition = _hoverPosition;
    if (pagePosition == null || _gesture != null) return false;
    final last = _lastRing;
    if (last != null &&
        last.template.conformation == null &&
        last.template.size == size &&
        identical(last.after, _molecule)) {
      final (template, shift) = _nextVariant(last);
      _placeRing(
        last.before,
        template,
        last.target,
        rotation: last.rotation,
        doubleBondShift: shift,
      );
      _ringKeyHeld = true;
      return true;
    }
    _placeRing(
      _molecule,
      RingTemplate(size),
      _ringTargetAt(pagePosition, RingTemplate(size)),
    );
    _ringKeyHeld = true;
    return true;
  }

  /// A few presses are enough to come back round to the saturated ring. Odd
  /// rings such as cyclopentadiene have more ways, which the wheel or the
  /// ring's popup reach.
  static const maxDoubleBondVariants = 3;

  (RingTemplate, int) _nextVariant(_PlacedRing last) {
    final unsaturated = RingTemplate(last.template.size, unsaturated: true);
    if (!last.template.unsaturated) return (unsaturated, 0);
    final count = math.min(
      maxDoubleBondVariants,
      doubleBondArrangements(
        last.before,
        unsaturated,
        last.target,
        rotation: last.rotation,
      ),
    );
    final next = last.doubleBondShift + 1;
    return next < count
        ? (unsaturated, next)
        : (RingTemplate(last.template.size), 0);
  }

  /// Stops the ring placed by a key from following the pointer, when the
  /// key is let go.
  void releaseRingKey() => _ringKeyHeld = false;

  /// Puts the ring placed by the held key where the pointer is now, in the
  /// same undo step, as if it had been placed there. Returns whether it
  /// moved.
  bool _moveHeldRing(Point2 pagePosition) {
    final last = _lastRing;
    if (last == null || !identical(last.after, _molecule)) {
      _ringKeyHeld = false;
      return false;
    }
    // The ring's own atoms are under the pointer; it goes where it would
    // have gone without them.
    _molecule = last.before;
    final target = _ringTargetAt(
      pagePosition,
      last.template,
      rotation: last.rotation,
    );
    _molecule = last.after;
    if (_sameTarget(target, last.target)) return false;
    _replaceHeldRing(last, target: target);
    return true;
  }

  /// Steps of the mouse wheel turn a ring by this much.
  static const ringTurnStep = math.pi / 12;

  /// Turns the ring placed by the held key by [steps] of [ringTurnStep],
  /// counterclockwise on the page for positive ones. A ring fused onto a
  /// bond can't turn, so its double bonds move round instead. Returns
  /// whether anything changed.
  bool turnHeldRing(int steps) {
    final last = _lastRing;
    if (!_ringKeyHeld ||
        steps == 0 ||
        last == null ||
        !identical(last.after, _molecule)) {
      return false;
    }
    if (last.target.bondId != null) {
      if (!last.template.unsaturated) return false;
      _replaceHeldRing(last, doubleBondShift: last.doubleBondShift + steps);
    } else {
      // Page y points down, so turning counterclockwise there is clockwise
      // in molfile coordinates.
      _replaceHeldRing(last, rotation: last.rotation - steps * ringTurnStep);
    }
    return true;
  }

  void _replaceHeldRing(
    _PlacedRing last, {
    RingTarget? target,
    double? rotation,
    int? doubleBondShift,
  }) {
    final placed = _PlacedRing(
      last.template,
      target ?? last.target,
      last.before,
      last.after,
      rotation: rotation ?? last.rotation,
      doubleBondShift: doubleBondShift ?? last.doubleBondShift,
    );
    _molecule = addRing(
      placed.before,
      placed.template,
      placed.target,
      rotation: placed.rotation,
      doubleBondShift: placed.doubleBondShift,
    );
    _lastRing = placed.withAfter(_molecule);
  }

  static bool _sameTarget(RingTarget a, RingTarget b) =>
      a.atomId == b.atomId &&
      a.bondId == b.bondId &&
      (a.atomId != null ||
          (a.centre?.x == b.centre?.x && a.centre?.y == b.centre?.y));

  /// Places [template] on its own around [pagePosition], such as the middle
  /// of the canvas, for a ring chosen without saying where. If the drawing
  /// is already there, the ring goes to the right of all of it instead.
  void addRingAt(RingTemplate template, Point2 pagePosition) {
    var centre = pageToModel(pagePosition);
    final clearance = template.radius + modelBondLength;
    final atoms = _molecule.atoms.values;
    if (atoms.any((atom) => atom.position.distanceTo(centre) < clearance)) {
      final right = atoms.map((atom) => atom.position.x).reduce(math.max);
      centre = Point2(right + clearance, centre.y);
    }
    _placeRing(_molecule, template, RingTarget.space(centre));
  }

  void _placeRing(
    Molecule before,
    RingTemplate template,
    RingTarget target, {
    double rotation = 0,
    int doubleBondShift = 0,
  }) {
    final previous = _molecule;
    _molecule = addRing(
      before,
      template,
      target,
      rotation: rotation,
      doubleBondShift: doubleBondShift,
    );
    _clearHoverIds();
    _recordChangeFrom(previous);
    _lastRing = _PlacedRing(
      template,
      target,
      before,
      _molecule,
      rotation: rotation,
      doubleBondShift: doubleBondShift,
    );
  }

  /// Keeps [_hoverPosition], so a key pressed again finds the pointer.
  void _clearHoverIds() {
    final position = _hoverPosition;
    _clearHover();
    _hoverPosition = position;
  }

  /// Forgets how the last dragged ring was turned, when a new drag begins.
  void startRingDrag() {
    _ringDragRotation = 0;
    _ringDragShift = 0;
  }

  /// Shows [template] where dropping it at [pagePosition] would put it, or
  /// nothing for null, such as when the drag leaves the canvas.
  void dragRing(RingTemplate template, Point2? pagePosition) {
    _ringDrag = pagePosition == null
        ? null
        : (template: template, pagePosition: pagePosition);
    _clearHover();
  }

  /// Turns the ring being dragged by [steps] of [ringTurnStep], as
  /// [turnHeldRing] turns one placed by a key. Returns whether anything
  /// changed.
  bool turnDraggedRing(int steps) {
    final drag = _ringDrag;
    if (drag == null || steps == 0) return false;
    final target = _ringTargetAt(
      drag.pagePosition,
      drag.template,
      rotation: _ringDragRotation,
    );
    if (target.bondId != null) {
      if (!drag.template.unsaturated) return false;
      _ringDragShift += steps;
    } else {
      _ringDragRotation -= steps * ringTurnStep;
    }
    return true;
  }

  /// Adds the ring being dragged. Returns whether there was one.
  bool dropRing() {
    final drag = _ringDrag;
    if (drag == null) return false;
    _ringDrag = null;
    final before = _molecule;
    _molecule = _withDraggedRing(_molecule, drag);
    _recordChangeFrom(before);
    startRingDrag();
    return true;
  }

  Molecule _withDraggedRing(
    Molecule molecule,
    ({RingTemplate template, Point2 pagePosition}) drag,
  ) => addRing(
    molecule,
    drag.template,
    _ringTargetAt(
      drag.pagePosition,
      drag.template,
      rotation: _ringDragRotation,
    ),
    rotation: _ringDragRotation,
    doubleBondShift: _ringDragShift,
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
        modelToPage(Point2(template.radius, 0)).x +
        HighlightLayout.unlabelledHalfSize;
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
  void setRingSaturated(List<int> ring, bool saturated) {
    if (!isRing(_molecule, ring)) return;
    final before = _molecule;
    _molecule = saturated
        ? saturateRing(_molecule, ring)
        : unsaturateRing(_molecule, ring);
    _recordChangeFrom(before);
  }

  /// Deletes [ring], keeping what other rings share with it. Atoms it
  /// leaves as lone unlabelled carbons go too, as when deleting a bond.
  void deleteRing(List<int> ring) {
    if (!isRing(_molecule, ring)) return;
    final before = _molecule;
    _molecule = removeRing(_molecule, ring, _isPlainCarbon);
    _clearHover();
    _recordChangeFrom(before);
  }

  /// The selected atoms that are still in the drawing.
  Set<int> get selectedAtomIds => _selectedIn(_molecule);

  Set<int> _selectedIn(Molecule molecule) => {
    for (final id in _selection)
      if (molecule.atoms.containsKey(id)) id,
  };

  /// The selected atoms with the bonds between them, for copying, or null
  /// when nothing is selected. Bonds keep their order, so the copy's
  /// crossings keep which bond is in front.
  Molecule? get selectedPart {
    final ids = selectedAtomIds;
    if (ids.isEmpty) return null;
    return Molecule(
      atoms: {for (final id in ids) id: _molecule.atoms[id]!},
      bonds: {
        for (final MapEntry(key: id, value: bond) in _molecule.bonds.entries)
          if (ids.contains(bond.begin) && ids.contains(bond.end)) id: bond,
      },
    );
  }

  /// Adds [part], such as one copied, and selects it instead of what was
  /// selected, so it can be moved, turned or deleted at once. Its middle
  /// goes to [at], such as where a popup was opened, or else to the
  /// pointer. Without either, it goes where a ring chosen without a place
  /// does: the middle of the page in view, or to the right of the drawing
  /// if that's taken. It stays on the page in view, and merges with nothing.
  /// Returns whether anything was added.
  bool paste(Molecule part, {Point2? at}) {
    if (part.atoms.isEmpty || _gesture != null) return false;
    final bounds = _boundsOf(part, part.atoms.keys.toSet())!;
    final middle = (bounds.topLeft + bounds.bottomRight) * 0.5;
    final placed = at ?? _hoverPosition;
    final area = visiblePage;
    var shift =
        (placed ??
            (area == null ? middle : (area.topLeft + area.bottomRight) * 0.5)) -
        middle;
    if (placed == null) {
      const clearance = Point2(AcsStyle.bondLength, AcsStyle.bondLength);
      final taken = [
        for (final atom in _molecule.atoms.values) modelToPage(atom.position),
      ];
      final from = bounds.topLeft + shift - clearance;
      final to = bounds.bottomRight + shift + clearance;
      if (taken.any(
        (p) => p.x >= from.x && p.x <= to.x && p.y >= from.y && p.y <= to.y,
      )) {
        final right = taken.map((p) => p.x).reduce(math.max);
        shift = Point2(right + AcsStyle.bondLength - bounds.topLeft.x, shift.y);
      }
    }
    if (area != null) {
      shift =
          shift +
          shiftIntoView((
            topLeft: bounds.topLeft + shift,
            bottomRight: bounds.bottomRight + shift,
          ), area);
    }
    final delta = pageToModel(shift) - pageToModel(const Point2(0, 0));
    final before = _molecule;
    var molecule = _molecule;
    final ids = <int, int>{};
    for (final MapEntry(key: id, value: atom) in part.atoms.entries) {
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
    for (final bond in part.bonds.values) {
      (molecule, _) = molecule.addBond(
        Bond(
          ids[bond.begin]!,
          ids[bond.end]!,
          order: bond.order,
          stereo: bond.stereo,
        ),
      );
    }
    _molecule = molecule;
    _selection = ids.values.toSet();
    _clearHoverIds();
    _recordChangeFrom(before);
    return true;
  }

  /// Selects every atom and bond. Returns whether there are any.
  bool selectAll() {
    _selection = _molecule.atoms.keys.toSet();
    _clearHoverIds();
    return _selection.isNotEmpty;
  }

  /// Returns whether anything was selected.
  bool clearSelection() {
    final hadSelection = selectedAtomIds.isNotEmpty;
    _selection = {};
    _hoveredSelectionPart = SelectionPart.none;
    return hadSelection;
  }

  /// Deletes the selected atoms with their bonds. Neighbours outside the
  /// selection stay, as when deleting a single atom. Returns whether
  /// anything was selected.
  bool deleteSelection() {
    final ids = selectedAtomIds;
    if (ids.isEmpty) return false;
    final before = _molecule;
    for (final id in ids) {
      _molecule = _molecule.removeAtom(id);
    }
    _selection = {};
    _clearHover();
    _recordChangeFrom(before);
    return true;
  }

  /// The box around the selected atoms and their labels on the page, or
  /// null when nothing is selected.
  ({Point2 topLeft, Point2 bottomRight})? get selectionBounds =>
      _boundsOf(_molecule, selectedAtomIds);

  static ({Point2 topLeft, Point2 bottomRight})? _boundsOf(
    Molecule molecule,
    Set<int> ids,
  ) {
    if (ids.isEmpty) return null;
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    const half = Point2(
      HighlightLayout.unlabelledHalfSize,
      HighlightLayout.unlabelledHalfSize,
    );
    for (final id in ids) {
      final position = modelToPage(molecule.atoms[id]!.position);
      final (topLeft, bottomRight) = switch (atomLabel(molecule, id)) {
        null => (position - half, position + half),
        final label => estimateLabelBounds(label),
      };
      left = math.min(left, topLeft.x);
      top = math.min(top, topLeft.y);
      right = math.max(right, bottomRight.x);
      bottom = math.max(bottom, bottomRight.y);
    }
    const padding = HighlightLayout.padding;
    return (
      topLeft: Point2(left - padding, top - padding),
      bottomRight: Point2(right + padding, bottom + padding),
    );
  }

  /// How far above the selection its rotation handle sits, and how close to
  /// it a press grabs it, in points.
  static const _handleDistance = RotationHandleOp.radius + 4;
  static const _handleGrabRadius = RotationHandleOp.radius + 2;

  /// Above the middle of the selection, or where that's off the page in
  /// view, such as at its top edge, to its right, its left or below it.
  RotationHandleOp? _rotationHandleOf(Molecule molecule, Set<int> ids) {
    final bounds = _boundsOf(molecule, ids);
    if (bounds == null) return null;
    final (:topLeft, :bottomRight) = bounds;
    final middle = (topLeft + bottomRight) * 0.5;
    final places = [
      Point2(middle.x, topLeft.y - _handleDistance),
      Point2(bottomRight.x + _handleDistance, middle.y),
      Point2(topLeft.x - _handleDistance, middle.y),
      Point2(middle.x, bottomRight.y + _handleDistance),
    ];
    final area = visiblePage;
    const radius = RotationHandleOp.radius;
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

  /// The middle of [selectionBounds], in molfile coordinates.
  Point2? _selectionCentre() {
    final bounds = selectionBounds;
    if (bounds == null) return null;
    return pageToModel((bounds.topLeft + bounds.bottomRight) * 0.5);
  }

  /// Selected atoms and bonds count as the selection, and so does empty
  /// space inside its box, so it can be dragged from anywhere inside.
  /// Charges don't, so they can still be dragged around their atoms.
  SelectionPart _selectionPartAt(
    Point2 pagePosition,
    int? atomId,
    int? bondId,
    int? chargeAtomId,
  ) {
    final selected = selectedAtomIds;
    final handle = _rotationHandleOf(_molecule, selected);
    if (handle == null) return SelectionPart.none;
    if (pagePosition.distanceTo(handle.centre) <= _handleGrabRadius) {
      return SelectionPart.rotationHandle;
    }
    if (chargeAtomId != null) return SelectionPart.none;
    final bool onSelection;
    if (atomId != null) {
      onSelection = selected.contains(atomId);
    } else if (bondId != null) {
      final bond = _molecule.bonds[bondId]!;
      onSelection =
          selected.contains(bond.begin) && selected.contains(bond.end);
    } else {
      final bounds = selectionBounds!;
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
  static Set<int> _atomsIn(Molecule molecule, Point2 a, Point2 b) {
    final left = math.min(a.x, b.x);
    final right = math.max(a.x, b.x);
    final low = math.min(a.y, b.y);
    final high = math.max(a.y, b.y);
    return {
      for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
        if (atom.position.x >= left &&
            atom.position.x <= right &&
            atom.position.y >= low &&
            atom.position.y <= high)
          id,
    };
  }

  /// What the rectangle [gesture] drags to [current] selects: the atoms
  /// inside, and with [_Gesture.extending] those selected already.
  Set<int> _enclosed(Molecule molecule, _Gesture gesture, Point2 current) => {
    if (gesture.extending) ..._selectedIn(molecule),
    ..._atomsIn(molecule, gesture.pressedAt, current),
  };

  /// Adds [atomId], or both atoms of [bondId], to the selection, or takes
  /// them out when they're all selected.
  void _toggleSelected(int? atomId, int? bondId) {
    final bond = _molecule.bonds[bondId];
    final ids = {
      if (atomId != null && _molecule.atoms.containsKey(atomId)) atomId,
      if (atomId == null && bond != null) ...[bond.begin, bond.end],
    };
    if (ids.isEmpty) return;
    final selected = selectedAtomIds;
    _selection = selected.containsAll(ids)
        ? selected.difference(ids)
        : {...selected, ...ids};
  }

  /// Highlights the selection, or what the rectangle being dragged would
  /// select, and draws the rotation handle.
  List<DrawOp> _selectionOps(Molecule molecule) {
    final gesture = _gesture;
    final current = gesture?.current;
    final box = gesture != null && current != null
        ? gesture.kind == _PressKind.item
              ? (gesture.pressedAt, current)
              : null
        : null;
    final selected = box == null
        ? _selectedIn(molecule)
        : _enclosed(molecule, gesture!, box.$2);
    final ops = <DrawOp>[
      for (final id in selected)
        SelectedAtomOp(atomHighlight(molecule, id).frame),
      for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
        if (selected.contains(bond.begin) && selected.contains(bond.end))
          _selectedBond(molecule, id),
    ];
    if (gesture != null && current != null && box == null) {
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
      final handle = _rotationHandleOf(_molecule, _selectedIn(_molecule))!;
      ops.add(
        RotationHandleOp(
          modelToPage(move(pageToModel(handle.centre))),
          // Page y points down, so the turn goes the other way there.
          angle: -turn,
        ),
      );
    } else if (_rotationHandleOf(molecule, selected) case final handle?) {
      final turn = gesture == null ? 0.0 : _selectionTransform(gesture).turn;
      ops.add(RotationHandleOp(handle.centre, angle: -turn));
    }
    return ops;
  }

  /// The atoms outside the selection that selected atoms of [moved] landed
  /// on, close enough to merge when dropped: for each selected atom the
  /// nearest, and each only once, to the closest.
  static Map<int, int> _landings(Molecule moved, Set<int> selected) {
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
            .addBond(Bond(begin, end, order: bond.order, stereo: bond.stereo))
            .$1;
      }
    }
    return result;
  }

  static bool _bonded(Molecule molecule, int a, int b) =>
      molecule.bondIdsOf(a).any((id) => molecule.bonds[id]!.otherAtom(a) == b);

  /// From atom to atom, even at labels, so the band runs into the label's
  /// highlight without a gap.
  static SelectedBondOp _selectedBond(Molecule molecule, int bondId) {
    final bond = molecule.bonds[bondId]!;
    return SelectedBondOp(
      modelToPage(molecule.atoms[bond.begin]!.position),
      modelToPage(molecule.atoms[bond.end]!.position),
      HighlightLayout.bandWidth,
    );
  }

  Molecule _withSelectionTransformed(Molecule molecule, _Gesture gesture) {
    final (:move, :turn) = _selectionTransform(gesture);
    return _transformed(molecule, _selectedIn(molecule), move, turn);
  }

  /// How [gesture] moves the selected atoms, in molfile coordinates, and
  /// how far it turns them, counterclockwise in radians. The rotation handle
  /// turns in steps of [ringTurnStep], like the wheel. A dragged selection
  /// turns by the wheel around what was grabbed, so that stays under the
  /// pointer, and snaps as ring templates do, keeping bond lengths and
  /// angles: onto a bond outside it that one of its bonds comes near, or
  /// else so that its atom nearest to an atom outside it lands on it, or
  /// else so that a bond joining it to the rest gets the usual length and
  /// angle. It
  /// stays on the page in view. Without [snaps], it neither snaps nor turns
  /// in steps.
  ({Point2 Function(Point2) move, double turn}) _selectionTransform(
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
          ? (angle / ringTurnStep).round() * ringTurnStep
          : angle;
      return _keptInView((
        move: (point) => _turned(point, centre, turn),
        turn: turn,
      ));
    }
    final turn = gesture.wheelTurn;
    final grabbed = _molecule.atoms[gesture.atomId]?.position;
    final pivot = grabbed ?? gesture.pressedAt;
    final offset = current - gesture.pressedAt;
    Point2 placed(Point2 point) => _turned(point, pivot, turn) + offset;
    if (!snaps) return _keptInView((move: placed, turn: turn));
    if (_bondSnap(placed) case (:final move, turn: final extra)?) {
      return _keptInView((move: move, turn: turn + extra));
    }
    final selected = selectedAtomIds;
    final snap =
        snapShift(_molecule, [
          for (final id in selected) placed(_molecule.atoms[id]!.position),
        ], excluding: selected) ??
        _attachmentShift(placed, selected) ??
        const Point2(0, 0);
    return _keptInView((move: (point) => placed(point) + snap, turn: turn));
  }

  /// How far to shift the selection, once [placed], so a bond joining it to
  /// an atom outside it gets the usual length and points in a 15° step from
  /// that atom's other bonds, as a bond being drawn does: the bond whose end
  /// comes nearest to such a place, within [snapDistance]. Null when none
  /// does.
  Point2? _attachmentShift(Point2 Function(Point2) placed, Set<int> selected) {
    Point2? shift;
    var nearest = snapDistance;
    for (final bond in _molecule.bonds.values) {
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
      // aren't lined up with the page, such as ones from molfiles.
      final reference =
          _neighbours(outside)
              .where((id) => !selected.contains(id))
              .map((id) => (_molecule.atoms[id]!.position - anchor).angle)
              .firstOrNull ??
          0.0;
      final angle =
          reference +
          ((pointing.angle - reference) / _angleStep).round() * _angleStep;
      final target = anchor + unitAt(angle) * modelBondLength;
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
  /// template fuses onto a bond, and how much further that turns it: the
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
    final selected = selectedAtomIds;
    final bounds = area == null
        ? null
        : _boundsOf(
            _transformed(_molecule, selected, placement.move, placement.turn),
            selected,
          );
    if (area == null || bounds == null) return placement;
    final shift = shiftIntoView(bounds, area);
    if (shift.x == 0 && shift.y == 0) return placement;
    final delta = pageToModel(shift) - pageToModel(const Point2(0, 0));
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
  /// find their place again.
  static Molecule _transformed(
    Molecule molecule,
    Set<int> ids,
    Point2 Function(Point2) move,
    double turn,
  ) {
    var result = molecule;
    for (final id in ids) {
      final atom = molecule.atoms[id]!;
      final angle = atom.chargeAngle;
      result = result.replaceAtom(
        id,
        _copyAtom(
          atom,
          position: move(atom.position),
          chargeAngle: angle == null ? null : _degrees(angle, turn),
        ),
      );
    }
    return result;
  }

  /// [degrees] turned by [turn] radians, between -180 and 180, in whole
  /// degrees like charges dragged by hand.
  static double _degrees(double degrees, double turn) {
    final turned = (degrees + turn * 180 / math.pi) % 360;
    return (turned > 180 ? turned - 360 : turned).roundToDouble();
  }

  /// Turns the selection by [steps] of [ringTurnStep], as the wheel turns a
  /// ring, while [pagePosition] is on it. Turns in a row are one undo step
  /// and keep the point they turn around, so turning back restores the
  /// drawing. Returns whether it turned.
  /// While the selection is dragged, it turns around what was grabbed, in
  /// the same step as the drag, wherever the pointer is.
  bool turnSelectionAt(Point2 pagePosition, int steps) {
    if (steps == 0) return false;
    if (_gesture case final gesture?) {
      if (gesture.kind != _PressKind.selection) return false;
      gesture
        ..wheelTurn -= steps * ringTurnStep
        ..current ??= gesture.pressedAt;
      return true;
    }
    final (:atomId, :bondId, :chargeAtomId) = _itemAt(pagePosition);
    final part = _selectionPartAt(pagePosition, atomId, bondId, chargeAtomId);
    if (part == SelectionPart.none) return false;
    final last = _selectionStep;
    final centre = last != null && identical(last.after, _molecule)
        ? last.centre ?? _selectionCentre()!
        : _selectionCentre()!;
    final turn = -steps * ringTurnStep;
    _stepSelection((point) => _turned(point, centre, turn), turn, centre);
    return true;
  }

  /// Moves the selection by [pageOffset], such as a point for each press of
  /// an arrow key, keeping it on the page in view. Presses in a row are one
  /// undo step. Returns whether anything is selected.
  bool nudgeSelection(Point2 pageOffset) {
    if (_gesture != null || selectedAtomIds.isEmpty) return false;
    final offset = pageToModel(pageOffset) - pageToModel(const Point2(0, 0));
    _stepSelection((point) => point + offset, 0, null);
    return true;
  }

  /// Applies a wheel turn or nudge of the selection, kept on the page in
  /// view, joining the undo step of the one before it.
  void _stepSelection(
    Point2 Function(Point2) move,
    double turn,
    Point2? centre,
  ) {
    final last = _selectionStep;
    final continues = last != null && identical(last.after, _molecule);
    final placement = _keptInView((move: move, turn: turn));
    final before = _molecule;
    _molecule = _transformed(
      _molecule,
      selectedAtomIds,
      placement.move,
      placement.turn,
    );
    if (!continues) _recordChangeFrom(before);
    _selectionStep = (after: _molecule, centre: centre);
  }

  Molecule _pendingMolecule() {
    if (_ringDrag case final drag?) return _withDraggedRing(_molecule, drag);
    final gesture = _gesture;
    if (gesture == null) return _molecule;
    if (gesture.kind != _PressKind.item) {
      return _withSelectionTransformed(_molecule, gesture);
    }
    if (gesture.chargeAtomId != null) return _pendingCharge(_molecule, gesture);
    final end = gesture.end;
    return end == null ? _molecule : _withBond(gesture, end);
  }

  /// [molecule] with the charge turned to where [gesture] dragged it.
  static Molecule _pendingCharge(Molecule molecule, _Gesture gesture) {
    final atomId = gesture.chargeAtomId!;
    final angle = gesture.chargeAngle;
    final atom = molecule.atoms[atomId]!;
    if (angle == null || angle == atom.chargeAngle) return molecule;
    return molecule.replaceAtom(atomId, _copyAtom(atom, chargeAngle: angle));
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
  /// common fix, as users often draw it from the wrong atom. Wavy and bold
  /// bonds look the same both ways, so clicking them changes nothing. Bond
  /// orders are in the popup, which makes such a bond plain.
  void _cycleOrder(int bondId) {
    final bond = _molecule.bonds[bondId]!;
    if (bond.order == BondOrder.single && bond.stereo != BondStereo.none) {
      if (_hasDirection(bond.stereo)) {
        _molecule = _molecule.replaceBond(
          bondId,
          Bond(bond.end, bond.begin, stereo: bond.stereo),
        );
      }
      return;
    }
    const orders = BondOrder.values;
    _molecule = _withOrder(
      _molecule,
      bondId,
      orders[(bond.order.index + 1) % orders.length],
    );
  }

  static bool _hasDirection(BondStereo stereo) =>
      stereo == BondStereo.wedge ||
      stereo == BondStereo.hash ||
      stereo == BondStereo.perspective;

  static Molecule _withOrder(Molecule molecule, int bondId, BondOrder order) {
    final bond = molecule.bonds[bondId]!;
    if (bond.order == order && bond.stereo == BondStereo.none) return molecule;
    return molecule.replaceBond(
      bondId,
      Bond(bond.begin, bond.end, order: order),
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
    if (neighbours.isEmpty) return unitAt(math.pi / 6);

    if (neighbours.length == 1) {
      final neighbourId = neighbours.single;
      final back = (_molecule.atoms[neighbourId]!.position - centre).angle;
      final a = unitAt(back + 2 * math.pi / 3);
      final b = unitAt(back - 2 * math.pi / 3);
      final previous = _incomingDirection(neighbourId, atomId);
      if (previous != null) return a.dot(previous) >= b.dot(previous) ? a : b;
      if ((a.x - b.x).abs() > 1e-9) return a.x > b.x ? a : b;
      return a.y > b.y ? a : b;
    }

    final angles = [
      for (final id in neighbours)
        (_molecule.atoms[id]!.position - centre).angle,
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
  /// [excluding]. A new bond parallel to it continues a zigzag.
  Point2? _incomingDirection(int atomId, int excluding) {
    for (final other in _neighbours(atomId)) {
      if (other == excluding) continue;
      return _molecule.atoms[atomId]!.position -
          _molecule.atoms[other]!.position;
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

  bool _isOnLabel(int atomId, Point2 pagePosition) {
    final label = atomLabel(_molecule, atomId);
    if (label == null) return false;
    final (topLeft, bottomRight) = estimateLabelBounds(label);
    const margin = AcsStyle.marginWidth;
    return pagePosition.x >= topLeft.x - margin &&
        pagePosition.x <= bottomRight.x + margin &&
        pagePosition.y >= topLeft.y - margin &&
        pagePosition.y <= bottomRight.y + margin;
  }

  /// The atom whose charge is within [margin] of [pagePosition]. Positions
  /// are estimated, like those of labels.
  int? _chargeAt(Point2 pagePosition, double margin) {
    for (final id in _molecule.atoms.keys) {
      final op = chargeOf(
        _molecule,
        id,
        atomLabel(_molecule, id),
        circled: circledCharges,
      );
      if (op == null) continue;
      final shape = chargeShape(op, estimateSpanWidth);
      if (pagePosition.x >= shape.topLeft.x - margin &&
          pagePosition.x <= shape.bottomRight.x + margin &&
          pagePosition.y >= shape.topLeft.y - margin &&
          pagePosition.y <= shape.bottomRight.y + margin) {
        return id;
      }
    }
    return null;
  }

  int? _bondAt(Point2 position) {
    int? nearest;
    var nearestDistance = _bondHitDistance;
    for (final MapEntry(key: id, value: bond) in _molecule.bonds.entries) {
      final distance = distanceToSegment(
        position,
        _molecule.atoms[bond.begin]!.position,
        _molecule.atoms[bond.end]!.position,
      );
      if (distance <= nearestDistance) {
        nearest = id;
        nearestDistance = distance;
      }
    }
    return nearest;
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

final class _PlacedRing {
  const _PlacedRing(
    this.template,
    this.target,
    this.before,
    this.after, {
    this.rotation = 0,
    this.doubleBondShift = 0,
  });

  final RingTemplate template;
  final RingTarget target;
  final Molecule before;
  final Molecule after;
  final double rotation;
  final int doubleBondShift;

  _PlacedRing withAfter(Molecule after) => _PlacedRing(
    template,
    target,
    before,
    after,
    rotation: rotation,
    doubleBondShift: doubleBondShift,
  );
}

/// Which part of the selection is at a point.
enum SelectionPart { none, body, rotationHandle }

enum _PressKind {
  /// On an atom, bond or charge, or on empty space.
  item,

  /// On the selection, which a drag moves.
  selection,

  /// On the selection's rotation handle.
  rotationHandle,
}

final class _Gesture {
  _Gesture(
    this.pressedAt,
    this.atomId,
    this.bondId, {
    this.chargeAtomId,
    this.kind = _PressKind.item,
    this.clearedSelection = false,
    this.extending = false,
    this.centre,
  });

  final Point2 pressedAt;
  final int? atomId;
  final int? bondId;
  final _PressKind kind;

  /// Whether the press cleared a selection, so a click does nothing else.
  final bool clearedSelection;

  /// Whether the press adds to the selection, as [Editor.extendsSelection].
  final bool extending;

  /// What a [_PressKind.rotationHandle] press turns the selection around.
  final Point2? centre;

  /// Where the pointer is, once a drag selects, moves or turns.
  Point2? current;

  /// Where the pointer last moved to, on the page, so the gesture can be
  /// updated when [Editor.snaps] changes.
  Point2? lastPosition;

  /// How far the wheel turned the selection while it's dragged,
  /// counterclockwise in radians.
  double wheelTurn = 0;

  bool get pressesNothing =>
      atomId == null && bondId == null && chargeAtomId == null;

  bool get isDragging => end != null || chargeAngle != null || current != null;

  /// The atom whose charge is pressed, to turn it around the atom.
  final int? chargeAtomId;

  /// Where the charge has been dragged to, as in [Atom.chargeAngle].
  double? chargeAngle;

  /// Set once the pointer has moved far enough to draw a bond.
  Point2? end;
  int? endAtomId;
}
