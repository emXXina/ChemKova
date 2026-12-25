// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';
import 'atom_label.dart';
import 'coordinates.dart';
import 'drawing.dart';
import 'geometry.dart';
import 'layout_cache.dart';
import 'renderer.dart';
import 'text_format.dart';
import 'warnings.dart';

/// One thing a placeholder can stand for.
sealed class DefinitionOption {
  const DefinitionOption();
}

/// A label written in the definition's text, such as the Me of R = Me, Et.
final class LabelOption extends DefinitionOption {
  const LabelOption(this.label);

  final String label;
}

/// A fragment drawn after the definition's text, connecting at its
/// attachment points, one for each of the placeholder's bonds, such as two
/// for a linker –R–.
final class FragmentOption extends DefinitionOption {
  const FragmentOption(this.atomIds, this.attachmentPoints);

  /// With the attachment points.
  final Set<int> atomIds;

  /// In [attachmentOrder].
  final List<int> attachmentPoints;
}

/// A definition's text, such as "R¹ = Me", "R¹, R² = H" or "Pol =", and
/// what it gives the placeholders it names.
final class Definition {
  const Definition(this.textId, this.labels, this.options);

  final int textId;

  /// As aliases hold them, such as R^1 for R¹, or Pol for free text.
  final List<String> labels;
  final List<DefinitionOption> options;
}

/// The R-group definitions written beside a drawing, as on paper: a text
/// such as "R¹ = Me, Et", or "R¹ =" followed on its line by fragments, each
/// with attachment points.
final class Legend {
  const Legend(this.definitions);

  static const empty = Legend([]);

  final List<Definition> definitions;

  /// The labels the definitions name.
  Set<String> get labels => {
    for (final definition in definitions) ...definition.labels,
  };

  /// What [label] stands for, the definitions' options in order. With
  /// [bonds], only fragments with as many attachment points.
  List<DefinitionOption> optionsFor(String label, {int? bonds}) => [
    for (final definition in definitions)
      if (definition.labels.contains(label))
        for (final option in definition.options)
          if (bonds == null ||
              option is! FragmentOption ||
              option.attachmentPoints.length == bonds)
            option,
  ];

  /// The definitions of [label].
  Iterable<Definition> definitionsOf(String label) =>
      definitions.where((definition) => definition.labels.contains(label));

  /// The definition whose fragment holds [atomId], if any.
  Definition? definitionHolding(int atomId) {
    for (final definition in definitions) {
      for (final option in definition.options) {
        if (option is FragmentOption && option.atomIds.contains(atomId)) {
          return definition;
        }
      }
    }
    return null;
  }

  /// The atoms of the definitions' fragments, which aren't part of the
  /// structure, so exports leave them out of it.
  Set<int> get fragmentAtomIds => {
    for (final definition in definitions)
      for (final option in definition.options)
        if (option is FragmentOption) ...option.atomIds,
  };
}

/// A definition's text: one or more placeholders, an equals sign and
/// perhaps labels, separated by commas.
final _definitionText = RegExp(r'^\s*([^=]+?)\s*=\s*(.*?)\s*$');

/// The labels of free text ChemKova doesn't know in [molecule]. Only these
/// can be defined, so a text such as "T = 25 °C" isn't read as a
/// definition unless an atom is labelled T.
Set<String> _unknownLabels(Molecule molecule) => {
  for (final atom in molecule.atoms.values)
    if (placeholderOf(atom) case final placeholder?
        when placeholder.kind == PlaceholderKind.unknown)
      placeholder.label,
};

/// The placeholders named before the equals sign at [end] of [text]'s
/// first line, one for each part between commas, as labels read them,
/// except that digits on the line after R are its number, as in R1, as raised
/// ones are, as in R¹, since a definition names one placeholder. Digits
/// lowered are a count, as in R₂ for two R groups, so R₂ = Me
/// defines R and R₂² = Me defines R². Any other part names one of the
/// [unknown] labels, as typed, whatever its formatting, so Pol₂ names the
/// Pol2 an atom holds, or a metal in brackets, as in [Pdᴵᴵ]. Null for a
/// part that names none.
List<String?> _definedLabels(TextItem text, int end, Set<String> unknown) {
  final scripts = [
    for (final run in text.runs)
      for (var i = 0; i < run.text.length; i++) run.script,
  ];
  final labels = <String?>[];
  var start = 0;
  for (final part in text.text.substring(0, end).split(',')) {
    final base = StringBuffer();
    final raised = StringBuffer();
    final lowered = StringBuffer();
    // As a label would be typed, with ^{…} and _{…}, as in [Pd^{II}].
    final marked = StringBuffer();
    TextScript? previous;
    final from = part.length - part.trimLeft().length;
    for (var i = from; i < part.trimRight().length; i++) {
      final script = scripts[start + i];
      if (script != previous) {
        if (previous != null && previous != TextScript.normal) {
          marked.write('}');
        }
        if (script != TextScript.normal) {
          marked.write(script == TextScript.superscript ? '^{' : '_{');
        }
        previous = script;
      }
      marked.write(part[i]);
      switch (script) {
        case TextScript.normal:
          base.write(part[i]);
        case TextScript.superscript:
          raised.write(part[i]);
        case TextScript.subscript:
          lowered.write(part[i]);
      }
    }
    if (previous != null && previous != TextScript.normal) marked.write('}');
    start += part.length + 1;
    final count = lowered.isEmpty ? '' : '_$lowered';
    final label = '$base$raised$count';
    final digits = _rWithDigits.firstMatch('$base')?[1];
    final named = raised.isNotEmpty
        ? '$base^{$raised}$count'
        : digits != null
        ? 'R^{$digits}$count'
        : label;
    final written = part.trim();
    labels.add(
      findPlaceholders(named)?.placeholder.label ??
          findPlaceholder('$marked')?.label ??
          (unknown.contains(written)
              ? written
              : unknown.contains(label)
              ? label
              : unknown.where((u) => _drawnText(u) == written).firstOrNull),
    );
  }
  return labels;
}

final _rWithDigits = RegExp(r'^R(\d+)$');

/// Free text on an atom without the ^, _ and braces that raise or lower
/// part of it, so [Pd^0] is named by a text's [Pd⁰].
String _drawnText(String label) =>
    [for (final (piece, _) in labelScripts(label)) piece].join();

