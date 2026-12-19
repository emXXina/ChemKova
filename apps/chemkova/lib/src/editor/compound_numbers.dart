// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'atom_label.dart';
import 'attached_texts.dart';

final _wholeNumber = RegExp(r'^[1-9][0-9]*$');

final _romanNumeral = RegExp(
  r'^M{0,3}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})$',
);

const _romanDigits = [
  (1000, 'M'),
  (900, 'CM'),
  (500, 'D'),
  (400, 'CD'),
  (100, 'C'),
  (90, 'XC'),
  (50, 'L'),
  (40, 'XL'),
  (10, 'X'),
  (9, 'IX'),
  (5, 'V'),
  (4, 'IV'),
  (1, 'I'),
];

/// [value], from 1 to 3999, as a Roman numeral, such as XIII for 13.
String romanNumeral(int value) {
  final written = StringBuffer();
  var left = value;
  for (final (digitValue, digit) in _romanDigits) {
    while (left >= digitValue) {
      written.write(digit);
      left -= digitValue;
    }
  }
  return written.toString();
}

/// The value of [written] as a Roman numeral in its usual form, such as
/// 4 for IV but not IIII, or null when it isn't one. A lone C, D, L or M
/// reads as a letter, as compounds are also labelled A, B, C, D.
int? romanValue(String written) {
  if (written.isEmpty ||
      const {'C', 'D', 'L', 'M'}.contains(written) ||
      !_romanNumeral.hasMatch(written)) {
    return null;
  }
  var value = 0;
  var rest = written;
  for (final (digitValue, digit) in _romanDigits) {
    while (rest.startsWith(digit)) {
      value += digitValue;
      rest = rest.substring(digit.length);
    }
  }
  return value;
}

/// Whether [text] reads as a number: a whole number, such as 12, or a
/// Roman numeral, such as XII.
bool isNumeral(TextItem text) {
  final written = text.text.trim();
  return _wholeNumber.hasMatch(written) || romanValue(written) != null;
}

/// A compound number's [value] and whether it's written as a Roman
/// numeral, as intermediates in a cycle are, counted apart from 1, 2, 3.
typedef CompoundNumber = ({int value, bool roman});

/// The compound number [text] shows, or null when it isn't one: a caption
/// or a text's number that is a whole number or a Roman numeral, so
/// numbers such as 3a, typed for a compound related to 3, are left as
/// they are.
CompoundNumber? compoundNumber(TextItem text) {
  final numbers = text.numberOf != null || text.captionOf != null;
  if (!numbers || text.showsFormula) return null;
  final written = text.text.trim();
  if (_wholeNumber.hasMatch(written)) {
    final value = writtenNumber(written);
    return value == null ? null : (value: value, roman: false);
  }
  if (romanValue(written) case final value?) {
    return (value: value, roman: true);
  }
  return null;
}

final _sign = RegExp(r'^[+\-−–~∼\s]+');
final _spaces = RegExp(r'\s+');

/// How many there are, as the 2 of 2 H⁺ or the 1/2 of 1/2 O₂, typed into
/// the text itself rather than as a coefficient of its own.
final _amount = RegExp(r'^\d+(?:[.,/⁄]\d+)?\s+');

/// The compound [text] names, such as NADH for + NADH: its lines without
/// the + or − in front, which say whether it goes in or comes out, or the
/// ~ of a shift, as in ~ H⁺ for a proton moving within the molecule, and
/// without how many there are, as in + 2 H⁺, so the same name gets the
/// same number on either side of an arrow.
String compoundName(TextItem text) => [
  for (final line in text.text.split('\n'))
    if (line
            .replaceFirst(_sign, '')
            .trim()
            .replaceFirst(_amount, '')
            .replaceAll(_spaces, ' ')
        case final name when name.isNotEmpty)
      name,
].join('\n');

final _countThenSigns = RegExp(r'^(\d*)(\++|[\-−–]+)$');
final _signThenCount = RegExp(r'^([+\-−–])(\d+)$');

