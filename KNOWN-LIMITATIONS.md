# Known limitations

Things in ChemKova that work differently from what you might expect, or not at all.

## Chemistry

- Aromaticity is read from the Kekulé structure as drawn, by Hückel's rule for each ring and for pairs of fused rings. Larger systems that are only aromatic round three or more rings together, and antiaromaticity, aren't recognised.
- SMILES exports aren't canonical: the same structure drawn in a different order gives a different string. Rings are written as drawn: in Kekulé form, or with lower-case aromatic atoms where they have a circle.
- Up and down on the chair, boat and envelope templates aren't read as stereochemistry, so substituents on them need wedges or hashes to count in SMILES.
- Formula captions have no molar mass for isotopes outside ChemKova's table of atomic masses, which holds the nuclides chemists label with or measure; the warning names the isotope. Labels that aren't elements or known groups, such as R¹, are written as they're drawn, after the elements.
- Hydrogens an atom implies have no isotope, so a deuterated group such as CD₃ or OD is a formula with D atoms of its own, like CH₂OH, rather than a carbon whose count follows its bonds as CH₃'s does: a second bond to CD₃ warns instead of making it CD₂.
- A mass number right after a count reads as part of the count, so (CH₂)₂¹³CH₃ can't be typed as a formula; after a bracket or a group without a count, as in CH(OH)13CH3 or Me13CO2H, it reads.
- Stereochemistry is read only for tetrahedral stereocentres and E/Z double bonds, from wedges. Allenes (axial chirality), atropisomers such as BINOL, and square-planar metal centres such as cis- and trans-platin aren't read.
- There are no dative bonds, for a ligand that binds with its own electron pair, as PPh₃ to Pd. Drawn as a plain single bond, a phosphine's P has four bonds and no charge, which RDKit refuses.
- Formulas don't read neutral ligands on a metal, such as Pd(PPh₃)₄, Pd(PPh₃)₂Cl₂, Pd₂(dba)₃, Ni(cod)₂ or Fe(CO)₅, so such labels stay free text with a warning. Two different metals bond only as tin or mercury with lithium or magnesium, as in Bu₃SnLi. A definition such as [Pd⁰] = Pd(PPh₃)₂ isn't filled in for exports, where the metal stays its element.

## Labels and groups

- Groups with fused rings, such as Fmoc or adamantyl, aren't built in, because the group layout draws only separate rings. Custom groups can hold them.
- Formulas written as bare atom counts read only where they name one compound or group ChemKova has in its table: C₂H₆, C₃H₈, C₆H₆, pairs of atoms such as N₂H₄ or C₂Cl₆, the straight chains C₂H₅ to C₂₀H₄₁, C₂H₃, C₆H₁₁ and C₆H₅, and a few anions such as the tartrate C₄H₄O₆. Others, such as C₄H₁₀, which could be butane or isobutane, stay free text with a warning. Anions whose central atoms share an oxygen or a bond are read only for those in the table.
- B₂H₆, once expanded, has borons with four bonds and hydrogens with two, which the valence check warns about.
- Free text that isn't a known group or formula isn't written the other way round when its bonds go to the right, since ChemKova can't tell how it reads backwards; it only ends at its atom.
- Expanding a link in a chain that's part of a ring, by Expand or in molfile exports, stretches its onward bond, as the ring can't move apart.
- A link's onward bond starts at its label's far letter as measured letter by letter, without kerning, so it can sit a little off that letter's middle.
- Drawings saved before links made room for their labels keep their short onward bonds until the label is typed again.
- Bonds from R groups and other free text in drawings saved before 1.0.4, lengthened past a raised number or a count, as from R² at the left end of a chain or in the middle of one, stay longer than the other bonds until the atom is dragged and snaps beside its neighbour again.
- In drawings saved before 1.0.4, a link ending in a count, such as CO₂ or C₆H₄, has its onward bond start after the count, so it shows shorter than the other bonds until the label is typed again; bonds from a metal written with its ligands or state, such as LₙPd⁽ᴵᴵ⁾, stay longer than the others until their atoms are dragged and snap again; and symbols of two letters, such as Cl or Br, sit half a letter further from their bonds than before.
- Where a bond stops short of a letter is worked out from Arial's usual widths, not the letter's outline, so a bond at 30° comes 0.2 pt nearer than the margin to the leg of an R or the arms of a K.
- A bond in a ring isn't lengthened where labels hide most of it, as beside R¹² or between two Se atoms in a ring.
- A hashed wedge that starts at a label begins about 2 pt further from it than other bonds do.
- An atom dragged to where its bond mirrors another bond of a label gets the length both need, but the bond that was there keeps its own, so the two differ: with O atoms on the left of Pd⁽ᴵᴵ⁾, an O dragged to the upper right ends 4 pt further out than they are.
- Bonds lengthened to match a bond they mirror stay that long after that bond is deleted, until the label is typed again.
- Bonds between two labels in drawings saved before 1.0.3, or read from molfiles, such as Os=O drawn sideways in OsO₄, keep showing next to nothing until a label at either end is typed again.
- Hydrogens go on the side away from the bonds, but a bond at a steep angle on their side, such as in the middle of a chain, can still come close to them.
- Charges placed automatically keep clear of their own atom's label and bonds, but not of neighbouring atoms, their labels or other charges. A charge that was dragged keeps its direction when bonds are added later, even if one runs into it.
- A label's field opens with the label as it was read, not as it was typed: ome opens as OMe, and \mu as μ.

