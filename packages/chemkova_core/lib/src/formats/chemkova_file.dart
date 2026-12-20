// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math' as math;

import '../abbreviations.dart';
import '../chemical_element.dart';
import '../document.dart';
import '../molecule.dart';
import '../placeholders.dart';

/// The version [writeChemKovaFile] writes. [readChemKovaFile] reads it and
/// every earlier version, so new versions must keep old files readable.
///
/// Version 2 added bold and perspective bonds, version 3 text objects,
/// version 4 arrows, version 5 partial bonds, as order 0, and unwedged
/// hashes, which earlier readers don't know, version 6 brackets, and
/// version 7 bent arrows and fishhooks, and version 8 arrows curved by
/// the way they leave their tail and arrive at their head, which replaced
/// version 7's single bend. Arrows anchored to parts of structures, the
/// reaches of arrows' tangents and points added on them came without a
/// new version, as earlier readers only lose the anchoring or draw the
/// curve with its default reaches and without the points, and so did
/// branches of reaction arrows, which they leave out, and points on
/// branches, which they draw without.
/// Groups, captions, texts on arrows, delocalised bonds, italic and small
/// capitals in texts, and structures written on arrows as reagents came
/// without a new version, as earlier readers ignore them and only lose the
/// grouping, what a text or structure belongs to, the circle or curve,
/// showing the Kekulé structure kept underneath, or the style. Dashed lines
/// of double and triple bonds came without one, as earlier readers draw
/// them solid. Frames came
/// without one too, as earlier readers only lose the pages the drawing was
/// laid out on.
/// Version 9 spells R groups in aliases as they're typed, R^1 for R¹, where
/// R1 now means R with a count of 1; readers turn the R1 of earlier files
/// into R^1 ([fromMolfileSpelling]).
const chemKovaFormatVersion = 9;

// The names of Radical, BondStereo, TextScript, ArrowKind, ArrowPartKind,
// BracketKind and FrameUnit values are written into files, so renaming them
// breaks existing files.

/// [group] is the label and backwards spelling of a custom group, which
/// Save as Group… writes beside its drawing, without a new version, as
/// readers that don't know them ignore them.
String writeChemKovaFile(Document document, {GroupSpelling? group}) {
  final json = {
    'format': 'chemkova',
    'version': chemKovaFormatVersion,
    if (group != null) ...{
      'groupLabel': group.label,
      'groupWrittenBackwards': ?group.backwards,
    },
    ...chemKovaDocumentToJson(document),
  };
  return '${const JsonEncoder.withIndent('  ').convert(json)}\n';
}

/// A custom group's label, such as CO2Bn, and how it's written when its
/// bond comes from the right, such as BnO2C, or null when it isn't turned
/// round.
typedef GroupSpelling = ({String label, String? backwards});

/// The custom group's label that [writeChemKovaFile] wrote into [text],
/// or null when there's none or [text] isn't a ChemKova file.
GroupSpelling? readChemKovaGroupSpelling(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (json is! Map<String, Object?>) return null;
  final label = json['groupLabel'];
  final backwards = json['groupWrittenBackwards'];
  if (label is! String || label.isEmpty) return null;
  return (
    label: label,
    backwards: backwards is String && backwards.isNotEmpty ? backwards : null,
  );
}

