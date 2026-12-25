// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import 'copyable_area.dart';
import 'shortcut_keys.dart';

/// What can be done to one kind of thing, each entry being how it's done
/// and what it does. Kept in step with `docs/editor-reference.md`.
typedef HelpSection = ({String title, List<(String, String)> entries});

const List<HelpSection> helpSections = [
  (
    title: 'Atoms and bonds',
    entries: [
      ('Click empty canvas', 'Places a carbon atom.'),
      ('Click an atom', 'Draws a bond from it, carrying on a chain\'s zigzag.'),
      (
        'Drag from an atom',
        'Draws a bond in 15° steps, joining the atom it ends on. Dragging '
            'back onto the atom takes the bond away again. To move the '
            'structure instead, drag one of its bonds or the inside of a ring.',
      ),
      (
        'Click a bond',
        'Steps through single, double and triple. A wedge, hash or '
            'perspective bond turns around instead, and a delocalised bond, a '
            'transition-state bond, a bond with a dashed line or a hydrogen '
            'bond stays as it is.',
      ),
      ('Drag a bond', 'Moves its whole structure, snapping onto the drawing.'),
      (
        'Hold an atom or bond, then drag',
        'Moves only that atom or bond, stretching the bonds to it.',
      ),
      (
        'Right-click, or hold and let go',
        'On an atom, opens its popup with a field for typing its label, and '
            'charges, an electron pair, a radical and the trash can below '
            'it. On a bond, opens its popup with every kind of bond.',
      ),
      (
        'Drag the atom while its popup is open',
        'Moves only that atom, with what you typed so far, while the popup '
            'stays open; it snaps into place, or onto an atom, where you let '
            'go.',
      ),
      (
        'C, H, N, O, S, P, F, I, B or K',
        'Changes the atom under the pointer, or every selected atom, to that '
            'element.',
      ),
      ('L, R or X', 'Makes it Cl, an R group or a halogen X.'),
      (
        'Two letters quickly, such as N then A',
        'Makes the label they spell, as typed in its field: Na, Al, Ti, OH, '
            'Br, Me or Ph.',
      ),
      ('R then 1 to 9, or R then \'', 'Makes R¹ to R⁹, or R′.'),
      ('+ or − over an atom', 'Adds a positive or negative charge.'),
      (
        ': over an atom',
        'Adds an electron pair, placed in the open angles between the '
            'atom\'s bonds, as two dots, or as a line with Settings → '
            'Electron Pairs as Lines.',
      ),
      (
        '. over an atom',
        'Adds a radical electron as a single dot, placed like an electron '
            'pair; a second makes a triplet.',
      ),
      (
        'Drag a charge, electron pair or radical',
        'Moves it around its atom, snapping straight beside, above or '
            'below it. Beside a label of several letters, such as PPh₃ or '
            'MeOH, it moves round the whole label and snaps above and below '
            'each letter, an electron pair lying along the label.',
      ),
      (
        'Click, double-click or right-click a charge, electron pair or '
            'radical, or hold and let go',
        'Opens its popup, whose trash can takes it off; Delete does too.',
      ),
      (
        'Drag a charge, electron pair or radical back near where it first '
            'sat, or towards it from further out',
        'Snaps it there, so it\'s placed by itself again, such as inside '
            'the curve or circle of a delocalised charge; Shift turns '
            'snapping off, so it stays where it\'s dropped.',
      ),
      (
        'Delete or Backspace',
        'Deletes the atom, bond, charge, electron pair, radical electron, '
            'ring, text or arrow under the pointer.',
      ),
      (
        'Hold Delete and move the pointer',
        'Rubs out everything the pointer passes over.',
      ),
      (
        'Shift while drawing a bond',
        'Turns snapping off, so the bond points anywhere and only an atom '
            'right under the pointer joins.',
      ),
      (
        'Shift+drag a bond',
        'Moves its whole structure with snapping off, so it lands just '
            'where it\'s dropped.',
      ),
    ],
  ),
  (
    title: 'Placing freely',
    entries: [
      (
        'Shift while dragging',
        'Turns snapping off for whatever is drawn, moved, turned or '
            'stretched, so it lands just where it\'s let go. A hint at the '
            'bottom of the canvas says so during drags until Shift has been '
            'used a few times, and again when a drag seems to fight the '
            'snapping: wobbling in one spot, or dragged again after an undo.',
      ),
      (
        'Hold the hint, or touch the canvas with a second finger, while '
            'dragging on a touch screen',
        'Turns snapping off as Shift does, while the finger stays down. '
            'Dragged by touch or pen, the hint offers to be held, until this '
            'has been used a few times; on a laptop with a touch screen, the '
            'mouse\'s hint and the finger\'s are learned apart.',
      ),
    ],
  ),
  (
    title: 'Atom labels',
    entries: [
      (
        'Type a label',
        'Reads it as chemists write it, also in lower case: co2me becomes '
            'CO₂Me and nh4+ NH₄⁺. The field keeps what you typed, and the '
            'atom shows how it reads. Known groups such as OMe or Boc can be '
            'expanded into their atoms. On an atom without bonds, a whole '
            'molecule such as H₂, O₂, CO₂, H₂SO₄ or Et₂O is read as one, '
            'for reaction equations, and can be expanded too.',
      ),
      (
        'D, T, or a mass number before the symbol, such as 13C or 18OH',
        'Gives the isotope: D and T are deuterium and tritium, as are 2H '
            'and 3H, and 13C is drawn as ¹³C. Formulas take them too, such '
            'as CD₃, OD, ¹³CO₂Me, CDCl₃ or D₂O, and Expand draws the D '
            'atoms out. Exports, formulas and molar masses count them.',
      ),
      (
        '^ or _ in a label, such as R^2 or NR^1R^2',
        'Raises or lowers what comes after it, as in texts. Digits on the '
            'line are counts, as in CH3, so R2 is R₂, two R groups, while '
            'R^2 is R², the second R group, and R^2_2 or R2^2 two R² '
            'groups, the ² over the ₂. Both still have Add Definition, and '
            'at the end of a bond, Expand draws them out as two R groups, '
            'each on its own bond. They count as two bonds there, as in '
            'warnings and exports.',
      ),
      (
        'A metal in square brackets, such as [Pd^0] or [Pd^{II}]',
        'Makes [Pd⁰] or [Pdᴵᴵ], the metal with its ligands left out, as in '
            'catalytic cycles, with Pd on the atom and no warning. [M] is '
            'any metal. Add Definition says what it stands for, such as '
            '[Pd⁰] = Pd(PPh₃)₂.',
      ),
      (
        'A metal after its ligands, such as L_nPd^{(0)} or L2Pd(II)',
        'Makes LₙPd⁽⁰⁾ or L₂Pd(II), the metal with its ligands written as '
            'L, as in catalytic cycles, with Pd on the atom and no warning. '
            'Pd(0) and Pd^0 work too, and L alone is a ligand.',
      ),
      (
        'Braces in a label, such as {co}',
        'Keep what\'s in them as typed, drawn without the braces, where it '
            'would otherwise be read as a formula or get subscripts.',
      ),
      ('Enter, or click elsewhere', 'Applies the label.'),
      ('Esc', 'Applies the label too, as Enter does. Undo takes it back.'),
      (
        'Expand in the atom\'s popup',
        'Draws a group, such as CO₂Me, as its atoms.',
      ),
      (
        'Add Definition in the popup of R, X, Ar or other text',
        'Writes "R¹ =" below the drawing, with an attachment point for each '
            'of its bonds, to draw what R¹ stands for. Text ChemKova doesn\'t '
            'know, such as Pol, is defined the same way, which settles its '
            'warning.',
      ),
      (
        'Drag a definition\'s text, such as "R¹ = Me"',
        'Moves it with the fragments it defines, lining it up with the other '
            'definitions and its fragments into their places after it. Hold '
            'it first to move the text alone; dragged near any attachment '
            'point, it snaps before it, as Add Definition places it. Shift '
            'turns snapping off, so it\'s placed freely.',
      ),
      (
        'Drag a fragment near a definition',
        'Snaps it onto the definition\'s line and along it into place, '
            'after its text or its other fragments, from anywhere on the '
            'line.',
      ),
    ],
  ),
  (
    title: 'Bond popup',
    entries: [
      ('Double again', 'Moves the second line to the other side of the bond.'),
      ('Wedge or Hash again', 'Turns it around.'),
      (
        'Double or triple bond with a dashed line',
        'Draws one line dashed, as forming or breaking in a transition '
            'state; the dashed line is half a bond when hydrogens are '
            'filled in. Again dashes a double bond\'s other line, and a '
            'triple bond\'s other outer line, then both, then all three.',
      ),
      (
        'Delocalised picture',
        'Draws the bond, if it\'s conjugated, with a curve along it. '
            'Again, or choosing an order, draws it as its order says again.',
      ),
      (
        'Crossing picture',
        'Brings a bond that crosses others to the front, or sends it to the '
            'back.',
      ),
    ],
  ),
  (
    title: 'Rings and templates',
    entries: [
      (
        'A number key over empty canvas or a bond',
        'Places the template chosen for it at the pointer: at first the '
            'unsaturated ring of that size for 3 to 8, such as benzene for 6.',
      ),
      (
        'A number key over an atom',
        'Writes the group chosen for it as the atom\'s label: at first 1 OH, '
            '2 NH₂, 3 COOH, 4 CHO, 5 OMe, 6 Ph, 7 NO₂, 8 CN, 9 CF₃, 0 CO₂Me.',
      ),
      (
        'Settings → Number Keys…',
        'Chooses what each number key places, over empty canvas and over an '
            'atom.',
      ),
      (
        'Drag a template from the Templates panel',
        'Places it where it\'s dropped, fused onto a bond or sharing an atom '
            'when near one.',
      ),
      ('Click a template', 'Places it where there\'s room.'),
      (
        'Shift while placing',
        'Turns snapping off, so the template stays around the pointer, '
            'joining only atoms its corners land right on.',
      ),
      (
        'Click inside a ring',
        'Opens its popup: Saturate, Unsaturate, Aromatise and the trash '
            'can.',
      ),
      (
        'Unsaturate again in the ring\'s popup',
        'Moves the ring\'s double bonds round, such as to benzene\'s other '
            'Kekulé structure.',
      ),
      (
        'Aromatise in the ring\'s popup',
        'Makes the ring aromatic, with alternating double bonds if needed, '
            'and draws it with a circle; SMILES then writes it in lower case. '
            'A ring only aromatic as an ion, such as ferrocene\'s C₅H₅, gets a '
            'warning asking for its charge. Unsaturate shows the double bonds '
            'again.',
      ),
      ('Drag from inside a ring', 'Moves its whole structure.'),
      (
        'Hold inside a ring, then drag',
        'Moves only the ring, stretching the bonds to it.',
      ),
      (
        'Drag or click a template under Custom',
        'Places a drawing from the library\'s Templates folder: where it\'s '
            'dropped, snapping and merging as a dragged selection does, or '
            'where there\'s room.',
      ),
      (
        'Save as Template… in the File menu or the selection\'s popup',
        'Adds the drawing, or the selection, to the Templates panel, with a '
            'name and a section: Custom, or a subfolder of its own.',
      ),
      (
        'Drag a group from the panel\'s Groups tab onto an atom',
        'Gives the atom that label, as typing it would. Dropped on empty '
            'canvas, it goes there on its own.',
      ),
      (
        'Click a group in the panel\'s Groups tab',
        'Labels the selected atoms with it, or with nothing selected, places '
            'it on its own where there\'s room. Its tooltip shows what it '
            'stands for.',
      ),
      (
        'Save as Group… in the selection\'s popup',
        'Gives a part joined to the rest by one bond a label of your own, '
            'such as Fmoc, read like the groups ChemKova knows: typed into '
            'any atom, expanded, and exported as its atoms.',
      ),
      (
        'Add Custom Groups from Opened Drawings in Settings → Library…\'s '
            'Groups tab',
        'On, opening or pasting a drawing adds the custom groups it uses '
            'that you don\'t have yet, so groups spread through a team.',
      ),
      (
        'Choose… in a warning about a group from an opened drawing',
        'Shows your version and the drawing\'s side by side, then reads the '
            'label as yours, draws the drawing\'s atoms out, or makes the '
            'drawing\'s yours in all your drawings.',
      ),
      (
        'Settings → Library…',
        'Shows where templates, groups and saved frames are read from, or '
            'picks another folder, such as one a team shares. Renames custom '
            'templates, moves them to another section or deletes them, '
            'changes custom groups\' labels or deletes them, and renames or '
            'deletes saved frames, without a file manager; number keys '
            'follow them.',
      ),
      (
        'Drag the edge between the Templates panel and the canvas',
        'Makes the panel wider, or taller along the top or bottom, so more '
            'custom templates show at once. A double-click fits it to what it '
            'shows again.',
      ),
      (
        'Drag the Templates heading to an edge of the window',
        'Docks the panel there. Settings → Templates Panel does the same.',
      ),
      (
        'Click the small tab on the canvas\'s edge beside the Templates panel',
        'Hides the panel, so the canvas has the whole window. The tab stays '
            'at the window\'s edge and shows the panel again. Hidden under '
            'Settings → Templates Panel does the same.',
      ),
    ],
  ),
  (
    title: 'Selecting',
    entries: [
      (
        'Drag from empty canvas',
        'Selects atoms, texts and arrows inside the rectangle.',
      ),
      (
        'Shift+drag from inside a ring',
        'Adds what\'s inside the rectangle to the selection, as a drag from '
            'empty space does.',
      ),
      (
        'Shift+click',
        'Adds an atom, bond, text or arrow to the selection, or takes it '
            'out. While a whole structure is selected, an atom or bond of '
            'another with nothing selected yet adds all of it, so an ion '
            'pair drawn apart is selected in two clicks.',
      ),
      ('Shift+drag', 'Adds what\'s inside the rectangle to the selection.'),
      ('Ctrl+A', 'Selects everything.'),
      (
        'Dashed rectangle first in the popup of an atom, bond, ring, text, '
            'arrow or bracket',
        'Selects it, for the selection\'s popup; for brackets, what they '
            'enclose.',
      ),
      ('Click anywhere, or Esc', 'Clears the selection.'),
    ],
  ),
  (
    title: 'The selection',
    entries: [
      (
        'Drag it',
        'Moves it, snapping onto the drawing; atoms dropped onto atoms merge '
            'with them.',
      ),
      (
        'Shift while dragging',
        'Turns snapping off, so the selection lands just where it\'s '
            'dropped and merges with nothing.',
      ),
      ('Arrow keys', 'Nudge it by a point.'),
      (
        'Drag the curved arrow above it',
        'Turns it in 15° steps; Shift turns snapping off, so it turns '
            'freely.',
      ),
      (
        'Its popup',
        'Copying, saving, captions, delocalised bonds, brackets, '
            'mirroring, grouping, aligning and the trash can; Help → Popup '
            'Buttons names each picture.',
      ),
      (
        'Mirror in its popup (⟵|⟶)',
        'Reflects it left to right. A label whose bonds don\'t say which '
            'way round it reads, without bonds, with a bond straight up or '
            'down or with bonds on both sides, switches too: OH₂ to H₂O, '
            'OMe to MeO, LₙPd to PdLₙ, and a molecule of its own such as '
            'PPh₃ to Ph₃P, taking its electron pairs along. Select just the '
            'atom to switch its label alone.',
      ),
      (
        'Align pictures in its popup',
        'Line up what it touches by left edges, centres, right edges, tops, '
            'middles or bottoms. A group, a definition with its fragments, or '
            'brackets with what they enclose when it reaches beyond them, '
            'counts as one. With a frame selected, they line up with its '
            'text area instead, so one item is enough.',
      ),
      (
        'Distribute pictures in its popup',
        'Space three or more evenly across or down, the outermost staying '
            'where they are, each row (or column) on its own. Pluses and '
            'arrows between them count: the gaps either side of a plus '
            'match the rest, and arrows between the items come out equal, '
            'except that one with a wide text or reagent on it keeps the '
            'length it needs. With a frame selected, each row is spread '
            'across its text area, two items being enough: the gaps at the '
            'margins match the rest, and a reaction reaches from margin to '
            'margin.',
      ),
      (
        'Delocalised picture in its popup',
        'Draws the selected conjugated bonds with a curve, as in an '
            'allyl cation, an enolate or a carboxylate, or a whole aromatic '
            'ring with a circle. Again draws them as their orders say '
            'again.',
      ),
      ('Ctrl+C, Ctrl+X', 'Copy or cut it.'),
      (
        'Ctrl+G, or Group in its popup',
        'Joins the structures, texts and arrows it touches into a group, '
            'which then moves as one. Ctrl+Shift+G, or Ungroup, splits it '
            'again.',
      ),
      ('Delete or Backspace', 'Deletes it.'),
    ],
  ),
  (
    title: 'Empty canvas',
    entries: [
      (
        'Hold and let go, or right-click',
        'Opens a popup with Paste, Text, a plus, a minus and arrows. '
            'Held, a dot shows where; drag on to select instead.',
      ),
      (
        'Ctrl+V',
        'Pastes at the pointer, or in the middle of the view. Over an item '
            'or close to its right, the copy goes next to it in its row, and '
            'close below it, it\'s centred under it. Beside an arrow, a '
            'structure is written on it, and at its free end, it\'s joined. '
            'It\'s selected, to be dragged where it goes. Copied text, such as '
            'part of a text, becomes a new text, with its popup open.',
      ),
    ],
  ),
  (
    title: 'Texts',
    entries: [
      (
        'T',
        'Starts a text at the pointer, or edits the one under it, except '
            'over an atom.',
      ),
      (
        'Click, double-click or right-click a text, or hold and let go',
        'Edits it.',
      ),
      (
        'Drag a text',
        'Moves it. A caption moves alone: dropped elsewhere in its '
            'structure\'s captions it goes there, dropped away it\'s free, '
            'and with Shift it\'s free wherever it lands. A coefficient '
            'takes its structure along, with everything joined to it by '
            'pluses and arrows; Shift turns snapping off, so it all lands '
            'just where it\'s dropped.',
      ),
      (
        'Drag a caption level with another structure\'s caption',
        'Keeps the two on one line from then on; every caption on it '
            'highlights while you drag, and when you point at either. '
            'Captions of the same kind, such as numbers, formulas or '
            'equivalents, share lines by themselves; this is for when they '
            'don\'t. Dragging either of the two elsewhere undoes it.',
      ),
      (
        'Hold a text, then drag',
        'Moves only the text, such as a coefficient away from its '
            'structure or a definition\'s text away from its fragments.',
      ),
      (
        'Type in the field of a text\'s popup',
        'The field keeps what you typed, and the text above it shows how it '
            'reads. Editing the text again shows what was typed.',
      ),
      (
        'Drag the text above an open popup',
        'Moves it while the popup stays open, so you can go on typing. It '
            'snaps into place where you let go, as a dropped text does.',
      ),
      ('Shift+Enter', 'Starts a new line.'),
      ('Enter, Esc, or click elsewhere', 'Applies the text.'),
      ('Ctrl+B', 'Bold.'),
      ('Ctrl+I', 'Italic, as in in vivo.'),
      ('Ctrl+Shift+Q', 'Small capitals, as in ᴅ-glucose.'),
      (
        'Ctrl+#',
        'Subscript: writes _{ } around the selection, or at the caret to '
            'type in. Pressed again there, takes them away.',
      ),
      ('Ctrl++', 'Superscript, with ^{ }, in the same way.'),
      (
        'Type a formula in lower case, such as ch2oh',
        'Shows it in capitals with its counts lowered, as CH₂OH, as soon as '
            'it has a count, and reagents such as thf in theirs.',
      ),
      (
        'R2, R^1, 13C, NH4+ or Cu2+ in a text',
        'Read as on an atom: R₂ with a count and R¹ with ^, the mass '
            'number of ¹³C raised, and a count before a plus as part of the '
            'formula, NH₄⁺, or of the charge after a lone element, Cu²⁺.',
      ),
      (
        '- in a text',
        'A hyphen, as in n-BuLi or Ein- und Ausgang, never a charge: type '
            'Cl^- or SO4^{2-} for one. It becomes a minus sign '
            'before a number (−78 °C), at the start of a line (− NAD⁺) or '
            'as the whole text, '
            'an en dash between numbers or '
            'spaces (0–5 °C) or names (Diels–Alder), and an em dash between '
            'formulas, for a bond (C—H, CH₃—OH), or for two hyphens.',
      ),
      (
        '1/2 at the start of a line in a text',
        'Is drawn as a fraction, ¹⁄₂, as a coefficient '
            'such as the 1/2 of 1/2 O₂. Further into a line, as in '
            'hexane/EtOAc 10/1, it stays as typed.',
      ),
      (
        '^ or _ in a text, such as c^2 or H_2O',
        'Raises or lowers what comes after it, as LaTeX writes them, as c² '
            'or H₂O. Braces take more, spaces and punctuation included, as '
            'in e^-_{solv.}, and run to the end of the line until they\'re '
            'closed.',
      ),
      (
        'A subscript right after a superscript',
        'Goes under it, as the solv. of e⁻ in e^-_{solv.}',
      ),
      (
        '\\alpha, \\beta, \\Delta, … in a text or label',
        'Is drawn as the Greek letter, such as α, β or Δ, as LaTeX writes '
            'them. The field keeps the command.',
      ),
      (
        '\\ddagger or \\dagger in a text or label',
        'Is drawn as ‡ or †, as LaTeX writes them, such as ‡ for a transition '
            'state or ΔG‡.',
      ),
      (
        'Braces in a text, such as {SN2} or {thf}',
        'Turn auto-formatting off for what\'s in them, which is drawn as '
            'typed, without the braces. Right after ^ or _ they say what\'s '
            'raised or lowered instead, so x^{{ab}} raises ab as typed.',
      ),
      (
        'co2 in a text\'s popup',
        'Writes those braces around the selection, or around the whole '
            'text when nothing is selected. It\'s marked where they are, and '
            'takes them away again.',
      ),
      (
        'Drop a text under a structure',
        'Makes it the structure\'s caption, which moves with it.',
      ),
      (
        'Type or drop a number just left of a structure or text',
        'Makes it a coefficient, such as the 2 of 2 H₂O or 2 NADH: it '
            'stands a word space before what it belongs to, level with '
            'it, and moves with it. 2, ½, 3/2 and 0.5 all count.',
      ),
      (
        'Drop a text beside an arrow',
        'Puts it on the arrow, as reagents or conditions.',
      ),
      (
        'Drop a structure beside an arrow',
        'Puts it on the arrow as a reagent, centred on the arrow and '
            'stacked with its texts, so H₂O can be drawn rather than '
            'written; the arrow grows to fit it, and its captions come '
            'along. This works beside an arrow with a free end too; only a '
            'structure dropped across the arrow\'s line near a free end '
            'joins that end instead. Dragged away, the structure is free '
            'again; Shift keeps it free.',
      ),
      (
        'Shift while dropping a text',
        'Turns snapping off, so it joins nothing and stays free.',
      ),
      (
        '+ over empty canvas, or the + in its popup',
        'Places a plus, as in A + B → C, joined to the structures or texts '
            'on either side, side by side, above each other or slanting, so '
            'it stays halfway between them as they move.',
      ),
      (
        '− over empty canvas, or the − in its popup',
        'Places a minus, which marks a reagent an arrow removes, as in '
            '− H₂O above it. Dropped before a structure or text on an '
            'arrow, a − or + becomes its sign; a minus elsewhere stays free.',
      ),
      (
        'Drop a + or − before a reagent on an arrow',
        'Makes it the reagent\'s sign, + for what\'s added along the arrow '
            'and − for what\'s removed, standing before it and moving with '
            'it, highlighted as you go. Dragged away it\'s free again, and '
            'it\'s deleted with the reagent.',
      ),
      (
        'Place a + or − beside an arrow, then the reagent after it',
        'A sign beside an arrow with nothing after it yet stands on the '
            'arrow alone, centred and moving with it. The structure or text '
            'placed or typed right after it then takes it as its sign.',
      ),
      (
        'Drag a plus',
        'Moves what it joins and everything joined to that by other '
            'pluses, as all of a + b + c. Arrows joined to them stay put at '
            'their other end, stretching and turning to stay joined. Shift '
            'turns snapping off, so it all lands just where it\'s dropped. '
            'A plus joining nothing moves alone, as when held first.',
      ),
      (
        'Hold a plus, then drag',
        'Moves only the plus, joining it to what\'s beside it where it\'s '
            'dropped, highlighted as you go; round an atom or text it stands '
            'at any angle, snapping level, upright or at 45° near them, and '
            'level with a tall structure\'s middle. Dragged away it\'s '
            'free, and Shift turns snapping off, so it joins nothing.',
      ),
      (
        'Drag a structure or text a plus joins',
        'Snaps it level, or at a 15° step, with the item on the plus\'s '
            'other side, and as far from the plus as the reaction\'s other '
            'pluses are from theirs. With an arrow from the plus, it also '
            'snaps where the plus, halfway between, puts the arrow upright, '
            'level or at a 15° step. Shift turns snapping off.',
      ),
      (
        'Drag a structure or text up to a plus',
        'Snaps it onto the plus\'s line, as far from it as the item on its '
            'other side, and joins it, if nothing is on that side yet, '
            'highlighting the plus; Shift turns snapping off, so it joins '
            'nothing. A plus carried along by what it joins, or in the '
            'selection, joins what it comes up to the same way.',
      ),
      (
        'Click beside a plus or an arrow\'s free end',
        'Places an atom there, joined to it, as is anything pasted or '
            'drawn there.',
      ),
      (
        'Click, double-click or right-click a plus or minus, or hold and '
            'let go',
        'Opens its popup, to select or delete it.',
      ),
      (
        'Number picture in the selection\'s popup (a bold 1)',
        'Adds a bold compound number under the structure, or under a '
            'selected text such as NADH: the number of the same compound '
            'elsewhere in the drawing, or the next free one.',
      ),
      (
        'Number picture in a text\'s popup (a bold 1)',
        'Adds a compound number under the text, such as a reagent too large '
            'to draw. Texts with the same name, without a + or − or how '
            'many in front, as in + 2 NADH, get the same number, and a text '
            'that writes what\'s drawn, such as H⁺ or H₂O, gets the '
            'structure\'s.',
      ),
      (
        'Roman number picture in the selection\'s or a text\'s popup (a bold '
            'I)',
        'Adds a Roman number, as for intermediates in a cycle: I, II, III, '
            'counted apart from 1, 2, 3, so both can share a figure.',
      ),
      (
        'Type a number under a text',
        'Makes it the text\'s compound number, which moves with it, a Roman '
            'numeral such as IV too.',
      ),
      (
        'Point at a compound number and type up to three digits',
        'Changes it to that number, written as a Roman numeral on a Roman '
            'number, so 13 makes it XIII. Digits typed within a second of '
            'each other make one number, such as 12; after a pause, they '
            'start a new one.',
      ),
      (
        'Formula picture in the selection\'s popup (C₃H₈)',
        'Adds the formula and molar mass under the structure, updated as it '
            'changes.',
      ),
    ],
  ),
  (
    title: 'Arrows',
    entries: [
      (
        'Right-click empty canvas, or hold and let go, then an arrow in its '
            'popup',
        'Places it there, joined to the structures or texts on either side, '
            'at any angle, so it snaps between them, or turned away from or '
            'towards the one nearest it, as a plus would join them: across '
            'beside it, down above or below it. Beside '
            'a selected structure or text, it joins everything selected as '
            'one, such as an ion pair drawn apart.',
      ),
      (
        'A over empty canvas',
        'Places a reaction arrow at the pointer the same way. Where it '
            'would land exactly on an arrow already there, it goes right at '
            'the pointer instead, parallel to that one and joining nothing.',
      ),
      (
        'A again in the same place',
        'Moves the arrow A just placed right to the pointer, when joining '
            'put it somewhere else, keeping its direction and joining '
            'nothing.',
      ),
      (
        'A over a plus',
        'Starts a reaction arrow leaving the plus, as from the + between '
            'two starting materials that react together: down from their '
            'row, or right from a column, its head free to drag where it '
            'goes.',
      ),
      (
        'A over a bond, electron pair, radical electron, charge or atom',
        'Starts a mechanism arrow there, anchored to it, with its head free '
            'beside it to drag where the electrons go: a fishhook from a '
            'radical electron, otherwise a full-headed arrow. Over an atom '
            'it comes after a moment, unless a second letter, as the L of '
            'Al, makes that label instead.',
      ),
      (
        'A again over where the electrons go',
        'Anchors the head of the arrow A just started there, as dropping it '
            'would: on a bond, an atom, an electron pair, a radical '
            'electron, a charge, or between two atoms where a bond would '
            'form. Until then its head is free; anything else changing the '
            'drawing first leaves it so, while Ctrl+Z after the wrong part '
            'frees it again for the right one.',
      ),
      (
        'Type a text of just ->, <-, <->, <=>, => or <=',
        'Makes it that arrow, placed the same way: → or ←, ↔ for '
            'resonance, ⇌ for equilibrium, ⇒ or ⇐ for retrosynthesis, as a '
            'text of just + is a plus.',
      ),
      (
        'Drag an arrow',
        'Moves its whole reaction while it joins something, so it all stays '
            'joined, and a mechanism arrow the structures it\'s anchored '
            'to; Shift turns snapping off, so it all lands just where '
            'it\'s dropped. An arrow joining nothing moves alone, as when '
            'held first.',
      ),
      (
        'Hold an arrow, then drag, or drag it while it\'s all that\'s '
            'selected',
        'Moves only the arrow, joining and turning it to what\'s around it '
            'as you go, as a plus does, at any angle round an atom or text, '
            'snapping level, upright or at 45° near them, and level with a '
            'tall structure\'s middle, or anchoring its ends to the parts '
            'of structures they\'re dropped on; its branches join what '
            'their free ends are dropped at. Shift turns snapping off, so '
            'it moves as it is, curve and all, and joins and anchors '
            'nothing.',
      ),
      (
        'Drag an arrow\'s end',
        'Stretches and turns it in 15° steps, joining what it ends up '
            'pointing at, while the other end keeps what it joins, or stays '
            'free; Shift '
            'turns snapping off, so it turns freely and that end joins '
            'nothing. '
            'Dropped beside a selected structure or text, it joins '
            'everything selected as one, such as an ion pair drawn apart, '
            'and runs from the middle of them all; the selection stays, '
            'showing what the end joins. With its popup open, an end '
            'beside an atom or electron pair is grabbed before them.',
      ),
      (
        'Drag an arrow\'s end up to a plus, or place an arrow beside one',
        'Joins the plus, as an arrow leaving the + between two starting '
            'materials says they react together: it stands the reaction\'s '
            'gap from the plus and follows it as they move. An arrow placed '
            'or dropped between the pluses of two rows, A + B over C + D, '
            'joins both pluses, even where the structures are nearer, and '
            'one placed below the plus between two items, with A or the '
            'popup, leaves that plus.',
      ),
      (
        'Drag an arrow\'s end onto an atom, bond, electron pair, radical '
            'electron or charge',
        'Anchors it there, as electron-pushing arrows in mechanisms are '
            'drawn: it follows that part, and ChemKova curves it, leaving a '
            'pair or charge outward and arriving at an atom or bond from '
            'its side. Dropped between the atom its electrons come from '
            'and another, its head anchors where a new bond forms. The '
            'parts it would anchor to light up while it\'s dragged; Shift '
            'anchors nothing. Dropped in the open beside another structure '
            'or text, the other end joins it whole and follows it.',
      ),
      (
        'Drag the filled handle at the end of a thin line from an arrow\'s '
            'end, with its popup open',
        'Curves it: the line is the tangent the arrow leaves its tail or '
            'arrives at its head along, and the further out the handle, the '
            'further the curve keeps that way before it bends. Both ends '
            'stay. An end anchored to a part of a structure turns about '
            'it, moving round it to where the tangent now leaves or '
            'arrives, and snaps square to its bond, or to the bond it '
            'forms, along its electron pair or radical electron, at an '
            'atom or charge level or upright, or back to the curve '
            'ChemKova gives it. Elsewhere, '
            'near level or upright on the page, it snaps there; back near '
            'the line between the ends, that end is straight again, near '
            'the other end\'s angle, mirrored, the curve is an even arc, '
            'and near the length that makes one, the tangent goes back to '
            'it; Shift turns snapping off.',
      ),
      (
        'Drag the small + beside an arrow\'s end handle, with its popup '
            'open, to a structure or text',
        'Joins it to that end too, as one with what the end joins already, '
            'such as the second half of an ion pair drawn apart; the arrow '
            'then runs from the middle of them all. The + shows only at an '
            'end that joins something.',
      ),
      (
        'Drag the small handle at the middle of one of several items an '
            'arrow\'s end joins, with its popup open',
        'Swaps that item for the structure or text it\'s dropped on, or '
            'takes it off the end when dropped on empty canvas.',
      ),
      (
        'Other Side in an arrow\'s popup (⟵|⟶, as for Mirror)',
        'Curves it round the other side of the line between its ends, such '
            'as to the right of a C=O instead of the left, the way ChemKova '
            'curves an arrow anchored to parts of structures included. Its '
            'branches go to the other side too, taking what they join with '
            'them.',
      ),
      (
        'The arrow\'s own kind again in its popup',
        'Points it the other way along the same curve, as choosing a double '
            'bond again moves its second line: its ends swap what they join '
            'or are anchored to, so an arrow from a lone pair arrives at it '
            'instead, and a branch going out comes in instead. A resonance '
            'arrow, the same either way, and an arrow whose head sits where '
            'a bond forms stay as they are.',
      ),
      (
        'Add Point in an arrow\'s popup (the curve with a square and a +)',
        'Adds a point halfway along the curve, shown as a square, without '
            'changing it. Dragged near the curve, the square slides along '
            'it, keeping its shape; pulled further off, it reshapes the '
            'curve through it, and Shift always does. The handles on its '
            'own tangent turn the curve through it and set how far it keeps '
            'that way on either side, snapping to as long as the other '
            'side.',
      ),
      (
        'Branch pictures in a reaction arrow\'s popup (no branch, a branch '
            'out, a branch in, and both)',
        'Gives it a branch for a product leaving, with a head of its own, '
            'or for a substrate coming in, as in catalytic cycles, sweeping '
            'off the middle of its curve on the outside of its bulge, or '
            'above a straight one, which Other Side mirrors. Other kinds of '
            'arrow have none, and turning a branched arrow into one drops '
            'them.',
      ),
      (
        'Drag the round handle on a branch\'s free end',
        'Moves that end in 15° steps from where the branch leaves the '
            'arrow, an arc staying an arc; Shift turns snapping off.',
      ),
      (
        'Drag a branch\'s free end up beside a structure or text, or drop '
            'one beyond it',
        'Joins it, as a substrate coming in or a product leaving: the '
            'free end comes to it, a gap from it, and follows it wherever '
            'it\'s moved, the branch stretching and turning to reach it, '
            'as an arrow\'s ends do. Turning the filled handle at the free '
            'end, with the arrow\'s popup open, has it arrive from another '
            'side. Shift joins nothing.',
      ),
      (
        'Slide a point on an arrow past where a branch leaves it, with the '
            'arrow\'s popup open',
        'Moves the point onto the branch while the pointer is nearer the '
            'branch than the arrow, to curve the branch through it as the '
            'arrow\'s points do; nearer the arrow again, it goes back onto '
            'the arrow. Both keep their shape.',
      ),
      (
        'Drag the diamond on a branch, with the arrow\'s popup open',
        'Slides where the branch leaves or joins the arrow along its '
            'curve, snapping to the middle, so a product can leave above '
            'where a substrate comes in; Shift turns snapping off. The '
            'filled handle at the branch\'s free end curves it as an '
            'arrow\'s ends do.',
      ),
      (
        'Click or right-click a point on an arrow, or hold and let go, with '
            'the arrow\'s popup open',
        'Opens its popup, whose trash can takes the point off; Delete '
            'does too.',
      ),
      (
        'Fishhook arrow in the popup of empty canvas',
        'Moves one electron in a mechanism; curve it, as any arrow, by the '
            'handles at its ends with its popup open.',
      ),
      (
        'Other Barb in a fishhook\'s popup (a fishhook with its barb below)',
        'Puts its barb on the other side.',
      ),
      (
        'Click or right-click an arrow, or hold and let go',
        'Opens its popup, to change its kind, branch or curve it, add '
            'points to it or delete it.',
      ),
      (
        'Put an arrow between two structures or texts',
        'Joins them: it stays between them as they move, and one moved '
            'near level with the other lines up with it.',
      ),
      (
        'Select an arrow between two structures or texts, then turn it '
            'more than a quarter turn or Mirror it',
        'Flips it, so it points from the second back to the first.',
      ),
      (
        'Drag a structure or text up to an arrow\'s free end',
        'Snaps it onto the arrow\'s line, where the arrow keeps its length, '
            'and joins it there, highlighting the arrow; Shift turns '
            'snapping off, so it joins nothing. An arrow carried along by '
            'what it joins, or in the selection, joins what its free end '
            'comes up to the same way.',
      ),
      (
        'Type a text beyond an arrow\'s free end or a plus\'s free side',
        'Joins it there, as a dragged text does, and once typed snaps it '
            'onto the line at the reaction\'s gap.',
      ),
      (
        'Drag a selection holding pluses or arrows into a reaction',
        'Spaces the items inside it to the reaction\'s gap as soon as it '
            'would join, so both match; Shift turns snapping off, so it '
            'keeps its own spacing.',
      ),
      (
        'Shift while dropping an arrow',
        'Turns snapping off, so it joins nothing.',
      ),
    ],
  ),
  (
    title: 'Reaction cycles',
    entries: [
      (
        'Join structures or texts with reaction or equilibrium arrows, one '
            'to the next and back to the first, all the same way round',
        'Makes a cycle, such as a catalytic cycle; its arrows stay '
            'ordinary arrows.',
      ),
      (
        'Point inside a cycle, along its arrows and structures',
        'Highlights the whole cycle. Its middle and its outside stay empty '
            'canvas.',
      ),
      (
        'Click or right-click there, or hold and let go',
        'Opens the cycle\'s popup, to select it or make it round.',
      ),
      (
        'Make Round in a cycle\'s popup (a circle of arrows)',
        'Places its structures and texts evenly on a circle, in the order '
            'of its arrows, and makes the arrows arcs of that circle between '
            'them, in one undo step. What belongs to them follows.',
      ),
      (
        'Drag the round handle on a round cycle\'s circle, beside where '
            'its popup was opened',
        'Makes the circle larger or smaller, its structures and texts '
            'keeping their places round it, evenly spaced, and the arcs '
            'following, never so small that they get too short.',
      ),
      (
        'Move a structure joined by an arc',
        'Keeps the arc as curved as it was, with its ends on the circle '
            'through the middles of what it joins.',
      ),
      (
        'Drag a structure or text of a round cycle near its circle',
        'Snaps it onto the circle, and into its place there, evenly spaced '
            'from the others. Shift turns snapping off.',
      ),
    ],
  ),
  (
    title: 'Brackets',
    entries: [
      (
        'Brackets picture in the selection\'s popup',
        'Puts square brackets around it, which follow what they enclose as '
            'it moves and changes; clicking again makes them round, then '
            'curly, then square again.',
      ),
      (
        'Click or right-click a bracket, or hold and let go',
        'Opens its popup, to make the brackets round, square or curly, mark '
            'what they enclose as a transition state with ‡, give it a '
            'charge, or delete them, leaving what they enclose.',
      ),
      (
        '+ or − over a bracket, or with its popup open',
        'Adds a positive or negative charge at its top right corner, after '
            'a ‡ there: −, then 2−, and back to none.',
      ),
      ('Drag a bracket, held first or not', 'Moves what it encloses.'),
      (
        'Type or drop text beside a bracket\'s top or bottom right corner',
        'Puts it there, such as a charge or the n of a repeating unit, '
            'after what stands there already, such as a ‡; a + or − there '
            'is drawn as an atom\'s charge is. Shift turns snapping off, so '
            'it stays free.',
      ),
    ],
  ),
  (
    title: 'Frames',
    entries: [
      (
        'File → Add Frame',
        'Puts a page around the selection, or else around the drawing, '
            'its text area\'s top left corner at theirs, and brings it '
            'into view: A4 in Word, an A4 page with Word\'s margins of '
            '2.54 cm, a bare A4 page, or one of your saved frames, by '
            'name. Custom Frame…, below the line, opens the Frame Size '
            'dialog on a new frame instead. What reaches past the right or '
            'bottom edge is what wouldn\'t fit beside the text. The solid '
            'edge is where exports cut, the dashed one a guide.',
      ),
      (
        'Only frames in Export As',
        'Cuts Copy image, PDFs and images at the frames\' solid edges '
            'instead of taking the whole drawing: a PDF page per frame, a '
            'numbered image file per frame, and the first frame for Copy '
            'image. Greyed out while the drawing has no frame.',
      ),
      (
        'Click or right-click a frame\'s edge, or hold and let go',
        'Opens its popup: Select, the ruler for the Frame Size dialog, '
            'whether exports cut at the page edge or the text area, Turn, '
            'and the trash can.',
      ),
      (
        'Ruler in a frame\'s popup, or File → Add Frame → Custom Frame…',
        'Opens the Frame Size dialog for exact numbers: width and height '
            'in mm, cm, inches or points, the named sizes, portrait or '
            'landscape, the margins with Word\'s presets, and where '
            'exports cut. Every change shows on the canvas at once; the '
            'dialog can be dragged aside by its title, and Cancel puts the '
            'frame back.',
      ),
      (
        'Save as Preset… in the Frame Size dialog',
        'Keeps the frame\'s size, margins, cutting edge and unit in the '
            'library under a name, so File → Add Frame offers it in every '
            'window, as it offers A4 in Word. The Library\'s Frames tab '
            'renames and deletes saved frames.',
      ),
      (
        'Drag a frame\'s dashed margin line',
        'Moves that margin, snapping to none, Word\'s Narrow, Moderate and '
            'Normal, 2 cm, 3 cm and the opposite margin unless Shift is '
            'held. A readout beside the line shows it in the frame\'s unit, '
            'as one beside each moving edge shows the width or height, '
            'with the page size it belongs to, while an edge is dragged.',
      ),
      (
        'Drag a frame\'s edge',
        'Moves the frame alone, over the drawing. To move it with what it '
            'holds, Select it in its popup and drag the selection.',
      ),
      (
        'Drag a handle at a corner or edge',
        'Resizes the frame, each side snapping to the widths and heights '
            'of A1 to A8 and Letter unless Shift is held. The handles show '
            'while the pointer is over the frame, while its popup is open '
            'and while it\'s selected.',
      ),
      (
        'Select in a frame\'s popup',
        'Selects the frame with what it holds; a rectangle around a frame '
            'or Shift+click on its edge selects it too. It moves with the '
            'selection and stays put when the selection is turned, and '
            'Align and Distribute in the selection\'s popup work against '
            'its text area.',
      ),
      (
        'Delete over a frame\'s edge',
        'Deletes the frame, leaving what it holds.',
      ),
    ],
  ),
  (
    title: 'The view',
    entries: [
      ('Mouse wheel', 'Scrolls up and down, or sideways with Shift.'),
      ('Ctrl+wheel', 'Zooms around the pointer.'),
      (
        'Ctrl++ or Ctrl+−',
        'Zoom in or out, around the pointer while it\'s over the drawing.',
      ),
      ('Drag with the middle mouse button', 'Moves the view.'),
      ('Two fingers on a touchpad', 'Move and zoom the view.'),
      ('Arrow keys', 'Move the view while nothing is selected.'),
      (
        'Fit, at the top right of the canvas',
        'Shows the whole drawing, zooming out only if it doesn\'t fit.',
      ),
      ('Resize the window', 'Fits the drawing into it, as Fit does.'),
      (
        '− and +, and the arrows below them',
        'Zoom, and move the view, without a keyboard.',
      ),
      (
        'Click the zoom percentage',
        'Type a zoom, such as 150, and press Enter; Escape keeps the old one. '
            '100% is the usual size for drawing, and 50% is print size.',
      ),
      (
        'The red dot after the bell, or Settings → Presenting and Recording…',
        'Opens the Presenting and Recording panel, which sets up this '
            'window\'s presentations and recordings: the shape, a caption, '
            'where the key caps show, the pointer\'s halo, the resolution, '
            'hiding the Templates panel and the end card. It stays open '
            'while you edit the drawing, and closes with Esc, the ×, Record '
            'or another click on the dot. The setup is kept with the window '
            'and copied to a new window.',
      ),
      (
        'Apply Without Recording, in that panel',
        'For lectures, or to arrange the drawing before a take: shows '
            'everything a recording shows, without recording. The window '
            'takes the shape, as tall as the screen allows, the caption '
            'shows above the canvas, the keys show as they\'re pressed, such '
            'as Ctrl+Z, letters typed together, such as Br, drags, and keys '
            'held during a click or drag, such as Shift + drag, but not '
            'what\'s typed into a text field, and a green halo follows the '
            'pointer with a ring at each click. Resizing the window by hand '
            'sets the shape to As It Is. Turning it off gives the window '
            'back its place. Exports never show any of it.',
      ),
      (
        'Ctrl+Shift+R, or Record in that panel',
        'Records the window as a video with the panel\'s setup: after a '
            'countdown of 3 seconds, until Ctrl+Shift+R, Esc or the stop '
            'button; Esc also cancels the countdown. Ctrl+Shift+R closes the '
            'menus and the panel first. The video ends before whatever '
            'stopped it, so it doesn\'t close on Ctrl and Shift or a click on '
            'the button, and the pointer, the halo and the key caps fade out '
            'at its end, so it ends on the drawing alone. Then asks where to '
            'save it; cancelling that asks whether to discard it. The button '
            'and the countdown aren\'t in the video, the mouse pointer is '
            'drawn into it with the shape it had, and pauses longer than 0.7 '
            'seconds are shortened, so you can stop and think. It\'s saved '
            'as an MP4 video, on Linux through ffmpeg, or without it as a '
            'folder of numbered PNG pictures.',
      ),
      (
        'Shape, in that panel',
        'The shape of recordings: As It Is, 9:16 (for YouTube Shorts), 1:1 '
            'or 16:9, which the window takes from the countdown to the end '
            'of the take, or while Apply Without Recording is on. A 9:16 '
            'window keeps the menus, the Templates panel and the key caps a '
            'little away from its sides, which phones cut off. Frame lists '
            'the drawing\'s frames by name: choosing one records only that '
            'frame, in its shape, following it as the view moves or zooms. '
            'While counting down and recording, a red border shows what\'s '
            'recorded, around the frame or the window; videos don\'t show '
            'it.',
      ),
      (
        'Above the Title and Title, in that panel',
        'A caption at the top of the canvas for clips, with an optional '
            'grey line above the title, such as Aspirin scheme · 4/10. '
            'Shift+Enter starts a new line in the title. Set it before '
            'zooming, as it makes the canvas smaller. While recording, Fit, '
            'the zoom and the arrows are hidden so they don\'t cover it; '
            'Ctrl+scroll still zooms.',
      ),
      ('Click the caption', 'Opens the Presenting and Recording panel.'),
      (
        'Key Caps Position and Pointer Halo, in that panel',
        'Where the keys show: in a corner of the canvas or halfway down its '
            'left or right side, or Off. Pointer Halo turns the green halo '
            'and the click rings on or off. Both show by default.',
      ),
      (
        'Resolution, in that panel',
        'How large recordings are, by their shorter side: 1080p (the '
            'default), 1440p or 2160p (4K). They\'re drawn at that size, so '
            'a larger one is sharper, but takes longer to save and makes a '
            'larger file.',
      ),
      (
        'End Card, in that panel',
        'Ends 9:16 recordings on a card: the finished drawing shows on its '
            'own for a second, then a white band fades in across its lower '
            'third for 2 seconds, holding the ChemKova icon, what ChemKova is '
            'and chemkova.com. On at first.',
      ),
    ],
  ),
  (
    title: 'Files and history',
    entries: [
      ('Ctrl+N', 'New drawing.'),
      (
        'Ctrl+Shift+N, or File → New Window',
        'Opens another ChemKova window, as starting ChemKova again does.',
      ),
      ('Ctrl+O', 'Opens a drawing or molfile.'),
      ('Ctrl+S', 'Saves.'),
      ('Ctrl+Shift+S', 'Saves under another name.'),
      (
        'Ctrl+E',
        'Export As: images, PDF, SMILES and molfiles. Above each kind, an '
            'orange card says how they\'ll differ from the drawing. Below '
            'them, a transparent or white background, and the entire '
            'drawing or only its frames.',
      ),
      (
        'Settings → Show Drawing Warnings',
        'Shows likely mistakes, such as an atom with too many bonds or a '
            'wedge that marks no stereocentre, in orange on the canvas and '
            'in the bar below it.',
      ),
      (
        'Settings → Show Export Warnings on the Canvas',
        'Shows there too where SMILES and molfiles will differ from the '
            'drawing, such as free text written as *. Off, only Export As '
            'lists them.',
      ),
      (
        'Draw somewhere else, press Esc or pause',
        'Shows the warnings that wait: a mistake drawing on could fix, '
            'such as a wedge at an atom with only two bonds or CH₂ at the '
            'end of a chain, waits while you draw on there, so it doesn\'t '
            'flash up with every bond. It shows once you draw elsewhere, '
            'press Esc, save, copy, open Export As or pause for a few '
            'seconds. Mistakes drawing on can\'t fix, such as too many '
            'bonds, show at once.',
      ),
      (
        'Turn off in the bar below the canvas',
        'Turns off the kind of warnings listed, or asks: either kind, or '
            'both. Turn on brings them back, asking the same when both are '
            'off.',
      ),
      ('Ctrl+Z', 'Undo.'),
      ('Ctrl+Y or Ctrl+Shift+Z', 'Redo.'),
      (
        'The bell beside redo',
        'Lists notices, such as a new version being out. Green with a dot '
            'when something is new, crossed out when ChemKova couldn\'t '
            'check or Settings → Check for New Versions is off.',
      ),
      (
        'Esc while dragging',
        'Drops what\'s being dragged, leaving the drawing as it was.',
      ),
    ],
  ),
];