## Bonds, rings and templates

- Ring templates are carbon only; heterocycles such as pyridine or furan need their atoms relabelled after placing, or a custom template.
- Rings of more than 12 atoms have no popup inside them, because the search for rings stops there. Clicking inside a ring opens its popup and dragging from there moves the ring, so an atom can't be placed there with a click.
- Crossed double bonds (unknown E/Z) from molfiles are drawn as plain double bonds, and the bond popup can't make them; wavy single bonds are what IUPAC recommends today.
- ACS settings don't size wavy bonds, so their wave is as wide as a wedge's wide end, with crests about a hash spacing apart.
- The gap where bonds cross is as wide as the front bond at its widest, so a wedge in front leaves the gap its wide end needs all along.

## Texts, arrows and layout

- Texts are read from the characters before each one, which guesses wrong now and then: SO42- becomes SO₄₂ and a hyphen rather than SO₄²⁻, SO42+ becomes SO₄₂⁺, and E2 or SN2 get subscripts. They need typing as SO4^2- or in braces, as {SN2}.
- A text typed before texts kept what was typed opens with a typed version worked out from how it's drawn, which can be more marked up than what was typed: SN2 kept without subscripts opens as {SN2}.
- Texts stay upright and unmirrored when a selection turns or is reflected, so only their places move, and a selection of texts alone has no rotation or reflect handle.
- Texts beside an upright arrow keep their lines centred rather than lined up against the arrow.
- A reaction plus joins one item on each side, so a plus beside an ion pair drawn apart stands beside one of its members, while an arrow's end can join them all.
- An arrow joining two structures too close for its texts reaches into them, as the layout doesn't push structures apart.
- A lone C, D, L or M isn't read as a Roman numeral, as compounds are also labelled A, B, C, D and ligands L. So Add Roman Number skips 50, 100 and 500, and typing those on a Roman number changes nothing.

## Files and export

- Molfile and SMILES exports leave texts, arrows and brackets out, which Export As says. A polymer's repeating unit isn't written as an SRU Sgroup, so its bracket and n are lost.
- Molfiles have no bold or perspective bonds, so molfile exports write them as plain bonds, which Export As says.
- Reading a molfile turns superatoms back into labels only for end groups; links in a chain, such as CO₂, keep their atoms.
- Exports can only draw characters from Arial, the fallback fonts ChemKova names (Segoe UI Symbol, Segoe UI, DejaVu Sans, Apple Symbols) and, in PDFs without Arial, Symbol; others, such as Chinese characters from TrueType collections (`.ttc`), become "?" in PDFs and are left to the viewer's fonts in SVGs and EMFs, which Export As says. Without Arial or Liberation Sans on the computer, PDFs use Helvetica. Kerning isn't applied. Made-up bold and italic of fallback fonts follow Skia's method, but may differ slightly from what the screen draws.

## Working with the editor

- Hit distances for atoms and bonds are sized on the page, so they shrink on screen when zoomed out, and at small zooms atoms and bonds are harder to hit.
- Label sizes for hit testing are estimated from average character widths, because the editor has no font metrics. Charges beside labels are hit where those estimates put them, which can be a little off from where they're drawn.
- Dragging a bond, selection or template to the edge of the canvas stops there instead of scrolling the view along.
- The Templates panel scrolls when the window is too small for it, and on touch screens a swipe there may scroll instead of dragging a ring.
- On touch screens, the view moves and zooms only with the − and + buttons, the arrows below them and Fit.
- On touch screens, a second finger on the canvas while another drags turns snapping off, so a pinch to zoom can't start while something is being dragged.

## Platforms

- Copying a selection as a structure and a picture works on Windows, Linux and macOS. Elsewhere it goes on the clipboard as plain text, which only ChemKova can paste, and Export As → Copy image says that copying images isn't available there.
- Opening ChemKova again on macOS brings the running one to the front rather than starting a second, as macOS does for every app; File → New Window starts another.
- The session is saved 0.3 s after each change, so a crash in that moment loses the last change. On platforms other than Windows, macOS and Linux it isn't saved at all, because finding the folder for it needs a plugin there.
- After closing several ChemKova windows, each later start reopens one of their drawings, newest first, rather than all of them at once.
- If the window is moved to a screen with a different scaling while hidden at startup, Windows scales its restored size.