/// A document's part of a ChemKova file, for embedding documents in other
/// JSON documents, such as the app's saved session. Texts, arrows, groups,
/// brackets and frames are left out when there are none.
///
/// The definitions of the user's own groups that its labels use go along,
/// only so another library can add them (see
/// [chemKovaGroupDefinitionsFromJson]); readers ignore them otherwise, so
/// they need no new version.
Map<String, Object?> chemKovaDocumentToJson(Document document) => {
  'molecule': chemKovaMoleculeToJson(document.molecule),
  if (groupDefinitionsUsedIn(document.molecule) case final used
      when used.isNotEmpty)
    'groupDefinitions': [
      for (final definition in used)
        {
          'label': definition.label,
          'writtenBackwards': ?definition.backwards,
          'molecule': chemKovaMoleculeToJson(definition.drawing),
        },
    ],
  if (document.texts.isNotEmpty)
    'texts': [
      for (final MapEntry(key: id, value: text) in document.texts.entries)
        {
          'id': id,
          'x': text.position.x,
          'y': text.position.y,
          'captionOf': ?text.captionOf,
          'levelWith': ?text.levelWith,
          if (text.coefficientOf case final item?)
            'coefficientOf': _itemRefToJson(item),
          'onArrow': ?text.onArrow,
          'onBracket': ?text.onBracket,
          'numberOf': ?text.numberOf,
          if (text.plusAfter case final after?)
            'plusAfter': _itemRefToJson(after),
          if (text.plusBefore case final before?)
            'plusBefore': _itemRefToJson(before),
          if (text.showsFormula) 'formula': true,
          if (text.typed case final typed?)
            'typed': [for (final run in typed) _runToJson(run)],
          'runs': [for (final run in text.runs) _runToJson(run)],
        },
    ],
  if (document.arrows.isNotEmpty)
    'arrows': [
      for (final MapEntry(key: id, value: arrow) in document.arrows.entries)
        {
          'id': id,
          if (arrow.kind != ArrowKind.reaction) 'kind': arrow.kind.name,
          'tail': {'x': arrow.tail.x, 'y': arrow.tail.y},
          'head': {'x': arrow.head.x, 'y': arrow.head.y},
          // In degrees, so files read as they're drawn.
          if (arrow.tailAngle != 0)
            'tailAngle': arrow.tailAngle * 180 / math.pi,
          if (arrow.headAngle != 0)
            'headAngle': arrow.headAngle * 180 / math.pi,
          'tailReach': ?arrow.tailReach,
          'headReach': ?arrow.headReach,
          if (arrow.points.isNotEmpty)
            'points': [
              for (final point in arrow.points) _arrowPointToJson(point),
            ],
          // The first item on its own too, for readers before the lists.
          'fromAtom': ?arrow.fromAtom,
          'fromText': ?arrow.from?.textId,
          if (arrow.fromItems.isNotEmpty)
            'fromItems': [
              for (final item in arrow.fromItems) _itemRefToJson(item),
            ],
          'toAtom': ?arrow.toAtom,
          'toText': ?arrow.to?.textId,
          if (arrow.toItems.isNotEmpty)
            'toItems': [
              for (final item in arrow.toItems) _itemRefToJson(item),
            ],
          if (arrow.tailPart case final part?)
            'tailPart': _arrowPartToJson(part),
          if (arrow.headPart case final part?)
            'headPart': _arrowPartToJson(part),
          if (arrow.tailTurn != 0) 'tailTurn': arrow.tailTurn * 180 / math.pi,
          if (arrow.headTurn != 0) 'headTurn': arrow.headTurn * 180 / math.pi,
          if (arrow.tailStretch != 1) 'tailStretch': arrow.tailStretch,
          if (arrow.headStretch != 1) 'headStretch': arrow.headStretch,
          if (arrow.otherSide) 'otherSide': true,
          if (arrow.otherBarb) 'otherBarb': true,
          if (arrow.reagents.isNotEmpty)
            'reagents': arrow.reagents.toList()..sort(),
          if (arrow.branchOut case final branch?)
            'branchOut': _arrowBranchToJson(branch),
          if (arrow.branchIn case final branch?)
            'branchIn': _arrowBranchToJson(branch),
        },
    ],
  if (document.groups.isNotEmpty)
    'groups': [
      for (final group in document.groups)
        {
          if (group.atoms.isNotEmpty) 'atoms': group.atoms.toList()..sort(),
          if (group.texts.isNotEmpty) 'texts': group.texts.toList()..sort(),
          if (group.arrows.isNotEmpty) 'arrows': group.arrows.toList()..sort(),
        },
    ],
  if (document.brackets.isNotEmpty)
    'brackets': [
      for (final MapEntry(key: id, value: bracket)
          in document.brackets.entries)
        {
          'id': id,
          'kind': bracket.kind.name,
          if (bracket.atoms.isNotEmpty) 'atoms': bracket.atoms.toList()..sort(),
          if (bracket.texts.isNotEmpty) 'texts': bracket.texts.toList()..sort(),
          if (bracket.arrows.isNotEmpty)
            'arrows': bracket.arrows.toList()..sort(),
          if (!bracket.wholeStructures) 'wholeStructures': false,
        },
    ],
  if (document.frames.isNotEmpty)
    'frames': [
      for (final MapEntry(key: id, value: frame) in document.frames.entries)
        {
          'id': id,
          'x': frame.topLeft.x,
          'y': frame.topLeft.y,
          'width': frame.width,
          'height': frame.height,
          if (!frame.margins.isNone)
            'margins': {
              'left': frame.margins.left,
              'top': frame.margins.top,
              'right': frame.margins.right,
              'bottom': frame.margins.bottom,
            },
          if (frame.cutAtTextArea) 'cutAtTextArea': true,
          'name': ?frame.name,
          if (frame.unit != FrameUnit.mm) 'unit': frame.unit.name,
        },
    ],
};