/// How far above or below a definition's line a fragment's attachment
/// point may lie, and how far after the text it may start, in points.
const _lineReach = AcsStyle.bondLength;
const _textReach = 10 * AcsStyle.bondLength;

/// The placeholders [text] defines and the labels written after its equals
/// sign, from its first line, or null when it isn't a definition's text.
/// [unknown] holds the labels of free text that may be defined.
({List<String> labels, List<String> written})? _definitionParts(
  TextItem text,
  Set<String> unknown,
) {
  final firstLine = text.text.split(RegExp('\r\n|\r|\n')).first;
  final match = _definitionText.firstMatch(firstLine);
  if (match == null) return null;
  final labels = _definedLabels(text, firstLine.indexOf('='), unknown);
  if (labels.isEmpty || labels.contains(null)) return null;
  return (
    labels: labels.nonNulls.toList(),
    written: [
      for (final part in match[2]!.split(','))
        if (part.trim().isNotEmpty) part.trim(),
    ],
  );
}

/// Whether [text] is a definition's text, such as "R¹ =" or "X = Cl", or
/// "Pol =" with an atom of [molecule] labelled Pol.
bool isDefinitionText(TextItem text, Molecule molecule) =>
    _definitionParts(text, _unknownLabels(molecule)) != null;

Legend readLegend(Document document, SpanWidth widthOf) =>
    _legends.of(document, widthOf, () => _readLegend(document, widthOf));

final _legends = LayoutCache<Document, SpanWidth, Legend>();

Legend _readLegend(Document document, SpanWidth widthOf) {
  final texts = <(int, List<String>, List<String>, Point2, Point2)>[];
  final unknown = _unknownLabels(document.molecule);
  for (final MapEntry(key: id, value: text) in document.texts.entries) {
    final parts = _definitionParts(text, unknown);
    if (parts == null) continue;
    final (topLeft, bottomRight) = textBounds(renderText(id, text), widthOf);
    texts.add((
      id,
      parts.labels,
      parts.written,
      topLeft,
      Point2(bottomRight.x, modelToPage(text.position).y),
    ));
  }
  if (texts.isEmpty) return Legend.empty;

  final fragments = <int, List<(double, FragmentOption)>>{};
  final molecule = document.molecule;
  for (final fragment in _fragments(molecule)) {
    final point = fragment.attachmentPoints.first;
    final at = modelToPage(molecule.atoms[point]!.position);
    (int, double)? nearest;
    for (final (id, _, _, _, end) in texts) {
      final gap = at.x - end.x;
      if ((at.y - end.y).abs() > _lineReach || gap < -2 || gap > _textReach) {
        continue;
      }
      if (nearest == null || gap < nearest.$2) nearest = (id, gap);
    }
    if (nearest != null) {
      (fragments[nearest.$1] ??= []).add((at.x, fragment));
    }
  }
  return Legend([
    for (final (id, labels, written, _, _) in texts)
      Definition(id, labels, [
        for (final label in written) LabelOption(label),
        for (final (_, fragment) in (fragments[id] ?? <(double, FragmentOption)>[])
          ..sort((a, b) => a.$1.compareTo(b.$1)))
          fragment,
      ]),
  ]);
}

/// The parts of [molecule] with attachment points, each bonded once.
List<FragmentOption> _fragments(Molecule molecule) {
  final seen = <int>{};
  final found = <FragmentOption>[];
  for (final start in molecule.atoms.keys) {
    if (!seen.add(start)) continue;
    final part = {start};
    final queue = [start];
    while (queue.isNotEmpty) {
      final at = queue.removeLast();
      for (final bondId in molecule.bondIdsOf(at)) {
        final next = molecule.bonds[bondId]!.otherAtom(at);
        if (part.add(next)) queue.add(next);
      }
    }
    seen.addAll(part);
    final points = [
      for (final id in part)
        if (isAttachmentPoint(molecule.atoms[id]!)) id,
    ];
    if (points.isNotEmpty &&
        part.length > points.length &&
        points.every((id) => molecule.bondIdsOf(id).length == 1)) {
      found.add(FragmentOption(part, attachmentOrder(molecule, points)));
    }
  }
  return found;
}

/// How far to move the fragment [atomIds], once its atoms are at [placed]
/// on the page, to snap it into place in a definition, as Add Definition
/// and opening an RGfile lay them out ([documentFromRGroupFile]): its
/// first attachment point on the line of a definition's text, wherever it
/// would belong to it (within a bond length of the line, from [reach]
/// before the text's end to the text reach after it), slid along the line
/// into the nearest place, half a bond length after the text, as Add
/// Definition places it, or a bond length after another of the
/// definition's fragments' box, as a structure slides along a plus's line
/// to the reaction's gap. It used
/// to keep its own distance on the line unless it was dropped right at a
/// place, which left a large fragment, grabbed far from its attachment
/// point, level with its text but a stray gap after it. Null when
/// [atomIds] isn't a fragment or no line is within reach.
Point2? fragmentSnapShift(
  Document document,
  Set<int> atomIds,
  Map<int, Point2> placed,
  SpanWidth widthOf, {
  required double reach,
}) {
  final molecule = document.molecule;
  bool isDragged(FragmentOption option) =>
      option.atomIds.length == atomIds.length &&
      option.atomIds.containsAll(atomIds);
  final fragment = _fragments(molecule).where(isDragged).firstOrNull;
  if (fragment == null) return null;
  final attachment = placed[fragment.attachmentPoints.first]!;

  Point2? slot;
  var nearestAlong = double.infinity;
  for (final definition in readLegend(document, widthOf).definitions) {
    final text = document.texts[definition.textId]!;
    final textEnd = textBounds(
      renderText(definition.textId, text),
      widthOf,
    ).$2.x;
    final dy = modelToPage(text.position).y - attachment.y;
    final gap = attachment.x - textEnd;
    if (dy.abs() > _lineReach || gap < -reach || gap > _textReach) continue;
    final along = [
      textEnd + AcsStyle.bondLength / 2 - attachment.x,
      for (final option in definition.options)
        if (option is FragmentOption && !isDragged(option))
          option.atomIds
                  .map((id) => _atomBox(molecule, id).$2.x)
                  .reduce(math.max) +
              AcsStyle.bondLength -
              attachment.x,
    ];
    for (final dx in along) {
      if (dx.abs() < nearestAlong &&
          attachment.x + dx - textEnd <= _textReach) {
        nearestAlong = dx.abs();
        slot = Point2(dx, dy);
      }
    }
  }
  return slot;
}

