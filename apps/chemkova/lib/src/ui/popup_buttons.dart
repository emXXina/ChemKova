// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart'
    show ArrowKind, BondOrder, BondStereo, BracketKind, FrameMargins;
import 'package:material_ui/material_ui.dart';

import '../editor/brackets.dart' show transitionStateMark;
import '../editor/frames.dart';
import '../editor/ring_template.dart';
import 'arrow_picture.dart';
import 'arrow_shape_picture.dart';
import 'bond_picture.dart';
import 'bracket_picture.dart';
import 'cycle_picture.dart';
import 'electron_mark_picture.dart';
import 'frame_picture.dart';
import 'popup_pictures.dart';
import 'template_panel.dart';
import 'text_style_picture.dart';

/// A button in a popup on the canvas, as it's drawn and named.
typedef PopupButton = ({Widget picture, String tooltip});

/// A popup's buttons, listed by Help → Popup Buttons, which gives touch
/// screens, where tooltips are hard to find, the names the tooltips give.
typedef PopupButtonSection = ({String title, List<PopupButton> buttons});

/// Every button in the popups on the canvas. The popups take their
/// pictures and tooltips from here, so Help → Popup Buttons shows them as
/// the popups do.
abstract final class PopupButtons {
  static const select = (
    picture: CustomPaint(size: Size.square(20), painter: SelectIconPainter()),
    tooltip: 'Select',
  );

  static const deleteTooltip = 'Delete';

  /// Drawn red by the popups' trash-can button itself.
  static const delete = (
    picture: Icon(Icons.delete_outline, size: 18, color: Colors.red),
    tooltip: deleteTooltip,
  );

  // Selection

  static const copy = (
    picture: Icon(Icons.content_copy, size: 18, color: Colors.black),
    tooltip: 'Copy (Ctrl+C)',
  );

  static const cut = (
    picture: Icon(Icons.content_cut, size: 18, color: Colors.black),
    tooltip: 'Cut (Ctrl+X)',
  );

  static const saveAsTemplate = (
    picture: SavePicture(group: false),
    tooltip: 'Save as template…: adds it to the Templates panel, under Custom',
  );

  static const saveAsGroup = (
    picture: SavePicture(group: true),
    tooltip:
        'Save as group…: makes it a group of your own with a label that can '
        'be typed and expanded like the groups ChemKova knows',
  );

  static const addNumber = (
    picture: CaptionPicture.number(),
    tooltip: 'Add number: compound number, the same for the same compound',
  );

  static const addRomanNumber = (
    picture: CaptionPicture.romanNumber(),
    tooltip:
        'Add Roman number: I, II, III, as for intermediates, counted apart '
        'from 1, 2, 3',
  );

  static const addFormula = (
    picture: CaptionPicture.formula(),
    tooltip: 'Add formula: formula and molar mass for the entire molecule',
  );

  static const delocalise = (
    picture: DelocalisedPicture(),
    tooltip:
        'Delocalise: shows the selected conjugated bonds and aromatic rings '
        'as delocalised (click again to return to double bonds)',
  );

  static const addBrackets = (
    picture: BracketPicture(BracketKind.square),
    tooltip:
        'Add brackets: square brackets (click again for round, then curly)',
  );

  static const mirror = (
    picture: CustomPaint(size: Size.square(20), painter: MirrorIconPainter()),
    tooltip: 'Mirror',
  );

  static const group = (
    picture: CustomPaint(
      size: Size.square(20),
      painter: GroupIconPainter(grouped: true),
    ),
    tooltip: 'Group: moves as one (Ctrl+G)',
  );

  static const ungroup = (
    picture: CustomPaint(
      size: Size.square(20),
      painter: GroupIconPainter(grouped: false),
    ),
    tooltip: 'Ungroup (Ctrl+Shift+G)',
  );