/// Reads what [chemKovaDocumentToJson] writes, in format [version]. Throws a
/// [FormatException] if [json] isn't a valid document.
Document chemKovaDocumentFromJson(
  Object? json, {
  int version = chemKovaFormatVersion,
}) {
  final document = json is Map<String, Object?>
      ? json
      : throw const FormatException('Expected an object for the document');
  final molecule = chemKovaMoleculeFromJson(
    document['molecule'],
    version: version,
  );
  Set<int> idsOf(String key, String what) => {
    for (final entry
        in _field<List<Object?>?>(document, key, 'file') ?? const [])
      _field<int>(_object(entry, what), 'id', what),
  };
  final known = _Known(
    atoms: molecule.atoms.keys.toSet(),
    bonds: molecule.bonds.keys.toSet(),
    texts: idsOf('texts', 'text'),
    arrows: idsOf('arrows', 'arrow'),
  );
  final brackets = <int, Bracket>{};
  for (final entry
      in _field<List<Object?>?>(document, 'brackets', 'file') ?? const []) {
    final bracket = _object(entry, 'bracket');
    final id = _field<int>(bracket, 'id', 'bracket');
    if (brackets.containsKey(id)) {
      throw FormatException('Duplicate bracket id $id');
    }
    final read = _readBracket(bracket, 'bracket $id', known);
    if (read.atoms.isEmpty && read.texts.isEmpty && read.arrows.isEmpty) {
      continue;
    }
    brackets[id] = read;
  }
  known.brackets.addAll(brackets.keys);
  final texts = <int, TextItem>{};
  for (final entry
      in _field<List<Object?>?>(document, 'texts', 'file') ?? const []) {
    final text = _object(entry, 'text');
    final id = _field<int>(text, 'id', 'text');
    if (texts.containsKey(id)) throw FormatException('Duplicate text id $id');
    texts[id] = _readText(text, id, known);
  }
  final arrows = <int, Arrow>{};
  final unlisted = <int, (bool, bool)>{};
  for (final entry
      in _field<List<Object?>?>(document, 'arrows', 'file') ?? const []) {
    final arrow = _object(entry, 'arrow');
    final id = _field<int>(arrow, 'id', 'arrow');
    if (arrows.containsKey(id)) {
      throw FormatException('Duplicate arrow id $id');
    }
    arrows[id] = _readArrow(arrow, 'arrow $id', known);
    unlisted[id] = (
      !arrow.containsKey('fromItems'),
      !arrow.containsKey('toItems'),
    );
  }
  _joinTiedStructures(molecule, arrows, unlisted);
  final frames = <int, Frame>{};
  for (final entry
      in _field<List<Object?>?>(document, 'frames', 'file') ?? const []) {
    final frame = _object(entry, 'frame');
    final id = _field<int>(frame, 'id', 'frame');
    if (frames.containsKey(id)) {
      throw FormatException('Duplicate frame id $id');
    }
    frames[id] = _readFrame(frame, 'frame $id');
  }
  final groups = [
    for (final entry
        in _field<List<Object?>?>(document, 'groups', 'file') ?? const [])
      _readGroup(_object(entry, 'group'), known),
  ];
  return Document(
    molecule: molecule,
    texts: texts,
    arrows: arrows,
    groups: [
      for (final group in groups)
        if (group.atoms.isNotEmpty ||
            group.texts.isNotEmpty ||
            group.arrows.isNotEmpty)
          group,
    ],
    brackets: brackets,
    frames: frames,
  );
}

Set<int> _ids(Map<String, Object?> object, String key, String where) => {
  for (final id in _field<List<Object?>?>(object, key, where) ?? const [])
    id is int
        ? id
        : throw FormatException('$where: "$key" has the wrong type'),
};

/// What a file holds, by id. Whatever points at anything else is read as
/// pointing at nothing: a caption of an atom that isn't there becomes a
/// free text, an arrow joined to one joins nothing there, and a bracket
/// left around nothing goes. An earlier ChemKova could leave such a
/// leftover in a file, and nothing drawn should be lost for it.
final class _Known {
  _Known({
    required this.atoms,
    required this.bonds,
    required this.texts,
    required this.arrows,
  });

  final Set<int> atoms;
  final Set<int> bonds;
  final Set<int> texts;
  final Set<int> arrows;
  final brackets = <int>{};

  int? atom(int? id) => atoms.contains(id) ? id : null;

  /// A text can't point at itself either, which [except] is.
  int? text(int? id, {int? except}) =>
      id != except && texts.contains(id) ? id : null;

  int? arrow(int? id) => arrows.contains(id) ? id : null;

  int? bracket(int? id) => brackets.contains(id) ? id : null;

  ItemRef? item(ItemRef? ref, {int? exceptText}) {
    if (ref == null) return null;
    final kept = ref.atomId != null
        ? atoms.contains(ref.atomId)
        : ref.textId != exceptText && texts.contains(ref.textId);
    return kept ? ref : null;
  }

  ArrowPart? part(ArrowPart? part) {
    if (part == null) return null;
    final kept = switch (part.kind) {
      ArrowPartKind.bond => bonds.contains(part.bondId),
      ArrowPartKind.electron =>
        atoms.contains(part.atomId) && part.index! >= 0,
      ArrowPartKind.newBond =>
        atoms.contains(part.atomId) &&
            atoms.contains(part.otherAtomId) &&
            part.atomId != part.otherAtomId,
      ArrowPartKind.atom ||
      ArrowPartKind.charge => atoms.contains(part.atomId),
    };
    return kept ? part : null;
  }
}

ItemGroup _readGroup(Map<String, Object?> group, _Known known) => ItemGroup(
  atoms: _ids(group, 'atoms', 'group').intersection(known.atoms),
  texts: _ids(group, 'texts', 'group').intersection(known.texts),
  arrows: _ids(group, 'arrows', 'group').intersection(known.arrows),
);