/// [document] with the fragments of definition [textId] that are among
/// [atomIds] laid out along its line as Add Definition and RGfiles lay
/// them out ([documentFromRGroupFile]): each on the line by its first
/// attachment point, the first's half a bond length after the text, as
/// Add Definition places it, and each next a bond length after the one
/// before's box, in their order,
/// so a definition dragged into the legend's layout brings its fragments'
/// gaps with it, and two definitions end up alike. Fragments of other
/// definitions it passes over aren't among [atomIds], so they stay.
Document withDefinitionLaidOut(
  Document document,
  int textId,
  Set<int> atomIds,
  SpanWidth widthOf,
) {
  final definition = readLegend(document, widthOf).definitions
      .where((definition) => definition.textId == textId)
      .firstOrNull;
  if (definition == null) return document;
  final text = document.texts[textId]!;
  final textEnd = textBounds(renderText(textId, text), widthOf).$2.x;
  final line = modelToPage(text.position).y;
  var molecule = document.molecule;
  var cursor = textEnd + AcsStyle.bondLength / 2;
  for (final option in definition.options) {
    if (option is! FragmentOption || !atomIds.containsAll(option.atomIds)) {
      continue;
    }
    final at = modelToPage(
      molecule.atoms[option.attachmentPoints.first]!.position,
    );
    final boxes = [for (final id in option.atomIds) _atomBox(molecule, id)];
    final shift = Point2(cursor - at.x, line - at.y);
    if (shift.length > 1e-9) {
      final by = pageShiftToModel(shift);
      for (final id in option.atomIds) {
        final atom = molecule.atoms[id]!;
        molecule = molecule.replaceAtom(
          id,
          _movedAtom(atom, atom.position + by, chargeAngle: atom.chargeAngle),
        );
      }
    }
    cursor =
        boxes.map((box) => box.$2.x).reduce(math.max) +
        shift.x +
        AcsStyle.bondLength;
  }
  return document.withMolecule(molecule);
}

/// How far to move the definition's text [moved] (text [textId] where the
/// drag has it, on its own, without its fragments) to stand before an
/// attachment point as Add Definition places it: the point half a bond
/// length after the text's end, on its line. Any fragment's first
/// attachment point counts, its own fragment's or another definition's,
/// so a legend can be put together from any text and any fragment, and the
/// nearest along the line wins, wherever the fragment would then belong to
/// the text: within a bond length of its line, from [reach] before the
/// text's end to the text reach after it. Null for a text that isn't a
/// definition's, such as a caption, or with no attachment point in reach.
Point2? definitionTextSnapShift(
  Document document,
  int textId,
  TextItem moved,
  SpanWidth widthOf, {
  required double reach,
}) {
  if (!isDefinitionText(moved, document.molecule)) return null;
  final textEnd = textBounds(renderText(textId, moved), widthOf).$2.x;
  final line = modelToPage(moved.position).y;
  final molecule = document.molecule;
  Point2? shift;
  var nearestAlong = double.infinity;
  for (final fragment in _fragments(molecule)) {
    final at = modelToPage(
      molecule.atoms[fragment.attachmentPoints.first]!.position,
    );
    final dy = at.y - line;
    final gap = at.x - textEnd;
    if (dy.abs() > _lineReach || gap < -reach || gap > _textReach) continue;
    final dx = gap - AcsStyle.bondLength / 2;
    if (dx.abs() < nearestAlong) {
      nearestAlong = dx.abs();
      shift = Point2(dx, dy);
    }
  }
  return shift;
}

/// How far to move definition [textId] with its fragments, once moved by
/// [offset] on the page, to line it up with the other definitions: its
/// text's left edge with one of theirs, and its line with one of theirs,
/// or its row, the text with its fragments, half a bond length below or
/// above one it overlaps sideways, as Add Definition stacks them, the
/// nearest within [reach] in each direction. Zero when none is.
Point2 definitionSnapShift(
  Document document,
  int textId,
  Point2 offset,
  SpanWidth widthOf, {
  required double reach,
}) {
  final definitions = readLegend(document, widthOf).definitions;
  final dragged = definitions
      .where((definition) => definition.textId == textId)
      .firstOrNull;
  if (dragged == null) return const Point2(0, 0);

  ({double textLeft, double line, Point2 topLeft, Point2 bottomRight}) rowOf(
    Definition definition,
    Point2 shift,
  ) {
    final text = document.texts[definition.textId]!;
    final (textTopLeft, textBottomRight) = textBounds(
      renderText(definition.textId, text),
      widthOf,
    );
    final boxes = [
      (textTopLeft, textBottomRight),
      for (final option in definition.options)
        if (option is FragmentOption)
          for (final id in option.atomIds) _atomBox(document.molecule, id),
    ];
    return (
      textLeft: textTopLeft.x + shift.x,
      line: modelToPage(text.position).y + shift.y,
      topLeft:
          Point2(
            boxes.map((box) => box.$1.x).reduce(math.min),
            boxes.map((box) => box.$1.y).reduce(math.min),
          ) +
          shift,
      bottomRight:
          Point2(
            boxes.map((box) => box.$2.x).reduce(math.max),
            boxes.map((box) => box.$2.y).reduce(math.max),
          ) +
          shift,
    );
  }

  final row = rowOf(dragged, offset);
  final sideways = <double>[];
  final upright = <double>[];
  for (final definition in definitions) {
    if (definition.textId == textId) continue;
    final other = rowOf(definition, const Point2(0, 0));
    sideways.add(other.textLeft - row.textLeft);
    upright.add(other.line - row.line);
    if (row.topLeft.x < other.bottomRight.x &&
        other.topLeft.x < row.bottomRight.x) {
      upright
        ..add(other.bottomRight.y + _betweenRows - row.topLeft.y)
        ..add(other.topLeft.y - _betweenRows - row.bottomRight.y);
    }
  }
  double nearest(List<double> shifts) {
    var best = 0.0;
    var bestDistance = reach;
    for (final shift in shifts) {
      if (shift.abs() < bestDistance) {
        best = shift;
        bestDistance = shift.abs();
      }
    }
    return best;
  }

  return Point2(nearest(sideways), nearest(upright));
}