  static PopupButton arrange(ArrangePicture shown) => (
    picture: CustomPaint(
      size: const Size.square(20),
      painter: ArrangeIconPainter(shown),
    ),
    tooltip: switch (shown) {
      ArrangePicture.left => 'Align left edges',
      ArrangePicture.centre => 'Align centres',
      ArrangePicture.right => 'Align right edges',
      ArrangePicture.top => 'Align top edges',
      ArrangePicture.middle => 'Align middles',
      ArrangePicture.bottom => 'Align bottom edges',
      ArrangePicture.across =>
        'Distribute horizontally: equal gaps between the outermost, or '
            'across a selected frame',
      ArrangePicture.down =>
        'Distribute vertically: equal gaps between the outermost, or down '
            'a selected frame',
    },
  );

  // Empty canvas

  static const paste = (
    picture: Icon(Icons.content_paste, size: 18, color: Colors.black),
    tooltip: 'Paste (Ctrl+V)',
  );

  static const text = (
    picture: Icon(Icons.text_fields, size: 20, color: Colors.black),
    tooltip: 'Text (T)',
  );

  static const plus = (
    picture: TextStylePicture('+'),
    tooltip: 'Plus, before a species that is added, as in A + B → C (+)',
  );

  static const minus = (
    picture: TextStylePicture('−'),
    tooltip:
        'Minus, before a species that is removed, as in − H₂O on an arrow (−)',
  );

  /// With the key that places a reaction arrow, as the empty canvas's
  /// popup places them; the arrow's own popup changes its kind, which no
  /// key does, so [withKey] is false there, and there the arrow's own kind
  /// chosen again points it the other way, as a double bond chosen again
  /// moves its second line, except a resonance arrow, the same either way.
  static PopupButton arrow(ArrowKind kind, {bool withKey = false}) => (
    picture: ArrowPicture(kind, width: BondPicture.size.width),
    tooltip: switch (kind) {
      ArrowKind.reaction when withKey => '${arrowName(kind)} (A)',
      _ when withKey || kind == ArrowKind.resonance => arrowName(kind),
      _ => '${arrowName(kind)} (again: points it the other way)',
    },
  );

  // Texts

  static const bold = (
    picture: TextStylePicture('B', bold: true),
    tooltip: 'Bold (Ctrl+B)',
  );

  static const italic = (
    picture: TextStylePicture('I', italic: true, serif: true),
    tooltip: 'Italic (Ctrl+I)',
  );

  static const smallCaps = (
    picture: TextStylePicture('Kk', smallCaps: true),
    tooltip: 'Small caps (Ctrl+Shift+Q)',
  );

  static const subscript = (
    picture: TextStylePicture('X', script: '2'),
    tooltip: 'Subscript (Ctrl+#)',
  );

  static const superscript = (
    picture: TextStylePicture('X', script: '2', superscript: true),
    tooltip: 'Superscript (Ctrl++)',
  );

  /// co2 left as typed, marked while the selection, or with none the whole
  /// text, is in braces, which turn auto-formatting off, as Bold is while
  /// bold.
  static PopupButton autoFormat({required bool on}) => (
    picture: const TextStylePicture('co2'),
    tooltip: on
        ? 'Turn off auto-formatting: {co2} stays co2'
        : 'Turn on auto-formatting: co2 → CO₂',
  );

  static const addTextNumber = (
    picture: CaptionPicture.number(),
    tooltip:
        'Add number: compound number under the text, the same for the same '
        'text',
  );

  static const addTextRomanNumber = (
    picture: CaptionPicture.romanNumber(),
    tooltip:
        'Add Roman number: I, II, III under the text, counted apart from 1, '
        '2, 3',
  );

  static const unlink = (
    picture: Icon(Icons.link_off, size: 20, color: Colors.black),
    tooltip:
        'Unlink and edit: turns the formula into plain text to edit, which no '
        'longer follows changes to its structure',
  );

  // Atoms

