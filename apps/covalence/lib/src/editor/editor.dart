import 'dart:math' as math;

import 'package:covalence_core/covalence_core.dart';

import 'acs_style.dart';
import 'atom_label.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'renderer.dart';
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
    _clearHover();
  }

  void _clearHover() {
    _hoveredAtomId = null;
    _hoveredBondId = null;
  }

  void _recordChangeFrom(Molecule before) {
    if (identical(before, _molecule)) return;
    _undoStack.add(before);
    _redoStack.clear();
  }

  /// When false, [drawing] leaves out the red warning highlights.
  bool showWarnings = true;

  /// The atom or bond under the pointer is highlighted behind everything
  /// else. An atom drawn without a label shows its label instead, on the
  /// same highlight.
  List<DrawOp> get drawing =>
      highlighting(atomId: _hoveredAtomId, bondId: _hoveredBondId);

  /// [drawing] with [atomId] or [bondId] highlighted instead of what's under
  /// the pointer, such as while its popup is open.
  List<DrawOp> highlighting({int? atomId, int? bondId}) {
    final hoveredAtom = atomId;
    final hoveredBond = bondId;
    final preview =
        hoveredAtom != null && atomLabel(_molecule, hoveredAtom) == null;
    return [
      if (hoveredAtom != null && !preview)
        atomHighlight(_molecule, hoveredAtom),
      if (hoveredBond != null) bondHighlight(_molecule, hoveredBond),
      for (final op in renderMolecule(_pendingMolecule()))
        if (showWarnings || op is! WarningOp) op,
      if (preview) HoverLabelOp(fullLabel(_molecule, hoveredAtom)),
    ];
  }

  /// [drawing] while [atomId]'s label is typed in a field on top, with
  /// [text] typed so far. It's drawn exactly like hovering over the atom,
  /// with the label the text would give, so nothing changes until the text
  /// does. The field shows only its caret and selection.
  List<DrawOp> editingLabelOf(int atomId, String text) {
    final label = labelWhileTyping(atomId, text);
    final shown = label.spans.isEmpty
        ? LabelOp(label.anchor, [LabelSpan(labelLead(atomId))])
        : label;
    final drawnBefore = atomLabel(_molecule, atomId) != null;
    final typed = label.spans.isNotEmpty;
    return [
      if (drawnBefore || !typed)
        AtomHighlightOp(AtomFrame(label.anchor, shown)),
      for (final op in renderMolecule(_pendingMolecule(), editedAtomId: atomId))
        if (showWarnings || op is! WarningOp) op,
      if (typed) drawnBefore ? label : HoverLabelOp(label),
    ];
  }

  /// The label [atomId] would get if [text] were applied, laid out as it
  /// would be drawn; no spans for empty text. Applies it to the current
  /// molecule and puts that back, so the preview can't differ from Enter.
  LabelOp labelWhileTyping(int atomId, String text) {
    final saved = _molecule;
    try {
      if (!_applyLabel(atomId, text)) {
        return LabelOp(pagePositionOf(atomId), const []);
      }
      return fullLabel(_molecule, atomId);
    } finally {
      _molecule = saved;
    }
  }

  /// Includes problems caused by the bond being drawn, matching [drawing].
  List<AtomWarning> get warnings => findWarnings(_pendingMolecule());

  bool get hasPress => _gesture != null;

  bool get isDragging => _gesture?.end != null;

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
    if (pagePosition != null && _gesture == null) {
      final position = pageToModel(pagePosition);
      atomId = _atomAt(position);
      bondId = atomId == null ? _bondAt(position) : null;
    }
    if (atomId == _hoveredAtomId && bondId == _hoveredBondId) return false;
    _hoveredAtomId = atomId;
    _hoveredBondId = bondId;
    return true;
  }

  /// The atom or bond at a point on the page, preferring atoms; both null
  /// for empty space.
  ({int? atomId, int? bondId}) itemAt(Point2 pagePosition) {
    final position = pageToModel(pagePosition);
    final atomId = _atomAt(position);
    return (atomId: atomId, bondId: atomId == null ? _bondAt(position) : null);
  }

  /// Deletes the atom or bond under the pointer. Returns whether there was
  /// one.
  bool deleteHovered() {
    if (_hoveredAtomId case final atomId?) {
      deleteAtom(atomId);
      return true;
    }
    if (_hoveredBondId case final bondId?) {
      deleteBond(bondId);
      return true;
    }
    return false;
  }

  /// Changes the atom under the pointer to the element [symbol], as typing it
  /// as the atom's label would. Returns whether there was an atom.
  bool setHoveredElement(String symbol) {
    final atomId = _hoveredAtomId;
    if (atomId == null) return false;
    setAtomLabel(atomId, symbol);
    return true;
  }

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

  /// Makes a bond a single bond with [stereo]. Choosing the wedge or hash it
  /// already is turns it around, so its point moves to the other atom; a
  /// wavy bond looks the same both ways, so it stays.
  void setBondStereo(int bondId, BondStereo stereo) {
    final bond = _molecule.bonds[bondId];
    if (bond == null) return;
    final unchanged = bond.order == BondOrder.single && bond.stereo == stereo;
    if (unchanged && stereo == BondStereo.wavy) return;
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

  /// The label as typed text, such as "CH2", even for atoms drawn without one.
  /// Hydrogens fixed at zero read "H0", although the drawing leaves them out,
  /// so editing shows that they're fixed.
  String labelText(int atomId) {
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
  /// hydrogens, such as "O" or "NH2", replaces the element; hydrogens that
  /// match what it implies stay implicit, so they adjust when bonds change
  /// later. Any other text, such as "COOH", becomes the atom's alias and
  /// keeps its element for exports. Returns false, changing nothing, for
  /// empty text.
  bool setAtomLabel(int atomId, String text) {
    final before = _molecule;
    final applied = _applyLabel(atomId, text);
    _recordChangeFrom(before);
    return applied;
  }

  bool _applyLabel(int atomId, String text) {
    final atom = _molecule.atoms[atomId];
    final trimmed = text.trim();
    if (atom == null || trimmed.isEmpty) return false;

    final label = parseAtomLabel(trimmed);
    if (label == null) {
      if (atom.alias != trimmed) {
        _molecule = _molecule.replaceAtom(
          atomId,
          Atom(
            atom.element,
            position: atom.position,
            charge: atom.charge,
            isotope: atom.isotope,
            radical: atom.radical,
            alias: trimmed,
          ),
        );
      }
      return true;
    }

    final implicit = _molecule.replaceAtom(
      atomId,
      Atom(
        label.element,
        position: atom.position,
        charge: atom.charge,
        isotope: label.element == atom.element ? atom.isotope : null,
        radical: atom.radical,
      ),
    );
    final hydrogens = label.hydrogens;
    final explicitHydrogens =
        hydrogens == null || hydrogens == implicit.hydrogenCount(atomId)
        ? null
        : hydrogens;
    if (label.element == atom.element &&
        explicitHydrogens == atom.explicitHydrogens &&
        atom.alias == null) {
      return true;
    }
    _molecule = explicitHydrogens == null
        ? implicit
        : implicit.replaceAtom(
            atomId,
            Atom(
              label.element,
              position: atom.position,
              charge: atom.charge,
              isotope: implicit.atoms[atomId]!.isotope,
              radical: atom.radical,
              explicitHydrogens: explicitHydrogens,
            ),
          );
    return true;
  }

  void press(Point2 pagePosition) {
    _clearHover();
    final position = pageToModel(pagePosition);
    final atomId = _atomAt(position);
    _gesture = _Gesture(
      position,
      atomId,
      atomId == null ? _bondAt(position) : null,
    );
  }

  void move(Point2 pagePosition) {
    final gesture = _gesture;
    if (gesture == null) return;
    final position = pageToModel(pagePosition);
    if (gesture.end == null &&
        position.distanceTo(gesture.pressedAt) < _dragThreshold) {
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
    if (end != null) {
      _molecule = _withBond(gesture, end);
    } else if (atomId != null) {
      _extendFrom(atomId);
    } else if (bondId != null) {
      _cycleOrder(bondId);
    } else {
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

  Molecule _pendingMolecule() {
    final gesture = _gesture;
    final end = gesture?.end;
    return gesture == null || end == null ? _molecule : _withBond(gesture, end);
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

  /// Clicking a wedge or hash turns it around, the most common fix, as
  /// users often draw it from the wrong atom. A wavy bond looks the same
  /// both ways, so clicking it changes nothing. Bond orders are in the
  /// popup, which makes a stereo bond plain.
  void _cycleOrder(int bondId) {
    final bond = _molecule.bonds[bondId]!;
    if (bond.order == BondOrder.single && bond.stereo != BondStereo.none) {
      if (bond.stereo != BondStereo.wavy) {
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

final class _Gesture {
  _Gesture(this.pressedAt, this.atomId, this.bondId);

  final Point2 pressedAt;
  final int? atomId;
  final int? bondId;

  /// Set once the pointer has moved far enough to draw a bond.
  Point2? end;
  int? endAtomId;
}