/// The charge [raised] writes, the superscript a text ends with, as the +
/// of H⁺, the 2+ of Cu²⁺ or the 2− of SO₄²⁻, or null when it's none.
int? _raisedCharge(String raised) {
  final int count;
  final String sign;
  if (_countThenSigns.firstMatch(raised) case final match?) {
    final (digits, signs) = (match[1]!, match[2]!);
    if (digits.isNotEmpty && signs.length > 1) return null;
    final written = digits.isEmpty ? signs.length : writtenNumber(digits);
    if (written == null) return null;
    count = written;
    sign = signs[0];
  } else if (_signThenCount.firstMatch(raised) case final match?) {
    final written = writtenNumber(match[2]!);
    if (written == null) return null;
    count = written;
    sign = match[1]!;
  } else {
    return null;
  }
  return sign == '+' ? count : -count;
}

/// The superscript [text] ends with, or nothing when it ends on the line.
String _raisedEnd(TextItem text) {
  final raised = <String>[];
  for (final run in text.runs.reversed) {
    if (run.script == TextScript.superscript) {
      raised.insert(0, run.text);
    } else if (raised.isNotEmpty || run.text.trim().isNotEmpty) {
      break;
    }
  }
  return raised.join().trim();
}

/// [text]'s name as the atom a label with it would make, so that a
/// compound written as H⁺, H₂O or MeOH can be told to be the one drawn:
/// an element with its hydrogens, isotope and charge, or else free text
/// with its charge, which [sameStructure] reads as the group or molecule
/// it knows it as. Null for names of several lines, and for those ending
/// in a superscript that's no charge.
Molecule? _writtenStructure(TextItem text) {
  final name = compoundName(text);
  if (name.isEmpty || name.contains('\n')) return null;
  final String rest;
  final int charge;
  final raised = _raisedEnd(text);
  if (raised.isEmpty) {
    (:rest, :charge) = splitCharge(name);
  } else {
    final written = _raisedCharge(raised);
    if (written == null || !name.endsWith(raised)) return null;
    rest = name.substring(0, name.length - raised.length).trim();
    charge = written;
  }
  if (rest.isEmpty) return null;
  // Labels read a small first letter as its capital, but in a text n is
  // a count or a prefix rather than nitrogen.
  final label = rest == capitaliseFirstLetter(rest)
      ? parseAtomLabel(rest)
      : null;
  final atom = label == null
      ? Atom(ChemicalElement.parse('C'), alias: rest, charge: charge)
      : Atom(
          label.element,
          charge: charge,
          isotope: label.isotope,
          explicitHydrogens: label.hydrogens,
        );
  return Molecule().addAtom(atom).$1;
}

/// The id of text [textId]'s compound number, or null when it has none.
int? numberOfText(Document document, int textId) {
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    if (text.numberOf == textId && id != textId) return id;
  }
  return null;
}

/// Whether text [textId] can take a compound number, as the name of a
/// reagent or by-product does: one that's free or on an arrow, without a
/// number yet, isn't a number or formula itself and names something.
/// Captions and texts at brackets belong to what they stand at, which is
/// numbered itself.
bool canTakeNumber(Document document, int textId) {
  final text = document.texts[textId];
  return text != null &&
      text.captionOf == null &&
      text.coefficientOf == null &&
      text.onBracket == null &&
      text.numberOf == null &&
      !isNumeral(text) &&
      compoundName(text).isNotEmpty &&
      numberOfText(document, textId) == null;
}

/// A structure, by its [atoms], or a text, by [textId], with its compound
/// [number].
typedef _Numbered = ({Set<int> atoms, int? textId, CompoundNumber number});

/// Whether the structure of [atomsA] or text [textA] is the same compound
/// as that of [atomsB] or [textB]: structures drawn alike, texts with the
/// same name, or a text whose name reads as a label would
/// ([_writtenStructure]) and what it writes, drawn or written another way,
/// so H⁺ as a text is the H⁺ drawn as an atom, and MeOH is CH₃OH. Other
/// names, such as NADH, are no structure's compound, as telling what they
/// stand for would need a dictionary.
bool _sameCompound(
  Document document,
  (Set<int>, int?) a,
  (Set<int>, int?) b,
) {
  final (atomsA, textA) = a;
  final (atomsB, textB) = b;
  final writtenA = textA == null ? null : document.texts[textA]!;
  final writtenB = textB == null ? null : document.texts[textB]!;
  if (writtenA != null &&
      writtenB != null &&
      compoundName(writtenA) == compoundName(writtenB)) {
    return true;
  }
  final moleculeA = writtenA == null
      ? document.molecule
      : _writtenStructure(writtenA);
  final moleculeB = writtenB == null
      ? document.molecule
      : _writtenStructure(writtenB);
  if (moleculeA == null || moleculeB == null) return false;
  return sameStructure(
    moleculeA,
    writtenA == null ? atomsA : moleculeA.atoms.keys,
    moleculeB,
    writtenB == null ? atomsB : moleculeB.atoms.keys,
  );
}