Bracket _readBracket(
  Map<String, Object?> bracket,
  String where,
  _Known known,
) => Bracket(
  kind: _byName(
    BracketKind.values,
    _field<String>(bracket, 'kind', where),
    where,
    'kind',
  ),
  atoms: _ids(bracket, 'atoms', where).intersection(known.atoms),
  texts: _ids(bracket, 'texts', where).intersection(known.texts),
  arrows: _ids(bracket, 'arrows', where).intersection(known.arrows),
  wholeStructures: _field<bool?>(bracket, 'wholeStructures', where) ?? true,
);

Frame _readFrame(Map<String, Object?> frame, String where) {
  double length(Map<String, Object?> object, String key, String place) =>
      _field<num>(object, key, place).toDouble();
  final margins = _field<Map<String, Object?>?>(frame, 'margins', where);
  try {
    return Frame(
      topLeft: Point2(length(frame, 'x', where), length(frame, 'y', where)),
      width: length(frame, 'width', where),
      height: length(frame, 'height', where),
      margins: margins == null
          ? FrameMargins.none
          : FrameMargins(
              left: length(margins, 'left', '$where margins'),
              top: length(margins, 'top', '$where margins'),
              right: length(margins, 'right', '$where margins'),
              bottom: length(margins, 'bottom', '$where margins'),
            ),
      cutAtTextArea: _field<bool?>(frame, 'cutAtTextArea', where) ?? false,
      name: _field<String?>(frame, 'name', where),
      unit: switch (_field<String?>(frame, 'unit', where)) {
        final name? => _byName(FrameUnit.values, name, where, 'unit'),
        null => FrameUnit.mm,
      },
    );
  } on ArgumentError catch (error) {
    throw FormatException('$where: ${error.message}');
  }
}

Arrow _readArrow(Map<String, Object?> arrow, String where, _Known known) {
  final kind = _field<String?>(arrow, 'kind', where);
  // Version 7's single bend is one arc, the same angle off the line at
  // either end.
  final bend = _field<num?>(arrow, 'bend', where)?.toDouble() ?? 0;
  if (!(bend.abs() < 360)) {
    throw FormatException('Bend $bend of $where is not under a full turn');
  }
  double angle(String name) {
    final degrees = _field<num?>(arrow, name, where)?.toDouble();
    if (degrees == null) return 0;
    if (!(degrees.abs() < 180)) {
      throw FormatException(
        '$name $degrees of $where is not under half a turn',
      );
    }
    return degrees * math.pi / 180;
  }

  return Arrow(
    _readPoint(arrow, 'tail', where),
    _readPoint(arrow, 'head', where),
    kind: kind == null
        ? ArrowKind.reaction
        : _byName(ArrowKind.values, kind, where, 'kind'),
    tailAngle: bend == 0 ? angle('tailAngle') : -bend / 2 * math.pi / 180,
    headAngle: bend == 0 ? angle('headAngle') : bend / 2 * math.pi / 180,
    fromItems: _readArrowEnd(arrow, 'from', where, known),
    toItems: _readArrowEnd(arrow, 'to', where, known),
    tailPart: known.part(_readArrowPart(arrow, 'tailPart', where)),
    headPart: known.part(_readArrowPart(arrow, 'headPart', where)),
    tailReach: _readReach(arrow, 'tailReach', where),
    headReach: _readReach(arrow, 'headReach', where),
    points: _readArrowPoints(arrow, where),
    tailTurn: angle('tailTurn'),
    headTurn: angle('headTurn'),
    tailStretch: _readReach(arrow, 'tailStretch', where) ?? 1,
    headStretch: _readReach(arrow, 'headStretch', where) ?? 1,
    otherSide: _field<bool?>(arrow, 'otherSide', where) ?? false,
    otherBarb: _field<bool?>(arrow, 'otherBarb', where) ?? false,
    reagents: _ids(arrow, 'reagents', where).intersection(known.atoms),
    branchOut: _readArrowBranch(arrow, 'branchOut', where, known),
    branchIn: _readArrowBranch(arrow, 'branchIn', where, known),
  );
}

Map<String, Object?> _arrowBranchToJson(ArrowBranch branch) => {
  'junction': branch.junction,
  'along': branch.along,
  'across': branch.across,
  'angle': branch.angle * 180 / math.pi,
  'reach': ?branch.reach,
  'junctionReach': ?branch.junctionReach,
  if (branch.points.isNotEmpty)
    'points': [for (final point in branch.points) _arrowPointToJson(point)],
  'atom': ?branch.joins?.atomId,
  'text': ?branch.joins?.textId,
};

/// A branch of an arrow written as [key], or null when it has none.
ArrowBranch? _readArrowBranch(
  Map<String, Object?> arrow,
  String key,
  String where,
  _Known known,
) {
  final branch = _field<Map<String, Object?>?>(arrow, key, where);
  if (branch == null) return null;
  final at = '$where $key';
  double number(String name) => _field<num>(branch, name, at).toDouble();
  final junction = number('junction');
  if (!(junction >= 0 && junction <= 1)) {
    throw FormatException('junction $junction of $at is not from 0 to 1');
  }
  final angle = number('angle');
  if (!(angle.abs() <= 180)) {
    throw FormatException('angle $angle of $at is over half a turn');
  }
  return ArrowBranch(
    junction: junction,
    along: number('along'),
    across: number('across'),
    angle: angle * math.pi / 180,
    reach: _readReach(branch, 'reach', at),
    junctionReach: _readReach(branch, 'junctionReach', at),
    points: _readArrowPoints(branch, at),
    joins: known.item(switch ((
      _field<int?>(branch, 'atom', at),
      _field<int?>(branch, 'text', at),
    )) {
      (final atomId?, _) => ItemRef.atom(atomId),
      (null, final textId?) => ItemRef.text(textId),
      _ => null,
    }),
  );
}