/// Warnings on definitions nothing in the drawing uses, such as R² = Me
/// without an R², on their texts, and on fragments whose attachment points
/// don't match the bonds of the placeholder they define, such as one
/// attachment point for an R with two bonds, as Expand can't put them in.
/// A fragment that fits none of the counts its placeholder is drawn with
/// gets one, and so does a placeholder whose count none of its fragments
/// fits while another drawing of it is fitted, as with R² drawn with one
/// bond and with two, defined by a fragment with one attachment point, so
/// one mismatch never gets two warnings. A placeholder in another
/// definition's fragment counts as used, as in R¹ = CH₂R². Definitions of
/// a placeholder with more bonds than RGfiles can mark attachment points
/// for get one on their texts too, which Export As lists, as Save molfile
/// with R groups… leaves them out ([writeRGroupMolfile]).
List<AtomWarning> legendWarnings(Document document, SpanWidth widthOf) =>
    _legendWarnings.of(
      document,
      widthOf,
      () => List.unmodifiable(_legendWarningsOf(document, widthOf)),
    );

final _legendWarnings =
    LayoutCache<Document, SpanWidth, List<AtomWarning>>();

List<AtomWarning> _legendWarningsOf(Document document, SpanWidth widthOf) {
  final legend = readLegend(document, widthOf);
  if (legend.definitions.isEmpty) return const [];
  final molecule = document.molecule;
  final inFragments = legend.fragmentAtomIds;
  final bonds = <String, Set<int>>{};
  for (final MapEntry(key: id, value: atom) in molecule.atoms.entries) {
    final label = placeholderOf(atom)?.label;
    final count = molecule.bondIdsOf(id).length;
    if (label == null || inFragments.contains(id) || count == 0) continue;
    (bonds[label] ??= {}).add(count);
  }
  final points = {
    for (final label in legend.labels)
      label: ?_attachmentCounts(legend, label),
  };
  bool used(Definition definition) {
    final own = {
      for (final option in definition.options)
        if (option is FragmentOption) ...option.atomIds,
    };
    return molecule.atoms.entries.any(
      (entry) =>
          !own.contains(entry.key) &&
          placeholderLabelsIn(entry.value).any(definition.labels.contains),
    );
  }

  String names(Definition definition) => [
    for (final label in definition.labels)
      placeholderName(placeholderNamed(label)),
  ].join(' or ');

  return [
    for (final definition in legend.definitions)
      if (!used(definition))
        AtomWarning.onText(
          definition.textId,
          'Nothing in the drawing is ${names(definition)}, so this '
          'definition isn\'t used.',
        ),
    for (final definition in legend.definitions)
      for (final option in definition.options)
        if (option is FragmentOption)
          if (_mismatch(definition, option, bonds) case (final label, final n)?)
            AtomWarning(
              option.attachmentPoints.first,
              '${placeholderName(placeholderNamed(label))} has '
              '${_counted(n, 'bond')}, so what it stands for needs '
              '${_counted(n, 'attachment point')}, but this fragment has '
              '${option.attachmentPoints.length}.',
            ),
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      if (placeholderOf(atom) case final placeholder?
          when !inFragments.contains(id))
        if (_unfitted(
              placeholder.label,
              molecule.bondIdsOf(id).length,
              bonds,
              points,
            )
            case final fitting?)
          AtomWarning(
            id,
            'This ${placeholderName(placeholder)} has '
            '${_counted({molecule.bondIdsOf(id).length}, 'bond')}, but the '
            'fragments it\'s defined as have '
            '${_counted(fitting, 'attachment point')}.',
          ),
    for (final definition in legend.definitions)
      if (definition.options.isNotEmpty)
        if (_beyondRGroupFiles(definition, bonds) case (final label, final n)?)
          AtomWarning.onText(
            definition.textId,
            'RGfiles mark at most $_rGroupFileBonds attachment points, so Save '
            'molfile with R groups… leaves out what '
            '${placeholderName(placeholderNamed(label))} stands for, as it '
            'has $n bonds.',
            aboutExports: true,
          ),
  ];
}

/// The most attachment points an RGfile marks for a fragment, 1 and 2 in
/// `M  APO`, so it can't define a placeholder with more bonds.
const _rGroupFileBonds = 2;

/// A label of [definition] drawn with more bonds than RGfiles can define,
/// with the most it's drawn with, by [bonds].
(String, int)? _beyondRGroupFiles(
  Definition definition,
  Map<String, Set<int>> bonds,
) {
  for (final label in definition.labels) {
    final most = (bonds[label] ?? const <int>{}).fold(0, math.max);
    if (most > _rGroupFileBonds) return (label, most);
  }
  return null;
}

/// A label of [definition] whose bond counts, by [bonds], [option] fits
/// none of, with those counts.
(String, Set<int>)? _mismatch(
  Definition definition,
  FragmentOption option,
  Map<String, Set<int>> bonds,
) {
  for (final label in definition.labels) {
    final counts = bonds[label];
    if (counts == null || counts.contains(option.attachmentPoints.length)) {
      continue;
    }
    return (label, counts);
  }
  return null;
}

/// How many attachment points [label]'s fragments have, by [points], when
/// none fits a drawing of it with [count] bonds while another drawing's
/// count, by [bonds], is fitted, or null.
Set<int>? _unfitted(
  String label,
  int count,
  Map<String, Set<int>> bonds,
  Map<String, Set<int>> points,
) {
  final fitting = points[label];
  if (count == 0 || fitting == null || fitting.contains(count)) return null;
  return (bonds[label] ?? const {}).any(fitting.contains) ? fitting : null;
}

/// How many attachment points [label]'s fragments have, or null without
/// any.
Set<int>? _attachmentCounts(Legend legend, String label) {
  final counts = {
    for (final option in legend.optionsFor(label))
      if (option is FragmentOption) option.attachmentPoints.length,
  };
  return counts.isEmpty ? null : counts;
}

