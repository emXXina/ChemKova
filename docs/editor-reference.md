# How the editor behaves

Each section describes one feature, with the code that implements it in brackets. "Popup" means the small bar of buttons that opens below what it acts on.

## Drawing atoms and bonds

- Click to place atoms or extend chains. A click on a chain end continues its zigzag, or, after a lone bond, puts the new atom level with the other end, so three clicks on one spot draw a flat ∨ (`Editor._freeDirection`).
- Drag from an atom for a bond, snapped to 15° steps, as in ChemDraw. Dragging it back onto the atom itself, not its label's hydrogens, which move once there's a bond, takes it away, so letting go there draws nothing, and dragging out again brings it back (`_Gesture.withdrawn`).
- Click a bond to cycle its order.
- **Moving atoms and bonds:** a drag starting on an atom draws a bond, so atoms move in other ways, each moving them as a selection that lasts only while they're dragged (`Editor.startMoving`, `_Gesture.dragMoves`, `selectedWhileDragged`), so they snap and merge as a dragged selection does (see "Moving"), without a rotation handle or Mirror, as those would be gone before they could be used:
  - dragging a bond moves its whole structure, every atom connected to it by bonds, partial ones included, with the groups it's in (see "Groups of items"), with the move cursor over bonds; a click still cycles its order;
  - holding an atom, a bond or a ring's inside picks up just that (`DrawingCanvasState._held`), a bond with its two atoms, so bonds to atoms outside it stretch: once the hold time passes, it's shown selected, with the move pointer, and dragging on moves it, once the pointer has moved by more than the usual slop. Letting go without moving opens the atom's label or the bond's or ring's popup, as holding texts and arrows opens theirs, and leaves it unselected. It's the long press that picks things up on phones, so it works with touch;
  - selecting it first, with a rectangle or Shift+click, and dragging it.

  A green four-arrow move handle above an open label, and above bond and ring popups, was tried and dropped: it crowded the popups, and holding is the gesture people expect.
- **Deleting:** Delete or Backspace deletes the atom, bond or ring inside under the pointer, or the bond or ring whose popup is open (`DrawingCanvasState.deleteEdited`).
  - Held, it also deletes every atom, bond, charge, text and arrow the pointer passes over, like rubbing them out, in the undo step the key began (`Editor.startRubbing`). It checks every 2 pt between pointer events, so a quick stroke doesn't skip a bond. A ring's inside isn't rubbed out, as passing through it would delete the whole ring. Letting go of the key, a click or an undo ends it.
  - Deleting a bond also removes ends left as lone unlabelled carbons.
  - Deleting an atom leaves its neighbours.
- **Element keys:** pressing C, H, N, O, S, P, F, I, B or K, or L for Cl, or R or X for those placeholders (see "Placeholders"), changes the atom under the pointer to that element, as typing it as its label would. While there's a selection, it changes every selected atom instead, in one undo step, even with the pointer elsewhere (`Editor.setSelectedElement`). While a label field is open, the keys go to the field.
- **Two-letter keys:** a second letter within half a second of the first, on the same atoms, makes one label of both, read as the label field reads them typed in lower case (`keyedLabel` in `atom_label.dart`, `EditorScreen._onElementKey`), in the same undo step as the first key's change (`Editor.combineElement`): N then A is Na, C then A Ca, O then H OH, which keeps its hydrogen as a typed label does, N then H NH, B then R Br, P then H Ph and M then E Me.
  - Only an element, with or without hydrogens, or a group or placeholder ChemKova knows counts, so two keys never make a condensed formula such as CC, and a key pressed twice, such as H and H, keeps its element. Readings follow the label field's, so C then O is cobalt and N then O stays O, as the field reads no as NO, a formula.
  - Letters that aren't element keys but start an element or group, such as the A of Al, Ag or Ac, the M of Mg or Me, the Z of Zn or the E of Et, change nothing over an atom or a selection and wait for the second (`Editor.hasElementTarget`). T and A, which start a text and place an arrow elsewhere, wait only over an atom (`Editor.isOverAtom`), so T then I makes Ti, T then S Ts and A then L Al.
  - Before, only O then H, B then R and F then E combined, so N then A made nitrogen and moved the view left.
  - After R, a digit from 1 to 9 makes R¹ to R⁹, winning over the ring that digit places, and an apostrophe R′, with another R″ (`EditorScreen._combinedLabel`). A combined label from two letters doesn't combine again; R′ does. Later, the second key does what it does alone.

## Hover and popups

- Popups on the canvas, the hover cards and the view controls in the corner share one soft shadow, even on every side (`floatingShadows` in `theme.dart`, `DrawingCanvasState._floating`), as Material's elevation falls below them and left their top edge lost on the white canvas. The rotation handle's disc has the close part of it.
- The atom or bond under the pointer gets a light green highlight, on screen only, so it's clear it can be clicked. It keeps the highlight while its popup or label field is open.
- Hovering over an unlabelled carbon shows its label with implied hydrogens on that highlight.
- **Atom:** holding it and letting go without moving, or double-clicking it, opens its label for typing (see "Labels"), with the atom's popup below: Select, a divider, Charge + and Charge −, a divider and the trash can, with the readings of Ac, Pr, Ts and Ar, a divider and Expand or Add Definition in a second row.
- **Bond:** holding it and letting go without moving, or double-clicking it, opens its popup, one row of pictures, each the bond it makes drawn by the renderer (`BondPicture` in `lib/src/ui/bond_picture.dart`), with tooltips that name them, say what they're for, mentioning stereochemistry for the stereo bonds and its absence for the depth-only ones, and what choosing the selected one again does, in groups set apart by thin lines:
  - Select (see below);
  - single, double, triple and the dashed partial bond;
  - wedge, hash and wavy, which carry stereo;
  - the unwedged hash on its own, which carries stereo outside rings and shows depth in them;
  - bold and perspective, which only show depth, set apart so they aren't taken for wedges;
  - only for a bond crossing others, a picture of the crossing as it would become (`CrossingPicture`, see "Crossing bonds");
  - and the trash can.

  The pictures draw the bond shorter than it is, so the widths that set a wedge's point apart from a perspective bond's thin end are large enough to see.

  The popup stays open after Double, Wedge, Hash or Perspective, so the same button can switch the double bond's side or turn the bond around right away, and closes after every other choice.
- Right-clicking an atom or bond opens the same popups, as an extra way for mouse users.
- **Select:** the atom's, bond's, ring's, text's, formula caption's, arrow's and bracket's popups each have Select first, set apart by a thin line: a dashed rectangle with a pointer (`_SelectIconPainter`), the sign for selecting in image editors, named by its tooltip, an exception to text labels like the trash can. It closes the popup and selects what it acts on (`Editor.select`), so the selection's popup opens on it, for Copy, Mirror, Align and the rest. The atom's and text's apply what was typed first, as clicking away would, so a new text is added and selected. Brackets can't be selected themselves, so theirs selects what they enclose (`bracketItems`), which they follow.
- Popups are placed by `_ActionBarLayout` in `drawing_canvas.dart`, which keeps them inside the canvas and puts them above what they act on when there's no room below, and their first row wraps onto another line in a window too narrow for it.
- Popups and the warning card keep the same room, `_popupRoom` (10 pixels), past the highlight of what they act on (`_popupGap`), so it isn't crowded: below a bond's lower end (`Editor.pageBelowBond`), or above its upper end (`pageTopOfBond`), so a slanted bond isn't covered, a ring's lowest atom, the selection, an arrow or a text, and below or above an atom's label field.

## Bond styles

### Double bonds

- The second line goes inside the smallest ring the bond is in (`smallestRingThrough` in `ring_template.dart`), so substituents on both atoms, as in hexafluorobenzene, can't push it out; outside rings it goes to the side with more neighbouring atoms. It's centred between labels and on a bond without neighbours. At an unlabelled atom, a centred double bond's lines run on to meet the next bond on their side (`_centredLineReach` in `renderer.dart`), so a carbonyl's C=O leaves no notch where it meets the chain.
- Choosing the selected double bond again in the bond's popup moves it to the other side, keeping the popup open, as its tooltip says (`Editor.canSwitchDoubleBondSide`; elsewhere it does nothing), and stores the side as `Bond.doubleBondSide` (left or right of `begin` towards `end`, in molfile coordinates), so it stays when the bonds around it change. Another bond order makes it automatic again. Mirroring a group's tail on Expand swaps it, as it swaps wedges and hashes.
- `.chemkova` files save it as `side` without a new version, as older readers ignore it, like `chargeAngle`. Molfiles and SMILES leave it out.

### Wedges, hashes and wavy bonds

- Set from the bond's popup.
- A wedge's point marks the stereocentre, its `Bond.begin`. Choosing the selected Wedge or Hash again turns it around.
- Wedges are filled outlines (`PolygonOp`), as wide as a bold bond at their wide end, as in ChemDraw's ACS settings, and a line width wide at the stereocentre instead of a point, as in the figures of IUPAC's 2006 recommendations. ACS sets neither end's width in its own table.
- Hashes are bars a line width thick, each the slice of that outline it covers, with square ends, so the first is a short dash, not a dot, and the last ends where the wedge would (`_hashes` in `renderer.dart`). They're `PolygonOp`s, so every export draws them as the screen does.
- Hash bars are about the ACS hash spacing (2.5 pt) apart from centre to centre, fitted to the bond's drawn length, so gaps are about 1.7 pt, within the two to four bond widths of IUPAC's 2008 recommendations (GR-1.3). There are at least three, as GR-1.3 asks, so short bonds between labels set them closer. Wavy bonds likewise have at least three half-waves.

### Unwedged hashes