  /// The atom's element, as in C⁺ for CH3+, as typed labels can be long or
  /// have counts a picture wouldn't lower.
  static PopupButton charge(String symbol, {required bool positive}) {
    final sign = positive ? '+' : '−';
    return (
      picture: TextStylePicture(symbol, script: sign, superscript: true),
      tooltip: 'Charge $sign (key $sign)',
    );
  }

  static PopupButton electronPair(String symbol, {required bool lines}) => (
    picture: ElectronMarkPicture(symbol, lines: lines),
    tooltip: 'Electron pair (key :)',
  );

  static PopupButton radical(String symbol) => (
    picture: ElectronMarkPicture(symbol, single: true),
    tooltip: 'Radical (key .)',
  );

  // Bonds

  static PopupButton bondOrder(BondOrder order) => (
    picture: BondPicture(order: order),
    tooltip: switch (order) {
      BondOrder.single => 'Single bond',
      BondOrder.double =>
        'Double bond (click again to put the second line on the other side)',
      BondOrder.triple => 'Triple bond',
      BondOrder.transitionState =>
        'Partial bond in a transition state, forming or breaking: dashed, '
            'without stereochemistry',
      BondOrder.hydrogenBond => 'Hydrogen bond: dotted',
    },
  );

  /// A double or triple bond with a dashed line, after the dashed
  /// transition-state bond, which is the single bond of the three.
  static PopupButton dashedBond(BondOrder order) => (
    picture: BondPicture(order: order, dashedLines: 1),
    tooltip: order == BondOrder.triple
        ? 'Triple bond with a dashed line, forming or breaking in a '
              'transition state (click again to dash the other outer line, '
              'then both, then all three)'
        : 'Double bond with a dashed line, forming or breaking in a '
              'transition state (click again to dash the other line)',
  );

  static const delocalisedBond = (
    picture: DelocalisedPicture(),
    tooltip:
        'Delocalised bond: part of a delocalised system (click again to '
        'return to a single or double bond)',
  );

  static PopupButton bondStereo(BondStereo stereo) => (
    picture: BondPicture(stereo: stereo),
    tooltip: switch (stereo) {
      BondStereo.wedge =>
        'Wedge, for stereochemistry: bond pointing towards you, from the '
            'stereocentre at its narrow end (click again to turn it around)',
      BondStereo.hash =>
        'Hash, for stereochemistry: bond pointing away from you, from the '
            'stereocentre at its narrow end (click again to turn it around)',
      BondStereo.wavy =>
        'Wavy bond, for stereochemistry: configuration unknown or mixed',
      BondStereo.unwedgedHash =>
        'Plain hashed bond, for depth or stereochemistry: back edge of a '
            'ring drawn in perspective, or a bond pointing away from you',
      BondStereo.bold =>
        'Bold bond, for depth without stereochemistry: front edge of a ring '
            'drawn in perspective',
      BondStereo.perspective =>
        'Perspective bond, for depth without stereochemistry: widens '
            'towards a bold front edge (click again to turn it around)',
      BondStereo.none || BondStereo.crossed => throw ArgumentError.value(
        stereo,
        'stereo',
        'not in the popup',
      ),
    },
  );

  static const bringToFront = (
    picture: CrossingPicture(inFront: true),
    tooltip: 'Bring to front',
  );

  static const moveToBack = (
    picture: CrossingPicture(inFront: false),
    tooltip: 'Move to back',
  );

  // Rings

  /// In logical pixels, as tall as the bond pictures are wide, so a ring
  /// reads clearly beside them.
  static const ringPictureSize = 22.0;

  static PopupButton saturate(int size) => (
    picture: RingPicture(RingTemplate(size), size: ringPictureSize),
    tooltip: 'Saturate',
  );

  static PopupButton unsaturate(int size) => (
    picture: RingPicture(
      RingTemplate(size, unsaturated: true),
      size: ringPictureSize,
    ),
    tooltip: 'Unsaturate (click again to rotate the double bonds)',
  );

