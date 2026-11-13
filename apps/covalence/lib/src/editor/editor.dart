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
import 'warnings.dart';

/// Draws atoms and bonds from press, move and release events, so mouse, pen
/// and touch all work the same way. Event positions are page coordinates.
final class Editor {
  static const _atomHitRadius = 0.3 * modelBondLength;
  static const _bondHitDistance = 0.2 * modelBondLength;
  static const _dragThreshold = 0.25 * modelBondLength;
  static const _angleStep = math.pi / 6;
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

  void _restore(Molecule molecule) {
    _molecule = molecule;
    _gesture = null;
    _ringDrag = null;
    _ringKeyHeld = false;
    _clearHover();
  }

  void _clearHover() {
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
    final ops = [
      for (final op in _render(_pendingMolecule()))
        // A charge beside a bare atom moves out of the way of its preview.
        if (op is ChargeOp && previewLabel != null && op.atomId == atomId)
          op.withLabel(previewLabel)
        else
          op,
    ];
    return [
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
      return (label: fullLabel(_molecule, atomId), molecule: _molecule);
    } finally {
      _molecule = saved;
    }
  }

  /// Includes problems caused by the bond being drawn, matching [drawing].
  List<AtomWarning> get warnings => findWarnings(_pendingMolecule());

  bool get hasPress => _gesture != null;

  bool get isDragging => _gesture?.end != null || _gesture?.chargeAngle != null;

  /// The atom under the current press, until the press turns into a drag.
  int? get pressedAtomId {
    final gesture = _gesture;
    return gesture == null || gesture.end != null ? null : gesture.atomId;
  }

  /// The bond under the current press. Moving away from it ends the press.
  int? get pressedBondId => _gesture?.bondId;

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
    if (pagePosition != null && _gesture == null) {
      (:atomId, :bondId, :chargeAtomId) = _itemAt(pagePosition);
      if (atomId == null && bondId == null && chargeAtomId == null) {
        ring = ringAt(_molecule, pageToModel(pagePosition));
      }
    }
    if (atomId == _hoveredAtomId &&
        bondId == _hoveredBondId &&
        chargeAtomId == _hoveredChargeAtomId &&
        _sameRing(ring, _hoveredRing)) {
      return false;
    }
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

  static Atom _copyAtom(Atom atom, {int? charge, double? chargeAngle}) => Atom(
    atom.element,
    position: atom.position,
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

  Point2 pageMidpointOf(int bondId) {
    final bond = _molecule.bonds[bondId]!;
    final begin = _molecule.atoms[bond.begin]!.position;
    final end = _molecule.atoms[bond.end]!.position;
    return modelToPage(Point2((begin.x + end.x) / 2, (begin.y + end.y) / 2));
  }

  Point2 pagePositionOf(int atomId) =>
      modelToPage(_molecule.atoms[atomId]!.position);

  /// The part of the label centred on the atom: the element symbol, or the
  /// first run of letters of free text, such as "COOH" or "CF" of "CF3".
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

  void press(Point2 pagePosition) {
    _clearHover();
    _ringKeyHeld = false;
    final position = pageToModel(pagePosition);
    final (:atomId, :bondId, :chargeAtomId) = _itemAt(pagePosition);
    if (chargeAtomId != null) {
      _gesture = _Gesture(position, null, null, chargeAtomId: chargeAtomId);
      return;
    }
    _gesture = _Gesture(position, atomId, bondId);
  }

  void move(Point2 pagePosition) {
    final gesture = _gesture;
    if (gesture == null) return;
    final position = pageToModel(pagePosition);
    if (gesture.end == null &&
        gesture.chargeAngle == null &&
        position.distanceTo(gesture.pressedAt) < _dragThreshold) {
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
    final angle = ((position - start).angle / _angleStep).round() * _angleStep;
    final end = start + unitAt(angle) * modelBondLength;
    final snappedId = _atomAt(end, excluding: gesture.atomId);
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
  /// atom.
  RingTarget _ringTargetAt(
    Point2 pagePosition,
    RingTemplate template, {
    double rotation = 0,
  }) {
    final (:atomId, :bondId) = itemAt(pagePosition);
    final position = pageToModel(pagePosition);
    if (template.conformation != null) {
      return snapConformationTarget(
        _molecule,
        template,
        position,
        rotation: rotation,
        atomId: atomId,
      );
    }
    if (atomId != null) return RingTarget.atom(atomId);
    if (bondId != null) return RingTarget.bond(bondId, side: position);
    return snapRingTarget(
      _molecule,
      template.size,
      position,
      rotation: rotation,
    );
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

  Molecule _pendingMolecule() {
    if (_ringDrag case final drag?) return _withDraggedRing(_molecule, drag);
    final gesture = _gesture;
    if (gesture == null) return _molecule;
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
    if (neighbours.isEmpty) return unitAt(_angleStep);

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

  static Molecule _connect(Molecule molecule, int a, int b) {
    final bonded = molecule
        .bondIdsOf(a)
        .any((id) => molecule.bonds[id]!.otherAtom(a) == b);
    return a == b || bonded ? molecule : molecule.addBond(Bond(a, b)).$1;
  }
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

final class _Gesture {
  _Gesture(this.pressedAt, this.atomId, this.bondId, {this.chargeAtomId});

  final Point2 pressedAt;
  final int? atomId;
  final int? bondId;

  /// The atom whose charge is pressed, to turn it around the atom.
  final int? chargeAtomId;

  /// Where the charge has been dragged to, as in [Atom.chargeAngle].
  double? chargeAngle;

  /// Set once the pointer has moved far enough to draw a bond.
  Point2? end;
  int? endAtomId;
}