- `BondStereo.unwedgedHash`: a hashed bond whose bars are all as wide as a bold bond, centred in equal steps, from the same popup, with a short tooltip naming both uses.
- In a ring, it's a back edge of a ring drawn in perspective, both atoms behind the page, showing only depth, so stereo analysis, SMILES and molfiles read it as a plain bond (`resolveDrawnBonds`). IUPAC's 2006 recommendations note this use (ST-0.3) but advise against hashed bonds for perspective (ST-3.3); older drawings use it.
- Outside rings, it points away from the viewer, read from whichever end is the stereocentre (`resolveDrawnBonds` in the core's `drawn_bonds.dart`): IUPAC accepts it only towards an atom with at most one other neighbour, so the end with more is the stereocentre. Where both ends have more, either could be meant, so SMILES leaves it out with a warning and the IUPAC link (`StereoProblem.ambiguousHash`). Molfiles write it as a hash from its stereocentre, or as a plain bond where it's ambiguous.
- IUPAC prefers the hash, which narrows towards the stereocentre, so the unwedged one is there for drawings that follow older conventions.

### Partial bonds

- `BondOrder.partial`, a dashed line along the bond (`_dashes` in `renderer.dart`), for partial bonds in transition states and hydrogen bonds, which IUPAC keeps apart from stereo bonds. It's chosen from the popup's orders, and clicking it changes nothing.
- It isn't a covalent bond, so it counts 0 towards valence, so the donor of a hydrogen bond keeps its hydrogen, and stereo analysis, SMILES and molfiles leave it out (`resolveDrawnBonds`), as they leave out texts and arrows. Export As says so (`partialBondsLeftOut` in `warnings.dart`), but the canvas doesn't, as it's drawn on purpose.
- It closes no rings either (`smallestRingThrough`, `ringAt`), so an intramolecular hydrogen bond gets no ring popup and doesn't pull a double bond's second line inside.

### Bold and perspective bonds

- `BondStereo.bold` and `BondStereo.perspective`, from the same popup.
- They only show depth, as the front edge of a ring drawn in perspective and the bonds widening towards it. They carry no stereo, so SMILES ignores them. As they look like wedges, one outside rings where a wedge would make a stereocentre gets a warning (see "Stereo" under "Warnings").
- A perspective bond widens from a plain line at its `Bond.begin` to a bold bond's width at its `end`, without a point, as it marks no stereocentre.
- Where bold ends meet, their edges are mitred into a sharp corner, as in ChemDraw (`_boldEnd` in `renderer.dart`).
- Molfiles can't hold them and get plain bonds. `.chemkova` files went to version 2 for them, and the session with them.

### Delocalised bonds

- `Bond.delocalised` draws a bond delocalised, while `Bond.order` keeps the Kekulé structure underneath, which valence, molfiles and SMILES outside circled rings use, and which shows again once the bond is localised. A delocalised double bond is drawn as a single line, and has no second line to switch (`drawnDoubleBondSide` is null).
- What's drawn (`_delocalisation` in `renderer.dart`):
  - an aromatic ring whose bonds are all delocalised gets a circle (`CircleOp`), 0.65 of the way from its middle to its nearest bond, following ChemDraw's look, as ACS doesn't size it, and kept clear of its labels, such as pyridine's N, by the ACS margin;
  - other delocalised bonds get a curve, solid by default, as chemists sketch it, or dashed with Settings → Dashed Delocalisation (`Settings.dashedDelocalisation`, `Editor.dashedDelocalisation`), as many textbooks draw a partly delocalised system; dashes are spaced as a partial bond's, each placed from its number rather than by adding up steps (`_dashedLine`). Aromatic rings' circles stay solid either way. Where they all lie in one ring, as in the cyclohexadienyl cation of an electrophilic substitution, it's an arc of that ring's circle (a whole circle for a whole ring that isn't aromatic, such as a ring whose atoms were delocalised one by one); elsewhere it runs a bond spacing beside them on the side their bends turn to, rounded at each atom, stopping short of the end atoms as a double bond's inner line does, or of their labels (`_curveAlong`). Branched systems, such as a guanidinium ion, get a curve along each branch (`_delocalisedPaths`).
  - A charge on a circle or curve goes inside it, as it's spread over all of it: in the middle of a circle or of the circle an arc belongs to, as for tropylium or the cyclohexadienyl cation, and in the middle of what an open curve encloses, halfway from the curve's middle to the line between its ends, so it's centred in a U-shaped chain, but at least a sign's width inside the curve, as for the shallow bend of an allyl cation (`_chargeSpots`, `_insideCurve`, `ChargeOp.at`). Only where the circle or curve has one charged atom, and not for a charge that was dragged, which keeps its direction. `chargeOf` works it out too (`delocalisedChargeSpot`), so the editor finds and drags the charge where it's drawn. Dragging a charge back near that spot snaps it there, as near any charge's automatic place (see "Charges"). Otherwise a delocalised bond keeps a charge as far away as a double bond does (`_obstacle` in `renderer.dart`), so it isn't placed on the curve.
- The chemistry is in the core's `conjugation.dart`, which also has ring perception (`findRings`, the shortest ring through each bond, up to 24 atoms):
  - `aromaticRings` applies Hückel's rule to the Kekulé structure as drawn: an atom in a double bond of the ring system gives 1 π electron, a lone pair without a double bond 2 (pyrrole's NH, furan's O, a carbanion), an empty p orbital 0 (a carbocation, boron), and a double bond out of the ring to O, N or S 0, as in 2-pyridone, uracil or tropone, as RDKit counts them. A CH₂ or a C=C out of the ring, as in fulvene, makes the ring non-aromatic. Fused rings that aren't aromatic alone are aromatic together if their outline is, as azulene's. So charged aromatic rings, such as the cyclopentadienyl anion, tropylium and cyclopropenyl cation, are covered.
  - `conjugatedSystems`: bonds, single or double, between two atoms with a p orbital, at least one in a double bond, in groups of at least two bonds. Atoms with a p orbital are those in a double bond, carbocations, carbanions and carbon radicals with three neighbours, boron with three, and N, P, O and S with a lone pair they can share, neutral or negative. Triple bonds are left out, as their delocalisation is rarely drawn.
- Each bond is delocalised only when that's chosen for it (the core's `delocalise` and `localise` mark only the bonds they're given, if they're in a conjugated system, `conjugatedBonds`):
  - Delocalised in the bond's popup, after the orders, a picture of an allyl cation's bonds with its curve, delocalises that bond alone (`Editor.setDelocalised`), greyed out where it isn't conjugated (`Editor.canDelocalise`), such as an isolated double bond. It's marked for a delocalised bond, and choosing it again, or an order or stereo bond, draws that bond as its order says again. The popup stays open.
  - For several bonds, Delocalise in the selection's popup, after Add Formula, delocalises the selected conjugated bonds whose atoms are both selected, in one undo step (`Editor.setSelectionDelocalised`); selecting a whole aromatic ring gives it its circle. It's greyed out where there are none that aren't delocalised yet, and becomes Localise where they all are (`canDelocaliseSelection`, `isSelectionDelocalised`), in the same place, so the popup keeps its shape.
  - Aromatise in the ring's popup (see "The ring's popup") delocalises that ring's bonds, not those of rings fused with it, and Saturate and Unsaturate localise them.
- Clicking a delocalised bond changes nothing, as its order isn't shown.
- After each edit, marks on bonds that are no longer in a conjugated system go (`withValidDelocalisation` in `Editor._recordChangeFrom`), such as after an allyl cation's charge is taken away; the renderer only draws marks that are still valid (`delocalisedBonds`), for drawings in between.
- **Files:** `.chemkova` files save it as `delocalised` without a new version, as older readers ignore it and show the Kekulé structure. Molfiles write the Kekulé structure. SMILES writes what's shown: circled rings with lower-case aromatic atoms, as in `c1ccccc1`, `c1cc[nH]c1` or `[cH-]1cccc1`, with `-` for a single bond between two aromatic atoms, as between biphenyl's rings, and the Kekulé structure for everything else, as SMILES has no notation for an allyl cation's curve. A ring with an atom SMILES has no aromatic form for stays in Kekulé form. The RDKit conformance check reads both forms of every fixture.

### Clicking a stereo bond

- Clicking a wedge, hash or perspective bond turns it around instead of cycling bond orders, because drawing it from the wrong atom is the common mistake.
- Clicking a wavy, bold or unwedged hashed bond changes nothing, as they look the same both ways.
- Single, Double or Triple in the popup makes a stereo bond plain again.

### Crossing bonds

- Where two bonds cross without sharing an atom, the one behind gets a gap of the ACS margin width on either side of the one in front (`_bondsWithGaps` in `renderer.dart`), on screen and in exports.
- The bond later in `Molecule.bonds` goes in front, so a newly drawn bond does, as in ChemDraw.
- The crossing picture in the bond's popup, the bond across in black and another in grey with a gap in the one behind, brings it to the front or moves it to the back, moving it to the end or start of that order (`Molecule.moveBondToEnd`, `moveBondToStart`). It shows only for a bond crossing others, as the crossing would become, bringing it to the front where both would change something. The popup closes, as a bond is seldom sent the other way right after. The bond keeps its id, so `.chemkova` files keep the order without a new field.

## Labels

### Typing a label

- Holding an atom and letting go, or double-clicking it, opens its label for typing another element or free text. Free text is kept as an alias with a warning.
- Labels typed in lower case, perhaps with a capital first letter, are read as they're meant (`readLabel`, `labelCase` in `atom_label.dart`), so ch4 is CH₄, ome OMe, nh4+ NH₄⁺ and co2- CO₂⁻:
  - element symbols win, so cl is chlorine and co cobalt, except nihonium, copernicium, nobelium and holmium typed all in lower case, so nh is NH and cn CN;
  - then groups in the table, whatever their case (`tableSpellingIgnoringCase` in the core), so boc is Boc rather than the formula BOC;
  - then the reading as an element with its hydrogens or a condensed formula with the fewest small letters, not counting those of common elements such as Si or Cl, then the fewest capitals, then small letters as late as can be, so co2me is CO₂Me and sime3 SiMe₃;
  - then the reading a formula in a text would get (`autoFormulaCase`, see "Formatting" under "Texts"), so et3n is Et₃N, h2 H₂ and thf THF, though they stay free text with a warning;
  - then the reading of the longest start of two letters or more that has one, with the rest as typed, so a label doesn't drop back to lower case on the way to a reading: co2m, typed on the way to co2me, is CO₂m rather than co2m, and sim Sim;
  - text without any, such as rt or om, stays as typed.
- Labels with capitals after the first letter, as when typing on after the CH of the CH₄ a field opened with, keep those capitals. One that reads as typed, such as CH₂Ph or SiMe₃, stays so. Otherwise its small letters are read as above, so CH2oh is CH₂OH and chO CHO, except one that makes an element symbol with the capital before it, so CoCl keeps its cobalt rather than becoming the formula COCl. Only a group in the table can raise those too, so OTbs is OTBS. Such labels skip the longest start's reading, so pKa stays as typed.
- LaTeX's commands for Greek letters become the letters as soon as their names are typed, as in texts (see "Formatting" under "Texts"; `greekCommandBefore`, which `_LabelEditingController` calls), for free text such as μ-Cl or δ+, where the + is read as a charge as for any label. Greek letters have no reading as labels, so they stay as typed, and the label stays free text with a warning.
- A red trash can below the field deletes the atom.
- Clicking anywhere outside the field, on the canvas, a menu or a button, applies it like Enter. A click on the canvas only closes the field, without drawing.
- Enter or a click away on an emptied field leaves the atom as it was, like Esc, with no error message.
- While a label is typed:
  - a hydrogen count written in it shows even where labels leave it out, such as BH₁ or NH₀ (`fullLabel`'s `writtenCount`), so the preview matches what's typed;
  - its atom's warning highlight is left out, because it would fit the old label rather than the preview.
  - the charge at the end of the field's text, such as the 2+ of C2+, takes next to no room in the field (`chargeStart`, `_LabelEditingController`), because the charge is drawn apart from the label, so the field's selection and caret don't reach past the drawn label.
- The caret is black, as green would vanish on the green highlight.

### Where bonds stop

- Bonds stop the ACS margin short of a label's letters (`_labelExit` in `renderer.dart`): 5.2 pt from a single letter on the atom, which is about round, and the margin from the box of each other letter, so a slanted bond clears the l of Cl. Small letters without ascenders count as tall as an x, and g, j, p, q and y reach below the line. Hydrogens stacked above or below don't count, as bonds keep clear of them.
- A link's onward bond starts from its far letter, or else from the edge of its label's box (see "Bonds that leave from the far end of a label").

### Where hydrogens go

- Labels put their hydrogens on the side away from the bonds, as in HO or H₃C when the bonds are on the right, with the element symbol still centred on the atom.
- When bonds go off to both sides, as for NH in the middle of a chain, the hydrogens are centred below the symbol, or above it when the bonds go down (`drawnLabel`, `stackedHydrogens` in `renderer.dart`; `fullLabel` leaves them as one line, as it's typed). They stay inside the same hover, warning and selection frame (`AtomFrame.hydrogens`, `HoverLabelOp.hydrogens`).
- Charges don't move out of the hydrogens' way, on purpose.

### Where free text goes

- Free-text labels start at their atom, as in ChemDraw, with the first letter on it.
- Only an element symbol in it, such as the Si of SiMe₃, sits on the atom as a whole. Words such as Me, Ac or Ph have their first letter on the atom, or their last when the bonds go to the right, like other text, as in ChemDraw. Centring them was tried and dropped: a slanted bond to a centred Me had to pass over its e. So Ac moves when the atom's popup switches it to actinium, which is centred.
- When the bonds go to the right, the label ends at the atom instead, with the last letter that isn't a subscript on it, so the text runs away from the bonds.
- Free text without bonds stays centred.

## Groups and condensed formulas

### Known groups

- Groups ChemKova knows, such as Me, OMe, CO₂Me, COOH, NO₂, Boc or OTBS, come from `findAbbreviation` in the core's `lib/src/abbreviations.dart`, a table written for ChemKova. The user's own groups join them (see "Custom groups").
- They're written the other way round when their bonds go to the right, whichever way they were typed, as OMe becomes MeO and COOH becomes HOOC, so the atom they're bonded through faces the bond.
- They get no warning unless they have more bonds than they form.
- Charged ones, such as CO₂⁻, SO₃⁻ or NMe₃⁺, count only with that charge.
- The groups are written as small SMILES strings, in a subset the table's own reader parses: rings in Kekulé form and never fused, so the layout can draw them as regular polygons. The core tests check every group against valence and overlapping atoms, and RDKit read them all as valid.

### Ac, Pr and Ts

- Typed like this, or in lower case as ac, also with a charge, they're acetyl, propyl and tosyl, not the elements (`parseAtomLabel`, `labelCase`, `ambiguousLabels`), as chemists drawing structures mean them far more often.
- The atom's popup shows which, as Acetyl or Actinium at the start of its second row, before a divider and Expand, and switches it (`Editor.setLabelReading`). Expand stays there greyed out while the element is chosen, so the buttons don't jump.
- An atom set to the element keeps it when its label is applied again.
- The reading matters beyond the picture: groups warn about extra bonds and export as their atoms, while actinium has no valence rules and exports as [Ac].

### Condensed formulas

Besides the table, `findAbbreviation` reads uncharged condensed formulas made of elements with their hydrogens, the table's groups, counts and brackets, such as CH₂OH, CONHMe, C(O)Me, CH(OH)Me or B(OH)₂:

- Each atom bonds to the one before it that still has room.
- O or S without hydrogens takes a double bond where there's room, as in CHO, CO₂Me or SO₂Ph.
- Neighbours with room left share it, as in CN.
- Formulas are read forwards, or backwards with hydrogens before or after their atoms (HOH₂C, HOCH₂), and keep the spelling typed for that way round (`Abbreviation.reversedLead` marks the bonding atom when it isn't the last letter).

### End groups and links

- An end group forms one bond.
- A formula with one bond's room left over is a link in a chain, such as CO₂, CO, SO₂, NMe or (CH₂)₃, which forms two (`Abbreviation.bonds`).
- A link's last atom takes the bond on the side its label ends (`onwardBond`).
- A label with two bonds or more and one off to its left always reads left to right (`labelWrittenBackwards`, which the drawing and exports share), so moving what comes after can't turn it round.
- Links get a warning for a missing bond, which exports fill with hydrogens, or for a double one.

### Bonds that leave from the far end of a label

- A link's onward bond starts at the label's far letter rather than the atom, as in ChemDraw (`_endsOf` in `renderer.dart`).
- So does any other free text's bond that goes off past its label's end, such as a second bond drawn to COOH, so it doesn't cross the text (`farBond`). Typing the label moves what's beyond that bond along too (`farLabelOffset`).
- Where that can't move, as in a ring, and the atom it goes to lies above or below the label rather than past it, the bond starts where it leaves the label's box instead (`_boxExit`).
- Typing or changing a link's label moves what comes after it along by the label's width, measured with the screen's font (`Editor._withRoomForLabel`, `onwardLabelOffset`), so its onward bond keeps its length and angle.

### Expand

- Expand, in the second row of the atom's popup, shows while the typed label is a group (`Editor.isGroupLabel`, `expandLabel`). It draws the group as its atoms in one undo step.
- `expandAbbreviation` picks the turn or mirror image of the group that keeps it clear of other atoms.
- Expanded, a link carries the chain on from the bond before it, its last atom where the next atom was drawn if it fits. What comes after moves along, turned as a whole so the chain zigzags on, which keeps its bonds and wedges (`_TailMove`, which also mirrors it, with wedges and hashes swapped so its stereocentres stay as they were).
- Expanding a link, by Expand or in exports, takes the offset its label made room with (`expandAbbreviation`'s `onwardOffset`, `onwardOffsets`), so what comes after keeps its angles instead of turning askew.

### Groups in exports

What's drawn and what's exported must agree, and where they can't, a warning says so.

- SMILES and molfile exports expand known groups into their atoms (`expandAbbreviations`), with the labelled atom as the one the group is bonded through and the others laid out away from its bonds.
- Other free text, which they can only write as the atom's element, keeps its warning.
- Molfiles mark each expanded group as a superatom, an Sgroup of type SUP with its atoms, crossing bonds and label as drawn (`expandAbbreviationsToSuperatoms`, `Superatom`), so ChemDraw shows OMe while RDKit reads the atoms.
- Molfiles write other free text as an atom alias (`A  ` lines), which shows the text on the atom's element.
- Reading a molfile turns aliases back into labels, and superatoms of end groups ChemKova knows back into labels when their atoms match the label's (`contractSuperatom`). Other superatoms, links among them, keep their atoms, and other Sgroup types are still refused.

### The panel's Groups tab

- The panel's heading switches between its templates and Groups, so groups never mix with templates (`TemplatePanel.showsGroups`). Clicking a tab switches; dragging the heading still docks the panel elsewhere. Its width fits the two tabs, a little wider than the Templates heading alone was.
- Sections, each closed and opened as the templates' are, and kept with them in `closedTemplateSections` as `groups/…`: Alkyl and Aryl, Oxygen and Sulfur, Nitrogen, Carbonyls, Protecting Groups, Sulfonyls and More (`builtInGroupSections` in `lib/src/editor/custom_groups.dart`, one spelling of each group, tested to be read as a group), then Custom with the user's own groups that can be used, or, while there are none, where they come from and Open Folder for `Groups`.
- Each group is a text button showing its label as drawn, such as CO₂Me, as wide as a ring and a bit, as many side by side as the panel's width has room for, or above each other as its height has along the top or bottom. Its tooltip names it, with the number key that writes it over an atom, and shows its structure drawn out from an attachment point (`groupPicture`), on white so the black lines show.
- **Clicking** one labels the selected atoms with it, as an element key does, or with nothing selected, places an atom labelled with it on its own where there's room, as a clicked template goes, a light selection in one undo step (`Editor.placeLabel`).
- **Dragging** one onto an atom labels that atom, as typing it would; the atom under the pointer is highlighted on the way. Dropped on empty canvas, it goes there on its own (`_groupDropTarget` in `drawing_canvas.dart`).

### Custom groups

- **Save as Group…** in the selection's popup, after Save as Template…, saves the selected atoms as a group of the user's own, such as Fmoc. It needs a selection joined to the rest of its structure by exactly one single bond, which becomes the group's attachment point; otherwise it's greyed out, with the reason in its tooltip (`Editor.selectionAsGroup`).
- Its dialog (`SaveGroupDialog`, `lib/src/ui/save_group_dialog.dart`) asks for a Label and how it's Written Backwards, such as CO2Bn and BnO2C, and shows both as they'll be drawn, joined from the left and from the right. Left empty, the label isn't turned round and ends at its atom, as free text does. Enter saves.
- A label means one thing everywhere, so one ChemKova reads already is refused, with the reason below the fields: an element, with or without hydrogens, a group of the table or a condensed formula, in any case, as typing ignores case, Ac, Pr, Ts and Ar, placeholders, `*`, and the user's other groups. Labels can't hold spaces or end with + or −, which type a charge (`groupLabelProblem` in `lib/src/editor/custom_groups.dart`).
- It's saved in the library's `Groups` folder as a `.chemkova` file of the group's atoms with an attachment point (`*`, see "Attachment points") where the bond left, named after the label, with characters Windows doesn't allow replaced and a number added when the name is taken (`GroupLibrary` in `lib/src/ui/group_library.dart`). The label and backwards spelling are written beside the drawing as `groupLabel` and `groupWrittenBackwards`, without a new version, as readers ignore what they don't know (`writeChemKovaFile`'s `group`, `readChemKovaGroupSpelling`). Molfiles aren't read as groups, as they can't mark the attachment point.
- A file made by hand works too: any `.chemkova` file in `Groups`, at any depth, with exactly one attachment point bonded once by a single bond; without a saved label, its file name is the label. One that breaks a rule above, or takes a label an earlier file in alphabetical order took, isn't used (`CustomGroup.problem`).
- Every window reads the folder when it starts, gets the focus again, or the library changes, so a label means the same in every window (`useDrawnGroups` in the core).
- They're read as the table's groups are (`findAbbreviation`, after the table and condensed formulas, so a built-in reading always wins): typed into a label in either spelling and in any case, written backwards when their bond comes from the right, expanded by Expand and in SMILES and molfile exports, and counted in formula captions and valence warnings.
- Expanding places the atoms as drawn, turned to the bond, so fused rings, which the table can't hold, work too (`drawnGroup`, `_Fragment.drawn`). It keeps their wedges and double bonds' sides, swapped when the group is placed mirrored, so stereocentres stay as drawn.
- The Library's Groups tab (Settings → Library…, see "Custom templates") lists every file in `Groups` in alphabetical order: its picture, with the attachment point's wavy mark, its label, how it's written backwards, if differently, and "File name: Bn.chemkova" when the file isn't named after its label (`GroupLibrary.otherFileName`), as renaming a file in a file manager doesn't rename the group, whose label is saved inside, so it's clear which counts; the number key that writes it over an atom, and Edit… and Delete. One that can't be used is faded, with why in orange instead.
  - Edit… asks for the label and backwards spelling again in the Save as Group dialog, filled in, its Save greyed out until one changes, saying that drawings with the old label read it as unknown text. The file keeps its drawing and is renamed after the new label when it was named after the old one (`GroupLibrary.relabel`). It's greyed out for a file whose drawing makes no group, as it only changes the label.
  - Delete asks first, showing the file's path, saying that drawings with it read its label as unknown text, and which number key it frees.
  - Number keys over an atom follow an edited group's label, and write nothing once it's deleted (`_groupChanged` in `editor_screen.dart`).
- **Definitions in drawings:** every `.chemkova` file, clipboard copy, session and template carries the definitions of the user's own groups its labels use, as `groupDefinitions` beside the molecule: each label, backwards spelling and drawing with its attachment point (`chemKovaDocumentToJson`, `drawnGroupsUsedIn`, `chemKovaGroupDefinitionsFromJson`). It needs no new version, as readers ignore what they don't know. They're only there to be added to another library: a drawing is always read with the user's own library, so a label means one thing in every window.
  - Opening a `.chemkova` file, pasting, reopening the session, or placing a custom template by clicking, dragging or a number key, adds the definitions whose labels nothing reads yet to the library's `Groups` folder, quietly, as files named after their labels (`GroupLibrary.import`, `_importGroups` in `editor_screen.dart`). So groups spread through a team, and come back on lab PCs that wipe the profile with the next drawing that uses them. Every window reads them from then on, as it reads the folder on getting the focus.
  - A definition whose label the library reads already isn't added. As the same group, however it's drawn (`definesSame`, with `sameStructure`), it changes nothing. Definitions whose label couldn't be saved, or whose drawing makes no group, aren't added either.
  - **The drawing's own:** the definitions that weren't added and differ from the library's reading, or that the library doesn't know with the setting off, stay with the window as the drawing's own (`useDrawingGroups` in the core, `_takeInGroups` in `editor_screen.dart`). Their labels then read as neither the library's group nor the drawing's (`findAbbreviation` gives nothing, `findLibraryAbbreviation` the library's), so nothing wrong reaches SMILES, molfiles or formulas, and files, copies and the session keep carrying the drawing's definitions (`groupDefinitionsUsedIn`). Opening a drawing or New forgets the last one's; pasting adds to them. Each window is its own process, so they belong to its drawing.
  - Its atoms warn, with the warning's export flag so Export As lists it at its top: "Fmoc in this drawing isn't your Fmoc, so it's read as neither…", or ChemKova's for a built-in group, or, with the setting off, '"Fmoc" is a custom group from another library…'. A warning rather than a dialog on opening, so opening isn't interrupted. After its message, in the panel below the canvas, in its one-line form and in Show all, is one button, **Choose…** (`AtomWarning.actions`, `_fixGroup` in `editor_screen.dart`). The atom's hover card adds "Choose… in the warnings panel below fixes it.", as the card goes away with the pointer and can't hold the button itself (`_withFix` in `drawing_canvas.dart`).
  - Choose… opens a dialog (`GroupChoiceDialog`, `lib/src/ui/group_choice_dialog.dart`) showing both versions as framed pictures side by side, blown up to fill their frames, up to four times print size, at the same scale, so a larger group looks larger (`TemplatePicture`'s `maxScale` and `sameScaleAs`; at print size, as on the panel's buttons, they left most of the frames empty): the library's ("Your Fmoc", or "ChemKova's Bn") and the drawing's ("Fmoc in this drawing"), or only the drawing's for one the library doesn't know. They're compared there without hovering, so it works on a tablet too. Tooltips on three buttons in the warning were planned first, but a tablet has no hover, and three buttons crowded the panel's one line.
  - Below the pictures, the choices go by what they change, so the one with big consequences can't be taken for its neighbour. **Only this drawing:** **Use My Fmoc** (or Use ChemKova's Bn), which forgets the drawing's, or **Add to My Groups From File** for one the library doesn't know, the same import as on opening, marked new from the drawing's file name; and **Draw It Out**. **All your drawings**, apart below them, only for the user's own groups, as built-in ones stay: what it does ("Your Fmoc becomes the one in this drawing, wherever you use it, also in drawings saved before"), then **Replace My Fmoc**, which overwrites the group's file with the drawing's. With both versions in view and that said beside it, it doesn't ask again. Choosing by the pictures, Replace and Draw It Out first sat side by side under the drawing's.
  - **Draw It Out** draws every atom with the label out as the drawing's group, in one undo step (`Editor.drawOut`, with `expandAbbreviation`'s `as`). The definition stays with the window, so undoing brings the warning back.
  - An added group is marked "New, from Ester.chemkova", or "from a pasted drawing", in the Library's Groups tab, written into its file as `groupImportedFrom`, until the dialog has shown it once (`GroupLibrary.markSeen`).
  - Settings → Files → Add Custom Groups from Opened Drawings, on by default (`addGroupsFromDrawings`), turns it off; the labels then read as unknown text.
- **A later ChemKova** that adds a built-in group with the label of one of the user's own reads the label as its own, as built-in readings always win (`_builtInNow` in `group_library.dart`). The user's group drops out:
  - quietly when it's the same group, however drawn (`definesSame`): its picture and label faded in the Library, with a grey note that ChemKova knows it already, so its file isn't needed. Its note and Edit… and Delete aren't faded, as they still work. The file is kept, as it's the user's; Delete removes it.
  - otherwise with the reason in orange in the Library: "ChemKova reads Bn differently." The notes don't say "now", as a file made by hand may take a label that was always built in. Drawings with the user's carry its definition, so opening one keeps it as the drawing's own and asks with Choose…, as for any clash: Use ChemKova's or Draw It Out.
- The warning on free text that isn't an element or a known group suggests drawing it out and saving it with Save as Group….

## Placeholders

R groups, X and Ar stand for a part of the structure left open (`Placeholder` in the core's `lib/src/placeholders.dart`).

- **Labels:** R, R1 to R99, R', R'' and R''' are R groups, X a halogen and Ar an aryl group, typed in any case (`placeholderSpellingIgnoringCase`, which `labelCase` asks first). Aliases keep them as typed in ASCII, so R¹ is `R1` and R′ `R'`, which molfiles and other programs read; primes typed as ′ or ″ are kept as apostrophes too.
- **Drawing:** ACS style raises the number, as in R¹, because a subscript would read as a count, as R₂ for two R groups; primes are drawn as ′ (`placeholderSpans` in `renderer.dart`). The R sits on the atom.
- **Ar** is also argon, so it's in `ambiguousLabels` like Ac: typed, even as ar, it's aryl, and the atom's popup switches to Argon. As for Ac, Pr and Ts, the popup's second row starts with the two readings, then a divider, then Expand or Add Definition, greyed out while the element is chosen, so switching doesn't move the buttons.
- **Warnings:** R and Ar may form two bonds, as in a linker –R– or an arylene –Ar–, and X one (`placeholderBonds`); more get a warning. Stereo analysis tells different placeholders apart (`_symmetryClasses` includes the label), so a centre with R¹ and R² is one, while one with R twice isn't.
- **Numbers in exports:** `rGroupNumbers` gives each R group a number: R¹ keeps 1, and R, R′, R″ and R‴, in that order, take the lowest numbers no numbered one uses. Atoms with the same label share one.
- **SMILES:** R groups are `[*:1]` with that number, which RDKit reads and its R-group decomposition writes, and X, Ar and attachment points `*`, any atom. A charge stays, as in `[*-:1]`.
- **Molfiles:** R groups are `R#` atoms with their numbers in `M  RGP`, with an alias where the label isn't R and its number, such as for R or R′; X is the halogen query atom `X`, Ar `*` with the alias Ar, and an attachment point `*` without one. RDKit reads R# as `[1*]` and X as a halogen query. Reading turns them back into labels.

### Attachment points

- An atom labelled `*` (`attachmentPointAlias`, `isAttachmentPoint`), typed like any label. Aliases ride along in every copy and file, so it needs no field of its own and no new `.chemkova` version; older readers show a `*`.
- With one bond it's drawn as a short wavy line across that bond's end, as IUPAC marks where a fragment connects (`attachmentMark` in `renderer.dart`, built from the wavy bond's `_wave`), without a label or hover label. Without bonds it shows its `*`, and a click draws its bond to the right, as after a definition's text (`_freeDirection`); with more than one it gets a warning.
- Its popup has only the trash can, as it has no charge.
- A hover card explaining it and Attachment Point in the empty canvas's popup were tried and dropped: the card was noise, and Add Definition gives an attachment point where it's needed.

### Definitions

- A legend beside the drawing says what placeholders stand for, as on paper (`readLegend` in `lib/src/editor/legend.dart`). Its definitions are texts whose first line is placeholders, an equals sign and perhaps labels separated by commas, such as "R¹ = Me, Et" or "R¹, R² = H", read whatever their scripts, so R1 typed with a subscript counts too.
- A fragment with one or two attachment points belongs to the nearest definition text before it on its line: its first attachment point within a bond length above or below the text's first line, and after its end by at most ten bond lengths. So a fragment the text runs into isn't one.
- **Moving:** dragging a definition's text moves its fragments with it, as captions move with their structure, along with any groups they're in (`Editor._dragMovesFrom`, `_fragmentsOfDefinition`), so the legend can be moved without leaving them behind or handing them to another definition. Carried along, they neither snap nor merge with atoms they come near, so a legend dropped beside the structure stays apart from it. A fragment dragged by itself still moves alone, which is how it moves to another definition, and with Shift the text moves alone. A selection moves only what's selected, as for groups.
- **Snapping:** unless snapping is off, as with Shift, the legend snaps into the layout Add Definition and opened RGfiles give it, within the usual snap distance (`fragmentSnapShift` and `definitionSnapShift` in `legend.dart`, `Editor._legendShift`):
  - A fragment dragged alone goes with its first attachment point on a definition's line, half a bond length after its text, or with its box a bond length after another of its fragments, whichever place is nearest; with neither near, it snaps onto the line alone, as long as it's after the text. This comes before snapping onto atoms and bonds.
  - A definition dragged by its text, even one without fragments, lines its text's left edge up with another definition's, and its line with another's, or puts its row, the text with its fragments, half a bond length below or above one it overlaps sideways, the nearest in each direction. It snaps onto nothing else.
- **Order:** attachment points, and a placeholder's bonds, count left to right, then top to bottom (`attachmentOrder` in the core), so a linker drawn the way it's used keeps its direction.
- **Showing what belongs together:** whenever a definition's text, one of its attachment points or a placeholder it defines is highlighted itself, by hovering, dragging, alone or in a dragged selection, such as a fragment moved by its attachment bond, or its popup or field being open, the others get the green highlight too (`Editor._definitionLinks`, read from the drawing as it would be, so a text dragged up to a fragment, or a fragment dragged up to a text, shows the other once it would take it). So it's clear a typed "R¹ = …" was read as a definition, and which fragment it takes. A placeholder links to all its definitions, an attachment point to its own fragment's attachment points and its definition. The fragment's other atoms and bonds link to nothing, as they're the structure drawn, so their popups look like any other.
- **Warnings:** a definition nothing in the drawing uses, such as R² = Me without an R², gets a warning on its text, with an orange band behind it (`AtomWarning.onText`, `TextWarningOp`) and a card on hover; a placeholder in another definition's fragment counts as a use, as in R¹ = CH₂R². A fragment whose attachment points don't match the bonds of the placeholder it defines, such as one for an R with two bonds, gets a warning on its first attachment point (`legendWarnings`, which the renderer and `Editor._warningsOf` add to the molecule's), and isn't offered by Expand. Placeholders drawn with different numbers of bonds get none, as it's open which is meant.
- **Add Definition**, in the second row of a placeholder's popup, after its Expand buttons, writes "R¹ =" a bond length below the drawing, or half a bond length below the box around the definitions there, fragments included, with a bond from an attachment point after it to draw on from, or for a placeholder with two bonds a carbon between two attachment points, in one undo step (`Editor.addDefinition`). The view follows, panning as little as it takes, or zooming out to show it with what was in view (`DrawingCanvasState._bringIntoView`).
- **Expand** shows before it once there's a definition: one button, or "Expand to …" for each option when there are several, naming a fragment by its formula in Hill order, such as C₆H₅ (`optionName`). A label goes in as if typed; a fragment's atom bonded to the attachment point takes the placeholder's place, with the attachment bond laid onto the placeholder's bond, the fragment or its mirror image, whichever is clearer of the other atoms, with wedges and hashes swapped in a mirror image so its stereocentres stay (`expandFragment`). One undo step, and the definition goes, text and fragments, once no atom outside the legend has the placeholder (`Editor.expandPlaceholder`). A placeholder with two bonds takes fragments with two attachment points: the second takes the place of its second neighbour, and what lies beyond moves there as a whole, turned so its bond comes in along the attachment bond, or, where it's joined to the rest another way, as in a ring, the bond stretches instead. Only fragments with as many attachment points as the placeholder has bonds are offered.
- Placeholders inside the legend's fragments get neither button, as they're definitions themselves.
- **Exports:** SMILES, Save molfile… and their export warnings leave the legend's fragments out of the structure (`withoutLegend`); the texts are left out as ever. Export As shows **Save molfile with R groups…** while there are definitions, which writes an MDL RGfile (`writeRGroupMolfile`, the core's `writeRGroupFile`): the structure, then a `$RGP` block for each defined placeholder with a `$CTAB` for each option, its attachment points left out and the atoms bonded to them marked in `M  APO` as 1 and 2, or 3 for one bonded to both. R# atoms with two bonds get their neighbours in order in `M  AAL`, only in RGfiles, as ChemKova's molfile reader and others refuse it. Written labels become fragments of their own, with known groups as their atoms, marked as superatoms in their `$CTAB` as in plain molfiles, so ChemDraw shows the label (`optionMoleculeWithGroups`, `writeRGroupFile`'s `fragmentSuperatoms`). Defined X and Ar become R# atoms too, numbered after the R groups, keeping their labels as aliases, as RGfiles define nothing else. ChemDraw and Marvin read RGfiles, RDKit doesn't, so plain molfiles stay the default.
- **Opening RGfiles:** Open reads a .mol file starting with `$MDL` as an RGfile (`isRGroupFile`, the core's `readRGroupFile`, `FileFormat.read`), as ChemDraw saves them as .mol too. Each `$RGP` block's fragments get their attachment points back as `*` atoms, bonded to the atoms `M  APO` marks and pointing away from their other bonds, and are named by the alias of the structure's R# atoms with that number, so X and Ar stay themselves. `M  LOG` and `M  AAL` are left out, as they change nothing drawn; ChemKova reads a linker's order from where its bonds are. `documentFromRGroupFile` in `legend.dart` then writes each definition below the structure as Add Definition would, an "R¹ =" text with the fragments after it, each turned so its first attachment point is on the left, on the text's line, and its bond, or the way to a linker's second point, points right, so `readLegend` reads them as before. Fragments beyond the text's reach start a row of their own with the text again. A fragment's superatoms are contracted once its attachment points are back, as `contractSuperatom` needs the bond to the rest, and a fragment that is then one labelled atom with its attachment points goes into the text as typed, styled as typing would, so "R¹ = H, Me, CO₂Me" comes back as written (`_writtenLabel`); a fragment drawn as one labelled atom, such as \*–OMe, comes back as text too. Other fragments, and a lone carbon without a label, stay drawn, and RGfiles from programs that write groups as plain atoms come back drawn.

## Charges

### Setting a charge

- `Atom.charge`; the core already handled charges in valence, SMILES and molfiles.
- Typed at the end of a label, such as NH4+, O- or Fe2+. A count before the sign counts as the charge only after a lone element symbol, so NH4+ keeps its hydrogens. Otherwise the label text writes the count after the sign, as in CH2+2.
- The atom's popup has Charge + and Charge − before a divider and the trash can, shown as pictures like the bond popup's: the atom's element with the sign raised, as in C⁺ and C⁻ (`TextStylePicture`), not the typed label, which can be long or have counts a picture wouldn't lower. They apply the typed label with the charge in one undo step and keep the field open, so a second click makes 2+. Their tooltips, Charge + (key +) and Charge − (key −), name the keys, which do the same over an atom.
- \+ and − over an atom do the same. Element keys keep the charge, and Delete over a charge removes it.

### Drawing a charge

- A charged carbon in a chain stays unlabelled, with a bare charge beside the vertex.
- Charges are `ChargeOp`s, laid out by `chargeShape` in `lib/src/editor/charge_layout.dart` with the label widths of each output, because the charge sits outside the label: a fixed radius around an unlabelled atom, a fixed gap around a label's capitals and, kept apart, around each subscript (`_labelBoxes`), so a charge after hydrogens, as in CH₂⁺ or NH₄⁺, sits over the low subscript as close to the H as after a capital. Keeping its gap from the whole label's box, subscripts included, left it floating far from the letters.
- Without a direction, an unlabelled atom with two bonds has its charge straight out between them on their open side, as above a chain's upper vertex and below its lower one, or above a straight chain (`_clearDirection`). Any other charge goes to the upper right, after the label's capitals, or the nearest direction clear of the atom's bonds. Dragging snaps back to that place, so it follows.
- The pointer turns into the move cursor over a charge, as it can be dragged (`Editor.isOverMovable`).
- Dragging the charge turns it around its atom and keeps that as `Atom.chargeAngle` (degrees, molfile coordinates, saved in `.chemkova` files, which older readers ignore). Dragging it to within about a third of a bond of where it's placed by itself, or, with the pointer further from the atom than that, to within 20° of its direction (`Editor._chargeSnapTurn`), as the charge keeps its distance however far out the pointer swings, snaps it there and forgets its direction (`Editor._automaticChargeCentre`, `Editor._chargeSnapDistance`), so it's placed automatically again, such as inside the curve or circle of delocalised bonds (see "Delocalised bonds").
- A charge right under the pointer wins over its atom, but the extra room around it, which makes the small sign easy to grab, counts only away from atoms.
- Signs are drawn as lines, not glyphs, so every export draws them alike. ACS settings don't size them, so they follow ChemDraw's look.
- Settings → Circled Charges (a setting, `circledCharges`) draws them in circles (`CircleOp`), as many German textbooks do. ACS style writes them plain, so it's off by default. Circles are larger than plain signs, and boxes take charges in (see "Aligning and distributing"), so changing it lays the drawing out again around them (`Editor.circledCharges`), without an undo step, as nothing was edited; the drawing then counts as changed if the layout moved anything.
- The superscript signs of texts, as in H⁺, NAD⁺ or Cu²⁺ on an arrow, are drawn as atoms' charges are, the same size and circled with them (see "Texts in the drawing").

## Warnings

### Valence

- Atoms with more bonds than their valence allows, or fewer because of typed hydrogens, get a light orange highlight behind the atom or its label, shown on screen only.
- A plain-language explanation appears in a panel below the canvas. It names the atom's charge, as in "C with a charge of 2− has 3 bonds, but can form at most 2.", because a charge changes how many bonds an atom forms.
- A hydrogen with more than one bond is flagged too.
- A ring drawn with a circle that's only aromatic by Hückel's rule with a + or − on one of its carbons, as Aromatise leaves the C₅H₅ ring of ferrocene, is flagged on all its bonds, as the charge can go on any of its carbons, saying which sign it needs (`_missingChargeMessage`), or that its carbons need charges where several lack them. The carbon a bond short isn't flagged on its own as well. Export As shows it too, as SMILES writes such a ring in Kekulé form, only the drawing counting it as aromatic. It's a warning, not a block, as ferrocene is drawn without the charges.

### Stereo

- Wedges and hashes that `analyzeStereo` leaves out of SMILES get a warning with a light orange band behind them (`BondWarningOp`) and the reason in the panel.
- `MoleculeStereo.ignoredCentres` gives the reason as a `StereoProblem`, and `warnings.dart` words it. It's found, as SMILES finds it, on the structure with known groups expanded, so a Me label and a drawn CH₃ count as identical neighbours.
- Bold and perspective bonds outside rings get a warning where a wedge in their place, from the perspective bond's narrow end or either end of a bold one, would make a stereocentre that isn't one yet (`_depthOnlyAtCentres` in `warnings.dart`), as they only show depth and are easily taken for wedges.
- Wedges and hashes that contradict each other also get a link to IUPAC's 2006 recommendations on drawing stereochemistry (`AtomWarning.link`), shown after the warning in blue, as it leaves ChemKova, and opened in the browser with `url_launcher`.

### The panel

- It shows the first warning on one line, with Show all when there are more or when it's too long for the line.
- The full list wraps long warnings.
- Its text can be selected and copied, with Ctrl+C or the right-click menu (`CopyableArea`); its buttons and link are left out of the selection. While it holds the selection, the drawing's keys are paused as while typing (`EditorScreen._isTyping`), and a click elsewhere gives it up.
- "Warnings are deactivated." is in orange (`warningText`), like the warnings.

### On hover

- Hovering over a highlighted atom or bond shows its warnings in a light orange card below it, placed like a popup (`Editor.hoveredWarnings`, `DrawingCanvasState._hoveredWarnings`).
- Its lines are balanced (`_BalancedText`), as narrow as the number of lines allows, so the last line never holds a lone word.
- It's left out while a popup or field is open or the pointer is pressed. It lets the pointer through, so it leaves out the IUPAC link, which stays in the panel.
- It adds to the panel rather than replacing it, as touch screens can't hover.

## Selection

### Selecting

- A drag from empty space, or with Shift from inside a ring, selects what's inside its rectangle: atoms, the bonds between them, and texts and arrows whose middle it encloses.
- `Editor` keeps what's selected as `_Parts`, a record of atom, text and arrow ids, which bounds, transforms and the selection's highlight take. A bond counts as selected when both its atoms are.
- Ctrl+A selects everything.
- Select in an item's popup selects just that item (see "Hover and popups").
- There's no Edit menu on purpose: the rectangle selects without a keyboard.

### What clears it

- Any press outside the selection clears it. A click then does nothing else, while a drag selects or draws as usual.
- A click on the selection only clears it too.
- **Light selections:** a ring just placed from a number key or the Templates panel, or an arrow from the popup of empty canvas, is selected, so it can be moved, turned and mirrored right away, but lightly (`Editor._lightSelection`): a press on it clears it, and a click on its atoms, bonds or ring does what it would do anyway, such as drawing on from an atom, cycling a bond or opening a ring's popup, so placing a ring costs no extra click. A click beside it only clears it, as for any selection, so getting rid of it places no atom. A drag from it still moves it, and it stays selected and light once dropped. Keys that act on the selection or what's under the pointer, such as element keys, + and − or Delete, act on what's under the pointer over a light selection, so O over one atom of a new ring changes only that atom (`_pointerWinsOverSelection`), and clear the selection, as drawing on from it does (`_dropLightSelection`). Deleting a ring just placed keeps what it shares with other rings, as its popup's trash can does (`_placedRingSelected`). Any other selecting, such as Shift+click or a rectangle, makes it an ordinary selection.
- Opening a popup or label field clears it.
- Esc clears it, but first drops whatever is being dragged, such as a bond, a moved or turned selection or a selection rectangle, leaving the drawing as it was.
- New and Open clear it.
- Undo and redo keep it, without atoms they take away, so undoing a move leaves the same atoms selected.

### The highlight

Light blue (`SelectionOp`s, on screen only), drawn as one smooth shape:

- round-ended bands from atom to atom behind bonds, or from the far letter of a label a bond leaves from, as it's drawn (`bondEnds` in `renderer.dart`),
- dots of the same width behind unlabelled atoms,
- behind labels, the hover highlight's frame, with corners as round as the bands' ends, which run into it from the atom's centre.

Selected atoms and texts, and already those a rectangle being dragged would select (`Editor._shownSelection`), leave out their warnings' orange highlights (`renderDocument`'s `quietAtomIds` and `quietTextIds`), which have the same shape and would hide the selection. They come back once it's cleared, and the panel still lists them.

### Moving

- Dragging a selected atom or bond, or empty space inside the selection's box, moves it. The arrow keys nudge it by a point on the page, presses in a row being one undo step (`Editor.nudgeSelection`).
- It snaps as ring templates do, within half a bond length, so bonds keep their lengths and angles. The first that applies wins:
  1. one of its bonds whose ends come near a bond outside it is laid onto that bond (`Editor._bondSnap`);
  2. its atom nearest to an atom outside it lands on it;
  3. a bond joining it to the rest of the drawing gets the usual length and points in a 15° step from the outside atom's other bonds, as a bond being drawn does (`Editor._attachmentShift`).
- Templates and selections share their snapping in `lib/src/editor/snapping.dart`: the snap distance, the merge distance, the nearest atom, and the shift that lands the nearest corner or atom on an atom.
- Atoms outside the selection stay, so bonds to them stretch.
- It stays on the canvas (`Editor.visiblePage`, the page in view, which the canvas sets as it's laid out), so it can't be dragged under the menus or the Templates panel. Rings and conformations placed in space stay on it the same way.

### Merging

- Selected atoms dropped onto atoms outside the selection merge into them (`Editor._merged`), each into the nearest, shown beforehand by a green highlight on it.
- The atom it lands on keeps its place and its element, unless it's a plain carbon and the dropped one isn't, and takes over the bonds, so a bond dropped onto a bond merges into it.

### Turning

- The handle above it (`RotationHandleOp`), a curved arrow of a third of a circle with heads at both ends, turns it around the box's middle in 15° steps. It's centred on the selection's middle. It sits on a white disc that leaves ACS's margin width (1.6 pt) around the arrow, as bonds leave around labels, with the close part of the popups' even shadow round it (`floatingEdgeShadow`), as wide on screen at any zoom, rather than an edge. Their wider glow made it stand out more than the drawing. It's drawn over everything else, and a press on the disc grabs it before any atom, bond, text, arrow or charge under it (`Editor._selectionPartAt`), so it can always be turned; clearing the selection reaches what's underneath. The handle turns with the selection, has a hand pointer over it (Windows has no grab pointer), a tooltip, "Rotate" (`_rotationHandleTooltip`, on a box that lets the pointer through to the canvas), and moves aside when its place is off the canvas: level with the selection's middle to its right or left, where the popup below can't cover them, or else below it.
- The mouse wheel turns nothing: only the handle turns.
- Selected atoms that arrow-key nudges move onto others merge with them, as when a selection is dropped. Nudging on parts them again, as each step goes on from the drawing before the merge (`Editor._stepSelection`).
- Turning keeps it on the canvas, shifting it as little as needed.
- Charges that were dragged turn with their atoms.
- Texts keep upright while their places turn, so a selection of texts alone has no rotation handle. Arrows turn with it, so a selection with arrows has the handle; one joining two structures flips instead (see "Arrows between structures").

### Reflecting

- **Mirror** in the selection's popup, ⟵|⟶ after Add Formula (`_MirrorIconPainter`), with Mirror as its tooltip, reflects the selection left to right across its box's middle, in one undo step (`Editor.reflectSelection`). Top to bottom is the same followed by half a turn, so it needs no button of its own. It was a ⟵|⟶ handle beside the rotation handle at first, which crowded it.
- Wedges and hashes stay, so stereocentres invert and the selection becomes its mirror image. Expand mirrors a group's tail the other way, swapping them, because there the molecule has to stay the same.
- Charges dragged by hand and double bonds' second lines (`Bond.doubleBondSide`, for bonds with both atoms selected) are mirrored with it. Texts stay readable, so only their places move; arrows point the other way.
- Like the rotation handle, it shows only for selections with atoms or arrows (`Editor.canReflectSelection`), and not while the selection is being dragged or turned.

### Groups of items

- An item is a connected structure, a text or an arrow. **Group** in the selection's popup joins the items the selection has a share in, a partly selected structure as a whole, into one group, such as an ion pair (`Editor.groupSelection`), and selects all of it. It's greyed out for fewer than two items, a group counting as one, and merges groups it takes in. **Ungroup** is greyed out unless the selection has a share in a group, and splits it again. Each is one undo step.
- Dragging a bond, a ring's inside, a text or an arrow's body moves its whole group (`Editor._dragMovesFrom`, `_withGroups`), shown selected while it's dragged. Holding an atom, a bond or a ring still picks up only that, and an arrow's ends still stretch it.
- `ItemGroup` in the core's `Document` holds atom, text and arrow ids. A structure belongs when any of its atoms is in it, so atoms drawn onto it later belong too. Each change drops ids of deleted items and groups left with fewer than two items (`Editor._withLiveGroups`), so an atom given a deleted one's id joins nothing.
- `.chemkova` files save them as `groups` without a new version, as older readers ignore them and only lose the grouping. Copy and paste keep groups among what's copied.

### Aligning and distributing

For what belongs nowhere, such as a legend or a column of starting materials; what belongs together is laid out by itself (see "Captions and texts on arrows" and "Arrows between structures").

- **In the selection's popup**, between Mirror and the trash can (`DrawingCanvasState._arrangeActions`), laid out like the bond and ring popups: pictures of what each does (`_ArrangeIconPainter`), with tooltips naming them, in groups set apart by thin lines: grey bars of different lengths lined up against a black line on the left, through the middle or on the right, then the same standing up against the top, the middle or the bottom, then for Distribute, across and down, a grey block between two black lines, the outermost items that stay, with small double arrows showing the gaps made equal; three blocks alone were tried and dropped, as they didn't say what happens. It's always there, dimmed where it doesn't apply as the ring popup dims its pictures, so the popup keeps its shape, and the popup stays after a choice, so a horizontal and a vertical one can follow each other. Each choice is one undo step, and the selection stays. Tried and dropped: a menu from an Align button, which covered the items it moved, and a second row of text buttons after "Align" and "Distribute" headings, which looked like buttons, greyed out or not.
- **Items** (`Editor._selectionItems`): each structure the selection has a share in, whole even when partly selected, each free text and each arrow, with a group as one item and a definition with its fragments as one item (see "Placeholders"). Captions, texts on arrows, texts at brackets, and reaction pluses and arrows that join anything, even at one end, aren't items, as they're laid out from what they belong to and follow it.
- **Brackets:** when the selection reaches beyond a pair of brackets, all they enclose is one item, even when only part of it is selected, lined up by the brackets' box with the texts at their corners, so a bracketed set of resonance structures lines up with what's beside it and isn't pulled apart. A selection within one pair of brackets lines up the items inside, and the brackets follow, as tidying what's inside is what's wanted there. Unlike groups, which exist to move as one, brackets only enclose, so they're one item only from outside.
- **Boxes:** an item lines up by its box as drawn, a structure's with its labels and charges, measured with the font's widths and the Circled Charges setting (`LabelMetrics`), but without its captions, as `_boundsOf` gives it. Centre and Middle leave charges out (`withCharges: false`), as joined arrows and pluses do, so Na and Na⁺ line up level; the edges take them in.
- **Align** (`Editor.alignSelection`, `ItemAlignment`) moves each item onto an edge or the middle of the box around them all, so Left takes them to the leftmost. It's greyed out for fewer than two items (`Editor.canAlignSelection`).
- **Distribute** (`Editor.distributeSelection`) puts the items in order by their middles, keeps the first and last where they are and moves the others so the gaps between their boxes are equal. Both are greyed out for fewer than three items (`Editor.canDistributeSelection`).
  - **Rows:** it works row by row, or column by column for Distribute Down: items whose boxes overlap across by at least half the smaller one's share a row (`inOneRow`, as captions share a line), so the top and bottom rows of a rectangle of reactions aren't mixed. Each row of two items or more is spaced on its own, keeping its own outermost items; an item alone in its row stays. When no two items share a row, as in a staircase, they're all one row, as before rows.
  - **Pluses and arrows:** reaction pluses and arrows joining items of the row, arrows joined at one end included, count as blocks between them with their current width and length, so the two sides of a plus and both ends of an arrow are gaps like the others. They aren't moved themselves but follow what they join, the plus halfway between its items, so each side gets the gap. Arrows across the row, such as one down to the next row, are left out. A joined arrow then keeps the length it had, as its ends take the plus's gap (see "Gap" under "Arrows between structures"), so with a plus in the reaction its gaps match the rest; without one, its ends stay half a bond length from what it joins and its length takes the rest. An arrow freed with Shift keeps the length it was drawn and is spaced like any item.
  - Boxes here leave out the highlight's padding, so items, pluses and arrows are measured alike.
- Structures moved onto one another don't merge, unlike when dropped, as nothing was aimed there.

### Copy, cut, paste and delete

- The selection's popup below it holds Copy, Cut, Save as Template… and Save as Group… (see "Custom templates" and "Custom groups"), a divider, Add Number and Renumber (see "Compound numbers"), Add Formula (see "Formula captions"), Delocalise or Localise (see "Delocalised bonds") and Add Brackets (see "Brackets"), a divider, Group and Ungroup (see "Groups of items"), a divider, Mirror (see "Reflecting"), a divider, the align and distribute pictures in three groups set apart by dividers (see "Aligning and distributing"), a divider and the trash can. They go from the clipboard to what's drawn, what belongs together and where things sit, so the text buttons come first and the pictures together after them. It keeps clear of the rotation handle as well as the selection, so going above the selection when there's no room below doesn't hide the handle. It keeps its shape, as the ring popup does, so buttons don't jump as the selection changes: those that don't apply are greyed out rather than left out. It's there so it can be copied and deleted without a keyboard, their shortcuts in their tooltips, such as Ctrl+C, which don't repeat the buttons' names, so they're found while the popup stays short. The keys do the same, and Delete or Backspace deletes it.
- Copying puts the selection on the clipboard through the runner's `copyImage` (`lib/src/ui/clipboard_image.dart`; `windows/runner/clipboard_image.cpp`, `linux/runner/clipboard_channel.cc`):
  - the selected part (`Editor.selectedPart`) as a `.chemkova` file, under a private clipboard format which only ChemKova reads, so Word and PowerPoint paste the picture instead: "ChemKova Drawing" on Windows, `application/x-chemkova-drawing` on Linux;
  - the pictures of Copy image: the EMF, PNG and bitmap on Windows, the SVG and PNG on Linux.
  Elsewhere, without the channel, the file goes on as text.
- Holding or right-clicking empty canvas opens a popup with Paste, greyed out while the clipboard holds no drawing, which pastes there, Text (see "Texts"), and after a thin line a + in the labels' font (`TextStylePicture`), which places a plus (see "Reaction pluses" under "Texts"), and after another a picture of each kind of arrow (`ArrowPicture`), which places one (see "Arrows"), with Ctrl+V, T and + in their tooltips, and the arrows' names in theirs. The plus and arrows are pictures, as what they place says more than a name, and were a text button and the Templates panel's Arrows section before.
- Ctrl+V pastes at the pointer, or, away from the canvas, where a clicked ring template goes, with the view following (`Editor.paste`).
- The pasted copy becomes the selection, stays on the canvas, and is one undo step. Where it would overlap the drawing, it goes to the nearest free space in view instead, as a clicked ring template does, so it merges with nothing and covers nothing until it's dragged onto the drawing, where it merges as any dropped selection does.

### Shift

Holding Shift turns all snapping off (`Editor.snaps`):

- bonds being drawn point anywhere and don't join an atom near where they end, only one under the pointer;
- templates go around the pointer instead of onto atoms and bonds, joining only atoms their corners land right on;
- a dragged selection lands where it's dropped;
- the rotation handle and arrow handles turn freely.

Changing Shift updates a bond being drawn and a dragged selection or template at once.

Shift also adds to the selection instead of replacing it (`Editor.extendsSelection`): a drag from empty space adds what it encloses, and a click on an atom, bond or text adds it, or takes it out if it's selected. The canvas reads Shift with each pointer event, and `EditorScreen` when Shift alone changes, so a dragged selection's preview updates at once.

## Rings and the Templates panel

### The panel

- `lib/src/ui/template_panel.dart`, docked to the right of the canvas by default.
- A heading with two tabs, Templates and Groups (see "The panel's Groups tab"), drawn as tabs: both bold, so neither changes width, the shown one dark with a bar along its bottom, on a thin line across an upright panel, the other grey. A click switches them, a setting (`groupsShown`). An underlined bold tab beside a plain grey one was tried first, and looked off; then sections, each with an arrow beside its subheading that opens and closes it (closed ones are a setting, `closedTemplateSections`), so the panel stays short as more kinds of templates come. The sections are Rings and Conformations, then the custom templates' (see "Custom templates"). Arrows were a section too, until they moved to the popup of empty canvas.
- The pictures are the templates themselves, so templates are an exception to naming commands in text. Their names, such as Cyclopentadiene, show as tooltips, with the number key that places it over empty canvas, if any, as in Benzene (6); custom templates' too.
- The panel fits what it shows until its edge towards the canvas is dragged: the line between them, or the last 5 pixels of the panel beside it, which show a resize cursor. Then it keeps that width when it stands upright, or that height along the top or bottom, as settings (`templatesWidth`, `templatesHeight`), kept apart so docking it elsewhere and back keeps both, and saved when the edge is let go. It's at least as wide as the rings side by side and the heading, or as high as a title and two rows of rings (`TemplatePanel.minWidth`, `minHeight`), and at most half the window, a size saved in a larger window shrinking to fit. A double-click on the edge fits it to what it shows again. Section titles too long for a narrowed panel end in an ellipsis. More custom templates fit in a line then (see "Custom templates"); rings and conformations stay as they are.
- Dragging the panel's heading to another edge of the window docks it there, with a tinted band showing where. Dropping it in the middle leaves it where it was. Settings → Templates Panel → Left, Right, Top or Bottom does the same without dragging. The side is a setting (`templatesSide`), shared by all windows.

### Ring templates

- Rings holds pictures of every ring from three to eight atoms, saturated and unsaturated, side by side, or in two rows when the panel lies along the top or bottom.
- **Dragging** a ring onto the canvas shows it where it would go and drops it there.
- **Clicking** one places it where there's room (`Editor._freeSpot`): in the middle of the page in view if it's a bond length clear of every item's box (each structure with its labels, each text and each arrow), or else at the clear spot in view nearest to the middle, the one to the right and then below winning among spots as near, or else, with no room in view, to the right of the drawing at its middle height, as a clicked arrow goes, and the view follows (`DrawingCanvasState.bringIntoView`, as for Add Definition). It used to go to the middle unless an atom was there, and landed on texts and arrows.
- Either way, the ring is then a light selection (see "What clears it" under "Selection"), so it's moved, turned and mirrored as any selection is.
- The geometry is in `lib/src/editor/ring_template.dart`, without Flutter.

### Custom templates

- Any `.chemkova` file or molfile in the library's `Templates` folder is a template (`lib/src/ui/template_library.dart`). The library is a folder holding `Templates` and `Groups`, for custom groups (see "Custom groups"). By default it's the app folder beside the settings (`%APPDATA%\ChemKova`, `~/Library/Application Support/ChemKova`), and on Linux `$XDG_DATA_HOME/chemkova` or `~/.local/share/chemkova` rather than the state folder the session uses, as templates are the user's own work (`defaultLibraryFolder` in `app_folder.dart`).
- Settings → Library…'s Folder part shows the library's path, with Change… and Use Default on its right, as every button that changes something in the dialog is on the right, says when it can't be read, and chooses another library with Change…, such as a network drive a team shares or a USB stick on lab PCs that wipe the profile at logout, or goes back with Use Default. Choosing the `Templates` folder itself, easily done while the dialog showed its path rather than the library's, chooses the library holding it, unless it holds a `Templates` folder of its own (`TemplateLibrary.libraryFor`). The dialog stays open after either, showing the new folder with its templates and groups, and when choosing is cancelled. The choice is a setting (`libraryFolder`), unset for the default. It was a Library Folder… dialog of its own at first, beside Library…, and was moved into it so the library is in one place.
- Files directly in `Templates` make the Custom section; each subfolder makes a section on the same level, such as Reagents – Custom, holding every file below it at any depth, as deeper folders only keep files tidy. Sections and files are in alphabetical order, ignoring case. Closed ones are kept as `custom` and `custom/<folder name>` in `closedTemplateSections`.
- While there are no custom templates at all, the Custom section says where they come from, with Open Folder below, both lined up with the section's title; once a subfolder has some, an empty Custom section is left out.
- Each template is a picture of its drawing, scaled down to fit a button two rings wide (one per row when the panel stands upright, two above each other when it lies along the top or bottom), never larger than print size, with lines at least a pixel wide. In a panel given a size by its edge, the buttons keep their size, and as many go side by side as its width has room for, or above each other as its height has room for along the top or bottom, so more show at once. Growing the buttons with the panel was tried first, but it blew small drawings up into large empty buttons. The tooltip names it, with its path inside the section when it lies deeper down, to tell apart files of the same name.
- A file that can't be read, such as an empty drawing or one from a newer ChemKova, is greyed out with a broken picture; its tooltip and a click say why.
- Every window reads the folder when it starts, when it gets the focus again, and when the library changes, so files added in a file manager or another window show up; only files whose modification time changed are read again.
- **Save as Template…** in the File menu saves the whole drawing, greyed out while it's empty, and in the selection's popup, after Cut, the selection, as Copy would copy it: with texts, arrows, brackets and groups. It's a `.chemkova` file in the library, so it's added to the panel with nothing else to do. Selection-only commands stay out of the File menu.
  - A dialog asks for a name, filled in with the drawing's file name when it has one, and a section: Custom, each subfolder of `Templates`, or New Subfolder…, which asks for the subfolder's name. It offers the section saved in last, while the window is open. Enter saves.
  - Names follow Windows' rules everywhere, as a library on a network drive may be opened from Windows too: no `< > : " / \ | ? *`, no space at either end or dot at the end, and none of Windows' reserved names such as CON or COM1 (`TemplateLibrary.nameProblem`). The problem shows below the fields once something is typed, and Save is greyed out meanwhile.
  - A template of the same name in the same section is only replaced after asking.
  - Its section opens in the panel if it was closed, so the new template shows there.
- **Settings → Library…**, under the Files heading, also tidies the templates and groups without a file manager (`lib/src/ui/library_dialog.dart`). Below the Folder part, while the folder can be read, a Templates tab and a Groups tab each start with what they hold and Open Folder, which closes the dialog and opens that folder (created if missing, through `url_launcher`). The Templates tab lists each section with its templates as rows: the picture, the name (with the path inside the section below it when the file lies deeper down, or why it can't be read, wrapped onto more lines rather than cut short), the number key that places it, if any, and Rename…, Move… and Delete. It shows the library as the panel does and updates at the same moments: the window reads the library once, when it gets the focus back or something is saved or changed, and tells both (`_libraryRead` in `editor_screen.dart`). So files changed in a file manager or another window show while it's open. At first it read them only when opened, and then briefly with a focus listener of its own. The Groups tab is described under "Custom groups".
  - Rename… asks for a new name, by the same rules as Save as Template…, keeping the file's folder and extension, so a molfile stays one. Move… offers Custom, each subfolder and New Subfolder…, and moves the file directly into that folder; it's greyed out for the section the file is already directly in. Both share Save as Template…'s dialog (`TemplatePlaceDialog`, `lib/src/ui/template_place_dialog.dart`).
  - Delete asks first, showing the file's path, and says when a number key places the template. Deleting is for good, as Dart can't move files to the bin.
  - A name another file has already is refused with the reason in a popup, but changing only its case isn't, as Windows finds a file under any case of its name.
  - Number keys follow a renamed or moved template, and place nothing once it's deleted (`_templateMoved` in `editor_screen.dart`).
  - Folders a move or delete leaves empty are deleted, up to `Templates`, so an emptied section is gone from the panel and from the section lists.
- **Clicking** a template places it as Paste does (`Editor.addTemplateAt`): in the middle of the view, or the nearest free space, so it covers nothing.
- **Dragging** one onto the canvas adds it to the drawing, centred on the pointer, and moves it as a dragged selection (`Editor.dragTemplate`, `dropTemplate`), so it snaps and merges as one does (see "Moving" under "Selection"), and Shift places it freely. Dropping it adds it in one undo step; leaving the canvas, or Esc, takes it out again, Esc until the drag ends. It used to be placed where dropped, merging only atoms that landed right on others, which made joining it to a bond fiddly.
- Either way it's a whole drawing, with its texts, arrows, brackets and groups, and then a light selection, as a placed ring is.
- Placing one takes in the custom groups its file carries, as opening or pasting a drawing does (`CustomTemplate.definitions`, `_takeInGroupsOf` in `editor_screen.dart`; see "Custom groups"): unknown ones are added, marked new from the template's file name, and one that means something else here becomes the drawing's own, with Choose… in its warning. Templates were read straight into drawings at first, which dropped the definitions, so a colleague's template in a shared folder turned their group into the user's own of the same label.

### Number keys

- Each number key, 0 to 9, places what Settings → Number Keys… chose for it, which depends on what's under the pointer (`_placeForNumberKey` in `editor_screen.dart`):
  - **Over empty canvas or a bond:** a template, any of the panel's (`canvasKeys`, named as `ring:6`, `ring:6:saturated`, `conformation:chair:mirrored:bold` or `file:Reagents/Boc.chemkova`, in `lib/src/editor/number_keys.dart`). By default 3 to 8 place the unsaturated ring of that size, as before, and the other keys nothing.
  - **Over an atom:** a group, written as its label, as typing it would (`atomKeys`, as typed, such as `NH2`). Rings were left out here, so a key always means one thing over an atom; a ring is dragged onto an atom instead. By default 1 OH, 2 NH₂, 3 COOH, 4 CHO, 5 OMe, 6 Ph, 7 NO₂, 8 CN, 9 CF₃ and 0 CO₂Me, and Expand turns Ph into its ring.
  - R then a digit still makes R¹ to R⁹, which wins over both.
  - A key whose custom template's file is gone does nothing.
- Settings → Number Keys…, under a Keyboard heading, has two sections below each other, On Empty Canvas or a Bond and Over an Atom, each listing the keys in keyboard order, 1 to 0, with what each places, as a picture and name or a label, and Choose… and Clear. Side by side in two columns was tried first, which was too busy. A change counts at once, as the menu's settings do, and Reset to Defaults goes back. Choose… opens the panel's templates as pictures, by section, or the groups in the same sections as the panel's Groups tab, the user's own under Custom (see "Custom groups"), with a field for any other label. It offered a shorter list of 30 common groups at first, fewer than the panel. A cleared key stays cleared, as the maps are written whole to `settings.json`. A custom template whose file is gone shows "File not found" with its path. Assigning keys by pressing them over the panel was suggested and rejected: the dialog is the only way.
- A ring placed by a key snaps onto atoms and bonds as a dragged one does, and a custom template as a dragged one does (see "Custom templates"). Either is then a light selection, atoms it shares included (see "What clears it" under "Selection"), so it's dragged, turned by the rotation handle, nudged and mirrored as any selection is, and bonds to atoms outside it stretch.
- Holding the key does nothing more: the ring used to follow the pointer while the key was held, which felt like a mode, as nothing on screen showed it.
- The same key again is no different from the first press: it places another one at the pointer. Pressing it again used to step through the ring's variants (saturated, unsaturated, its other Kekulé structures), which was dropped so that number keys could be linked to any template. The ring's popup still saturates it and moves its double bonds round. A custom template pressed again without moving lands on the first and merges with it.

### Where a ring goes

- Rings placed by a key or dragged snap onto the drawing when near it (`snapRingTarget`): fused onto a bond when the pointer is near where the fused ring's centre would be, or sharing an atom one of its corners comes near, so bonds keep their usual angles and lengths.
- A ring on an atom shares that atom, its centre in the widest gap between the atom's bonds.
- A ring on a bond is fused there, on the side away from the bond's other bonds.
- A ring in empty space has a flat bottom edge, except hexagons, which stand on a corner like benzene in ACS drawings.
- Ring corners that land on existing atoms use them.
- Unsaturated rings get as many alternating double bonds as fit, only where both atoms have a hydrogen to give up and no other double bond, so benzene fused onto benzene gives naphthalene in Kekulé form.

### The ring's popup

- Hovering inside a ring, away from its atoms and bonds, highlights its inside (`RingHighlightOp`). Clicking, double-clicking, right-clicking or holding there and letting go without moving opens the ring's popup instead of placing an atom. Holding there and dragging moves only the ring (see "Moving atoms and bonds").
- Dragging from there moves the ring's whole structure, as dragging a bond does, with the move cursor over it: its atoms are selected while it's dragged and moved as a selection is (see "Moving"), so it snaps and merges the same way. Dropping it, or Esc, leaves nothing selected, and it shows no rotation handle or Mirror meanwhile (see "Moving atoms and bonds"). With Shift, a drag from inside a ring selects instead, as from empty space.
- `ringAt` in `ring_template.dart` finds the smallest ring around a point, from the shortest ring through each bond, up to 12 atoms. The core's `findRings` does the same up to 24 atoms, for aromaticity; the editor keeps its own, smaller search for speed while hovering.
- The popup is laid out like the bond's, one row of pictures of a ring of its size, drawn as the Templates panel draws them (`RingPicture`, up to eight atoms, which stands for larger rings too), with tooltips naming them, in groups set apart by thin lines, after Select, which selects the ring's atoms (see "Hover and popups"). It always has the same pictures, so they don't jump, and greys out what doesn't apply, dimming the picture as a text button would be:
  - Saturate and Unsaturate, the ring saturated and unsaturated, with what the ring is marked, neither for a partly unsaturated one such as cyclohexene, and Unsaturate greyed out where no double bond fits (`Editor.canUnsaturateRing`). Choosing the marked Unsaturate again moves the double bonds round by one bond, as choosing the marked Double switches a bond's side, and its tooltip says so: clockwise on the page, whichever way round `ringAt` lists the ring (`Editor.rotateRingDoubleBonds`, `rotateDoubleBonds`), such as to benzene's other Kekulé structure. Where they can't move it does nothing (`canRotateDoubleBonds`). It was a button of its own, Rotate Double Bonds, before;
  - Aromatise, the ring with a circle inside (`RingPicture.circled`), with the tooltip naming Hückel's rule, which makes the ring aromatic and draws it with a circle (`Editor.aromatiseRing`, `aromatisedRing` in `ring_template.dart`): with its double bonds as they are if they make it aromatic, or else the first arrangement of alternating double bonds that does, tried with the ones it has and then from none, so cyclohexane becomes benzene and pyrrolidine pyrrole. Where none is aromatic as drawn but one would be with a + or − on the carbon its double bonds leave out, that one is taken, the carbon keeping the hydrogens it would have as the ion, so cyclopentane becomes the C₅H₅ ring of ferrocene and cycloheptane that of tropylium, without the charge, and a warning asks for it (see "Valence" under "Warnings"; `aromaticRings` with `missingCharges`, `chargesMissing`). That carbon's hydrogen is fixed, but it's drawn as a plain corner like the ring's other CHs, with or without its charge (`_isCircledRingCh` in `renderer.dart`), so a CH typed there doesn't show either. A charge put on any carbon of the ring counts: the double bonds kept underneath move round so that carbon is the one left out, and the carbon that lacked the charge gets its hydrogen back (`withRingChargesPlaced`, after each edit). Saturate and Unsaturate give that carbon its hydrogen back too. Only the ring's own bonds are delocalised; a ring fused with it keeps its double bonds unless it's aromatised too. It's marked for a ring with a circle, and greyed out there and where no arrangement is aromatic, even with a charge, such as cyclooctane's (`canAromatiseRing`). Unsaturate is then not marked, and choosing it shows the double bonds again; Saturate takes them away with the circle;
  - the trash can, which deletes the ring but keeps what another ring shares with it, so naphthalene leaves benzene, and removes atoms it leaves as lone unlabelled carbons.
- It stays open after each choice except Select and deleting.

### Conformations

- Below Rings: the chair and boat of cyclohexane, the envelope of cyclopentane, and 1,5-cyclooctadiene as a tub with both double bonds upright on the right, one behind the other, facing a metal to their right, as it's drawn as a bidentate ligand, and the flat six- and five-membered rings of Haworth projections, as pyranoses and furanoses are drawn, all carbon, so the ring oxygen is typed onto the back right corner of the six-membered ring or the back corner of the five-membered one (`RingConformation`). The Haworth rings follow the figures of IUPAC's 2006 recommendations (ST-1.9), measured against their bonds outside the ring: larger than other rings, with a front edge one and a half bond lengths long, front and back edges half the ring's width, and sides at about 50°, leaving room for the groups above and below. The bold front is IUPAC's preferred form; the plain ring, without wedges, is acceptable, while perspective sides without a bold front edge are not, so there's no such template.
- They're 3D models projected onto the page, so parallel bonds stay parallel.
- Each comes plain and with a bold front (`RingTemplate.boldFront`): its `frontBonds` bold, with the single bonds beside them perspective, widening towards them (`frontSides`), so cyclooctadiene's tub has its bottom edge and the one above it bold and both short bonds on the left widening, side by side in the panel as saturated and unsaturated rings are.
- The chair, envelope and cyclooctadiene aren't symmetric, so they come mirrored too (`RingTemplate.mirrored`).
- They keep their shape, so they never fuse onto a bond. They're placed around the pointer or dropped like a ring in space, and moved to share an atom when a corner comes near one or the pointer is over one (`snapConformationTarget`).

## Texts

Text objects hold reagents, conditions and compound numbers (`TextItem` in the core's `Document`, beside the one `Molecule`).

### Creating and editing

- T over the canvas starts one at the pointer, or edits the one under it, except over an atom, where it starts a two-letter label such as Ti (see "Two-letter keys" under "Drawing atoms and bonds"). So does Text beside Paste in the popup of empty canvas.
- A click, double-click, hold or right-click on a text edits it. Dragging it moves it, kept on the canvas. The pointer turns into the move cursor over a text, as it can be dragged (`Editor.isOverText`).
- Enter and clicking away apply the text, and Esc leaves it as it was, as for labels. Shift+Enter starts a new line.
- The field handles Enter itself, because Windows would type a line break of its own, a lone `\r`, which `renderText` also counts as one.
- A text emptied of letters is deleted.

### Layout

- Its lines are centred on its position, the middle of the first line at half its capitals' height, like a label on its atom, `TextLayout.lineHeight` apart.
- Arial 10 pt like labels, and bold, italic or in small capitals where set.
- Arial has no small capitals, so they're made up as word processors do: small letters are drawn as capitals at `LabelLayout.smallCapScale` (80%, as LibreOffice makes them), and capitals, digits and signs stay as they are, as in ᴅ-glucose (`smallCapParts` in `drawing.dart`, which `renderText` splits runs into, each such part its own `LabelSpan` with `smallCap`, so every export draws them as the screen does). Letters whose capital is more than one character, such as ß, stay small, so each character still has one, which the caret counts on. The caret stays as tall as the line's in them (`lineFontSize`).
- A subscript and a superscript right after each other are stacked, in either order: the second starts where the first does, as in e⁻ with solv. below it, or SO₄²⁻ with the 2⁻ over the 4, as atoms put charges over their subscripts, and what follows goes on after the wider of the two (`textLineLayout` in `drawing.dart`, which `textOps` and `textBounds` lay lines out with; a stacked script is its own `LabelOp`, so every export draws it as the screen does). Of more scripts in a row, they're stacked in pairs from the left (`StyledText.stacksAt` reads the same pairs). Stacking only a subscript after a superscript was tried first and dropped, as SO₄²⁻ then looked unlike the same ion on an atom.
- Its box is measured with the screen's font (`Editor.spanWidth`, which the canvas sets to `DrawingPainter.spanWidth`), not estimated like labels. Its signs are measured circled or plain as Settings → Circled Charges draws them: layouts that place items by their boxes (pluses, joined arrows, captions, texts on arrows, brackets, numbers, Align and Distribute) take `LabelMetrics` (`lib/src/editor/label_metrics.dart`, `Editor.metrics`), the font's widths with that setting, rather than the widths alone. The legend still measures with the widths alone. Each run is measured to where the caret would go after it, because `TextPainter.width` rounds up to a whole point, which adds up over a text's runs and puts the field's caret off the drawn text.

### Formatting

- Typing formats formulas as chemists write them (`StyledText.autoStyled` in `lib/src/editor/text_format.dart`):
  - digits after a letter or closing bracket become subscripts, as in K₂CO₃ or Pd(PPh₃)₄;
  - a sign after one becomes a superscript that takes those digits along, as in Cu²⁺;
  - a letter right after such a minus makes it a hyphen again, as in n-BuLi;
  - digits after an R on its own are superscripts instead, as in R¹ = Me, as R groups come up in texts far more often than formulas such as R₂NH;
  - bold, italic and small capitals (`CharStyle.face`), and subscripts set by hand on letters, carry on, and typing over a selection at the start of a text takes them from what it replaces, so a compound number typed over stays bold.
- Hyphens become the dashes they stand for once their word ends, at a space, punctuation or line break, or when the text is applied (`StyledText.withDashesBefore`):
  - a minus sign (−, U+2212) for a raised hyphen, a charge or an exponent's sign, as in Cl⁻, O²⁻, e⁻ or 10⁻³, as IUPAC's 2008 recommendations ask for negative charges (GR-5.1, an en dash only where a font lacks the minus); it's drawn as an atom's charge either way (see "Texts in the drawing"), but the text holds the right character;
  - a minus sign for a hyphen on its own at the start of a line, followed by a space, as in − NAD⁺ on an arrow, where it says what comes out of the reaction, as + says what goes in (see "Compound numbers"), so it's as wide as the + and as high;
  - a minus sign before a number at the start of a word, or after an opening bracket, =, <, >, ≤, ≥ or ≈, as in −78 °C, (−78 °C) or ΔG=−5;
  - an en dash (–) between numbers, for ranges such as 0–5 °C or 2–3 h; for a hyphen on its own between spaces, the dash in a sentence as Word sets it and German writes it (Gedankenstrich); and between two people's names, each a capital and at least three small letters, as in Diels–Alder, Friedel–Crafts or Horner–Wadsworth–Emmons. Shorter words are left out, as peptides join amino acids with hyphens (Boc-Gly-OH); a double-barrelled name of one person, such as Lennard-Jones, gets an en dash too, which Backspace takes back;
  - an em dash (—) between formulas of element symbols, with counts and brackets, for a bond, as in C—H, (C—Cl), CH₃—CH₂—OH or (CH₃)₃C—Br, and for two hyphens, as in Word, so word--word and a -- b get one. Formulas with groups, such as Ph, Me or THF, aren't bonds, so H₂O-THF and N-Boc keep their hyphens; two formulas of elements, such as H₂O-CH₃OH, get an em dash, as a bond is the more common reading. Two hyphens after a letter would be a charge, so a letter after them brings both back onto the line, as it does one (`autoStyled`);
  - everything else stays a hyphen (Bindestrich): n-BuLi, tert-butyl, 2-methyl, (S)-2-butanol, C-1 and E-2-butene.

  A digit right after a raised minus brings it back onto the line as a hyphen, as a letter does, since a charge's count comes before its sign (O²⁻, not O⁻²), so C-1 and E-2-butene aren't charges.

  Backspace right after puts the hyphens back, as for formulas below, and the word keeps them while the text is edited. When two hyphens shorten the text, the caret stays after the same character.
- Words typed in lower case that are formulas get their capitals once they end, at a space, punctuation or line break, when the caret leaves them, or when the text is applied (`StyledText.withFormulaCaseBefore`, `autoFormulaCase` in `lib/src/editor/text_formula.dart`), so ch3 becomes CH₃. Texts hold words as well as formulas, and No, In, As, He or Ph are elements and groups too, so only these count:
  - words with a count after a letter or bracket, which plain words almost never have, as in ch3, k2co3 or zn(oac)2, and that read completely as element symbols, groups ChemKova knows and ligands such as dba or cod, without rare elements such as Te or Cd;
  - the reagents and solvents in `reagentWords`, such as thf, dcm, hcl or n-buli. Words that are words too, such as TEA, TEMPO or NaH (German for near), are left out, and so are pH, Co and No.
  - Readings take the fewest small letters, not counting those of groups, ligands or common elements (`commonElements`, shared with labels), then the fewest capitals, then the fewest small letters in groups, so co2 is CO₂, pph3 PPh₃ and caco3 CaCO₃. Co, Cs and Os aren't common, so cs2 and cos stay CS₂ and COS.
  - Parts joined by a hyphen, dash or slash are read on their own, as in H₂O-THF, and a charge or brackets around the word stay.
  - A part that reads as no formula but starts with one keeps that start's capitals, with the rest as typed, as labels do, so co2m, typed on the way to co2me, is CO₂m.
  - While the caret is in such a word, it's already shown in its capitals, as soon as it reads as a formula (`StyledTextController.shown`, which the field and the drawing show), so ch2 shows as CH₂ when the 2 is typed, as a label would, rather than as ch₂ until the space. Before its count it stays as typed, so words never flicker. It's only shown: the text holds the word as typed until it ends, so Backspace right after can still put it back, and words put back stay as typed. Reagents such as thf have no count, so they get their capitals only when they end. Showing words' capitals only once they end was what it did first, and felt different from labels, which show theirs on every key.
  - Backspace right after puts the word back as typed, and it stays that way while the text is edited (`StyledTextController._kept`). Words with a capital, or with subscripts or superscripts set by hand, are left alone.
- ^ and _ raise or lower what comes after them, as LaTeX writes superscripts and subscripts, once their word ends, at a space, punctuation or line break, or when the text is applied, and then go, so c^2 shows as typed until the space or Enter makes it c² (`StyledText.withScriptMarkersBefore`, part of `withWordFinishedBefore`). What they take is one letter, as in x_i; digits and signs, as in Cu^2+, 10^-3 or R^12, without signs a letter follows, which are hyphens, as in R^1-R^2; or what's in braces, as in x^{ab}. Punctuation in braces that aren't closed yet doesn't end the word, nor does punctuation in a subscript or superscript once they're gone (`StyledText.endsWordAt`), so e-_{solv.} or e^-_{solv.} gives e⁻ with solv. below it, period included; spaces and line breaks still end it. So H_2O is H₂O, with the O on the line. A marker with none of these after it stays, as in c^ or a^(b). The rest of the word is formatted as it would be otherwise, so ch_3 becomes CH₃ and the − of 10⁻³ is a minus sign. Backspace right after puts the word back as typed, as for formulas above, and with auto-formatting off they stay as typed. Converting them as they're typed, as the Superscript and Subscript buttons do, was tried first and dropped: the ^ and _ should show until the word ends.
- LaTeX's commands for Greek letters become the letters as soon as their names are typed, such as \alpha as α, \mu as μ or \Delta as Δ, in the backslash's style (`StyledText.withGreekLetterBefore`, `greekCommandBefore` and `greekLetters` in `lib/src/editor/greek_letters.dart`). Free-text labels do the same (see "Typing a label"). No name starts another, so none has to wait for its word to end, and what's typed after it stays, so \DeltaG gives ΔG, \Delta G gives Δ G and \alpha-helix α-helix. LaTeX itself would swallow the space after \Delta, but a text would then need two spaces for λ = 254 nm. Only LaTeX's own commands count: capitals that look like Latin letters, such as Alpha, have none. \epsilon and \varepsilon both give ε, and \phi and \varphi both φ, the shapes text fonts draw, as LaTeX's difference between them is one of math fonts. Backspace takes the letter away like any other, and with auto-formatting off, commands stay as typed. PDF exports draw μ as the micro sign µ, which looks the same; other Greek letters are still missing there (see `ROADMAP.md`).
- The text's popup below it is laid out like the bond's: pictures of what each button makes, in the labels' font (`TextStylePicture` in `lib/src/ui/text_style_picture.dart`), with tooltips naming them and their shortcuts. Select (see "Hover and popups"), a divider, a bold B for Bold, an italic I with serifs, in Times New Roman, for Italic, as Arial's is only a slanted bar, Kk with the k a small capital for Small Caps, a divider, X₂ for Subscript and X² for Superscript, a divider, co2, as typed, for turning auto-formatting off (tooltip "Turn off auto-formatting: co2 stays co2"), another divider, Add Number (see "Compound numbers") and the trash can. An Arial italic I, then Aa, and Ab for Small Caps were tried first: Arial's I read as a bar, and Ab as plain capitals. A Format as Formula button, which wrote the word at the caret as a formula as typing would, was dropped: everything it did can be done with the style buttons, the formatting as typed does the rest, and it turned a stacked CO₂⁺ into CO²⁺, reading it as typed anew. Bold, Italic, Small Caps, Subscript and Superscript each show whether the selection has it, or, with nothing selected, what's typed next, until the caret moves or a space or line break is typed, so the formatting as typed takes over again for the next word.
- **Turning auto-formatting off**, with co2, turns all of this off for the text being typed: what's typed then stays on the line and as it is, only bold, italic or in small capitals where the text around it is, as in a word processor, with no capitals at word ends and none shown early (`StyledText.edited`'s `autoStyle`, `StyledTextController.toggleAutoFormat`), for text that isn't chemistry. What's formatted already stays, as undo can deal with it, and taking it away would also take the formulas meant. Bold, Italic, Small Caps, Subscript and Superscript still work. The co2 button is then marked, as Bold is for bold text, and its tooltip reads "Turn on auto-formatting: co2 → CO₂". It was a text button, Turn Off Auto-Formatting and Turn On Auto-Formatting, before. It's saved with the text, in the undo step that applies it (`TextItem.autoFormat`, `Editor.setText`), and in `.chemkova` files as the text's `autoFormat: false`, written only when off, without a new version, as older readers only format it again.
- Italic and small capitals are saved in `.chemkova` files as a run's `italic: true` and `smallCaps: true`, written only when set, without a new version, as older readers only lose the style.
- Ctrl+B, Ctrl+I, Ctrl+Shift+Q, Ctrl+# and Ctrl++ do the same, as in the German Word on Windows, shown in the buttons' tooltips, as popups name shortcuts only there. With Ctrl held, Windows reports some keys by their place on an English keyboard, such as + as =, so # and + are also matched by their physical keys, where \ and ] are on English keyboards.
- Ctrl+= and Ctrl+Shift+=, Word's English shortcuts, are left out while ChemKova focuses on Windows with German keyboards, as Ctrl++ arrives as Ctrl+=.

### How the field works

The field works like the label field:

- `StyledTextController` (`lib/src/ui/text_editing.dart`) keeps a style per character.
- The field's text is transparent, with its line height forced to the drawing's, in a style that inherits nothing from the theme, whose letter spacing would make the caret drift from the drawn text (the label field's too).
- The painter draws the text with subscripts lowered and superscripts raised (`LabelSpan.raised`), which a field can't.
- So the field's own caret is hidden, and the canvas draws one where the painter draws the text (`DrawingCanvasState._textCaret`, placed by `textCaret` in `drawing.dart`), blinking as the field's would: as tall as the character before it, so it's small and raised after a superscript, centred on the sign after a charge or its count, as they're drawn higher (see "Texts in the drawing"), and small and lowered after a subscript, or as the one after it at the start of a line.
- Stacked scripts (see "Layout") step back in the field too, with letter spacing on the first one's last character and the second one's (`StyledTextController._stacked`), so clicks and selections land on the drawn characters. The field alone would pick a character on the stacked part by where it is across, not whether it's above or below, so while the button is down on it, the canvas puts the caret in the row that was clicked, whichever of the two is nearer up and down, between the characters nearest across (`textCaretAt` in `drawing.dart`, `DrawingCanvasState._placeCaretOnStack`, `StyledTextController.placeCaret`). It does this as soon as the field places the caret, as the button goes down on Windows and Linux and again on the release, before a frame is drawn, as correcting it only on the release showed the caret jump from one row to the other. The field sets its value again unchanged now and then, which keeps the row; clearing it then lost the row while the button was still down. Drags, Shift+clicks and double-clicks, which select, are left to the field.
- The caret knows which row it stands in at a stacked pair (`StyledTextController.caretScript`, which `textCaret` draws), as the same offset can be in both: the superscript, the subscript, or the line after the pair. The arrow keys walk a pair as it's seen, whichever was typed first: from before it into the superscript's start, along it, down to the subscript's start, along it, and on to the line after the pair, at full height after the wider of the two, and back the same way (`StyledText.caretStops`, `StyledTextController.stepCaret`). Following the order in the text was tried first and dropped, as t_111^111 then walked the subscript first. What's typed takes the row's style, so typing after the pair is on the line. Any other move or edit leaves the row to the character before the caret.

### Texts in the drawing

- Texts are part of the selection (`Editor.selectedTextIds`): moved, nudged, copied, cut, pasted and deleted with the atoms.
- Atoms win over texts under the pointer, and texts win over bonds.
- The screen and exports turn each line into a `LabelOp` (`textOps` in `drawing.dart`), so SVG, PDF (Helvetica-Bold for bold, Helvetica-Oblique and Helvetica-BoldOblique for italic), EMF and PNG draw them as the screen does. Molfiles and SMILES leave them out.
- A superscript +, - or −, as in H⁺, NAD⁺ or Cu²⁺, is drawn as an atom's charge is, with lines of the same size, and in a circle of the same size with Settings → Circled Charges (`signOps` in `charge_layout.dart`, `textOps`), splitting its line into labels around it, so a charge looks the same in a text as on an atom. It sits as far right of the letter before it as an atom's charge does of its label's corner, `ChargeLayout.aboveCaps`, as a full gap from the letter put it further out than on atoms. In place of its character it takes `ChargeLayout.textSignWidth`, room for that offset, a circled sign and the gap an atom's charge keeps from its label (`ChargeLayout.labelGap`), circled or not, as the gap between an atom's count and sign crowded the letters, so the setting doesn't move texts or what's laid out around them (`withSignRoom`, which `textLines` and `textBounds` measure with). After a count, as in Cu²⁺, the sign keeps the gap an atom's charge keeps from its count (`ChargeLayout.countGap`) instead, as the label's gap there looked like a space between digit and sign, and takes `ChargeLayout.textSignAfterCountWidth` (`textSignRoom`). The text field widens the sign by the same room with letter spacing (`StyledTextController._signSpacing`), so the caret stays on the drawn text. It sits as high as an atom's charge at its label's upper right corner, its centre `ChargeLayout.aboveCaps` above the capitals, rather than at a superscript's height, which looked too low beside atoms' charges; a count before it, as the 2 of Cu²⁺, rises with it, centred on the sign as an atom's count is, and a text whose first line has a charge reaches up to it in `textBounds`. A charge on a later line can come within a point of the capitals of a wider line above. A circle of the character's width, smaller than an atom's, was tried first and dropped, as charges then looked different in texts and on atoms. Signs on the line, such as the + of + H⁺, are plus signs, not charges, and stay as they are.

### Reaction pluses

The + between the items of a reaction, as in A + B → C or Na → Na⁺ + e⁻ (Natrtium), is a text holding a lone + on the line (`isReactionPlus` in `lib/src/editor/reaction_plus.dart`), so it's selected, moved, copied, grouped, bracketed and deleted as texts are. A + at a bracket's corner is that bracket's charge instead, and stays a text there.

- **Placing:** + over empty canvas places one at the pointer (`Editor.placePlusAtPointer`), as it changes the charge of an atom under the pointer, and so does the + in the popup of empty canvas (`Editor.placePlus`). A text typed as a lone + is one too.
- **Joining:** placed, dropped or dragged in a selection without atoms or arrows, it joins what's beside it (`plusNeighboursAt`, in `withTextsAttachedWhereDropped`), by the rule a placed or dragged arrow follows too (`lib/src/editor/joined_items.dart`):
  - **Near by what's drawn:** how near an item is counts from its drawn parts, not its box (`nearbyPart`, `itemsNear`): a text's box, or a structure's atoms, with their labels and charges, and its bonds, as a large or slanting structure's box can reach far from anything drawn and would otherwise win everywhere. Where the nearest part is, its atom (the nearer end of a bond) is the one a plus or arrow beside it alone stands by: at the atom, or for a labelled atom at its label's middle across, without its charge, and the atom's height (`anchorOf`), so an arrow down to CH₄ points at the middle of CH₄ rather than at its C.
  - **Between two items:** the two nearest where one is drawn within 30° of straight away from the other's nearest part (`pairAround`), each no further than `betweenReach` (6 bond lengths), as standing between them says what's meant across a wider space, so A + B side by side, A over + over B and a slanting pair all join, and so does a bent structure whose nearest bond lies off to the side, recorded by any of their atoms.
  - **Beside one item:** else the nearest in any direction, no further than `joinReach` (3 bond lengths; for an arrow, from its nearer end), by the atom it stands by, so it can be taken round an atom or a text, at any angle, snapping across, down or to 45° within `sideSnap` (10°) of one, or within `sideSnapOffset` (a third of a bond length) of its line, as close to an atom a small slip is a large angle (`sideDirection`), so one placed a little off level beside a nearby atom stands level. Only 45° steps were tried first, which made other angles impossible.
  - The one before the plus in reading order (`readsBefore`), left of it or, where they stand more above each other, above it, is `TextItem.plusAfter`, the other `TextItem.plusBefore`.
  - Tried and dropped: measuring from items' boxes and middles, and taking items only across or down, which joined long slanting structures from far away and missed a plus placed by eye between a slanting pair. The legend's fragments, captions, texts on arrows or at brackets, numbers and other pluses join none. With Shift, or with nothing beside it, it's free and stays where it is; dragged away, it's free again. The other way round, a structure moved whole or a free text, dragged alone or in a selection, or a text typed there, joins a plus that isn't dragged with it on a side where the plus joins nothing yet, if `plusNeighboursAt` finds it there (`withPlusesJoiningMoved`, in `Editor._withJoiningMoved`), so a plus can be placed first and the next item dragged up to it. The item on the plus's other side isn't joined twice. With Shift it joins none.
  - **Whatever moves:** a free side joins what `plusNeighboursAt` finds there when one of the two moves and the other stays (`withPlusesJoiningMoved`), found where everything goes once laid out: a plus that stays joins items moved up to it, and a plus in a dragged selection, or carried along by the item it joins, joins items that stay. An item nearest a free side that moved with it, or stayed with it, doesn't join, so a plus left beside an item with Shift stays free. New items, such as an atom placed with a click, a pasted structure or a typed text, count as moved (in `Editor._recordChangeFrom`), so clicking beside a plus places CH₄'s carbon joined to it.
  - **Highlights:** while dragging, or typing a text, every plus and arrow that would join something new is highlighted with what it would join (`Editor._newJoins`), so it's seen before the drop.
- **Layout:** after every change and in every drag's preview, after arrows and their texts (`laidOutPluses`, in `laidOutAttachedTexts`), a plus joining two items goes on the line between their middles, halfway between where that line leaves their boxes, so it stays between them as they move and level with them in a row. A structure's middle is its box's, with labels but without charges, as for arrows, so a plus after Na⁺ stays level with Na; where it leaves a box, the box takes in charges (`structureBox`, `atomBox`), so a plus after Na⁺ stands halfway from its charge, not from its label. A text's middle is its first line's, as an atom label's, and its box ends where its last sign is drawn, without the room `textSignRoom` leaves after it (`textBounds`). One joining a single item stands by its atom, or a text's middle (`anchorOf`), on the side the plus is on, at its angle, snapped across, down or to 45° near one (`sideDirection`), its reaction's gap (`reactionGap`, see **Gap** under "Arrows between structures"; `ReactionPlusLayout.gap`, half a bond length, in a reaction without a plus between two items) past what's drawn that way (`clearDistance`, as for arrows' ends), so a plus after the last item matches the reaction's other pluses. It can be taken round an atom and stays on its side when turned or mirrored. As its side comes from where it is, it's carried along when that atom moves without it (`withPlusesCarried`, beside `withArrowTextsCarried`).
- **Lining up:** as for arrows between structures, a structure dragged as a whole, or a text dragged, while the item on the plus's other side stays, snaps so the line between their middles is in a 15° step on the page, such as level, within the selection's snap distance (`joinedPlusShift`, `angleStepShift` in `joined_arrows.dart`, shared with arrows). A structure joined by both an arrow and a plus takes whichever snap is nearer (`Editor._joinedShift`), so Na⁺ dragged near the row of + CH₄ goes level with CH₄ even when the arrow from Na would slant; it takes the other one too only where their lines cross close by, as for arrows. A lone text dragged snaps this way too (`Editor._withTextMoved`). A structure or text that comes up to a plus on a side where it joins nothing yet, no further than `ReactionPlusLayout.reach`, snaps onto the plus's line instead (`freePlusSideShift`), as onto an arrow's: on from the item the plus joins on its other side, at whatever angle, or, for a plus beside nothing, in the nearest 15° step from it, so it joins on release, and along that line so its gap from the plus is the one on the plus's other side, the reaction's, or `ReactionPlusLayout.gap` for a plus beside nothing, so the plus stays where it is once joined; whichever snap is nearest wins. A structure or text moved along a plus that joins it to an item that stays snaps the same way to the gap the reaction's other pluses already use (`reactionGap` with the plus itself skipped), or `JoinedArrowLayout.gap` without one, so uneven pluses rarely arise (`joinedPlusShift`). Each of these is a line to snap onto (`LineSnap`), across the plus's line, so it combines with the snap onto the line itself (`combinedSnap`). A text typed at a plus's free side or an arrow's free end snaps the same way once it's typed (`Editor._withTypedTextSnapped`), not while it is, as its width, and so its gap, changes with every letter. Shift turns it off.
- **A selection joining a reaction:** a selection dragged so a plus or an arrow joins one of its items to an item that stays spaces its own items to that reaction's gap, live while it's dragged (`Editor._withSelectionSpaced`): from the item that joins, each item joined to it by a plus or an arrow inside the selection goes along the line between their middles, so its gap at a plus is the reaction's, and at an arrow, which keeps its length, so are both ends'; and on from there. So B + C dropped after A → takes the gap of A's reaction. Shift keeps the selection as it is, joining nothing.
- **Showing what belongs together:** a highlighted plus, hovered, dragged or with its popup open, highlights what it joins (`Editor._attachmentLinks`).
- **Deleting:** a plus whose atom is deleted joins another atom of that structure; once none is left, or the text it joins is deleted or no longer free, it joins nothing on that side and stays beside the other (`withLivePluses`, in `withLiveAttachedTexts`).
- **Copying:** a plus copied with what it joins, or part of a structure, joins the copies; otherwise it joins nothing on that side. Align leaves a plus that joins anything out of the items, as it does arrows joining two structures.
- **Files:** `.chemkova` files save what it joins as the text's `plusAfter` and `plusBefore`, each `{"atom": id}` or `{"text": id}`, without a new version, as older readers only lose what it joins.
- **Never attached:** it's never a caption, a text on an arrow or a number, and dropping one frees it, so a + dropped below a structure doesn't become its caption.
- **Popup:** a click, double-click, hold, right-click or T on it opens its own popup rather than the text field (`_plusActions` in `drawing_canvas.dart`), as for formula captions: Select, a divider and the trash can, as there's nothing to type or style.

### Captions and texts on arrows

Compound numbers under a structure, and reagents, conditions and yields on an arrow, belong to it (`lib/src/editor/attached_texts.dart`), so schemes are laid out from what belongs together rather than with guides. A text is a caption (`TextItem.captionOf`, any atom of the structure, as groups hold them), on an arrow (`TextItem.onArrow`) or at a bracket's corner (`TextItem.onBracket`, see "Brackets"), at most one of them.

- **Attaching:** a text typed, dropped, or dragged in a selection without atoms or arrows attaches where it is (`withTextsAttachedWhereDropped`), to whichever is nearer when both would take it. While a text is dragged or typed it already sits where it would go.
  - Under a structure: its anchor lies within the structure's width, at least `CaptionLayout.minHalfWidth` either side of its middle, below its box and no further than `CaptionLayout.reach` below its last other caption; the nearest structure above wins.
  - Beside an arrow: the middle of its box lies between the arrow's ends, on either side, no further than `ArrowTextLayout.reach` beyond the outermost other text on that side; the nearest arrow wins.
- **Staying free:** with Shift, or dragged away, a text is free again. Definitions such as R¹ = Me stay free, as their fragments sit after them on their line, and the legend's fragments get no captions. Texts in older files stay free until moved.
- **Layout:** after every change, and in the preview of every drag (`Editor._pendingDocument`), attached texts are put in their places (`laidOutAttachedTexts`), so they move and turn with what they belong to and stay centred as it changes, while the texts themselves stay upright:
  - Captions are centred under the middle of their structure's box with labels but without charges, below the box with them, the first `CaptionLayout.gap` below it, the others stacked `CaptionLayout.spacing` apart in their order from top to bottom, so one dropped between two goes there.
  - Beside an arrow nearer upright than level, such as one down to a second row, texts are stacked down instead, top to bottom as they stand, as one block per side centred on its middle, each `ArrowTextLayout.gap` beyond its line, and it grows until the taller block fits. Texts level with each other, as turning a level arrow clockwise leaves them, go right to left, which keeps the order they read in above and below it.
  - Texts on a level arrow are centred on its middle and stacked outwards on the side they're on, its left or right, which is above or below for a horizontal arrow, starting `ArrowTextLayout.gap` beyond its heads, `ArrowTextLayout.spacing` apart, as the lines of one text are, so conditions typed as separate texts read as one block. The side comes from where a text is. So that it stays, a text whose arrow moves, turns or stretches without it is first carried along, keeping its place beside the arrow (`withArrowTextsCarried`, given the drawing before the change or drag), as otherwise an arrow dragged past its texts would take them to its other side. Mirror mirrors the texts of a mirrored arrow with it, even unselected, so a text above stays above, where carrying it would turn it to the other side with the arrow.
  - An arrow grows around its middle until its widest text fits with `ArrowTextLayout.overhang` at either end. It doesn't shrink again when the text does, keeping the length it was drawn or stretched to, and a handle dragged shorter stops there.
- **Rows:** structures with captions whose heights overlap by half the smaller one's stand in one row, joined in a chain, and their first captions share a line below the lowest of them, so numbers line up under structures of different heights.
- **Deleting:** a caption whose atom is deleted moves to another atom of its structure; once none is left, the caption is deleted with it. Texts on an arrow are deleted with it (`withLiveAttachedTexts`, given the drawing before the change).
- **Showing what belongs together:** as for definitions (see "Placeholders"), whenever an attached text is highlighted, by hovering, dragging or editing it, alone or in a dragged selection, its structure's atoms and bonds or its arrow get the highlight too (`Editor._attachmentLinks`, read from the drawing as it would be, so a text dragged or typed near a structure or arrow shows it once it would attach). A structure or arrow doesn't highlight its texts, which was tried and dropped.
- **Copying:** copies only what's selected, as it's easy to select the texts with what they belong to, and a structure is often wanted without them. Captions copied with part of their structure stay its captions, moved to a copied atom, texts on arrows copied with their arrow stay on it, and the others are free; paste gives them the copied atoms and arrows.
- **Files:** `.chemkova` files save them as the text's `captionOf` and `onArrow` without a new version, as older readers only lose what a text belongs to.

### Formula captions

- **Add Formula** in the selection's popup (`Editor.addFormula`), with the tooltip "Formula and molar mass for the entire molecule", as a selection may hold only part of it, adds a caption under each structure the selection has a share in, after its other captions, in one undo step: the molecular formula, then M = 116.12 g/mol on a second line, as in Reaktionsgleichung1. It's greyed out once every selected structure has one (`Editor.canAddFormula`), and the legend's fragments get none.
- The core works it out (`molecularFormula` in `lib/src/formula.dart`) from what SMILES would hold: known groups such as OMe as their atoms, hydrogens filled in, hydrogens drawn as atoms counted, attachment points left out. It's written in Hill order, C and H first, then the others alphabetically, or all alphabetically without carbon, with counts as subscripts and the charge as a superscript (`formulaCaptionRuns`).
- The molar mass comes from IUPAC's standard atomic weights, with its conventional values for those given as intervals, such as 1.008 for H, rounded to two decimals. Electrons of a charge are left out.
- It's left out, with a warning on the caption saying why (`formulaWarnings`), for labels that aren't elements or known groups, such as R, which the formula writes as they are after the elements, for isotopes, and for elements without a standard atomic weight, such as Tc.
- It's a caption like any other, but marked (`TextItem.showsFormula`), so the caption layout works it out again whenever the structure changes, also while it's dragged. Freeing it from its structure makes it ordinary text.
- **Telling it from typed text:** a click, hold, right-click or T on it opens its own popup instead of the text field (`DrawingCanvasState._formulaActions`), so it can't be turned into typed text by accident: Select and a divider, "Formula of its structure, updated as it changes" in grey, **Unlink and Edit** and the trash can. A typed text that looks like a formula opens the field, so the popup is what tells them apart. Unlink and Edit makes it ordinary text as it is now (`Editor.keepFormulaAsText`), in one undo step, and opens the field with the style buttons, which a worked-out formula doesn't need, as it's styled as it's worked out.
- The caption's button is called Unlink and Edit rather than Edit as Text, which made the text popup's former Format as Formula look like the way back. Undo is the way back.
- `.chemkova` files save the mark as the text's `formula` without a new version; older readers keep the text as it was last worked out.

### Compound numbers

`lib/src/editor/compound_numbers.dart`. A caption or a text's number whose text is a whole number, such as 12, is a compound number (`compoundNumber`); numbers such as 3a, typed for a compound related to 3, and formula captions aren't.

- A number edited stays bold: typing over a selection at the start of a text, with nothing before it to carry bold on from, takes bold from what it replaces (`StyledText.edited`), as clicking a text selects all of it.

- **Add Number** in the selection's popup (`Editor.addNumber`) adds a bold number under each structure the selection has a share in that has none, above its other captions, in one undo step: the number of the same compound elsewhere in the drawing, or else the next after the highest number in it, 1 in a drawing without numbers. Two selected copies of a new compound get one number. It's greyed out once every selected structure has a number (`Editor.canAddNumber`), and the legend's fragments get none.
- **Renumber** beside it (`Editor.renumber`) numbers the structures with a number that the selection has a share in, or whose number is selected, again in reading order: rows as for captions (structures whose heights overlap by half the smaller one's), from the top, each left to right. It counts from the lowest of their numbers, as numbers in a thesis count on across schemes, so ones starting at 14 start at 14 again, and closes gaps. Every other number stays as it is: a selected structure that is the same compound as one left out takes its number, and new numbers skip those taken. The same compound keeps one number. A structure with several number captions is numbered by its topmost; the others and numbers such as 3a stay as they are. It's greyed out when nothing would change (`Editor.canRenumber`, kept until the drawing or selection changes, as comparing structures takes time).
- **The same compound** (`sameStructure` in the core's `lib/src/same_structure.dart`): the structures are compared as SMILES reads them, with known groups as their atoms, matching atoms by element or label, charge, isotope, radical and hydrogens and bonds by order, then checking that each stereocentre and double bond agrees, so enantiomers and cis and trans isomers get different numbers. Bonds in the rings `aromaticRings` finds aromatic count as aromatic, so an aromatic ring is the same in any Kekulé form, fused ones such as naphthalene's too.
- **Numbers of texts:** reagents and by-products written as text, such as NADH and NAD⁺ on an arrow, which are too large to draw, are numbered as compounds too, the number under the text (`TextItem.numberOf`, the text's id). Add Number numbers the selected texts as well as the structures, and the text's popup has Add Number between the divider after co2 and the trash can (`Editor.addNumberTo`), which keeps what was typed and then numbers it. It's greyed out for a new text and for texts that can't take one (`canTakeNumber`): captions and texts at brackets, which belong to what's numbered itself, whole numbers, formula captions, definitions and texts with a number already.
  - **The same compound:** texts with the same name (`compoundName`): their lines without the + or − in front, which say whether it goes in or comes out, so + NADH and NADH get one number, and NAD⁺ another. A text is never the same compound as a structure, as telling what a name stands for would need a dictionary. Texts and structures share one count, and Renumber takes the selected texts' numbers, or texts whose number is selected, in reading order with the structures, by the text's box.
  - **Layout:** the number is centred under its text, `ArrowTextLayout.spacing` below it, as the lines of one text are (`_laidOutTextNumbers`, after the rest of the layout). On an arrow, the text and its number are stacked as one block, so a number above the arrow stands between its text and the line, as in Reaktionsgleichung1.
  - **Attaching:** a whole number typed, dropped or dragged in a selection without atoms or arrows, whose box's middle lies within the width of a text that could take it, below that text's middle, its top no further than `TextNumberLayout.reach` below the text, becomes that text's number, before a bracket, an arrow or a structure would take it; the nearest text wins (`_numberTarget`). Dragged away or dropped with Shift, it's free again.
  - It moves with its text, is deleted with it, and is freed when its text becomes a caption, goes to a bracket or becomes a whole number itself (`withLiveAttachedTexts`). Hovering, dragging or editing it highlights its text, as captions do their structure. Copied with its text, it stays its number, and is free otherwise. Align leaves it out of the items, as it does captions.
  - `.chemkova` files save it as the text's `numberOf` without a new version, as older readers only lose what the number belongs to.
- Roman numerals for intermediates in a cycle and counting round a cycle come with reaction cycles (see `ROADMAP.md`).

## Arrows

`Arrow` in the core's `Document`, from `tail` to `head` in molfile coordinates, with an `ArrowKind`: reaction, equilibrium, resonance, retrosynthesis or fishhook, and a `bend` (see "Curved arrows"). `.chemkova` files went to version 4 for arrows, and the session with them, and to version 7 for bends and fishhooks.

### Placing

- From the popup of empty canvas (see "Selection"), a picture of each kind, all straight: a curved arrow is one bent by its middle handle (see "Curved arrows"). Their names, such as "Reaction arrow", are their tooltips (`arrowName` in `lib/src/ui/arrow_picture.dart`), with (A) after the reaction arrow's, the key that places one at the pointer.
- It's centred where the popup was opened, horizontal and `ArrowLayout.defaultLength` (3 bond lengths) long, kept on the page in view (`Editor.addArrow`), and joined at once to what's around it, as a plus there would be (see "Joining" under "Reaction pluses", and `Editor._arrowAround`): between two items it points from the one before to the one after, at any angle, on the line between their middles; beside a single item it turns to point away from it, at any angle, snapped across, down or to 45° near one (`sideDirection`), or at it when the item comes after it in reading order, judged from the item's nearest drawn part rather than its middle, which on a large structure can lie far off, standing by the atom nearest it. With nothing near, or with Shift, it points right and joins nothing.
- A over empty canvas places a reaction arrow at the pointer the same way (`Editor.placeArrowAtPointer`), as T starts a text and + places a plus. Over an atom, A starts a two-letter label such as Al instead (see "Two-letter keys" under "Drawing atoms and bonds"), and over anything else it does nothing.
- It's then a light selection, as a placed ring is (see "What clears it" under "Selection").
- It used to come from the Templates panel's Arrows section, dragged or clicked, which put a clicked one to the right of the drawing; the popup places it where it's wanted without a drag, and works the same on touch.

### Drawing

- `arrowOps` in `lib/src/editor/arrow_layout.dart` draws them as lines and filled heads, so every export draws them as the screen does.
- ChemDraw's look, as ACS settings don't size arrows:
  - reaction: a thin line and a filled head swept in at the back;
  - equilibrium: two lines with one barb each on the outside;
  - resonance: heads at both ends;
  - retrosynthesis: two lines into an open chevron;
  - fishhook: a line and a head with one barb, on the left of a straight one, as on the upper line of an equilibrium arrow, and outside the curve of a bent one.

### Editing

- The pointer over an arrow highlights it, with a round handle on each end (`ArrowHandleOp`).
- Dragging the arrow moves it, with the move cursor.
- Dragging an end's handle, with the precise cursor, stretches and turns it around the other end, in 15° steps unless Shift is held, never shorter than a bond along its line. A bent one keeps its bend.
- An arrow at least `ArrowLayout.bendableLength` (2 bond lengths) along its line also has a handle in its middle, which bends it (see "Curved arrows"). Shorter ones don't, so there's room between their end handles to grab and move them.
- A click, double-click, hold or right-click opens its popup, laid out like the bond's: one row with Select and a thin line, a picture of each kind, drawn as the popup of empty canvas draws them (`ArrowPicture`), with tooltips naming them and the current kind marked, then a thin line and the trash can.
- Delete over an arrow, or with its popup open, deletes it.

### Curved arrows

For electron-pushing arrows in mechanisms, such as Mechanismus3's and Palladiumreduktion's in `Beispielbilder/`, and later the arcs of reaction cycles.

- **Making one:** any arrow is bent by its middle handle, as new arrows are all straight. A bent arrow's popup shows its kinds curved, arched by `curvedArrowBend` (120°).
- **Shape:** an arc of a circle from tail to head, stored as `Arrow.bend`, how far its direction turns, in radians, anticlockwise in molfile coordinates (so a positive bend bulges right of the way it points). An angle keeps the shape when the arrow is moved, turned, scaled or stretched, and reflecting it only flips the sign. Every kind can bend, its second line a concentric arc. Files write it in degrees, as `bend`, only when it isn't 0.
- **Geometry:** `ArrowPath` in `lib/src/editor/arrow_layout.dart` gives points, directions and the middle along the line on the page, for drawing, hit-testing, bounds, highlights and handles. Curves are drawn as short straight pieces of at most 5° each, which round caps join smoothly, as for round brackets, and highlighted and selected as a band per piece. A head points along the last head length of its line rather than the tangent at its tip, so it sits on the curve.
- **Bending:** dragging the middle handle bends the arrow so the middle of its curve follows the pointer's distance from the line between the ends, which stay (`Editor._withArrowBent`): a bulge `h` over half the line `c` turns it by `4·atan(h/c)`. Within `ArrowLayout.straightSnap` (a fifth of a bond length) of that line it's straight again, unless Shift is held. It bends at most `maxArrowBend` (315°), enough to loop round an atom, as round a C=O, without the circle growing huge.
- **Texts on it** stand clear of its bulge on the side it bulges to.
- **Joining:** a bent arrow joins no structures, and bending a joined one frees it, as mechanism arrows sit inside structures rather than between them. Arcs between structures come with reaction cycles.
- **Selecting:** a rectangle selects it by the middle of its curve.

### Arrows in the drawing

- Arrows are part of the selection like texts, counted by their middle, but turn with it. The ends of a selected arrow still stretch it.
- Atoms win over arrows under the pointer, and arrows win over bonds.

### Arrows between structures

A reaction arrow belongs to the structures on either side, so a scheme's rows line up from what belongs together rather than with an Align command (`lib/src/editor/joined_arrows.dart`). An arrow joins an item at its tail (`Arrow.from`) and one at its head (`Arrow.to`), or only one of them, or none. An item is a structure, by any of its atoms, as captions hold theirs, or a free text, such as Na⁺ or e⁻ written as text, as a plus joins either (`ItemRef`, with the helpers shared with pluses in `lib/src/editor/joined_items.dart`).

- **Texts:** everything below about structures holds for free texts too: they're joined where an arrow is dropped, join a free end when dragged, alone or in a selection, or typed beyond it, snap onto its line and level with the item at its other end, and are highlighted with the arrow. A text's box is its `textBounds`, its middle its first line's, as for pluses, and an arrow's end stays `JoinedArrowLayout.gap` clear of the box and `JoinedArrowLayout.captionGap` past the text's number if its line crosses it. Captions, texts on arrows or at brackets, numbers and pluses join none, and a text that becomes one of them, or is deleted, frees the end joining it.
- **Joining when placed or dragged whole:** a straight arrow placed or dragged by its line joins and turns to what's around its middle while it's dragged, as a plus does (`Editor._arrowAround`), so it can be taken round an atom or between two items; with Shift it's moved as it is and joins nothing.
- **Joining when stretched:** a straight arrow stretched by an end handle, or dragged in a selection without atoms, keeps the angle it was given and joins what it ends up pointing at (`withArrowsJoinedWhereDropped`, `Editor._withArrowsJoined`), by the atom nearest each end: at each end the nearest item drawn beyond it, behind the tail or ahead of the head, within `betweenTolerance` (30°) of its line, as its 15° steps rarely point straight at a slanting neighbour, no further than `JoinedArrowLayout.reach` (`joinReach`, 3 bond lengths, the same as for pluses) from the end, measured from what's drawn, atoms, labels, charges, bonds and texts' boxes (`nearbyAhead`, `_joinedAt`). An item drawn across the arrow between an end and the arrow's middle, within `acrossWidth` (a quarter of a bond length) of its line (`liesAcross`), counts as at that end, so a structure dropped onto an arrow near its free end joins it and layout puts the end past it; it snaps onto the line there too (`freeArrowEndShift`). Tried and dropped: items' boxes and middles, which needed a guard against ends deep inside a large structure's box. Stretching one end keeps what the other end joins (`Editor._withArrowChanged`), as it stays. The legend's fragments join none. With Shift it joins nothing, and dragged away it's free again. While it's dragged it already sits where it would go. The other way round, a structure moved whole, alone or in a selection, joins the free end of a straight arrow that isn't dragged with it, where `_joinedAt` finds it beyond that end (`withArrowsJoiningMoved`, in `Editor._withJoiningMoved`), so an arrow can be drawn first and the product dragged up to its head. It goes both ways, as for pluses (see "Whatever moves" under "Reaction pluses"): an arrow in a dragged selection, or carried along by an item it joins, joins at its free end an item that stays, and new items, such as an atom placed with a click, join a free end they're placed beyond. While dragging, what would join is highlighted. The legend's fragments join none, and with Shift nothing joins.
- **Layout:** after every change and in every drag's preview, before the texts on arrows are laid out (`laidOutJoinedArrows`, in `laidOutAttachedTexts`), an arrow joining two structures goes on the line through the middles of their boxes, with labels but without captions or charges, its ends the reaction's gap (see **Gap** below) along it past the furthest part of each structure, atoms with their labels, charges and bonds, within `JoinedArrowLayout.corridor` (a bond length) of its line (`clearDistance`), rather than past the box, which left a slanted arrow far from a large structure, as its line left the box at a corner with nothing drawn in it, or the same gap from the far side of any caption its line crosses, whichever is further, so an arrow down from a structure starts below its captions, while one beside it isn't kept off by captions underneath (`_middleAndEnd`); captions are laid out first for that, so it's at their middle height when they stand side by side, at any angle otherwise, such as down to a second row. Structures too close for the gaps get an arrow `ArrowLayout.minLength` long centred between them. One joining a structure at one end only keeps its direction and length, its line through the atom it stands by, or a text's middle (`anchorOf`), so it stays where it was put beside a large structure rather than going to its middle. Texts on it are carried along, so they keep their side.
- **Gap:** an arrow's ends are as far from what it joins as the reaction's pluses are from theirs (`reactionGap`), so a scheme is spaced alike throughout. A reaction is everything joined by pluses and joined arrows, in any direction, rows and columns alike, and its gap is the smallest that any plus between two items leaves on either side (`plusGap`, halfway between their boxes, with charges), kept between `ReactionPlusLayout.minGap` (a quarter of a bond length), so labels never touch an arrow, and `ReactionPlusLayout.reach`. The tightest plus wins, so nothing gets crowded. Without a plus between two items, it's `JoinedArrowLayout.gap`, half a bond length, as far as a plus beside one item stands from it. Arrows joined at one end and the captions they cross take it too. The arrow's length takes the rest, never below `ArrowLayout.minLength`. Until 5 December 2026 the gap was a bond length everywhere, and captions half a bond length; drawings from before change when next edited.
- **Lining up:** a structure dragged, as a whole, while the structure at the other end of an arrow joining both stays, snaps so the line between their middles is in a 15° step on the page, such as level, within the selection's snap distance and after the selection's own snaps (`joinedArrowShift` in `Editor._selectionTransform`). So moving a product beside its starting material puts it level, with the arrow straight. A structure that would join a free end of a straight arrow, beyond it and no further than `JoinedArrowLayout.reach`, snaps instead so its middle is on the arrow's line (`freeArrowEndShift`), at any angle the arrow points, and along it so it's the reaction's gap beyond the end, so the arrow keeps its length once joined. The nearest snap wins, and then the structure slides along its line, no further than the snap distance, to where the line of another snap crosses it, if there's one, so it lines up with both (`combinedSnap` in `geometry.dart`, from `Editor._joinedShift`): a structure with an arrow down from it to one below, dragged up to the head of an arrow coming from the left, goes both level with that arrow and straight above the one below. Each snap only fixes one direction, across its line, so the nearest alone left the structure off the other line. Shift turns it off. Atoms dragged on their own don't snap, as they change the structure's shape.
- **Flipping:** a selected arrow joining two structures that the rotation handle or Mirror leaves pointing back, from the second structure towards the first, more than a quarter turn from the line between them, joins them the other way round, so the layout flips it instead of turning it back (`withJoinedArrowsFacing`, in `Editor._transformed`). Less than that, it goes back as it was. Structures turned with it turn the line too, so they flip nothing.
- **Showing what belongs together:** a highlighted arrow, hovered, dragged or with its popup open, highlights the structures it joins (`Editor._attachmentLinks`).
- **Deleting:** an arrow whose atom is deleted joins another atom of that structure; once none is left it stays where it is, joining nothing there (`withLiveJoinedArrows`). A structure bonded to the one at its other end joins it at the tail only.
- **Copying:** an arrow copied with its structures, or part of them, joins the copies; otherwise it's free at that end.
- **Files:** `.chemkova` files save them as the arrow's `fromAtom` and `toAtom`, or `fromText` and `toText` for texts, without a new version, as older readers only lose what the arrow joins.

## Brackets

A pair of brackets around items, such as resonance structures, a complex ion, a transition state or a polymer's repeating unit (`Bracket` in the core's `Document`, `lib/src/editor/brackets.dart`). Like captions, they belong to what they enclose rather than sitting where they were put, so they follow it.

### Adding

- **Add Brackets** in the selection's popup, after Add Formula, with the tooltip "Square brackets, which follow what they enclose; again for round, then curly", puts square brackets around the selection in one undo step, and the selection stays (`Editor.addBrackets`). Square comes first, as resonance structures, complex ions and repeating units all take it. Clicked again while brackets enclose exactly what it would enclose, it adds no second pair but turns them into the next shape, square to round to curly and back, each one undo step, so the shape can be chosen without opening the bracket's popup. It's greyed out without anything to enclose besides texts at brackets (`Editor.canAddBrackets`).
- **What they enclose:** the selected atoms, texts and arrows, as ids like a group's. When each selected structure is selected whole, an atom stands for its whole structure (`Bracket.wholeStructures`), so atoms drawn onto it later are enclosed too. With part of a structure selected, only those atoms are, so a polymer's repeating unit is bracketed with the bonds out of it crossing the brackets. Texts at brackets aren't enclosed, as they stand outside them.

### Layout

- Nothing is stored about where they are: their box is worked out from what they enclose whenever they're drawn, hit or laid out (`bracketFrame`), so they move, turn and grow with it, and stay upright.
- The box is the enclosed items' boxes together, a structure's with its labels as `structureBox` gives it, without its captions unless they're enclosed too, then `BracketLayout.gap` (a quarter bond length) out to each bracket's inside and `BracketLayout.depth` (a quarter bond length) across it, and `BracketLayout.overhang` (a quarter bond length) above and below. ACS settings don't size brackets, so these follow ChemDraw's look.
- **Shapes** (`BracketKind`, drawn by `bracketOps` as `LineOp`s, so every export draws them as the screen does): square, an upright line with ends turned in; round, an arc of a circle through both ends and the middle of the bulge; curly, quarter circles that curl the ends in and point the middle out, smaller in a short brace. Curves are short straight pieces, which round caps join smoothly, as for wavy bonds. Each bracket spans `BracketLayout.depth` across, and the right one mirrors the left.
- The selection's box, and so its popup and rotation handle, takes in the brackets around what it holds (`Editor._boundsOf`), and so do the drawing's bounds.

### Editing

- Its lines win over bonds under the pointer, after atoms, texts and arrows, within `BracketLayout.bandWidth`. The pointer over one highlights it with bands behind its lines and shows the move cursor.
- **Showing what belongs together:** whenever brackets are highlighted, hovered or with their popup open, what they enclose is highlighted too (`Editor._bracketContent`), as a definition's fragments are with it (see "Placeholders"), so it's clear what they belong to and what the popup acts on.
- A click, hold or right-click opens its popup, laid out like the arrow's: Select, which selects what they enclose, and a thin line, a picture of each shape (`BracketPicture` in `lib/src/ui/bracket_picture.dart`), with tooltips naming them and the current one marked, then a thin line and the trash can, which deletes the brackets and the texts at their corners, leaving what they enclosed. Delete over one, or with its popup open, does the same, and so does rubbing it out.
- Dragging one moves what it encloses, with every group it's in, as a selection that lasts while it's dragged, so it snaps and merges as one does (`Editor._dragMovesFrom`).

### Texts at its corners

- A text typed, dropped or dragged so its box comes within `BracketLayout.reach` (a bond length) of the top or bottom end of the right bracket, right of the brackets' middle, stands at that corner (`bracketTarget`, in `withTextsAttachedWhereDropped`), which wins over captions and arrows, as it's a small, particular spot. Shift keeps it free, and dragging it away frees it.
- It's placed `BracketLayout.textGap` right of the bracket, centred on the height of the end it's nearer (`laidOutBracketTexts`, last in `laidOutAttachedTexts`, as brackets go around captions and arrows laid out before them), such as a charge at the top or the n of a repeating unit at the bottom. Texts at one corner stack outwards from it.

### In the drawing

- **Deleting:** ids of deleted items are dropped from brackets after each change, and brackets enclosing nothing are deleted, with the texts at their corners (`withLiveBrackets`, then `withLiveAttachedTexts`).
- **Copying:** brackets come along when all they enclose is copied, with the texts at their corners; otherwise they're left out and their texts are free.
- **Files:** `.chemkova` files went to version 6 for brackets, and the session with them, as an older reader would lose them without a word: `brackets`, each with its `kind`, its `atoms`, `texts` and `arrows`, and `wholeStructures` when false, and the text's `onBracket`. Molfiles and SMILES leave them out.

## The canvas view

- `CanvasView` in `lib/src/editor/view.dart` (not `View`, which Flutter has), kept as `Editor.view`, outside the undo history but in the session.
- Ctrl and the wheel zoom around the pointer, and Ctrl and + or − step the zoom.
- The wheel scrolls the view, sideways with Shift. It turns nothing.
- The middle mouse button drags the view, and two fingers on a trackpad move and pinch it.
- **Keys:** the arrow keys move the view by `DrawingCanvasState.panStep` (40 pixels) while nothing is selected, and nudge the selection otherwise. W, A, S and D used to move it too, as in games, and were dropped: the letters are wanted for labels such as Al, Ti or Sn, and A places an arrow (see "Placing" under "Arrows").
  - Both repeat while held.
  - The arrow keys don't move focus between buttons, as Flutter's default traversal would: the app leaves Flutter's `DirectionalFocusIntent` shortcuts out of its `shortcuts` (`ChemKovaApp`), while text fields and open menus still get the keys. Overriding them wouldn't do, as shortcut activators have no equality, so the default would stay and be found first. A key that acts on the drawing also takes focus from a button clicked before it (`EditorScreen._onKey`), so no focus ring shows up on it.
- In the canvas's upper right corner:
  - Fit shows the whole drawing, keeping the zoom if the drawing fits at it and zooming out until it fits otherwise, with a tooltip saying so. It never zooms in, so a view zoomed in or out on purpose stays that way where it can (`CanvasView.showing`'s `upTo`). Opening a drawing instead zooms to the default where the drawing fits at it, so a lone ring isn't blown up. It's centred across, and a little above centre up and down, as an exactly centred drawing looks low: 40% of the room left over beyond the margins goes above it (`CanvasView._shareAbove`). Opening a drawing and zooming out to bring something into view place it the same way. It's one word beside the zoom, the usual name for it, because testers searching for it skipped the longer Show Drawing and Focus on Drawing. A fit symbol was tried and dropped, as it's also full screen elsewhere;
  - the zoom shows as a percentage between − and + buttons that step through `CanvasView.steps`. A click on the percentage turns it into a field with the number selected (`_ZoomField`): Enter zooms to what's typed, around the canvas's middle and within 10% to 800%, taking it with or without % and with a decimal comma, while Escape, clicking elsewhere or something that isn't a number leaves the zoom as it was;
  - below them, on a small card of its own lined up with their right edge, four arrows with tails pointing out from the middle (`_PanArrowPainter`) move the view a step per click, repeating while held (`_RepeatingButton`), for mice without a middle button and, later, touch screens.
- 100% is print size, the size in documents at 96 pixels per inch. ChemKova starts at 200%, because bonds at their real 14.4 pt are fiddly to hit.
- New goes back to the default view, at the page's top left, and Open shows the opened drawing.

## Undo and the window title

- Undo and redo arrow buttons at the right of the menu bar (Ctrl+Z, Ctrl+Y, Ctrl+Shift+Z) step through the drawing's history.
- `Editor` keeps every earlier immutable document with no limit, clears the history on New and Open but not on Save, and adds no step for gestures or label changes that change nothing.
- The window title shows the file name, such as "*Ethanol.chemkova - ChemKova", with * for unsaved changes. A drawing that was never saved or opened shows "New drawing" instead, as it has no name or file yet, and the unsaved-changes dialogs say "The new drawing hasn't been saved." rather than naming it. Save As still suggests "Untitled.chemkova", as do the exports with their own extensions. The Windows and Linux runners set it through the `chemkova/window` method channel (`lib/src/ui/window_title.dart`; `linux/runner/window_channel.cc` on Linux), because Flutter can't change a desktop window's title.

## Sessions and unsaved changes

### Reopening as it was closed

- ChemKova reopens as it was closed, without asking to save: the drawing with its unsaved changes and full undo history, its file, the warnings setting, and the window's position and size.
- The screen saves this session 0.3 s after each change (`lib/src/editor/session.dart`, written by `lib/src/ui/session_store.dart` to `%APPDATA%\ChemKova\sessions\`), and once more when the window closes.
- The Windows runner keeps the window placement in the registry under `HKEY_CURRENT_USER\Software\ChemKova` (`windows/runner/window_placement.cpp`). The Linux runner keeps only the size and whether it's maximized, in `window.ini` beside the sessions (`linux/runner/window_size.cc`), as Wayland doesn't let apps place their windows. It's tracked while the window is open, leaving out maximized, full-screen and tiled sizes, and written when the window closes.
- Tests pass no session store, so they never touch the real session.

### Several windows

- Several copies of ChemKova may run at once, so each has its own session file, held with a lock file the operating system releases when the process ends, even in a crash.
- A starting ChemKova reopens the newest session no running one holds.
- A blank drawing deletes its session.

### When saving the session fails

- If a session file can't be written, such as a read-only one, the session moves to a new file.
- A session that's out of date is deleted, or, if it can't be, marked by text in its lock file, and a starting ChemKova never reopens it.
- If a session can't be saved, a red bar below the canvas says so, even with warnings turned off, and saving is retried every 5 s. It's red rather than orange like the warnings, because it's an error, not a possible mistake in the drawing.

### Asking about unsaved changes

- New and Open ask Save, Don't Save or Cancel ("Save changes first?") whenever there are unsaved changes, in the same dialog as closing, and go on only once the drawing is saved or Don't Save is chosen.
- Closing asks only when there are unsaved changes and the session couldn't keep them: its last save failed, even after one more try on closing, or there is no session store. Closing then also marks the session out of date, so the next start doesn't reopen an older state.
- Settings → Ask About Unsaved Changes When Closing makes closing ask whenever there are unsaved changes, for people who'd rather decide and for lab PCs that wipe the profile. Don't Save then saves the session as if the changes had been undone: the drawing as last saved, with the undo history up to there and nothing to redo. Only if that can't be saved is the session deleted, so the discarded changes never come back.

## Help

- Help → How to Do What? (`HelpDialog` in `lib/src/ui/help_dialog.dart`) lists every way to work with ChemKova: clicks, drags, holding, double- and right-clicks, the wheel, keys and shortcuts, in sections by what they act on, such as atoms and bonds, atom labels, the selection, texts or the view, each entry being how it's done and what it does. The menu item has no "…", as the dialog only shows text and asks for nothing.
- Its text is a plain list (`helpSections`) at the top of that file, so it's easy to find, translate and keep in step with this reference. **When a gesture, key or shortcut is added or changes here, add or change its entry there too.**
- Sections start closed, with an arrow beside each title that opens and closes it, as in the Templates panel, so the titles give an overview of the long list.
- A search field above the list has the focus when it opens, and keeps the entries holding every word typed, in any case, or a whole section whose title does (`matchingHelp`). A search opens every section it finds something in, and clearing it closes them all again.
- The entries can be selected and copied (`CopyableArea`). In a narrow window, how goes above what instead of beside it.
- Help → Licenses (`showLicenses` in `lib/src/ui/licenses.dart`) opens Flutter's license page, with ChemKova's own version and license at the top and every third-party license Flutter collects from the packages and its engine below, selectable like other text to read. `registerExtraLicenses` adds Material Icons' credit and CC BY 4.0 terms (`assets/licenses/material-icons-license.txt`), as Flutter leaves the icon font out of its notices, and on Windows the Visual C++ runtime's terms from `visual-cpp-runtime-license.txt` beside `chemkova.exe`, as Flutter doesn't know of the DLLs; a debug build has no such file and leaves them out.
- The release builds also put `LICENSE`, `THIRD-PARTY-NOTICES.txt` (Flutter's gzipped `NOTICES.Z`, unpacked), `material-icons-license.txt` and, on Windows, `visual-cpp-runtime-license.txt` beside the program, so the terms can be read without starting it.

## Settings

- The Settings menu, between File and Help, holds every setting, so it's clear what can be changed: Show Warnings and Templates Panel under View, Circled Charges, Dashed Delocalisation and Bond Ends under Style, Number Keys… under Keyboard, Library…, Add Custom Groups from Opened Drawings and Ask About Unsaved Changes When Closing under Files, and Check for New Versions under Updates. The headings can't be clicked (`_MenuHeading` in `editor_screen.dart`). They're small and grey, lined up with the items' left edge, close above their items with more room above, so they read as titles rather than items; Templates Panel, Bond Ends, Number Keys… and Library… have an empty space the width of a checkbox before them, so their names line up with the checkboxes' labels. The top-level menus are as wide as their names, as Flutter's minimum width of 64 put more room after File than after Settings. There were View and Style menus at first, and the closing question was in the File menu, spread out so the settings were easily missed. Transparent or white backgrounds stay in Export As, where they're used.
- Shared by all windows of a user, unlike sessions: `lib/src/editor/settings.dart`, written by `lib/src/ui/settings_store.dart` to `%APPDATA%\ChemKova\settings.json`.
- Read again when the Settings menu or Export As opens, and on closing, so a change in one window counts in the others.
- Bond Ends, a submenu of three choices like Templates Panel's, sets what the free end of a carbon chain, a plain carbon with one bond, shows (`BondEnds` in `settings.dart`):
  - Nothing, the default, as skeletal formulas draw it.
  - CH₃, CH₂ or CH: the end's label, with its hydrogens away from the bond, as in H₃C– (see "Where hydrogens go"), and a charge beside it, such as CH₂⁺.
  - Me for Methyl: methyls as Me, laid out as typed Me labels are (see "Where free text goes"), and other ends with their hydrogens, as for CH₃, CH₂ or CH, such as =CH₂, ≡CH or CH₂⁺ with the charge on the label. Leaving those bare was tried first, but among the Me labels a bare end looked left out.
  - Only the drawing changes: the atom stays a carbon with implicit hydrogens, so SMILES, molfiles and formulas are the same whichever is chosen. Its label still counts as a label everywhere: bonds stop short of it, a double bond to it is centred, and its highlight and frame fit it.
  - It's kept in `bondEndLabels` in `renderer.dart`, set for the whole app rather than passed along like Circled Charges, because whether an atom has a label decides where its bonds stop, its highlight and what a click hits all through the editor.
  - A methyl's label field shows Me, and confirming it unchanged keeps the carbon rather than making it free text (`_applyLabelOnly` in `editor.dart`).
- Library… under Files shows and changes where custom templates are read from, and renames, moves and deletes them (see "Custom templates").
- Add Custom Groups from Opened Drawings under Files, on by default, adds the custom groups an opened or pasted drawing carries that the library doesn't know (see "Custom groups").
- Check for New Versions under Updates, on by default, fetches `notices.json` (see "Notices and new versions"). Off, nothing is fetched, and the bell is crossed out, saying so in its tooltip and popup. Without an app folder, and in tests, it's greyed out, as nothing would keep what was read.
- Among them: `bondEnds`, `circledCharges`, `closedFontWarning`, `closedTemplateSections`, `libraryFolder`, `templatesHeight`, `templatesSide`, `templatesWidth`, `whiteExportBackground`, and `canvasKeys` and `atomKeys` for Number Keys… (see "Number keys"), and `checkForNewVersions`, `readNotices` and `announcedNotices` (see "Notices and new versions"). Whether warnings are shown is kept in the session instead.

## Notices and new versions

ChemKova has no mailing list, so it learns of new versions and other news from `https://chemkova.com/notices.json` (`noticesUrl` in `lib/src/editor/notices.dart`), a static file in `website/public/`.

- **The file:**
  ```json
  {
    "format": "chemkova-notices",
    "version": 1,
    "latestVersion": "0.2.0",
    "notices": [
      {
        "id": "0.2.0",
        "date": "2027-01-15",
        "before": "0.2.0",
        "title": {"en": "ChemKova 0.2.0 is out", "de": "ChemKova 0.2.0 ist da"},
        "text": {"en": "…", "de": "…"},
        "link": "https://github.com/emXXina/ChemKova/releases/tag/v0.2.0"
      }
    ]
  }
  ```
  - A notice is for the versions from its `from` on and below its `before`, either left out for no limit, so copies that have 0.2.0 never see that it's out. Versions are compared number by number, so 0.10 comes after 0.9, and 1.2 is 1.2.0 (`Version`).
  - Its `id` must never change, as the settings remember it was read; a new version's notice is best named after it.
  - Notices are shown newest first by `date`. A notice without an id, a date or a title is left out, so one mistake doesn't hide the rest; a file of a newer `version` is refused as a whole. Copies already released read the file, so it can only grow: new fields are fine, and a change older copies would misread needs a new `version`.
  - The UI takes `en` until the German translation comes, which will take `de`.
- **The check** (`NoticeChecker` in `lib/src/ui/notice_check.dart`):
  - A plain GET with `http`, without the version or any ID, so every copy sends the same request and compares versions itself. It gives up after 20 s.
  - On start, and hourly while the window is open, but the server is asked at most once a day: what it sent is kept with the time in `notices.json` beside the settings, and every window and start reads that until it's a day old. A failed check isn't kept, so the next hourly one tries again, and the notices from before stay.
  - Nothing is downloaded or run: notice texts are shown as plain text, and a link is kept only when it's HTTPS to `chemkova.com`, `www.chemkova.com` or `github.com/emXXina/ChemKova` (`isSafeLink`), and checked again before it's opened. Others are left out, as are ports and user names in them.
  - `appVersion` in `notices.dart` is this copy's version, as Flutter can't read the pubspec's without a plugin. A test keeps it the same as `version:` in `pubspec.yaml`.
- **The bell,** right of undo and redo (`NoticeBell` in `lib/src/ui/notice_bell.dart`), one of the icons without a name, as everyone knows it:
  - grey while nothing is unread, and green with a red dot when something is, its tooltip counting them;
  - crossed out and grey while Settings → Check for New Versions is off, with its tooltip and popup saying so and how to turn it on, rather than gone, so it's clear checking is off;
  - crossed out and grey when the last check failed, as when offline, behind a firewall or with a server error, with no message, so anyone who pays attention notices; the tooltip says why;
  - a click opens a popup listing the notices for this version, newest first, each with its title, date, text and link, and below them which version this is and, if there's one, that a newer one is out, and why the last check failed. The text can be selected and copied. Opening it marks every notice in it read, in `readNotices` in the settings, so all windows agree.
- **A new notice** also shows once on a card below the canvas's view controls (`NoticeCard`), with up to five lines of its text and Close. Its id goes into `announcedNotices`, so no other window or later start shows the card again. It goes when the drawing changes, as drawing starts, and closing it marks it read. Nothing in it takes focus until its text is selected, so keys still reach the drawing.
- Later, a machine-wide registry policy could turn the check off for lab PCs.

## Exports

### The Export As popup

- File → Export As (Ctrl+E) chooses the format before the file dialog opens, so the dialog never asks for a file type.
- Warnings about SMILES or molfile exports differing from the drawing, such as free text written as its element, a link's missing bond filled with hydrogen, or wedges SMILES leaves out (`AtomWarning.aboutExports`, `Editor.exportWarnings`), show at the top of it in a light orange card, even while warnings are off, as they're about what the file holds.
- All its text, the warnings, the options' titles and their details, can be selected and copied.
- Exports are grouped by where they go, such as For documents and slides or For chemistry programs and code.
- Each option is a tonal button whose title starts with what it does, such as "Copy SMILES", with "…" when a file dialog follows, as in "Save molfile…". "Save" is on purpose, because users expect it for files and the Export As title already says it's an export.
- Each option's ⓘ button shows a line below it that says exactly what it makes, such as EMF and a 300 dpi PNG, for technical users. It opens on click, not hover, so it works with touch.
- The popup is anchored at the top, so opening details doesn't move the ⓘ buttons.
- When the options don't fit, the bottom edge fades out with a raised ⌄ button on it that scrolls down, until the end, so it's clear there's more. The scrollbar shows only while scrolling or hovering, as usual.
- Below the options, always in view, a centred toggle between Transparent background and White background, whose segments name the choice themselves, chooses the background (a setting, `whiteExportBackground`) for Copy image, PDF, SVG and PNG. JPG is always on white, as it has no transparency.
- New exports follow the same pattern.

### Image formats

- `ExportLayout` (`lib/src/editor/export_layout.dart`) picks what exports show and the box around it, for every image format.
- **SVG:** draws the same drawing list as the screen, without highlights and warnings, in points. `writeSvg` (`lib/src/editor/svg_export.dart`) takes label widths from the UI (`DrawingPainter.spanWidth`), because only Flutter has font metrics; `drawing.dart` holds the label layout both use.
- **PDF** (`lib/src/editor/pdf_export.dart`): one page cropped to the drawing, with labels in Helvetica, one of the fonts every PDF reader has, so no font is embedded. Helvetica is as wide as Arial, so the screen's measurements hold. Its WinAnsiEncoding has the en and em dash; Helvetica's minus sign isn't in it, so the fonts' encoding gives it the unused code 0x81 (`_minusCode`). Characters still missing, such as Greek letters in free text, become "?".
- **Without Arial's widths:** labels ask for Arial, then Liberation Sans and Arimo (`AcsStyle.fontFamilyFallback`), which have its widths, then whatever the system offers. Flutter can't say which font it picked, so `checkLabelFont` (`lib/src/ui/label_font.dart`) measures common label characters at startup against Arial's widths, within 1.5%. If they differ, as on a Linux without Liberation Sans, PDF and SVG exports, and drawings opened elsewhere, may show gaps or overlaps around labels, so an orange bar below the canvas says so, with the commands that install Arial or Liberation Sans on the distribution `/etc/os-release` names (Arial only on Debian and Ubuntu, which package Microsoft's installer). It shows even with warnings turned off. Close keeps it away until the measured widths change (the `closedFontWarning` setting), and the same warning stays at the top of Export As.
- **Copy image:** copies the drawing to the clipboard as an EMF (`lib/src/editor/emf_export.dart`), for pasting into Word and PowerPoint as vectors, as a 300 dpi PNG painted by the screen's painter (`lib/src/ui/png_export.dart`, also behind Save PNG image…), and as a CF_DIB bitmap of the same pixels (`lib/src/editor/dib_export.dart`), because Discord and other Chromium-based apps paste nothing else. The bitmap is always laid onto white and has no alpha, as most programs reading bitmaps drop it and would show black bonds on black. Flutter's clipboard only takes text, so the Windows runner puts them there through the `chemkova/clipboard` method channel (`windows/runner/clipboard_image.cpp`). Linux has no EMF, so there the Linux runner puts an SVG (`writeSvg`) and the PNG on the clipboard instead (`linux/runner/clipboard_channel.cc`), and lets a clipboard manager keep them after ChemKova closes. The Dart side sends every format to both, and each runner takes what its system uses.

- **JPG:** Save JPG image… (`writeJpg` in `lib/src/ui/png_export.dart`) paints the same 300 dpi picture as the PNG, always on white, and encodes it with the `image` package, as Flutter can't write JPEG, at quality 95, as lower qualities smudge around the sharp lines. Its JFIF header gets the 300 dpi with the inch as unit (`withJpegResolution` in `lib/src/editor/jpeg_resolution.dart`), as encoders often leave a density without a unit, which readers take as 72 or 96 dpi. A name typed with .jpeg keeps it.

### Chemistry formats

- **SMILES:** copies to the clipboard instead of opening a file dialog, with no message. Rings drawn with a circle are written with lower-case aromatic atoms, others in Kekulé form (see "Delocalised bonds"). Free-text labels go in as their element, which their warning already says.
- **Molfile:** see "Groups in exports" for superatoms and aliases, and "Bold and perspective bonds" for what it can't hold.