/// A length [key] of [object], which can't be negative, or null when it
/// isn't given.
double? _readReach(
  Map<String, Object?> object,
  String key,
  String where,
) {
  final value = _field<num?>(object, key, where)?.toDouble();
  if (value != null && !(value >= 0 && value.isFinite)) {
    throw FormatException('$key $value of $where is negative');
  }
  return value;
}

Map<String, Object?> _arrowPointToJson(ArrowPoint point) => {
  'along': point.along,
  'across': point.across,
  'angle': point.angle * 180 / math.pi,
  'backReach': point.backReach,
  'forwardReach': point.forwardReach,
};

/// The points added on an arrow or branch, [object].
List<ArrowPoint> _readArrowPoints(
  Map<String, Object?> object,
  String where,
) => [
  for (final (i, entry)
      in (_field<List<Object?>?>(object, 'points', where) ?? const []).indexed)
    _readArrowPoint(_object(entry, '$where point'), '$where point $i'),
];

ArrowPoint _readArrowPoint(Map<String, Object?> point, String where) {
  double number(String key) => _field<num>(point, key, where).toDouble();
  final angle = number('angle');
  if (!(angle.abs() <= 180)) {
    throw FormatException('angle $angle of $where is over half a turn');
  }
  return ArrowPoint(
    along: number('along'),
    across: number('across'),
    angle: angle * math.pi / 180,
    backReach: _readReach(point, 'backReach', where) ?? number('backReach'),
    forwardReach:
        _readReach(point, 'forwardReach', where) ?? number('forwardReach'),
  );
}

Map<String, Object?> _arrowPartToJson(ArrowPart part) => {
  'kind': part.kind.name,
  'atom': ?part.atomId,
  'bond': ?part.bondId,
  'index': ?part.index,
  'otherAtom': ?part.otherAtomId,
};

/// The part of a structure an arrow's end is anchored to, written as
/// [key], or null when it has none.
ArrowPart? _readArrowPart(
  Map<String, Object?> arrow,
  String key,
  String where,
) {
  final part = _field<Map<String, Object?>?>(arrow, key, where);
  if (part == null) return null;
  final at = '$where $key';
  int id(String name) => _field<int>(part, name, at);
  return switch (_byName(
    ArrowPartKind.values,
    _field<String>(part, 'kind', at),
    at,
    'kind',
  )) {
    ArrowPartKind.atom => ArrowPart.atom(id('atom')),
    ArrowPartKind.bond => ArrowPart.bond(id('bond')),
    ArrowPartKind.electron => ArrowPart.electron(id('atom'), id('index')),
    ArrowPartKind.charge => ArrowPart.charge(id('atom')),
    ArrowPartKind.newBond => ArrowPart.newBond(id('atom'), id('otherAtom')),
  };
}

/// Gives each end of an arrow written before ends could join several
/// items, without `fromItems` or `toItems` by [unlisted], every structure
/// an electron-pushing arrow anchored at both ends tied to the structure
/// it joined. ChemKova 1.0.0 laid out such structures as one item, as two
/// starting materials with an arrow from one to the other react together,
/// so those drawings keep their layout now that the lists say it instead.
void _joinTiedStructures(
  Molecule molecule,
  Map<int, Arrow> arrows,
  Map<int, (bool, bool)> unlisted,
) {
  final ties = <List<int>>[];
  for (final arrow in arrows.values) {
    final (tail, head) = (arrow.tailPart, arrow.headPart);
    if (tail == null || head == null) continue;
    final atoms = [
      for (final part in [tail, head])
        ...switch (part) {
          ArrowPart(kind: ArrowPartKind.bond, :final bondId) => [
            ?molecule.bonds[bondId]?.begin,
          ],
          _ => [?part.atomId, ?part.otherAtomId],
        },
    ].where(molecule.atoms.containsKey).toList();
    if (atoms.length > 1) ties.add(atoms);
  }
  if (ties.isEmpty) return;

  List<ItemRef> tied(List<ItemRef> items) {
    if (items.length != 1 || items.first.atomId == null) return items;
    final atomId = items.first.atomId!;
    if (!molecule.atoms.containsKey(atomId)) return items;
    final found = _structureOf(molecule, atomId);
    final result = [...items];
    for (var grew = true; grew;) {
      grew = false;
      for (final tie in ties) {
        if (!tie.any(found.contains)) continue;
        for (final id in tie) {
          if (found.contains(id)) continue;
          final structure = _structureOf(molecule, id);
          found.addAll(structure);
          result.add(ItemRef.atom(structure.reduce(math.min)));
          grew = true;
        }
      }
    }
    return result;
  }

  for (final MapEntry(key: id, value: (fromUnlisted, toUnlisted))
      in unlisted.entries) {
    final arrow = arrows[id]!;
    if (arrow.isAnchored) continue;
    final fromItems = fromUnlisted ? tied(arrow.fromItems) : arrow.fromItems;
    final toItems = toUnlisted ? tied(arrow.toItems) : arrow.toItems;
    if (fromItems.length > arrow.fromItems.length ||
        toItems.length > arrow.toItems.length) {
      arrows[id] = arrow.joiningItems(fromItems, toItems);
    }
  }
}

