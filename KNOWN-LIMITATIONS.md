# Known limitations

Things in ChemKova that work differently from what you might expect, or not at all yet. What's planned and what's done is on [Roadmap & Ideas](https://chemkova.com/roadmap).

## Chemistry

- Aromaticity is read from the Kekulé structure as drawn, by Hückel's rule for each ring and for pairs of fused rings. Larger systems that are only aromatic round three or more rings together, and antiaromaticity, aren't recognised.
- SMILES exports aren't canonical: the same structure drawn in a different order gives a different string. Rings are written as drawn: in Kekulé form, or with lower-case aromatic atoms where they have a circle.
- Up and down on the chair, boat and envelope templates aren't read as stereochemistry, so substituents on them need wedges or hashes to count in SMILES.
- Formula captions have no molar mass for isotopes outside ChemKova's table of atomic masses, which holds the nuclides chemists label with or measure; the warning names the isotope. Labels that aren't elements or known groups, such as R¹, are written as they're drawn, after the elements.
- Hydrogens an atom implies have no isotope, so a deuterated group such as CD₃ or OD is a formula with D atoms of its own, like CH₂OH, rather than a carbon whose count follows its bonds as CH₃'s does: a second bond to CD₃ warns instead of making it CD₂.
- A mass number right after a count reads as part of the count, so (CH₂)₂¹³CH₃ can't be typed as a formula; after a bracket or a group without a count, as in CH(OH)13CH3 or Me13CO2H, it reads. A leading bracket with a count, as in (CD₃)₂SO or (CH₃)₂SO, reads as a link rather than a molecule; CD₃SOCD₃ and Me₂SO read as molecules.
- Formulas read the bonds of oxygen and sulfur from what fits, which suits CO₂Me and SO₂Ph but would give P(=O)(=O) for PO₃H₂, so groups like it need an entry in the table. A ligand such as PPh₃ on a metal counts as a link in a chain, as P can form five bonds, so it's warned about.
- Stereochemistry is read only for tetrahedral stereocentres and E/Z double bonds, from wedges. Allenes (axial chirality), atropisomers such as BINOL, and square-planar metal centres such as cis- and trans-platin aren't read yet.
- There are no dative bonds yet, for a ligand that binds with its own electron pair, as PPh₃ to Pd. Drawn as a plain single bond, a phosphine's P has four bonds and no charge, which RDKit refuses. A dative bond kind is planned, drawn as a plain line or an arrow, counted in valence so the donor gains no hydrogen for it, and written to SMILES as `P->[Pd]`, which RDKit reads.
- Formulas refuse metals with their ligands, such as Pd(PPh₃)₄, Pd(PPh₃)₂Cl₂, Pd(OAc)₂, Pd₂(dba)₃ or Ni(cod)₂, as a metal has no valence limit. So a definition such as [Pd⁰] = Pd(PPh₃)₂ isn't filled in for exports, where the metal stays its element. Planned is a table of common ligands with the atom each binds through, the neutral ones (PPh₃, PCy₃, CO, NH₃, MeCN, THF, pyridine, dba, cod) bonding datively and the anionic ones (Cl, Br, OAc, OTf) with ordinary bonds, and Expand drawing four or six ligands around the metal.

## Labels and groups

- Groups with fused rings, such as Fmoc or adamantyl, aren't built in yet, because the group layout draws only separate rings. Custom groups can hold them.
- A lone label reads as a molecule of its own only where its atoms fill each other's valences without charges, or as a salt of Li, Na, K, Cs, Mg, Ca, Zn or NH₄ read as ions, so CO stays a link with a warning, and NO₂, NaNO₃, KMnO₄ or C₂H₆, a Hill formula, stay free text with the warning that ChemKova doesn't know them. Anions that need a positive charge too, as nitrate's N⁺, aren't read, nor salts of two metals.
- Free text that isn't a known group or formula isn't written the other way round when its bonds go to the right, since ChemKova can't tell how it reads backwards; it only ends at its atom.
- Formulas with brackets are written the other way round bracket by bracket, as in Me(HO)HC for CH(OH)Me, which chemists would rather write as MeCH(OH).
- Expanding a link in a chain that's part of a ring, by Expand or in molfile exports, stretches its onward bond, as the ring can't move apart.
- A link's onward bond starts at its label's far letter as measured letter by letter, without kerning, so it can sit a little off that letter's middle.
- Drawings saved before links made room for their labels keep their short onward bonds until the label is typed again.
- Hydrogens go on the side away from the bonds, but a bond at a steep angle on their side, such as in the middle of a chain, can still come close to them.
- Charges placed automatically keep clear of their own atom's label and bonds, but not of neighbouring atoms, their labels or other charges. A charge that was dragged keeps its direction when bonds are added later, even if one runs into it.
- While a label is typed, the cursor and selection come from a text field with transparent text over the drawn preview. The field doesn't lower subscripts, so they sit slightly off for digits, and for text the drawing changes, such as a lower-case "o" or "H0".

## Bonds, rings and templates

- Ring templates are carbon only; heterocycles such as pyridine or furan need their atoms relabelled after placing, or a custom template.
- Rings of more than 12 atoms have no popup inside them, because the search for rings stops there. Clicking inside a ring opens its popup and dragging from there moves the ring, so an atom can't be placed there with a click.
- Crossed double bonds (unknown E/Z) from molfiles are drawn as plain double bonds, and the bond popup can't make them; wavy single bonds are what IUPAC recommends today.
- ACS settings don't size wavy bonds, so their wave is as wide as a wedge's wide end, with crests about a hash spacing apart.
- The gap where bonds cross is as wide as the front bond at its widest, so a wedge in front leaves the gap its wide end needs all along.

## Texts, arrows and layout

- Texts are formatted as typed from the characters before each one, which guesses wrong now and then: SO42− becomes SO⁴²⁻ rather than SO₄²⁻, and E2 or SN2 get subscripts. Bold, Subscript and Superscript in the text's popup fix them.
- While a text is typed, its caret comes from a text field over the drawn text, which can't lower subscripts or raise superscripts, so the caret sits on the line beside them.
- Texts stay upright and unmirrored when a selection turns or is reflected, so only their places move, and a selection of texts alone has no rotation or reflect handle.
- Texts beside an upright arrow keep their lines centred rather than lined up against the arrow.
- A reaction plus joins one item on each side, so a plus beside an ion pair drawn apart stands beside one of its members, while an arrow's end can join them all.
- An arrow joining two structures too close for its texts reaches into them, as the layout doesn't push structures apart.
- A lone C, D, L or M isn't read as a Roman numeral, as compounds are also labelled A, B, C, D and ligands L. So Add Roman Number skips 50, 100 and 500, and typing those on a Roman number changes nothing.
- Brackets around several structures, as around resonance forms, count towards none of them alone, so a plus beside the pair can still reach into them.
- Items side by side without a mechanism arrow between them, such as an ion pair, can't be joined by one reaction arrow; a group isn't an item for arrows yet.

## Files and export

- Molfile and SMILES exports leave texts, arrows and brackets out, which Export As says. Molfiles could hold a polymer's repeating unit as an SRU Sgroup with its bracket and n, which isn't written yet.
- Molfiles have no bold or perspective bonds, so molfile exports write them as plain bonds, which Export As says.
- Reading a molfile turns superatoms back into labels only for end groups; links in a chain, such as CO₂, keep their atoms.
- Exports can only draw characters from Arial, the fallback fonts ChemKova names (Segoe UI Symbol, Segoe UI, DejaVu Sans, Apple Symbols) and, in PDFs without Arial, Symbol; others, such as Chinese characters from TrueType collections (`.ttc`), become "?" in PDFs and are left to the viewer's fonts in SVGs and EMFs, which Export As says. Without Arial or Liberation Sans on the computer, PDFs use Helvetica. Kerning isn't applied. Made-up bold and italic of fallback fonts follow Skia's method, but may differ slightly from what the screen draws.

## Working with the editor

- Hit distances and the selection's handle are sized on the page, so they shrink on screen when zoomed out and grow when zoomed in; at small zooms, atoms and bonds are harder to hit.
- Label sizes for hit testing are estimated from average character widths, because the editor has no font metrics. Charges beside labels are hit where those estimates put them, which can be a little off from where they're drawn.
- Dragging a bond, selection or template to the edge of the canvas stops there instead of scrolling the view along.
- The Templates panel scrolls when the window is too small for it, and on touch screens a swipe there may scroll instead of dragging a ring.
- On touch screens, the view moves and zooms only with the − and + buttons, the arrows below them and Fit so far.
- On touch screens, a second finger on the canvas while another drags turns snapping off, so a pinch to zoom can't start while something is being dragged.

## Platforms

- Copying a selection as a structure and a picture works on Windows, Linux and macOS. Elsewhere it goes on the clipboard as plain text, which only ChemKova can paste, and Export As → Copy image says that copying images isn't available there yet. Each platform's runner needs a few lines of native code to put images on the clipboard in the formats its programs paste (PNG on mobile and the web), as `windows/runner/clipboard_image.cpp` does.
- Opening ChemKova again on macOS brings the running one to the front rather than starting a second, as macOS does for every app; File → New Window starts another.
- The session is saved 0.3 s after each change, so a crash in that moment loses the last change. On platforms other than Windows, macOS and Linux it isn't saved at all, because finding the folder for it needs a plugin there.
- After closing several ChemKova windows, each later start reopens one of their drawings, newest first, rather than all of them at once.
- If the window is moved to a screen with a different scaling while hidden at startup, Windows scales its restored size.