/// Each structure and text with a compound number, once for each of its
/// numbers.
List<_Numbered> _numberedItems(Document document) {
  final molecule = document.molecule;
  final found = <_Numbered>[];
  for (final text in document.texts.values) {
    final number = compoundNumber(text);
    if (number == null) continue;
    if (text.numberOf case final textId?) {
      if (document.texts.containsKey(textId)) {
        found.add((atoms: const <int>{}, textId: textId, number: number));
      }
    } else if (text.captionOf case final atomId?
        when molecule.atoms.containsKey(atomId)) {
      found.add((
        atoms: structureOf(molecule, atomId),
        textId: null,
        number: number,
      ));
    }
  }
  return found;
}

/// Whether the structure of [atomId] has a compound number.
bool hasCompoundNumber(Document document, int atomId) {
  for (final text in document.texts.values) {
    if (compoundNumber(text) == null) continue;
    final captioned = text.captionOf;
    if (captioned == null || !document.molecule.atoms.containsKey(captioned)) {
      continue;
    }
    if (structureOf(document.molecule, captioned).contains(atomId)) {
      return true;
    }
  }
  return false;
}

/// [document] with a bold compound number caption above the other captions
/// of the structure of each of [atomIds], and under each of texts
/// [textIds]: the number of the same compound drawn or written elsewhere,
/// or else the next after the highest in the drawing. With [roman], they
/// are Roman numerals, counted apart from whole numbers, so compounds 1,
/// 2, 3 and intermediates I, II, III can share a figure.
Document withCompoundNumbers(
  Document document,
  Iterable<int> atomIds, {
  Iterable<int> textIds = const [],
  bool roman = false,
}) {
  final molecule = document.molecule;
  final known = [
    for (final (:atoms, :textId, :number) in _numberedItems(document))
      if (number.roman == roman)
        (atoms: atoms, textId: textId, number: number.value),
  ];
  var next =
      known.fold(0, (highest, other) => math.max(highest, other.number)) + 1;
  String written(int number) => roman ? romanNumeral(number) : '$number';
  int numberFor(Set<int> atoms, int? textId) {
    for (final other in known) {
      if (_sameCompound(document, (atoms, textId), (
        other.atoms,
        other.textId,
      ))) {
        return other.number;
      }
    }
    // L, C and D alone would read as letters.
    while (roman && romanValue(written(next)) == null) {
      next++;
    }
    known.add((atoms: atoms, textId: textId, number: next));
    return next++;
  }

  var result = document;
  for (final atomId in atomIds) {
    final atoms = structureOf(molecule, atomId);
    final number = numberFor(atoms, null);
    // Above the other captions, so it's stacked first; the layout centres
    // it.
    final captionHeights = [
      for (final text in result.texts.values)
        if (atoms.contains(text.captionOf)) text.position.y,
    ];
    final y = captionHeights.isEmpty
        ? atoms.map((id) => molecule.atoms[id]!.position.y).reduce(math.min) -
              1
        : captionHeights.reduce(math.max) + 1;
    (result, _) = result.addText(
      TextItem(
        [TextRun(written(number), bold: true)],
        position: Point2(molecule.atoms[atomId]!.position.x, y),
        captionOf: atomId,
      ),
    );
  }
  for (final textId in textIds) {
    final number = numberFor(const <int>{}, textId);
    (result, _) = result.addText(
      TextItem(
        [TextRun(written(number), bold: true)],
        position: document.texts[textId]!.position,
        numberOf: textId,
      ),
    );
  }
  return result;
}