/// The atoms bonded to [atomId], through any bonds.
Set<int> _structureOf(Molecule molecule, int atomId) {
  final found = {atomId};
  final pending = [atomId];
  while (pending.isNotEmpty) {
    final current = pending.removeLast();
    for (final bondId in molecule.bondIdsOf(current)) {
      final neighbour = molecule.bonds[bondId]!.otherAtom(current);
      if (found.add(neighbour)) pending.add(neighbour);
    }
  }
  return found;
}

/// What an arrow joins at an end: all of it as `fromItems` for [end]
/// `from`, or else the first item alone as `fromAtom` or `fromText`, which
/// is written beside the list, so readers from before the lists, and from
/// before texts could be joined, join the first alone.
List<ItemRef> _readArrowEnd(
  Map<String, Object?> arrow,
  String end,
  String where,
  _Known known,
) {
  final items = _field<List<Object?>?>(arrow, '${end}Items', where);
  final List<ItemRef> read;
  if (items != null) {
    read = [
      for (final item in items)
        _itemRef(_object(item, 'item of $where ${end}Items'), where),
    ];
  } else if (_field<int?>(arrow, '${end}Atom', where) case final atomId?) {
    read = [ItemRef.atom(atomId)];
  } else {
    read = switch (_field<int?>(arrow, '${end}Text', where)) {
      final textId? => [ItemRef.text(textId)],
      null => const [],
    };
  }
  return [
    for (final item in read) ?known.item(item),
  ];
}

Point2 _readPoint(Map<String, Object?> object, String key, String where) {
  final point = _field<Map<String, Object?>>(object, key, where);
  return _position(point, '$where $key');
}

/// The place [object]'s x and y give. JSON reads a number such as 1e999
/// as infinity, which nothing can be drawn at.
Point2 _position(Map<String, Object?> object, String where) {
  final x = _field<num>(object, 'x', where).toDouble();
  final y = _field<num>(object, 'y', where).toDouble();
  if (!x.isFinite || !y.isFinite) {
    throw FormatException('$where is at no place on the page');
  }
  return Point2(x, y);
}

TextItem _readText(Map<String, Object?> text, int id, _Known known) {
  final where = 'text $id';
  ItemRef? item(String key) =>
      known.item(_readItemRef(text, key, where), exceptText: id);
  final runs = [
    for (final run in _field<List<Object?>>(text, 'runs', where))
      _readRun(_object(run, 'run'), where),
  ];
  final typed = _field<List<Object?>?>(text, 'typed', where);
  return TextItem(
    runs,
    position: _position(text, where),
    captionOf: known.atom(_field<int?>(text, 'captionOf', where)),
    levelWith: known.text(_field<int?>(text, 'levelWith', where), except: id),
    coefficientOf: item('coefficientOf'),
    onArrow: known.arrow(_field<int?>(text, 'onArrow', where)),
    onBracket: known.bracket(_field<int?>(text, 'onBracket', where)),
    numberOf: known.text(_field<int?>(text, 'numberOf', where), except: id),
    plusAfter: item('plusAfter'),
    plusBefore: item('plusBefore'),
    showsFormula: _field<bool?>(text, 'formula', where) ?? false,
    typed: typed != null
        ? [for (final run in typed) _readRun(_object(run, 'run'), where)]
        : _field<bool?>(text, 'autoFormat', where) == false
        ? typedAsDrawn(runs)
        : null,
  );
}

Map<String, Object?> _runToJson(TextRun run) => {
  'text': run.text,
  if (run.bold) 'bold': true,
  if (run.italic) 'italic': true,
  if (run.smallCaps) 'smallCaps': true,
  if (run.script != TextScript.normal) 'script': run.script.name,
};

Map<String, Object?> _itemRefToJson(ItemRef neighbour) => {
  'atom': ?neighbour.atomId,
  'text': ?neighbour.textId,
};

ItemRef? _readItemRef(
  Map<String, Object?> text,
  String key,
  String where,
) {
  final neighbour = _field<Map<String, Object?>?>(text, key, where);
  if (neighbour == null) return null;
  return _itemRef(neighbour, '$where $key');
}

ItemRef _itemRef(Map<String, Object?> item, String where) {
  final atomId = _field<int?>(item, 'atom', where);
  if (atomId != null) return ItemRef.atom(atomId);
  return ItemRef.text(_field<int>(item, 'text', where));
}