/// [counts] of [noun], such as "1 bond", "2 bonds" or "1 or 3 bonds".
String _counted(Set<int> counts, String noun) {
  final sorted = counts.toList()..sort();
  final numbers = sorted.length == 1
      ? '${sorted.single}'
      : '${sorted.sublist(0, sorted.length - 1).join(', ')} or ${sorted.last}';
  final plural = sorted.length > 1 || sorted.single != 1;
  return '$numbers ${plural ? '${noun}s' : noun}';
}

/// [option] as a molecule of its own with its attachment points, such as
/// for an RGfile: a fragment's atoms, or a label on an atom bonded to one
/// of them, or two for more [bonds], with known groups as their atoms.
Molecule optionMolecule(
  Molecule molecule,
  DefinitionOption option,
  SpanWidth widthOf, {
  int bonds = 1,
}) => optionMoleculeWithGroups(molecule, option, widthOf, bonds: bonds).$1;

/// [optionMolecule], with the atoms each known group became, which an
/// RGfile marks as superatoms, so the group reads back as its label.
(Molecule, List<Superatom>) optionMoleculeWithGroups(
  Molecule molecule,
  DefinitionOption option,
  SpanWidth widthOf, {
  int bonds = 1,
}) {
  final Molecule part;
  switch (option) {
    case FragmentOption(:final atomIds):
      part = Molecule(
        atoms: {for (final id in atomIds) id: molecule.atoms[id]!},
        bonds: {
          for (final MapEntry(key: id, value: bond) in molecule.bonds.entries)
            if (atomIds.contains(bond.begin)) id: bond,
        },
      );
    case LabelOption(:final label):
      final carbon = ChemicalElement.parse('C');
      part = Molecule(
        atoms: {
          0: Atom(carbon, alias: attachmentPointAlias),
          1: _labelledAtom(label, const Point2(modelBondLength, 0)),
          if (bonds > 1)
            2: Atom(
              carbon,
              alias: attachmentPointAlias,
              position: const Point2(2 * modelBondLength, 0),
            ),
        },
        bonds: {0: const Bond(0, 1), if (bonds > 1) 1: const Bond(1, 2)},
      );
  }
  return expandAbbreviationsToSuperatoms(
    part,
    onwardOffset: onwardOffsets(part, widthOf),
  );
}

/// An atom with [label], an element with its hydrogens, such as H or NH2,
/// or otherwise an alias, as typing it would give.
Atom _labelledAtom(String label, Point2 position) {
  final typed = readLabel(label);
  final read = parseAtomLabel(typed.rest);
  return read == null
      ? Atom(
          ChemicalElement.parse('C'),
          alias: typed.rest,
          charge: typed.charge,
          position: position,
        )
      : Atom(
          read.element,
          position: position,
          charge: typed.charge,
          isotope: read.isotope,
          explicitHydrogens: read.hydrogens,
          hydrogensFirst: read.hydrogensFirst,
        );
}

/// What a button names [option] by: its label, or a fragment's formula in
/// Hill order, carbon and hydrogen first, as C₆H₅.
String optionName(
  Molecule molecule,
  DefinitionOption option,
  SpanWidth widthOf,
) {
  if (option is LabelOption) return option.label;
  final part = optionMolecule(molecule, option, widthOf);
  final counts = <String, int>{};
  for (final MapEntry(key: id, value: atom) in part.atoms.entries) {
    if (isAttachmentPoint(atom)) continue;
    final symbol = atom.alias ?? atom.element.symbol;
    counts[symbol] = (counts[symbol] ?? 0) + 1;
    final hydrogens = part.hydrogenCount(id);
    if (hydrogens > 0) counts['H'] = (counts['H'] ?? 0) + hydrogens;
  }
  final symbols = counts.keys.toList()
    ..sort((a, b) {
      int rank(String s) => counts.containsKey('C')
          ? (s == 'C' ? 0 : s == 'H' ? 1 : 2)
          : 2;
      final byRank = rank(a) - rank(b);
      return byRank != 0 ? byRank : a.compareTo(b);
    });
  return [
    for (final symbol in symbols)
      '$symbol${counts[symbol] == 1 ? '' : _subscript(counts[symbol]!)}',
  ].join();
}

String _subscript(int count) =>
    [for (final digit in '$count'.split('')) '₀₁₂₃₄₅₆₇₈₉'[int.parse(digit)]]
        .join();