  static PopupButton aromatise(int size) => (
    picture: RingPicture(
      RingTemplate(size),
      size: ringPictureSize,
      circled: true,
    ),
    tooltip:
        'Aromatise: adds alternating double bonds if needed, drawn as a '
        'circle',
  );

  // Arrows

  /// Mirror's ⟵|⟶, as the curve is mirrored to the other side.
  static const otherSide = (
    picture: CustomPaint(size: Size.square(20), painter: MirrorIconPainter()),
    tooltip: 'Other Side',
  );

  /// A fishhook with its barb below, as choosing it puts a fishhook's barb
  /// on the other side.
  static final otherBarb = (
    picture: ArrowPicture(
      ArrowKind.fishhook,
      width: BondPicture.size.width,
      otherBarb: true,
    ),
    tooltip: 'Other Barb: puts a fishhook\'s barb on the other side',
  );

  static const addPoint = (picture: AddPointPicture(), tooltip: 'Add Point');

  /// A reaction arrow without branches, with a branch going [out] for a
  /// product, one coming [into] it for a substrate, or both.
  static PopupButton branches({required bool out, required bool into}) => (
    picture: ArrowPicture.branches(
      width: BondPicture.size.width,
      out: out,
      into: into,
    ),
    tooltip: switch ((out, into)) {
      (false, false) => 'No branch',
      (true, false) => 'Branch out, for a product leaving',
      (false, true) => 'Branch in, for a substrate coming in',
      (true, true) => 'Branches in and out',
    },
  );

  /// The four branch pictures in the arrow's popup, in their order.
  static const branchChoices = [
    (out: false, into: false),
    (out: true, into: false),
    (out: false, into: true),
    (out: true, into: true),
  ];

  // Reaction cycles

  static const makeRound = (
    picture: CyclePicture(),
    tooltip:
        'Make Round: places its structures evenly on a circle, in the order '
        'of its arrows, which bend into arcs',
  );

  // Brackets

  static PopupButton bracket(BracketKind kind) => (
    picture: BracketPicture(kind),
    tooltip: switch (kind) {
      BracketKind.round => 'Round brackets',
      BracketKind.square => 'Square brackets',
      BracketKind.curly => 'Curly brackets',
    },
  );

  static const transitionState = (
    picture: BracketPicture(BracketKind.square, mark: transitionStateMark),
    tooltip:
        'Transition state: puts ‡ at the top corner (click again to take '
        'it away)',
  );

  /// Square brackets with the sign at their top corner, where the charge
  /// of what they enclose goes.
  static PopupButton bracketCharge({required bool positive}) {
    final sign = positive ? '+' : '−';
    return (
      picture: BracketPicture(BracketKind.square, mark: sign),
      tooltip: 'Charge $sign at the top corner (key $sign)',
    );
  }

  // Frames

  /// Material's ruler, the icon for measuring.
  static const frameSize = (
    picture: Icon(Icons.straighten, size: 20, color: Colors.black),
    tooltip: 'Size and margins…: exact width, height and margins',
  );

  static const cutAtPageEdge = (
    picture: FramePicture(
      width: 595.28,
      height: 841.89,
      margins: FrameMargins.all(PageSizes.wordMargin),
    ),
    tooltip: 'Cut at the page edge: exports take the whole page',
  );

  static const cutAtTextArea = (
    picture: FramePicture(
      width: 595.28,
      height: 841.89,
      margins: FrameMargins.all(PageSizes.wordMargin),
      cutAtTextArea: true,
    ),
    tooltip: 'Cut at the text area: exports take what\'s inside the margins',
  );

  /// Material's icon for turning by a right angle, as every program
  /// shows it.
  static const turnFrame = (
    picture: Icon(Icons.rotate_90_degrees_cw, size: 20, color: Colors.black),
    tooltip: 'Turn: portrait to landscape or back',
  );
}