TextRun _readRun(Map<String, Object?> run, String where) {
  final script = _field<String?>(run, 'script', where);
  return TextRun(
    _field<String>(run, 'text', where),
    bold: _field<bool?>(run, 'bold', where) ?? false,
    italic: _field<bool?>(run, 'italic', where) ?? false,
    smallCaps: _field<bool?>(run, 'smallCaps', where) ?? false,
    script: script == null
        ? TextScript.normal
        : _byName(TextScript.values, script, where, 'script'),
  );
}

/// The molecule part of a ChemKova file, for embedding molecules in other
/// JSON documents, such as the app's saved session.
Map<String, Object?> chemKovaMoleculeToJson(Molecule molecule) => {
  'atoms': [
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      {
        'id': id,
        'element': atom.element.symbol,
        'x': atom.position.x,
        'y': atom.position.y,
        if (atom.charge != 0) 'charge': atom.charge,
        'isotope': ?atom.isotope,
        if (atom.radical != Radical.none) 'radical': atom.radical.name,
        'hydrogens': ?atom.explicitHydrogens,
        'alias': ?atom.alias,
        'chargeAngle': ?atom.chargeAngle,
        if (atom.electronPairs.isNotEmpty)
          'electronPairs': [
            for (final pair in atom.electronPairs) {'angle': ?pair.angle},
          ],
        if (atom.radicalAngles.any((angle) => angle != null))
          'radicalAngles': atom.radicalAngles,
        if (atom.hydrogensFirst) 'hydrogensFirst': true,
      },
  ],
  'bonds': [
    for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
      {
        'id': id,
        'begin': bond.begin,
        'end': bond.end,
        if (bond.order != BondOrder.single) 'order': bond.order.value,
        if (bond.order == BondOrder.hydrogenBond) 'hydrogenBond': true,
        if (bond.stereo != BondStereo.none) 'stereo': bond.stereo.name,
        'side': ?bond.doubleBondSide?.name,
        if (bond.delocalised) 'delocalised': true,
        if (bond.order.value > bond.solidLines)
          'dashedLines': bond.order.value - bond.solidLines,
      },
  ],
};

/// The definitions of custom groups that [json], a document's part of a
/// ChemKova file, carries. Damaged ones are left out, as they're only
/// offered to the library. [version] is the format's, by default the one
/// [json] names, as a whole file does, or else the current one.
List<GroupDefinition> chemKovaGroupDefinitionsFromJson(
  Object? json, {
  int? version,
}) {
  if (json is! Map<String, Object?>) return const [];
  final definitions = json['groupDefinitions'];
  if (definitions is! List<Object?>) return const [];
  final written = switch (json['version']) {
    final int named => named,
    _ => chemKovaFormatVersion,
  };
  return [
    for (final definition in definitions)
      ?_definition(definition, version ?? written),
  ];
}

GroupDefinition? _definition(Object? json, int version) {
  if (json is! Map<String, Object?>) return null;
  final label = json['label'];
  final molecule = json['molecule'];
  final backwards = json['writtenBackwards'];
  if (label is! String || label.isEmpty || molecule == null) return null;
  final drawing = _definitionMolecule(molecule, version);
  if (drawing == null) return null;
  return (
    label: label,
    backwards: backwards is String && backwards.isNotEmpty ? backwards : null,
    drawing: drawing,
  );
}