/// [molecule] with the fragment of [option] put in for the placeholder
/// [atomId]: its atom bonded to the first attachment point takes the
/// placeholder's place, with that attachment bond laid onto the
/// placeholder's first bond, in [attachmentOrder]. With two, its second
/// attachment point takes the placeholder's second neighbour's place: what
/// lies beyond that neighbour moves there as a whole, turned so its bond
/// comes in along the attachment bond, unless it's joined to the rest some
/// other way, as in a ring, where the bond stretches instead. With more,
/// each further neighbour's bond stretches to the atom its attachment
/// point was bonded to, and nothing moves. Of the
/// fragment and its mirror image, the one clearer of the other atoms is
/// taken, with wedges and hashes swapped in a mirror image, so its
/// stereocentres stay as drawn. Null unless the placeholder has as many
/// bonds as the fragment has attachment points.
Molecule? expandFragment(
  Molecule molecule,
  int atomId,
  FragmentOption option,
) {
  final neighbours = attachmentNeighbours(molecule, atomId);
  final points = option.attachmentPoints;
  if (neighbours.length != points.length) return null;
  int anchorOf(int point) =>
      molecule.bonds[molecule.bondIdsOf(point).single]!.otherAtom(point);
  final anchor = anchorOf(points.first);
  final target = molecule.atoms[atomId]!.position;
  final along = _angle(molecule.atoms[neighbours.first]!.position, target);
  final base = molecule.atoms[anchor]!.position;
  final fragmentAlong = _angle(
    molecule.atoms[points.first]!.position,
    base,
  );

  Point2 place(Point2 position, {required bool mirrored}) {
    final local = _rotated(position - base, -fragmentAlong);
    final flipped = mirrored ? Point2(local.x, -local.y) : local;
    final turned = _rotated(flipped, along);
    return Point2(target.x + turned.x, target.y + turned.y);
  }

  final tail = neighbours.length == 2
      ? _beyond(molecule, atomId, neighbours.last)
      : const <int>{};
  final others = [
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      if (id != atomId && !option.atomIds.contains(id) && !tail.contains(id))
        atom.position,
  ];
  double clearance({required bool mirrored}) {
    var nearest = double.infinity;
    for (final id in option.atomIds) {
      if (points.contains(id) || id == anchor) continue;
      final at = place(molecule.atoms[id]!.position, mirrored: mirrored);
      for (final other in others) {
        nearest = math.min(nearest, at.distanceTo(other));
      }
    }
    return nearest;
  }

  final mirrored =
      clearance(mirrored: true) > clearance(mirrored: false) + 1e-6;
  var result = molecule;
  final newIds = <int, int>{anchor: atomId};
  for (final id in option.atomIds) {
    if (points.contains(id) || id == anchor) continue;
    final atom = molecule.atoms[id]!;
    final (added, newId) = result.addAtom(
      _movedAtom(atom, place(atom.position, mirrored: mirrored)),
    );
    result = added;
    newIds[id] = newId;
  }
  result = result.replaceAtom(
    atomId,
    _movedAtom(molecule.atoms[anchor]!, target),
  );
  for (final bond in molecule.bonds.values) {
    if (!option.atomIds.contains(bond.begin) ||
        points.contains(bond.begin) ||
        points.contains(bond.end)) {
      continue;
    }
    result = result
        .addBond(
          Bond(
            newIds[bond.begin]!,
            newIds[bond.end]!,
            order: bond.order,
            stereo: mirrored ? _mirroredStereo(bond.stereo) : bond.stereo,
            doubleBondSide: mirrored
                ? switch (bond.doubleBondSide) {
                    DoubleBondSide.left => DoubleBondSide.right,
                    DoubleBondSide.right => DoubleBondSide.left,
                    null => null,
                  }
                : bond.doubleBondSide,
            delocalised: bond.delocalised,
            dashedLines: bond.dashedLines,
          ),
        )
        .$1;
  }
  for (var i = 1; i < neighbours.length; i++) {
    final neighbour = neighbours[i];
    final pointAnchor = newIds[anchorOf(points[i])]!;
    final bondId = molecule.bondIdsOf(atomId).firstWhere(
      (id) => molecule.bonds[id]!.otherAtom(atomId) == neighbour,
    );
    final bond = molecule.bonds[bondId]!;
    if (pointAnchor != atomId) {
      result = result.removeBond(bondId).addBond(
        Bond(
          bond.begin == atomId ? pointAnchor : bond.begin,
          bond.end == atomId ? pointAnchor : bond.end,
          order: bond.order,
          stereo: bond.stereo,
          doubleBondSide: bond.doubleBondSide,
          delocalised: bond.delocalised,
          dashedLines: bond.dashedLines,
        ),
      ).$1;
    }
  }
  if (tail.isNotEmpty) {
    final point = place(
      molecule.atoms[points.last]!.position,
      mirrored: mirrored,
    );
    final pointFrom = place(
      molecule.atoms[anchorOf(points.last)]!.position,
      mirrored: mirrored,
    );
    final from = molecule.atoms[neighbours.last]!.position;
    final turn = _angle(pointFrom, point) - _angle(target, from);
    for (final id in tail) {
      final atom = result.atoms[id]!;
      final moved = _rotated(atom.position - from, turn);
      result = result.replaceAtom(
        id,
        _movedAtom(
          atom,
          Point2(point.x + moved.x, point.y + moved.y),
          chargeAngle: atom.chargeAngle == null
              ? null
              : atom.chargeAngle! + turn * 180 / math.pi,
          turn: turn,
        ),
      );
    }
  }
  return result;
}