/// The sections, keeping only the entries with every word of [query] in
/// them, or a whole section whose title has them.
List<HelpSection> matchingHelp(String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+'))
    ..removeWhere((word) => word.isEmpty);
  bool matches(String text) {
    final lower = text.toLowerCase();
    return words.every(lower.contains);
  }

  return [
    for (final section in helpSections)
      if (matches(section.title))
        section
      else if ([
            for (final entry in section.entries)
              if (matches(keyNames('${entry.$1} ${entry.$2}'))) entry,
          ]
          case final entries when entries.isNotEmpty)
        (title: section.title, entries: entries),
  ];
}

/// Lists every way to work with ChemKova, with a search field above, as
/// the list is long. Sections start closed, so the headings give an
/// overview; a search opens every section it finds something in. The rule
/// behind it all stands above the list in one sentence ([HelpDialog.rule]).
class HelpDialog extends StatefulWidget {
  const HelpDialog({super.key});

  static const title = 'How to Do What?';

  static const rule =
      'Dragging an atom draws, dragging anything else moves what it grabs, '
      'holding first moves just that piece, and dragging from empty space '
      'selects.';

  @override
  State<HelpDialog> createState() => _HelpDialogState();
}

class _HelpDialogState extends State<HelpDialog> {
  final _scroll = ScrollController();
  var _query = '';
  var _open = <String>{};