Molecule? _definitionMolecule(Object json, int version) {
  try {
    return chemKovaMoleculeFromJson(json, version: version);
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

/// [chemKovaGroupDefinitionsFromJson] for a whole file's [text], or none if
/// it isn't a ChemKova file.
List<GroupDefinition> readChemKovaGroupDefinitions(String text) {
  try {
    return chemKovaGroupDefinitionsFromJson(jsonDecode(text));
  } on FormatException {
    return const [];
  }
}

/// The format version [text] names if it's a ChemKova file, or null for
/// anything else, such as plain text or a molfile, so a file a newer
/// ChemKova wrote can be told from one that isn't a drawing at all.
int? chemKovaFileVersion(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (json is! Map<String, Object?> || json['format'] != 'chemkova') {
    return null;
  }
  return switch (json['version']) {
    final int version => version,
    _ => null,
  };
}

/// Throws a [FormatException] if [text] isn't a ChemKova file, is damaged, or
/// was written by a newer version of ChemKova.
Document readChemKovaFile(String text) {
  final Object? document;
  try {
    document = jsonDecode(text);
  } on FormatException {
    throw const FormatException('Not a ChemKova file');
  }
  if (document is! Map<String, Object?> || document['format'] != 'chemkova') {
    throw const FormatException('Not a ChemKova file');
  }

  final version = _field<int>(document, 'version', 'file');
  if (version > chemKovaFormatVersion) {
    throw FormatException(
      'The file needs a newer version of ChemKova (format version $version)',
    );
  }
  if (version < 1) {
    throw FormatException('Unknown format version $version');
  }

  return chemKovaDocumentFromJson(document, version: version);
}

/// Reads what [chemKovaMoleculeToJson] writes, in format [version]. Throws a
/// [FormatException] if [json] isn't a valid molecule.
Molecule chemKovaMoleculeFromJson(
  Object? json, {
  int version = chemKovaFormatVersion,
}) {
  final molecule = json is Map<String, Object?>
      ? json
      : throw FormatException(
          json == null
              ? 'file: "molecule" is missing'
              : 'file: "molecule" has the wrong type',
        );
  final atoms = <int, Atom>{};
  for (final entry in _field<List<Object?>>(molecule, 'atoms', 'molecule')) {
    final atom = _object(entry, 'atom');
    final id = _field<int>(atom, 'id', 'atom');
    if (atoms.containsKey(id)) throw FormatException('Duplicate atom id $id');
    atoms[id] = _readAtom(atom, 'atom $id', version);
  }

  final bonds = <int, Bond>{};
  for (final entry in _field<List<Object?>>(molecule, 'bonds', 'molecule')) {
    final bond = _object(entry, 'bond');
    final id = _field<int>(bond, 'id', 'bond');
    if (bonds.containsKey(id)) throw FormatException('Duplicate bond id $id');
    bonds[id] = _readBond(bond, 'bond $id');
  }

  try {
    return Molecule(atoms: atoms, bonds: bonds);
  } on ArgumentError catch (error) {
    throw FormatException('${error.message}');
  }
}

Atom _readAtom(Map<String, Object?> atom, String where, int version) {
  final symbol = _field<String>(atom, 'element', where);
  final alias = _field<String?>(atom, 'alias', where);
  final element =
      ChemicalElement.tryParse(symbol) ??
      (throw FormatException('$where: unknown element "$symbol"'));
  final radical = _field<String?>(atom, 'radical', where);
  return Atom(
    element,
    position: _position(atom, where),
    charge: _field<int?>(atom, 'charge', where) ?? 0,
    isotope: _field<int?>(atom, 'isotope', where),
    radical: radical == null
        ? Radical.none
        : _byName(Radical.values, radical, where, 'radical'),
    explicitHydrogens: _field<int?>(atom, 'hydrogens', where),
    alias: alias != null && version < 9 ? fromMolfileSpelling(alias) : alias,
    chargeAngle: _field<num?>(atom, 'chargeAngle', where)?.toDouble(),
    electronPairs: [
      for (final pair
          in _field<List<Object?>?>(atom, 'electronPairs', where) ?? const [])
        ElectronPair(
          angle: _field<num?>(
            _object(pair, '$where electron pair'),
            'angle',
            '$where electron pair',
          )?.toDouble(),
        ),
    ],
    radicalAngles: [
      for (final angle
          in _field<List<Object?>?>(atom, 'radicalAngles', where) ?? const [])
        switch (angle) {
          null => null,
          final num angle when angle.isFinite => angle.toDouble(),
          _ => throw FormatException(
            '$where: "radicalAngles" has the wrong type',
          ),
        },
    ],
    hydrogensFirst: _field<bool?>(atom, 'hydrogensFirst', where) ?? false,
  );
}

Bond _readBond(Map<String, Object?> bond, String where) {
  final orderValue = _field<int?>(bond, 'order', where) ?? 1;
  // Hydrogen bonds share order 0 with transition-state bonds, which they
  // were before they had a kind of their own, so older readers draw them as
  // partial bonds.
  final hydrogenBond = _field<bool?>(bond, 'hydrogenBond', where) ?? false;
  final order = hydrogenBond && orderValue == 0
      ? BondOrder.hydrogenBond
      : BondOrder.values
            .where((order) => order.value == orderValue)
            .firstOrNull;
  if (order == null) {
    throw FormatException('$where: unknown bond order $orderValue');
  }
  final stereo = _field<String?>(bond, 'stereo', where);
  final side = _field<String?>(bond, 'side', where);
  return Bond(
    _field<int>(bond, 'begin', where),
    _field<int>(bond, 'end', where),
    order: order,
    stereo: stereo == null
        ? BondStereo.none
        : _byName(BondStereo.values, stereo, where, 'stereo'),
    doubleBondSide: side == null
        ? null
        : _byName(DoubleBondSide.values, side, where, 'side'),
    delocalised: _field<bool?>(bond, 'delocalised', where) ?? false,
    dashedLines: order.value > 1
        ? (_field<int?>(bond, 'dashedLines', where) ?? 0).clamp(0, order.value)
        : 0,
  );
}

Map<String, Object?> _object(Object? value, String what) =>
    value is Map<String, Object?>
    ? value
    : throw FormatException('Expected an object for each $what');

T _field<T>(Map<String, Object?> object, String key, String where) {
  final value = object[key];
  // JSON reads a number such as 1e999 as infinity, which nothing can be
  // drawn with.
  if (value is double && !value.isFinite) {
    throw FormatException('$where: "$key" is not a finite number');
  }
  if (value is T) return value;
  throw FormatException(
    value == null
        ? '$where: "$key" is missing'
        : '$where: "$key" has the wrong type',
  );
}

T _byName<T extends Enum>(
  List<T> values,
  String name,
  String where,
  String key,
) =>
    values.asNameMap()[name] ??
    (throw FormatException('$where: unknown $key "$name"'));