/// What Help → Popup Buttons lists: Select and the trash can once, as most
/// popups have them, then each popup's own buttons in the popup's order.
/// Pictures that change with what they act on show a carbon atom and a
/// six-membered ring.
List<PopupButtonSection> popupButtonSections() => [
  (
    title: 'In most popups',
    buttons: [PopupButtons.select, PopupButtons.delete],
  ),
  (
    title: 'Atom',
    buttons: [
      PopupButtons.charge('C', positive: true),
      PopupButtons.charge('C', positive: false),
      PopupButtons.electronPair('C', lines: false),
      PopupButtons.radical('C'),
    ],
  ),
  (
    title: 'Bond',
    buttons: [
      PopupButtons.bondOrder(BondOrder.single),
      PopupButtons.bondOrder(BondOrder.double),
      PopupButtons.bondOrder(BondOrder.triple),
      PopupButtons.delocalisedBond,
      PopupButtons.bondOrder(BondOrder.transitionState),
      PopupButtons.dashedBond(BondOrder.double),
      PopupButtons.dashedBond(BondOrder.triple),
      PopupButtons.bondOrder(BondOrder.hydrogenBond),
      for (final stereo in const [
        BondStereo.wedge,
        BondStereo.hash,
        BondStereo.wavy,
        BondStereo.unwedgedHash,
        BondStereo.bold,
        BondStereo.perspective,
      ])
        PopupButtons.bondStereo(stereo),
      PopupButtons.bringToFront,
      PopupButtons.moveToBack,
    ],
  ),
  (
    title: 'Ring',
    buttons: [
      PopupButtons.saturate(6),
      PopupButtons.unsaturate(6),
      PopupButtons.aromatise(6),
    ],
  ),
  (
    title: 'Text',
    buttons: [
      PopupButtons.bold,
      PopupButtons.italic,
      PopupButtons.smallCaps,
      PopupButtons.subscript,
      PopupButtons.superscript,
      PopupButtons.autoFormat(on: true),
      PopupButtons.autoFormat(on: false),
      PopupButtons.addTextNumber,
      PopupButtons.addTextRomanNumber,
    ],
  ),
  (title: 'Formula caption', buttons: [PopupButtons.unlink]),
  (
    title: 'Arrow',
    buttons: [
      for (final kind in ArrowKind.values) PopupButtons.arrow(kind),
      for (final (:out, :into) in PopupButtons.branchChoices)
        PopupButtons.branches(out: out, into: into),
      PopupButtons.otherSide,
      PopupButtons.otherBarb,
      PopupButtons.addPoint,
    ],
  ),
  (title: 'Reaction cycle', buttons: [PopupButtons.makeRound]),
  (
    title: 'Brackets',
    buttons: [
      for (final kind in BracketKind.values) PopupButtons.bracket(kind),
      PopupButtons.transitionState,
      PopupButtons.bracketCharge(positive: true),
      PopupButtons.bracketCharge(positive: false),
    ],
  ),
  (
    title: 'Selection',
    buttons: [
      PopupButtons.copy,
      PopupButtons.cut,
      PopupButtons.saveAsTemplate,
      PopupButtons.saveAsGroup,
      PopupButtons.addNumber,
      PopupButtons.addRomanNumber,
      PopupButtons.addFormula,
      PopupButtons.delocalise,
      PopupButtons.addBrackets,
      PopupButtons.mirror,
      PopupButtons.group,
      PopupButtons.ungroup,
      for (final shown in ArrangePicture.values) PopupButtons.arrange(shown),
    ],
  ),
  (
    title: 'Frame',
    buttons: [
      PopupButtons.frameSize,
      PopupButtons.cutAtPageEdge,
      PopupButtons.cutAtTextArea,
      PopupButtons.turnFrame,
    ],
  ),
  (
    title: 'Empty canvas',
    buttons: [
      PopupButtons.paste,
      PopupButtons.text,
      PopupButtons.plus,
      PopupButtons.minus,
      for (final kind in ArrowKind.values)
        PopupButtons.arrow(kind, withKey: true),
    ],
  ),
];