/// The atoms reachable from [start] without passing [atomId], or none if
/// that leads back to [atomId] another way, as in a ring.
Set<int> _beyond(Molecule molecule, int atomId, int start) {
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

/// Forgets where a charge was turned to, unless [chargeAngle] says, and
/// turns the electron pairs and the radical's dots placed by hand with it,
/// by [turn] in radians.
Atom _movedAtom(
  Atom atom,
  Point2 position, {
  double? chargeAngle,
  double turn = 0,
}) => Atom(
  atom.element,
  position: position,
  charge: atom.charge,
  isotope: atom.isotope,
  radical: atom.radical,
  explicitHydrogens: atom.explicitHydrogens,
  alias: atom.alias,
  chargeAngle: chargeAngle,
  electronPairs: [
    for (final pair in atom.electronPairs) pair.turned(turn * 180 / math.pi),
  ],
  radicalAngles: [
    for (final angle in atom.radicalAngles)
      angle == null ? null : angle + turn * 180 / math.pi,
  ],
  hydrogensFirst: atom.hydrogensFirst,
);

BondStereo _mirroredStereo(BondStereo stereo) => switch (stereo) {
  BondStereo.wedge => BondStereo.hash,
  BondStereo.hash => BondStereo.wedge,
  _ => stereo,
};

double _angle(Point2 from, Point2 to) =>
    math.atan2(to.y - from.y, to.x - from.x);

Point2 _rotated(Point2 point, double angle) {
  final cos = math.cos(angle);
  final sin = math.sin(angle);
  return Point2(point.x * cos - point.y * sin, point.x * sin + point.y * cos);
}

/// [document]'s molecule without the legend's fragments, as SMILES and
/// molfiles hold the structure.
Molecule withoutLegend(Document document, SpanWidth widthOf) {
  final fragmentAtoms = readLegend(document, widthOf).fragmentAtomIds;
  var molecule = document.molecule;
  for (final id in fragmentAtoms) {
    molecule = molecule.removeAtom(id);
  }
  return molecule;
}

/// [document]'s molecule as SMILES and molfiles hold it: without the
/// legend's fragments, and with each placeholder the legend defines just
/// one way filled in, as Expand would fill it in: R¹ = Me puts Me in for
/// every R¹, and a fragment is laid onto the placeholder's bonds. A
/// definition that uses another placeholder, as R¹ = CH₂R², is filled in
/// turn. Placeholders defined more than one way, as in R¹ = Me, Et, stand
/// for several compounds, which one SMILES or molfile can't hold, so they
/// stay open and are in [leftOpen], by label. Several of one on one bond,
/// as R_2, are drawn out first ([drawOutSeveral]), so each is filled in.
({Molecule molecule, Set<String> leftOpen}) fillInDefinitions(
  Document document,
  SpanWidth widthOf,
) {
  final legend = readLegend(document, widthOf);
  final inFragments = legend.fragmentAtomIds;
  var molecule = document.molecule;
  final leftOpen = <String>{};
  // Passes end a definition that names its own placeholder, as R = CH₂R.
  for (var pass = 0; pass < 8 && legend.definitions.isNotEmpty; pass++) {
    var changed = false;
    leftOpen.clear();
    molecule = drawOutSeveral(molecule, except: inFragments);
    for (final id in molecule.atoms.keys.toList()) {
      if (inFragments.contains(id)) continue;
      final atom = molecule.atoms[id];
      if (atom == null) continue;
      final found = findAliasPlaceholders(atom.alias, charge: atom.charge);
      if (found == null) {
        // A group holding a defined placeholder, as the OR of R = Me, is
        // drawn out, so its R can be filled in on the next pass.
        final held = placeholderLabelsIn(atom);
        if (held.any((label) => legend.optionsFor(label).isNotEmpty)) {
          if (expandAbbreviation(molecule, id) case final expanded?) {
            molecule = expanded;
            changed = true;
          }
        }
        continue;
      }
      final label = found.placeholder.label;
      final options = legend.optionsFor(
        label,
        bonds: math.max(1, molecule.bondIdsOf(id).length),
      );
      if (options.isEmpty) continue;
      final filled = options.length == 1 && found.count == 1
          ? switch (options.single) {
              final LabelOption option => molecule.replaceAtom(
                id,
                _labelledAtom(option.label, atom.position),
              ),
              final FragmentOption option => expandFragment(
                molecule,
                id,
                option,
              ),
            }
          : null;
      if (filled == null) {
        leftOpen.add(label);
      } else {
        molecule = filled;
        changed = true;
      }
    }
    if (!changed) break;
  }
  for (final id in inFragments) {
    molecule = molecule.removeAtom(id);
  }
  return (molecule: molecule, leftOpen: leftOpen);
}

/// The note Export As gives for placeholders [fillInDefinitions] left open
/// though the legend defines them, or null for none.
String? definitionsLeftOpenNote(Set<String> leftOpen) {
  if (leftOpen.isEmpty) return null;
  final names = [
    for (final label in leftOpen) placeholderName(placeholderNamed(label)),
  ];
  final listed = names.length == 1
      ? names.single
      : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  return '$listed ${names.length == 1 ? 'has' : 'have'} more than one '
      'definition here, so SMILES and molfile exports leave '
      '${names.length == 1 ? 'it' : 'them'} open, as any atom. Save molfile '
      'with R groups… writes every definition.';
}

/// An RGfile of [document]: the structure, without the legend's fragments
/// and with known groups as superatoms, as a molfile writes it, and the
/// legend's definitions of its placeholders. RGfiles mark at most two
/// attachment points, so placeholders with more bonds stay undefined.
String writeRGroupMolfile(Document document, SpanWidth widthOf) {
  final legend = readLegend(document, widthOf);
  final structure = withoutLegend(document, widthOf);
  final (molecule, superatoms) = expandAbbreviationsToSuperatoms(
    structure,
    onwardOffset: onwardOffsets(structure, widthOf),
  );
  final labels = {
    for (final atom in structure.atoms.values) ?placeholderOf(atom)?.label,
  };
  int bondsOf(String label) => structure.atoms.entries
      .where((entry) => placeholderOf(entry.value)?.label == label)
      .map((entry) => structure.bondIdsOf(entry.key).length)
      .fold(1, math.max);
  final fragments = {
    for (final label in labels)
      if (legend.optionsFor(label, bonds: bondsOf(label)) case final options
          when options.isNotEmpty && bondsOf(label) <= _rGroupFileBonds)
        label: [
          for (final option in options)
            optionMoleculeWithGroups(
              document.molecule,
              option,
              widthOf,
              bonds: bondsOf(label),
            ),
        ],
  };
  return writeRGroupFile(
    molecule,
    {
      for (final MapEntry(key: label, value: options) in fragments.entries)
        label: [for (final (fragment, _) in options) fragment],
    },
    superatoms: superatoms,
    fragmentSuperatoms: {
      for (final MapEntry(key: label, value: options) in fragments.entries)
        label: [for (final (_, groups) in options) groups],
    },
  );
}

/// The room from the structure to the first definition, and between rows
/// of definitions, in points, as Add Definition leaves.
const _structureToLegend = AcsStyle.bondLength;
const _betweenRows = AcsStyle.bondLength / 2;

/// The drawing of an opened RGfile: its structure, with its definitions
/// below it, as Add Definition writes them, so they're read as a legend
/// again: a text such as R¹ =, followed on its line by the fragments, each
/// turned so its first attachment point is on the left, on the line, half
/// a bond length after the text as Add Definition places it, or a bond
/// length after the fragment before's box, and its bond, or for a linker
/// its second attachment point, points right.
/// Fragments that don't fit within reach of the text start a row of their
/// own with the text again.
Document documentFromRGroupFile(RGroupFile file, SpanWidth widthOf) {
  var molecule = file.molecule;
  final atomBoxes = [
    for (final id in molecule.atoms.keys) _atomBox(molecule, id),
  ];
  final left = atomBoxes.isEmpty
      ? 0.0
      : atomBoxes.map((box) => box.$1.x).reduce(math.min);
  var top = atomBoxes.isEmpty
      ? 0.0
      : atomBoxes.map((box) => box.$2.y).reduce(math.max) + _structureToLegend;
  final texts = <TextItem>[];

  for (final MapEntry(key: label, value: fragments)
      in file.definitions.entries) {
    final placeholder = placeholderNamed(label);
    final written = [
      for (final fragment in fragments) ?_writtenLabel(fragment),
    ];
    final halfLine = AcsStyle.fontSize / 2;
    var pending = [
      for (final fragment in fragments)
        if (_writtenLabel(fragment) == null) _turnedRight(fragment),
    ];
    var firstRow = true;
    while (firstRow || pending.isNotEmpty) {
      final runs = [
        ...definitionTextRuns(placeholder),
        if (firstRow && written.isNotEmpty)
          ..._typed(' ${written.join(', ')}').toRuns(),
      ];
      firstRow = false;
      final (textLeft, textRight) = textBounds(
        renderText(null, TextItem(runs, position: const Point2(0, 0))),
        widthOf,
      );
      final textWidth = textRight.x - textLeft.x;
      // Laid out on a line at 0 first, then moved below what's above.
      final textEnd = left + textWidth;
      var cursor = textEnd + AcsStyle.bondLength / 2;
      final row = <Molecule>[];
      var rowTop = -halfLine;
      var rowBottom = halfLine;
      while (pending.isNotEmpty) {
        final (fragment, point) = pending.first;
        final at = modelToPage(fragment.atoms[point]!.position);
        final boxes = [
          for (final id in fragment.atoms.keys) _atomBox(fragment, id),
        ];
        final shiftX = cursor - at.x;
        if (row.isNotEmpty &&
            at.x + shiftX - textEnd > _textReach - AcsStyle.bondLength) {
          break;
        }
        pending = pending.sublist(1);
        final shift = Point2(shiftX, -at.y);
        row.add(_movedBy(fragment, shift));
        rowTop = math.min(
          rowTop,
          boxes.map((box) => box.$1.y + shift.y).reduce(math.min),
        );
        rowBottom = math.max(
          rowBottom,
          boxes.map((box) => box.$2.y + shift.y).reduce(math.max),
        );
        cursor =
            boxes.map((box) => box.$2.x + shiftX).reduce(math.max) +
            AcsStyle.bondLength;
      }
      final line = top - rowTop;
      texts.add(
        TextItem(
          runs,
          position: pageToModel(Point2(left + textWidth / 2, line)),
        ),
      );
      for (final fragment in row) {
        molecule = _added(molecule, _movedBy(fragment, Point2(0, line)));
      }
      top = line + rowBottom + _betweenRows;
    }
  }
  var document = Document(molecule: molecule);
  for (final text in texts) {
    document = document.addText(text).$1;
  }
  return document;
}

/// The label [fragment] was written as, such as the Me of R¹ = Me, when
/// it's one labelled atom with its attachment points, as an RGfile holds a
/// label, or null for a fragment to draw. A carbon without a label stays
/// drawn, as it was.
String? _writtenLabel(RGroupFragment fragment) {
  final molecule = fragment.molecule;
  final atoms = [
    for (final id in molecule.atoms.keys)
      if (!fragment.attachmentPoints.contains(id)) id,
  ];
  if (atoms.length != 1) return null;
  final id = atoms.single;
  final label = atomLabel(molecule, id);
  if (label == null) return null;
  return withCharge(
    fullLabel(molecule, id).spans.map((span) => span.text).join(),
    molecule.atoms[id]!.charge,
  );
}

/// The start of a definition's text, the placeholder as drawn and an
/// equals sign, such as R¹ = or Et₃N =.
List<TextRun> definitionTextRuns(Placeholder placeholder) => [
  for (final span in placeholderSpans(placeholder))
    TextRun(
      span.text,
      script: span.raised
          ? TextScript.superscript
          : span.subscript
          ? TextScript.subscript
          : TextScript.normal,
    ),
  const TextRun(' ='),
];

/// [text] styled as typing it would, such as CO₂Me with its subscript.
StyledText _typed(String text) {
  var styled = StyledText.empty;
  for (var i = 0; i < text.length; i++) {
    styled = styled.autoStyled(i, text[i]);
  }
  return styled;
}

/// The box around atom [id] on the page, with its label.
(Point2, Point2) _atomBox(Molecule molecule, int id) {
  final position = modelToPage(molecule.atoms[id]!.position);
  const half = Point2(bareAtomHalfSize, bareAtomHalfSize);
  return switch (atomLabel(molecule, id)) {
    null => (position - half, position + half),
    final label => estimateLabelBounds(label),
  };
}

/// [fragment] turned so its first attachment point's bond, or the way to
/// its second one, points right, keeping its stereo, with that first
/// point.
(Molecule, int) _turnedRight(RGroupFragment fragment) {
  final molecule = fragment.molecule;
  final first = fragment.attachmentPoints.first;
  final from = molecule.atoms[first]!.position;
  final towards = fragment.attachmentPoints.length > 1
      ? molecule.atoms[fragment.attachmentPoints[1]]!.position
      : molecule
            .atoms[molecule.bonds[molecule.bondIdsOf(first).first]!.otherAtom(
              first,
            )]!
            .position;
  final turn = -_angle(from, towards);
  return (
    Molecule(
      atoms: {
        for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
          id: _movedAtom(
            atom,
            from + _rotated(atom.position - from, turn),
            chargeAngle: atom.chargeAngle == null
                ? null
                : atom.chargeAngle! + turn * 180 / math.pi,
            turn: turn,
          ),
      },
      bonds: molecule.bonds,
    ),
    first,
  );
}

/// [molecule] moved by [pageShift] on the page.
Molecule _movedBy(Molecule molecule, Point2 pageShift) => Molecule(
  atoms: {
    for (final MapEntry(key: id, value: atom) in molecule.atoms.entries)
      id: _movedAtom(
        atom,
        pageToModel(modelToPage(atom.position) + pageShift),
        chargeAngle: atom.chargeAngle,
      ),
  },
  bonds: molecule.bonds,
);

/// [molecule] with [part]'s atoms and bonds added under new ids.
Molecule _added(Molecule molecule, Molecule part) {
  final ids = <int, int>{};
  var result = molecule;
  for (final MapEntry(key: id, value: atom) in part.atoms.entries) {
    final (added, newId) = result.addAtom(atom);
    result = added;
    ids[id] = newId;
  }
  for (final bond in part.bonds.values) {
    result = result
        .addBond(
          Bond(
            ids[bond.begin]!,
            ids[bond.end]!,
            order: bond.order,
            stereo: bond.stereo,
            doubleBondSide: bond.doubleBondSide,
            delocalised: bond.delocalised,
            dashedLines: bond.dashedLines,
          ),
        )
        .$1;
  }
  return result;
}