  static const _maxWidth = 640.0;
  static const _howWidth = 210.0;

  /// Below this, how goes above what, as two columns would be too narrow.
  static const _minTwoColumnWidth = 480.0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The dialog's insets of 40 on each side, and some room to spare.
    final available = MediaQuery.sizeOf(context).width - 112;
    final width = available < _maxWidth ? available : _maxWidth;
    final twoColumns = width >= _minTwoColumnWidth;
    final sections = matchingHelp(_query);
    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.fromLTRB(40, 48, 40, 24),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
              child: CopyableArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      HelpDialog.title,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(HelpDialog.rule, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                autofocus: true,
                onChanged: (query) {
                  setState(() {
                    _query = query;
                    _open = query.trim().isEmpty
                        ? {}
                        : {
                            for (final section in matchingHelp(query))
                              section.title,
                          };
                  });
                  if (_scroll.hasClients) _scroll.jumpTo(0);
                },
                decoration: const InputDecoration(
                  labelText: 'Search',
                  hintText: 'Such as wedge, rotate or zoom',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            Flexible(
              child: Scrollbar(
                controller: _scroll,
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context)
                      .copyWith(scrollbars: false),
                  child: SingleChildScrollView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                    child: CopyableArea(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (sections.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Text('Nothing matches “$_query”.'),
                            ),
                          for (final section in sections) ...[
                            _HelpHeading(
                              section.title,
                              open: _open.contains(section.title),
                              onToggled: () => setState(() {
                                if (!_open.remove(section.title)) {
                                  _open.add(section.title);
                                }
                              }),
                            ),
                            if (_open.contains(section.title))
                              for (final (how, what) in section.entries)
                                _HelpEntry(how, what, twoColumns: twoColumns),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 16, 12),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A section's title with an arrow that opens and closes it, as in the
/// Templates panel.
class _HelpHeading extends StatelessWidget {
  const _HelpHeading(this.title, {required this.open, required this.onToggled});

  final String title;
  final bool open;
  final VoidCallback onToggled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: InkWell(
        onTap: onToggled,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Icon(
                open ? Icons.expand_more : Icons.chevron_right,
                size: 20,
                color: color,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HelpEntry extends StatelessWidget {
  const _HelpEntry(this.how, this.what, {required this.twoColumns});

  final String how;
  final String what;
  final bool twoColumns;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final howText = Text(
      keyNames(how),
      style: style?.copyWith(fontWeight: FontWeight.w600),
    );
    final whatText = Text(what, style: style);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 3, 0, 3),
      child: twoColumns
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: _HelpDialogState._howWidth, child: howText),
                const SizedBox(width: 16),
                Expanded(child: whatText),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [howText, whatText],
            ),
    );
  }
}
