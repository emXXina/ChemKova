# Roadmap

What's planned for ChemKova, what it can't do yet, and what's been done so far. If something you need is missing, or you'd order things differently, say so in an issue or discussion on GitHub: requests from people who draw structures every day decide what comes first.

- **[Coming next](#coming-next)** is being worked on now, in order.
- **[Later](#later)** is planned, grouped by topic, without fixed dates.
- **[Known limitations](#known-limitations)** are things that work differently from what you might expect, or not at all yet.
- **[Done](#done)** lists every finished feature by the day it was finished, newest first.

For the project: tick items off when they're done and move them into that day's group in Done. Add new features and limitations as they come up.

## Coming next

The last goal, tidy reaction schemes, mechanisms and catalytic cycles with little effort, is reached: ChemKova lays out what belongs together, compound numbers with their structures, reagents and conditions with their arrows, arrows with the structures beside them or the parts they push electrons from and to, and intermediates round their cycle, and Align and Distribute handle the rest.

The next goal is metal complexes, so catalytic cycles can say what their catalyst is:

- [ ] **Dative bonds:** a bond kind for a ligand that binds with its own electron pair, as PPh₃ to Pd, in the molecule model, drawn as a plain line or an arrow, counted in valence so the donor gains no hydrogen for it, saved in `.chemkova` format version 10, written to SMILES as `P->[Pd]`, which RDKit reads, and to molfiles once it's checked how readers take coordination bonds there; with warnings, Help and the reference. Written as plain single bonds instead, a phosphine's P would have four bonds and no charge, which RDKit refuses.
- [ ] **Metal complexes in labels:** formulas such as Pd(PPh₃)₄, Pd(PPh₃)₂Cl₂, Pd(OAc)₂, Pd₂(dba)₃ or Ni(cod)₂ read as the metal with its ligands, as formulas now refuse a metal, which has no valence limit: a table of common ligands with the atom each binds through, the neutral ones (PPh₃, PCy₃, CO, NH₃, MeCN, THF, pyridine, dba, cod) bonding datively and the anionic ones (Cl, Br, OAc, OTf) with ordinary bonds, and Expand drawing four or six ligands around the metal. Then a definition such as [Pd⁰] = Pd(PPh₃)₂ is filled in for exports as other definitions are, where the metal stays its element now.

<details>
<summary>Why there are no smart guides</summary>

Guide lines that appear while dragging, as in presentation software, were tried and dropped. Lining up each text by hand until it caught the right one of many nearby lines was fiddly, and it redid by hand what the drawing already knows.

</details>

## Later

### Drawing

- [ ] **Sandwich and half-sandwich complexes,** such as ferrocene or (η⁶-C₆H₆)Cr(CO)₃, drawn the usual way: a line from the middle of each ring to the metal, the rings circled, no charges.
  - The line is drawn by dragging from the ring's middle, as a bond from an atom, while the rest of the ring's inside still moves the structure; Shift frees its length and angle.
  - It holds the complex together when moved, copied and saved, and exports that can't hold it say so.
  - A ring joined to a metal this way gets no warning about its missing charge, as the metal makes up for it.
- [ ] **Haworth projections** for sugars: furanose and pyranose rings as templates, lying flat with a bold front edge and perspective bonds beside it, with the ring oxygen at the back right and substituents as straight lines up or down. The all-carbon rings are in the Templates panel's Conformations section already. SMILES reads the stereochemistry from up and down: α or β at the anomeric carbon from its OH, and an unknown anomer for a wavy bond there.
- [ ] **Fischer projections:** carbon chains drawn as crossing lines, with D- and L-sugars as templates. SMILES reads the stereochemistry by the convention that horizontal bonds point towards the viewer and vertical ones away.
- [ ] **Marking projections** instead of guessing them from the drawing, since a quaternary carbon drawn at right angles, or a flat ring with vertical substituents, can look like a projection without being one, and one drawing can mix projections with wedges:
  - Templates mark their atoms, the mark is saved in `.chemkova` files, and SMILES reads only marked atoms by the projection's convention; all others are read from their wedges as now.
  - Hand-drawn and opened structures can be marked and unmarked: Read as Haworth Projection in the ring's popup, Read as Fischer Projection in a carbon's popup.
  - Marks stay when atoms are dragged, but a marked projection that no longer fits, such as a Fischer centre whose bonds aren't at right angles any more, or a wedge inside a Haworth ring, gets a warning with the reason.
  - Perhaps a quiet hint for structures that look like an unmarked projection, offering to mark them, if it turns out to help.
  - Molfile exports turn marked projections into wedges, as molfiles can't say that a ring is a Haworth projection and other programs would read it as flat.

### Stereochemistry

ChemKova reads tetrahedral stereocentres and E/Z double bonds from wedges and writes them to SMILES. Still to come:

- [ ] Allenes (axial chirality)
- [ ] Atropisomers, such as BINOL
- [ ] Square-planar metal centres, such as cis- and trans-platin

### Files and exchange

- [ ] **CDXML,** opened and exported, for exchange with ChemDraw.
- [ ] **A SMILES for each combination** of placeholders the legend defines several ways, as R¹ = Me, Et, one per line, where exports now leave them open; the lines multiply with each placeholder, so it needs a limit.
- [ ] **Opening a drawing by double-clicking it,** on Windows and Linux: ChemKova opens a `.chemkova` file or molfile passed to it at startup in a new window, and the installers register `.chemkova` as a file type. Files passed to ChemKova are ignored so far.

### Interface

- [ ] **Smooth for a hand-shaped arrow:** a button in the arrow's popup that takes the lumps out of a curve led round other things with a point dragged into a corner, keeping its path, its ends and the ways they point, asked for by an issue on 11 December 2026. Tried the same day as a least-squares fit of the fewest cubic pieces within a tenth of a bond length of the old path, and set aside as more involved than wanted for now: it removed points that happened to shape nothing and could be pressed twice for two slightly different results.
- [ ] **A tidier selection popup.** It has grown long with Add Number, Add Formula, Add Brackets, Group, Ungroup, Mirror, Align and Distribute, and wraps onto more rows in small windows.
- [ ] **The Templates panel along the top or bottom of the window** laid out so that opening or closing a section moves the others around less.
- [ ] **A ChemKova pointer** for presentation mode: larger, in ChemKova's green and shaped so it's recognisably ChemKova's, natively on Windows and Linux, as Flutter has no custom pointers on desktop and one drawn by the app lags behind. The green halo stands in for it.

### Touch screens

Everything is designed so it can work without a mouse or keyboard; these are the parts still missing for tablets and touch screens.

- [ ] Touch support in general, including moving and zooming the view with two fingers.
- [ ] Adding to and removing from the selection, as Shift+click and Shift+drag do with a keyboard.
- [ ] Turning snapping off, as holding Shift does: bonds at any angle, templates and selections placed freely, handles turned freely, texts and arrows kept free of structures.
- [x] The names and explanations of the pictures in the popups, which tooltips give with a mouse: Help → Popup Buttons lists each picture with its tooltip.
- [ ] Explanations that other tooltips give with a mouse, such as what handles do. Tooltips that only name keyboard shortcuts don't need one. Flutter shows tooltips on a long press, which may be enough where a long press doesn't already do something else.
- [ ] Two-finger rotation, to turn a template while placing it, and a selection.

### Languages

- [ ] **German,** with a way to switch between English and German, including molar masses with a decimal comma, as in M = 116,12 g/mol.

### Installing and releases

- [ ] **More platforms:** mobile and the web. Windows, Linux and macOS run already; the macOS app is built on GitHub's Mac runners (`.github/workflows/macos.yml`) and signed ad hoc only, so macOS asks before the first start until it's signed with a Developer ID and notarized, which needs Apple's developer programme.
- [ ] **Linux packages,** without bundling a font, released on GitHub first. The `.tar.gz` for any distribution is done:
  - [ ] a `.deb` that recommends Liberation Sans (`fonts-liberation`), so apt installs it by default while ChemKova still runs without it, and adds ChemKova to the app menu with a `.desktop` file and its icon;
  - [ ] later Flathub, which needs AppStream metadata with a description and screenshots, and Flathub's review. Flatpak, AppImage and Snap all use the system's fonts.
- [ ] **A Windows installer,** released on GitHub with the Linux packages; a zip will do for the first release. Without code signing, Windows SmartScreen warns about an unknown publisher, which the release notes explain.
- [ ] **No Visual C++ runtime DLLs beside `chemkova.exe`:** link the runtime statically (`/MT`) into the runner and the plugins, the only files that import `vcruntime140.dll` and `msvcp140.dll`, as Flutter's engine needs neither and Windows 10 and later bring the rest (`api-ms-win-crt-*`). It needs `windows/CMakeLists.txt` to reach the plugins' own build files too, a check that nothing imports the DLLs any more, and a look at the Visual Studio license's wording for statically linked runtime code, after which `InstallRequiredSystemLibraries`, `visual-cpp-runtime-license.txt` and the question of whose Visual Studio the DLLs come from would all go.
- [ ] **The icon** in the program and on `.chemkova` files. The design and the website's icons are done.
  - **Program:** replace `windows/runner/resources/app_icon.ico` with sizes from 16 to 256 px. The Linux icons are ready in `linux/icons/hicolor/`; the package still has to install them with a `.desktop` file, which GNOME under Wayland needs to show any icon.
  - **Files:** `windows/runner/resources/chemkova_document.ico` is ready; the Windows installer has to register it, together with opening `.chemkova` files in ChemKova.
- [ ] **Settings for IT departments,** machine-wide in the registry (`HKEY_LOCAL_MACHINE\Software\ChemKova`): Ask About Unsaved Changes When Closing, for lab PCs that wipe the user's profile, and with it their settings, at logout; and Check for New Versions, so IT can turn the check off.

### Website

The landing page in `website/public/`, in English and German, hosted on the project's own server.

- [ ] A reaction scheme drawn in ChemKova as the link preview instead of the icon (`assets/preview.png`), shown wide at 1200 × 630 px with `twitter:card` set to `summary_large_image`.

## Known limitations

### Chemistry

- Aromaticity is read from the Kekulé structure as drawn, by Hückel's rule for each ring and for pairs of fused rings. Larger systems that are only aromatic round three or more rings together, and antiaromaticity, aren't recognised.
- SMILES exports aren't canonical: the same structure drawn in a different order gives a different string. Rings are written as drawn: in Kekulé form, or with lower-case aromatic atoms where they have a circle.
- Up and down on the chair, boat and envelope templates aren't read as stereochemistry, so substituents on them need wedges or hashes to count in SMILES.
- Formula captions have no molar mass for isotopes outside ChemKova's table of atomic masses, which holds the nuclides chemists label with or measure; the warning names the isotope. Labels that aren't elements or known groups, such as R¹, are written as they're drawn, after the elements.
- Hydrogens an atom implies have no isotope, so a deuterated group such as CD₃ or OD is a formula with D atoms of its own, like CH₂OH, rather than a carbon whose count follows its bonds as CH₃'s does: a second bond to CD₃ warns instead of making it CD₂.
- A mass number right after a count reads as part of the count, so (CH₂)₂¹³CH₃ can't be typed as a formula; after a bracket or a group without a count, as in CH(OH)13CH3 or Me13CO2H, it reads. A leading bracket with a count, as in (CD₃)₂SO or (CH₃)₂SO, reads as a link rather than a molecule; CD₃SOCD₃ and Me₂SO read as molecules.
- Formulas read the bonds of oxygen and sulfur from what fits, which suits CO₂Me and SO₂Ph but would give P(=O)(=O) for PO₃H₂, so groups like it need an entry in the table. A ligand such as PPh₃ on a metal counts as a link in a chain, as P can form five bonds, so it's warned about.

### Labels and groups

- Groups with fused rings, such as Fmoc or adamantyl, aren't built in yet, because the group layout draws only separate rings. Custom groups can hold them.
- A lone label reads as a molecule of its own only where its atoms fill each other's valences without charges or metals, so CO stays a link with a warning, and NO₂, NaCl, NaOH, NaBH₄ or C₂H₆, a Hill formula, stay free text with the warning that ChemKova doesn't know them.
- Free text that isn't a known group or formula isn't written the other way round when its bonds go to the right, since ChemKova can't tell how it reads backwards; it only ends at its atom.
- Formulas with brackets are written the other way round bracket by bracket, as in Me(HO)HC for CH(OH)Me, which chemists would rather write as MeCH(OH).
- Expanding a link in a chain that's part of a ring, by Expand or in molfile exports, stretches its onward bond, as the ring can't move apart.
- A link's onward bond starts at its label's far letter as measured letter by letter, without kerning, so it can sit a little off that letter's middle.
- Drawings saved before links made room for their labels keep their short onward bonds until the label is typed again.
- Hydrogens go on the side away from the bonds, but a bond at a steep angle on their side, such as in the middle of a chain, can still come close to them.
- Charges placed automatically keep clear of their own atom's label and bonds, but not of neighbouring atoms, their labels or other charges. A charge that was dragged keeps its direction when bonds are added later, even if one runs into it.
- While a label is typed, the cursor and selection come from a text field with transparent text over the drawn preview. The field doesn't lower subscripts, so they sit slightly off for digits, and for text the drawing changes, such as a lower-case "o" or "H0".

### Bonds, rings and templates

- Ring templates are carbon only; heterocycles such as pyridine or furan need their atoms relabelled after placing, or a custom template.
- Rings of more than 12 atoms have no popup inside them, because the search for rings stops there. Clicking inside a ring opens its popup and dragging from there moves the ring, so an atom can't be placed there with a click.
- Crossed double bonds (unknown E/Z) from molfiles are drawn as plain double bonds, and the bond popup can't make them; wavy single bonds are what IUPAC recommends today.
- ACS settings don't size wavy bonds, so their wave follows ChemDraw's look: as wide as a wedge's wide end, with crests about a hash spacing apart.
- The gap where bonds cross is as wide as the front bond at its widest, so a wedge in front leaves the gap its wide end needs all along.

### Texts, arrows and layout

- Texts are formatted as typed from the characters before each one, which guesses wrong now and then: SO42− becomes SO⁴²⁻ rather than SO₄²⁻, and E2 or SN2 get subscripts. Bold, Subscript and Superscript in the text's popup fix them.
- While a text is typed, its caret comes from a text field over the drawn text, which can't lower subscripts or raise superscripts, so the caret sits on the line beside them.
- Texts stay upright and unmirrored when a selection turns or is reflected, so only their places move, and a selection of texts alone has no rotation or reflect handle.
- Texts beside an upright arrow keep their lines centred, where ChemDraw lines them up against the arrow.
- A reaction plus joins one item on each side, so a plus beside an ion pair drawn apart stands beside one of its members, while an arrow's end can join them all.
- An arrow joining two structures too close for its texts reaches into them, as the layout doesn't push structures apart.
- A lone C, D, L or M isn't read as a Roman numeral, as compounds are also labelled A, B, C, D and ligands L. So Add Roman Number skips 50, 100 and 500, and typing those on a Roman number changes nothing.
- Brackets around several structures, as around resonance forms, count towards none of them alone, so a plus beside the pair can still reach into them.
- Items side by side without a mechanism arrow between them, such as an ion pair, can't be joined by one reaction arrow; a group isn't an item for arrows yet.

### Files and export

- Molfile and SMILES exports leave texts, arrows and brackets out, which Export As says. Molfiles could hold a polymer's repeating unit as an SRU Sgroup with its bracket and n, which isn't written yet.
- Molfiles have no bold or perspective bonds, so molfile exports write them as plain bonds, which Export As says.
- Reading a molfile turns superatoms back into labels only for end groups; links in a chain, such as CO₂, keep their atoms.
- Exports can only draw characters from Arial, the fallback fonts ChemKova names (Segoe UI Symbol, Segoe UI, DejaVu Sans, Apple Symbols) and, in PDFs without Arial, Symbol; others, such as Chinese characters from TrueType collections (`.ttc`), become "?" in PDFs and are left to the viewer's fonts in SVGs and EMFs, which Export As says. Without Arial or Liberation Sans on the computer, PDFs use Helvetica. Kerning isn't applied. Made-up bold and italic of fallback fonts follow Skia's method, but may differ slightly from what the screen draws.

### Working with the editor

- Hit distances and the selection's handle are sized on the page, so they shrink on screen when zoomed out and grow when zoomed in; at small zooms, atoms and bonds are harder to hit.
- Label sizes for hit testing are estimated from average character widths, because the editor has no font metrics. Charges beside labels are hit where those estimates put them, which can be a little off from where they're drawn.
- Dragging a bond, selection or template to the edge of the canvas stops there instead of scrolling the view along.
- The Templates panel scrolls when the window is too small for it, and on touch screens a swipe there may scroll instead of dragging a ring.
- On touch screens, the view moves and zooms only with the − and + buttons, the arrows below them and Fit so far.

### Platforms

- Copying a selection as a structure and a picture works on Windows, Linux and macOS. Elsewhere it goes on the clipboard as plain text, which only ChemKova can paste, and Export As → Copy image says that copying images isn't available there yet. Each platform's runner needs a few lines of native code to put images on the clipboard in the formats its programs paste (PNG on mobile and the web), as `windows/runner/clipboard_image.cpp` does.
- Opening ChemKova again on macOS brings the running one to the front rather than starting a second, as macOS does for every app; File → New Window starts another.
- The session is saved 0.3 s after each change, so a crash in that moment loses the last change. On platforms other than Windows, macOS and Linux it isn't saved at all, because finding the folder for it needs a plugin there.
- After closing several ChemKova windows, each later start reopens one of their drawings, newest first, rather than all of them at once.
- If the window is moved to a screen with a different scaling while hidden at startup, Windows scales its restored size.

## Done

Grouped by the day they were finished, newest first. A day ends at 5 am, so work after midnight counts for the evening before.

### Tuesday, 15 December 2026

- [x] Popups go below everything highlighted with them, so an arrow's popup stands below the structures it joins, which stay in view while it's edited, rather than covering them
- [x] An arrow placed or dropped between the pluses of two rows, A + B over C + D, joins both pluses rather than the structures beside it, which are often nearer
- [x] Signs on arrows before their reagents: a + or − placed beside an arrow with no reagent after it is written on the arrow alone, centred, following it and deleted with it, and the structure or text placed after it next takes it as its sign, so − then H₂O can be written in either order

### Monday, 14 December 2026

- [x] Recordings pause while a file dialog is open (Open, Save As, exports, the Library's folder), so the video goes straight from the menu to what was chosen rather than standing still behind a dialog it can't show, and presentation mode then shows a line such as Opened aspirin.chemkova
- [x] Recordings saved as MP4 on Linux through the system's own ffmpeg, with x264 or OpenH264, as on Windows; without ffmpeg a dialog says MP4 needs it, with Save as PNGs and Check Again for ffmpeg installed meanwhile
- [x] Settings → Recording Area resizes the window on Linux too, for Short, Square and Wide, with Window as It Is giving back its place, as on Windows
- [x] Recordings on macOS: MP4 through AVFoundation and the window resized to the recording area, built by GitHub's Mac runners but not yet tried on a Mac

### Sunday, 13 December 2026

- [x] SMILES and molfile exports fill in placeholders the legend defines just one way, as Expand would, such as R¹ = Et or a drawn fragment, also in turn, as R¹ = CH₂R² with R² = OH, and inside groups, as OR¹; placeholders defined several ways stay open, which Export As says, pointing to Save molfile with R groups…. Before, exports left every placeholder open
- [x] Metals after their ligands as labels, such as LₙPd⁽⁰⁾, Lₙ₋₁Pdᴵᴵ or L₂Pd(II), typed L_nPd^{(0)}, L_{n-1}Pd^{II} or L2Pd(II), and metals with an oxidation state, such as Pd(0) or Pd⁰, read as the metal placeholder catalytic cycles use, as [Pd⁰] already was: no warning, the metal on the atom, the ligands' count below the line and the state raised or on the line as typed. L alone is a ligand. Exports now write every metal placeholder, [Pd⁰] included, as its element, as C[Pd] in SMILES and a Pd atom with its label in molfiles, and formulas count its mass, as only the ligands are left open; [M] stays any atom
- [x] Placeholders in formulas: R, R¹, R′, X and Ar read as end groups in labels such as OR, NR₂, CO₂R¹, NR¹R², B(OR)₂, NHAr or CX₃, and in molecules of their own such as ROH or ArB(OH)₂, where they were free text with a warning. They stay open as a drawn R does, in Expand, formula captions and exports, and a legend's R counts as used when only a group holds it. B(OMe)₂ and other formulas whose first oxygen took a double bond it couldn't keep read now too, and so do charged formulas, with the charge on the first atom it fits, as the borate B(R)₂⁻ between two oxygens, where only the table's charged groups such as CO₂⁻ were read before
- [x] Pasting a drawing copied in a newer version of ChemKova says so and asks to update, where it did nothing before; Paste stays offered for it, as opening such a file already explained itself
- [x] Labels are typed as they're drawn: a digit on the line after R is a count, as after any other letters, so R2 is R₂, two R groups, R^2 is R², R^2_2 or R2^2 two R² groups, and R1 is R; R then 1 to 9 over an atom still makes R¹ to R⁹. Aliases keep R¹ as `R^1`, so `.chemkova` files and sessions went to version 9, whose readers turn an earlier file's `R1` into `R^1`; molfiles keep `R1` for R¹, translated where they're read and written. Before, R groups were the only labels whose digits on the line were raised, which stood in the way of reading formulas with R in them, such as NR₂ or B(R)₂
- [x] Partial bonds split in two, after issue #11: dashed transition-state bonds, each half a bond when hydrogens fill an atom up, so O, I and B gain no hydrogens for them, an SN2 carbon keeps three and an atom with a double bond, whose π bond is the other half, keeps its own, and dotted hydrogen bonds, as IUPAC's 2008 recommendations draw partial bonds (GR-1.8), which count for nothing, so the donor keeps its hydrogen. Partial bonds saved before open as transition-state bonds; hydrogen bonds are saved as `hydrogenBond` without a new version
- [x] Double and triple bonds with a dashed line, for π bonds forming or breaking in a transition state, as issue #11 asked for: two pictures in the bond's popup after the transition-state bond, where choosing the selected one again dashes a double bond's other line, and a triple bond's other outer line, then both, then all three. The popup's bonds are grouped by meaning with it: whole bonds with Delocalised, bonds of transition states, the hydrogen bond, then stereo and depth as before. A dashed line is half a bond when hydrogens fill an atom up, counted together with transition-state bonds, so a Diels–Alder transition state keeps its hydrogens; SMILES and molfiles write the solid lines, which Export As says. Saved as `dashedLines` without a new version

- [x] A again over a bond, atom, electron pair, radical electron, charge or the spot where a bond would form anchors the head of the mechanism arrow A just started there, as dropping it would, so an arrow takes two key presses and a mouse move, and Ctrl+Z after the wrong part leaves it open for the right one; anything else changing the drawing first leaves the head free
- [x] Recording, first stage: the red dot after the bell, or Ctrl+Shift+R, records the window after a countdown, keeping each frame's scene and rendering the pictures after stopping, so the video's size doesn't depend on the screen's; saved as a PNG sequence. Second stage: MP4 on Windows, H.264 through Media Foundation. Then None for Presentation Keys, and Ctrl+Shift+R cutting the take back before its own key caps, and Settings → Recording Resolution: 1080p, 1440p or 2160p, and the mouse pointer drawn into the video with its shape, and Settings → Recording Area: Short (9:16), Square or Wide (16:9), the window resized to it on Windows, and an end card on Shorts with the icon, what ChemKova is and its address, and the drawing's frames listed under Recording Area, the chosen one recorded alone, the video following it as the view moves, with a red border around what's recorded during the countdown and the take. Still to come: trying MP4 and the window's shape on a Mac.
- [x] Releases built on GitHub for all three platforms: pushing a version tag builds Windows (after analyze and the tests), Linux (in the same Ubuntu 22.04 container as before) and macOS, and drafts one release with all three downloads; the Windows zip holds its files at its root, so unzipping gives one folder, and the macOS build of a release says it's official
- [x] Presentation mode for Shorts: a plain drag shows Drag, letters typed into text fields, labels and dialogs no longer show, the version card is gone, and Settings → Presentation Keys puts the keys in a corner or halfway down a side, kept as a setting, in place of dragging the version.
- [x] A caption for presentation mode, Settings → Presentation Caption… or a click on it: a white strip between the menu bar and the canvas with a title for a clip and an optional grey line above it, one height and one text size whatever it holds, kept for the window, which menus and dialogs draw over, in place of hook pictures laid over recordings that covered the menus.

### Saturday, 12 December 2026

- [x] Warnings that wait: a warning drawing on could fix, such as a wedge at an atom with only two bonds, a wedge beside two groups still the same, CH₂ at a chain end, or an N with four bonds still without its +, waits while that structure is drawn on, so it doesn't flash up and vanish with every bond, and shows once the drawing goes on elsewhere, on Esc, before saving, copying and Export As, or after a 3-second pause; mistakes drawing on can't fix, such as a C with five bonds, which no charge allows, or wedges that contradict each other, show at once; the bond being dragged shows only the problems its drop would cause; the stereo warnings are drawing warnings now, worded about the drawing first ("The hash at C doesn't mark a stereocentre: … SMILES leaves it out."), still listed in Export As, so turning export warnings off no longer hides contradictory wedges
- [x] Saved frames: Save as Preset… in the Frame Size dialog keeps a frame's size, margins, cutting edge and unit in the library's Frames folder under a name, File → Add Frame lists them after the built-in frames, with Custom Frame… set apart below a line as the one entry that opens a dialog, and the Library dialog's Frames tab shows each with its picture and a description, to rename and delete
- [x] Align and Distribute against a selected frame: with a frame in the selection, the items line up with its text area, one item being enough, and each row is spread across it, two being enough, the gaps at the margins equal to the rest, or nothing where arrows share the row's length, so a reaction reaches from margin to margin
- [x] Image exports are on a white background by default, as most pasted and uploaded pictures land on dark slides, in chats in dark mode or where an opaque picture is expected; Transparent background stays a click away in Export As
- [x] Each end of a mechanism arrow goes the way its own part gives, whatever the other end does: along an electron pair or radical electron, square to a bond or to the bond a head forms, and straight into an atom, level or upright when nearly so, or bent 60° where straight would run through a label or across a bond, and at a charge or nothing bent so, never straight. An end turned right back makes a U-turn, and both tangents grow so it swings clear of the pair and its atom's label. A head dropped on a charge, an electron pair or a radical electron anchors to that mark, as a tail does; Reverse keeps the curve of an arrow from a bond onto its own atom; and A over an atom starts a mechanism arrow there, after the moment it waits for the L of Al or the R of Ar. A click on an atom or bond waits the double-click time too, so double-clicking for the label or the bond popup no longer flashes a bond. Reverse is no longer a button: choosing the arrow's own kind again points it the other way, as choosing a double bond again moves its second line, except for a resonance arrow and an arrow whose head sits where a bond forms, which until then got its tail moved to the atom; Other Barb, a fishhook drawn with its barb below, takes over putting a fishhook's barb on the other side. An arrow with no way of its own at either end, as from a charge onto an atom, bends at its tail and comes in straight at its head rather than being a fat arc Before, the head mirrored the tail and every curve was an arc, so an arrow from a lone pair facing away from the atom its head was at looped out wide across the neighbouring label; now it hooks round close to the pair, its tangent there shorter, and comes straight down onto the atom. ChemKova picks the curve that runs through the fewest labels and bonds, then the one turning least, then the one least crowded; Other Side works for any arrow with an end at a bond, taking the other way square to it
- [x] A mechanism arrow's tangent handle turns about what its end sits on, the atom's or charge's middle, the electron mark or the bond's middle, so the end follows round a wide label such as CH₄ with the handle staying under the pointer, and its snaps, square to the bond, or to the bond a head forms, or along an electron pair or radical electron, which are the only snaps there, level or upright onto an atom or charge, or back to ChemKova's curve, are judged from there once and hold; a tangent at a slanted bond no longer snaps upright 30° off square. A turn is kept as how far the end's way is turned from ChemKova's, so turning one end leaves the other's tangent as it is, where before the other tangent swung with the line between the ends, taking a tail snapped square to its bond off square. Before, the way was measured from where the end had been before the drag and tried a few times over, so the handle drifted and the snaps flickered wherever the end moved far, and a handle dragged behind its end after turning round the front jumped to the far limit. Anchored arrows' ends are placed until they stay put, so one from a lone pair leaves exactly along it

### Friday, 11 December 2026

- [x] A new notice no longer pops up on a card over the canvas: the bell turns green, and the notices show when it's clicked. The link in the bell's popup wraps instead of running past its edge
- [x] Isotopes in labels: a mass number before the symbol, as 13C or 18OH, D and T for deuterium and tritium, also in formulas such as CD₃, OD, ¹³CO₂Me, CDCl₃ or D₂O, drawn with the mass number raised, written to SMILES and molfiles, and counted in formula captions with the isotopes' masses
- [x] Frames: pages to lay a drawing out on and check that it fits beside the text in Word, added from File → Add Frame around the selection or the drawing, A4 in Word, A4 Page or Custom Frame, with the page edge and the text area inside its margins, one of them the edge exports will cut at, solid, the other a dashed guide; dragged alone by an edge, resized by handles snapping to A1 to A8, Letter and Slide 16:9, its margins dragged by their dashed line snapping to Word's and the opposite one, with readouts of the width, height or margin in the frame's unit beside the edges that move; a popup with Select, which takes what it holds, the ruler, the cut, Turn and the trash can; and the Frame Size dialog for exact numbers in mm, cm, inches or points, live on the canvas and draggable aside. Saved in `.chemkova` files without a new version.
- [x] Exporting only frames: a toggle in Export As beside the background's, Entire drawing or Only frames, greyed out while there are none, which cuts Copy image, PDFs and images at each frame's cutting edge, a PDF page per frame in reading order and numbered image files, asking before replacing any; Copy image takes the first frame.

### Thursday, 10 December 2026

- [x] A label on an atom without bonds reads as a molecule of its own, such as H₂, O₂, CO₂, H₂SO₄, MeOH or Et₂O, for reaction equations: no warning, its atoms in exports and formula captions, and Expand draws it out
- [x] Distribute makes the arrows between a row's items equal, every gap the reaction's, instead of keeping each arrow's length; an arrow whose texts or reagents need more keeps the length they need and the others share the rest. Mechanism arrows no longer count as items for Align and Distribute, as they follow the parts they're anchored to, where before one stood as a block in the row and threw the spacing off
- [x] A small + beside an arrow's end handles, with its popup open, joins one more structure or text to that end once the arrow exists, and each of several items an end joins has a small handle at its middle that swaps it for what it's dropped on or takes it off the end when dropped on empty canvas
- [x] Shift+click on an atom or bond of a structure with nothing selected yet adds the whole structure while the selection already holds a whole structure, so an ion pair drawn apart is selected in two clicks; a structure with any atom selected still gains or loses the atom or bond alone
- [x] A bond into a narrow single letter such as I stops the usual margin from it, where it stopped 5.2 pt from the letter's centre as from a round C or O, leaving I–Me with a wide gap after the I and a bond shoved towards Me
- [x] Coefficients: a number, decimal or fraction typed or dropped just before a structure or a text, as the 2 of 2 H₂O or 2 NADH, belongs to it, standing a word space before it and level with it, and moves, copies and goes with it; pluses and arrows measure from it
- [x] Fractions: 1/2 typed at the start of a line becomes ¹⁄₂ once its word ends, as auto-formatting does for formulas

### Wednesday, 9 December 2026

- [x] An arrow's end dropped beside a selected structure or text, or an arrow placed beside one from the popup of empty canvas or with A, joins everything selected as one, so an ion pair drawn apart is selected and the arrow's end dragged to it; pressing an arrow's end keeps the selection, so it shows what the end joins
- [x] An end of a reaction arrow can join several items as one, such as an ion pair drawn apart or a substrate with its nucleophile, running from the middle of the box around them all and keeping the others when one is deleted; files save the list beside the first item, which older versions join alone
- [x] Structures joined by an electron-pushing arrow are items of their own again, and a reaction dragged no longer carries them along: tying them together made a reagent on an arrow with such an arrow to the substrate part of the substrate, so the reaction arrow and the reagent's number jumped with every edit, and a reaction arrow's end dropped beside the substrate with an electron-pushing arrow to a reagent on it moved out past the reagent. Drawings from 1.0.0 keep their layout, as their tied structures become the list when the file is read
- [x] Presentation mode, Settings → Presentation Mode, for lectures and clips: the version on a card that can be dragged anywhere on the canvas, saying when it's a debug or development build between releases, with its commit; the keys as they're pressed, letters typed together as one, such as Br, chords counted, such as Ctrl + Z ×3, and keys held during a click or drag, such as Shift + drag; a green halo around the pointer and a ring at each click; and notice cards held back until it's off. The version's build note also shows in the bell, on the Licenses page and in problem reports, and only the release scripts, for the tagged commit, make an official build

### Tuesday, 8 December 2026

- [x] The website's screenshots and videos are licensed under CC BY 4.0, explained under Use the pictures in English and German, so they can go into lectures and course materials; the name and logo stay all rights reserved. `REUSE.toml` records which file is under which license

### Monday, 7 December 2026

- [x] Structures an electron-pushing arrow ties, such as a thiolate and the arene it attacks, are one item for reaction arrows and pluses, so the arrow to the intermediate starts from both, through the middle of the box around them
- [x] Mechanism arrows at a bond start and end beside the middle of the line as drawn, short of labels, 1.5 pt clear of its outermost line on that side, so they sit close to single bonds and clear of a double bond's second line, and their tangent handles snap square to the bond
- [x] A mechanism arrow from a lone pair leaves along the pair even when its head lies nearly straight behind it, as anchored arrows' ends may now turn up to about 175° from the line between them, so its tangent handle snaps straight down from a pair below an O
- [x] Mechanism arrows at a charge start clear of its sign or circle and curve towards where they go, rather than leaving along the charge's direction and looping round; Other Side works for them
- [x] Arrows join reaction pluses, as an arrow leaving the + between organoborane and base says both react: an end dragged up to a plus, an arrow placed or A pressed beside one, or a plus typed or dropped ahead of a free end, joins it, stands the reaction's gap from it and follows it, and the arrow belongs to the plus's reaction. Pluses still join only structures and texts, and branches don't join pluses. A over a plus starts a reaction arrow leaving it, down from its row
- [x] A curved arrow joining two items leaves and arrives at each through its middle along the curve, as one joining a single item does, so an S-shaped arrow from a plus starts straight below it, rather than its chord running between the middles with its ends off to the side
- [x] What a branch joins moves together with what reaction pluses join to it, such as L + RO–B(R)₂ leaving a cycle, so the cycle no longer shifts with every click, as moving one item of it alone changed the gap at its plus, which spaces the whole cycle
- [x] Branches follow what they join, as an arrow's ends do: the item stays where it's moved and the branch stretches and turns to reach it, an arc staying an arc, also when the item is another arrow's end or the arrow follows its tail, and a free end joins an item it's dropped beside, as seen from the junction; a hand-shaped branch arrives through the item's middle, so turning its tangent picks the side, and Other Side takes the branches' items to the other side with them; a branch lets go only as an end does. An arrow held and dragged, or dragged while it's all that's selected, moves alone, its branches joining what their free ends are dropped at, and an end stretched with Shift keeps what the other end joins
- [x] The website's features redone, in English and German: ACS style, reaction schemes, catalytic cycles, electron-pushing arrows, labels, warnings and Copy, paste, done, each with a clip or screenshot recorded in ChemKova in place of the placeholders, a Suzuki cycle as the picture at the top, and a Get started section with the steps for Windows and Linux
- [x] Reverse in the arrow's popup, Material's ⇄ swap icon beside Other Side, points an arrow the other way along the same curve: what its ends join or are anchored to swaps, a branch going out comes in instead, and an end at an electron pair or charge stays there, so the curve keeps its shape. Greyed out for resonance arrows, which look the same either way
- [x] Mechanism arrows are complete. A over a bond, electron pair, radical electron or charge starts one anchored there, a fishhook from a radical electron, with its head free beside it to drag where the electrons go; over an atom, A still starts a two-letter label. An arrow anchored at one end and joined to a whole structure or text at the other now follows that item when it moves, its end standing the reaction's gap clear of it, and a free end never joins the structure its other end is anchored to. Arrows from the popups of bonds, pairs and charges were planned and dropped for the key
- [x] Arrows leading into or out of a reaction cycle, such as from a precatalyst or to a product, are branches of the cycle's arrows
- [x] An arrow's ends can be dragged while its popup is open, even where an atom, electron pair or other mark sits beside an anchored end; without the popup, pressing there still draws from the atom
- [x] An arc stays an arc when points are added on it, slid along it or taken off, so an arrow in a round reaction cycle stays on its circle
- [x] Choosing Fishhook arrow again in its popup puts the barb on the other side, as choosing Double again moves a double bond's second line; `.chemkova` files save it as `otherBarb` without a new version
- [x] Roman numerals for any structure or text: Add Roman Number, a bold I, beside Add Number's bold 1 in the selection's popup and a text's, and the two series are counted apart, so compounds 1, 2, 3 and intermediates I, II, III can share a figure. Pointing at a Roman number and typing 13 makes it XIII, and a Roman numeral typed under a structure or text becomes its number, as a whole number does
- [x] Branched arrows, as substrates come into catalytic cycles and products leave them: four pictures in a reaction arrow's popup, no branch, a branch out with a head of its own, a branch in, and both, greyed out for other kinds. Each branch leaves the curve at its own junction, tangent to it, which a diamond slides along the curve; its free end has a handle that moves it and a tangent handle that curves it, and joins a structure or text, which stands where the branch puts it. A point slid along the curve past a junction moves onto the branch if that's nearer the pointer, and back the same way, both lines keeping their shape, and shapes the branch as points shape the curve
- [x] Metals in square brackets as labels, such as [Pd⁰] or [Pdᴵᴵ] typed [Pd^0] or [Pd^{II}], read as the metal with its ligands left out: no warning, the metal on the atom, and definitions such as [Pd⁰] = Pd(PPh₃)₂, with what's bonded past the ] moved along to make room, also for one bond
- [x] A bond drawn out from a label past its end, such as a second bond from COOH, starts at its far letter, its new atom moved along as typing the label would have
- [x] Transition states: Transition state in the bracket's popup puts ‡ at the brackets' top corner, or takes it away, and \ddagger and \dagger type ‡ and † in texts and labels, as in ΔG‡
- [x] A member of a round reaction cycle dragged near its circle snaps onto it, and into its place evenly spaced from the others, as structures snap level with arrows, rather than the circle being kept by layout. Shift turns it off
- [x] Charges, electron pairs and radical electrons have a small popup of their own, as a point on an arrow does, opened by a click, double-click, right-click, or holding and letting go: the trash can, which takes off that one mark, as Delete does while it's open. A click on one did nothing before, and a right-click opened the atom's popup, which could only delete the whole atom
- [x] A round reaction cycle's circle resized by a handle on it while the cycle's popup is open, its members staying evenly spaced round it and the arcs following
- [x] Reaction cycles recognised from joined arrows leading round and back to the first item, equilibrium arrows either way, with nothing stored. Pointing along the inside of a cycle highlights it, and its popup has Select and Make Round, which places its structures evenly on a circle in the order of its arrows and makes the arrows arcs of it, in one undo step. Arcs joining two items keep how far they turn as those move, with their ends on the circle through their middles. Steps are added or removed with the tools there are, then made round again. Cycles joined by a branched arrow are each recognised, and the one running through the branches is made round too, its branch ends following its members
- [x] Curves shaped in the arrow's popup instead of by a handle in its middle, which sat where an arrow is grabbed to move it, and could only make symmetric arcs. A curve is cubic Bézier pieces, tangent at each end to a line shown while the popup is open, whose handle turns it and sets how far the curve keeps that way, so a mechanism arrow can leave a lone pair straight outward, swing out wide and arrive at a bond from its side. Add Point in the popup adds a point on the curve, with a tangent of its own whose two sides reach their own lengths, always smooth, and its own popup with the trash can. Snapping makes an end straight near the line between the ends, the curve an arc near the other end's angle mirrored, and a tangent's length the arc's near it; Shift turns snapping off. Two arcs joined smoothly, set by the angles alone, and lever handles beside the ends were tried first. Dragging an arrow works the same, straight or curved, and curved arrows join structures and texts as straight ones do, each end what lies ahead of the way it points there, so curving a joined arrow no longer frees it. `.chemkova` files and sessions went to version 8, and read version 7's bends as single arcs
- [x] Saving and exporting on Windows give the file the name as typed, in its case, rather than an existing file's that differs only in case, and ask before replacing a file whose extension ChemKova added, such as Untitled.pdf for Untitled
- [x] Exports show labels as the screen does: PDFs embed Arial, or Liberation Sans, with only the letters used, and the fonts the screen falls back on for characters Arial lacks, such as ⇌, which SVGs and copied images draw as outlines; ChemKova names those fonts itself, so both use the same
- [x] Clearer, quieter warnings: Show Warnings is now Show Drawing Warnings, a global setting for likely mistakes, and Show Export Warnings on the Canvas a second one for where SMILES and molfiles differ from the drawing, which Export As lists either way; Export As shows each section's warnings above its own formats, and says what molfiles write plain, what SMILES and molfiles leave out, and which characters PDFs can't hold; PDFs draw Greek letters, arrows and other signs in Symbol instead of "?"
- [x] Resizing the window fits the drawing into the canvas as Fit does, zooming back in to the zoom from before when it grows again
- [x] Pointing at a compound number and typing up to three digits changes it, replacing Renumber in the selection's popup
- [x] Structures on arrows: a structure dropped beside an arrow stands on it as a reagent, centred and stacked with the arrow's texts, with its captions, and follows the arrow; − over empty canvas or in its popup places a minus like the plus, and a + or − dropped before a reagent, structure or text, is its sign, saying whether the arrow adds or removes it, as in − H₂O. `.chemkova` files save an arrow's `reagents` without a new version

### Sunday, 6 December 2026

- [x] Lone pairs on atoms, added like charges, drawn as two dots or a line by a setting, placed in the open angles between bonds and moved around their atom, taking the electrons hydrogens would bond, with a warning when there are too many for the atom's valence shell
- [x] Radicals as single dots on an atom, each placed and moved around it on its own like lone pairs, keeping charges, pairs and dots where they are when another is dragged
- [x] Link previews: messengers, email programs and social media show the icon beside a shared link to chemkova.com (`og:image`, `assets/preview.png`)
- [x] The website is live at chemkova.com over HTTPS, with its Impressum and privacy notice checked
- [x] The licenses of the third-party libraries in Flutter's engine are reviewed for the first release, and shipped with the release builds in `THIRD-PARTY-NOTICES.txt`
- [x] Custom templates and groups, so users place their own structures with a click, a drag or a number key, and name their own abbreviations, such as Fmoc or CO₂Bn, which ChemKova then reads like Me or Boc. Templates are drawn out where they're placed; groups are labels on an atom:
  - A library folder holding `Templates/` and `Groups/`, by default in the app folder (`%APPDATA%\ChemKova`; on Linux `$XDG_DATA_HOME/chemkova`, not the state folder the session uses, as templates and groups are the user's own work). Settings → Files → Library… moves it, such as to a network drive a team shares, or a USB stick on lab PCs that wipe the profile at logout. Every window reads it again when it gets focus and after a change, so all windows agree
  - Custom templates in the Templates panel: every `.chemkova` file and molfile in `Templates/` is a template, shown as a picture of its drawing in a section headed Custom, each subfolder a section of its own, such as Reagents – Custom. Clicking one places it in free space and dragging places it under the pointer, snapping and merging as a dragged selection. A file that can't be read is greyed out, with the reason on hover and on click
  - The Templates panel's width, or its height along the top or bottom, can be changed by dragging its edge
  - Save as Template… in the File menu for the whole drawing, and in the selection's popup for the selection, asking for a name and a section
  - Settings → Number Keys…, a dialog assigning any template to each key from 0 to 9 on empty canvas (by default the unsaturated rings for 3 to 8), and any group over an atom (by default 1 OH, 2 NH₂, 3 COOH, 4 CHO, 5 OMe, 6 Ph, 7 NO₂, 8 CN, 9 CF₃ and 0 CO₂Me), never rings, to avoid confusion. Assigning keys by pressing them over the panel was suggested and rejected: the dialog is the only way
  - Settings → Library…, for tidying up without a file manager: templates by section with Rename, Move to Section and Delete, and a Groups tab with each group's picture, label and backwards spelling, Edit and Delete
  - Custom groups: Save as Group… in the selection's popup, for a selection joined to the rest of its structure by exactly one bond, which becomes the attachment point, asking for a label and how it's written backwards, such as CO₂Bn and BnO₂C. They're read as built-in groups are, Expand draws them from their own drawing, so fused groups such as Fmoc work, and SMILES, molfiles, formula captions and valence warnings see their atoms
  - A Groups tab beside Templates in the panel: built-in and custom groups as text buttons, dragged onto an atom or clicked to change the selected atoms
  - Drawings carry the definitions of the custom groups they use, so groups spread through a team. Unknown ones are added to the library on opening or pasting (Settings → Files → Add Custom Groups from Opened Drawings). A label that already means something else is read as neither, so nothing wrong reaches SMILES or exports, until the user chooses Use My Fmoc, Replace My Fmoc or Draw It Out; a later built-in group with the same structure quietly takes over a custom group's label
- [x] One meaning for each gesture, everywhere, as testers dragged an atom to move it and drew a bond instead, holding opened some items at once but picked others up, and Shift meant different things in different places:
  - Dragging an atom keeps drawing a bond, as drawing is what people do most and is fastest that way, as in ChemDraw, and atoms show the precise cursor where bonds and rings show the move cursor, so the difference shows before the press; the help for dragging from an atom says how to move the structure instead. Tried and dropped: dragging an atom to move its structure, drawing instead from a faint bond shown on every hovered atom, which suggested a bond that wasn't there, cluttered the drawing and clashed with the hover preview's hydrogens, or from a small handle on the atom's highlight, which didn't work well in use. Telling drawing from moving by how far the drag goes was rejected, as people overshoot when drawing and nudge structures a short way, and the meaning would change mid-drag and with the zoom
  - Holding acts only once the pointer moves or lets go, everywhere: the held item shows it's lifted, letting go opens its popup, label or editor, and moving moves it alone. A held bracket moves what it encloses, and held empty canvas selects when dragged on
  - Dragging a caption, a joined plus or a joined arrow moves its whole reaction, so it all stays joined; holding first moves only the item, and Shift+drag is the same drag with snapping off
  - Since 15 December 2026 a dragged plus takes only what's joined to it through pluses, such as a + b + c, and leaves the arrows joined to them where they are at their other end, stretching and turning to stay joined, so a + b can be moved about a reaction without the rest of it following
  - A definition's text, such as "R¹ = Me", moves alone by holding then dragging; the held text dragged near any attachment point snaps before it, as Add Definition places it. A fragment dropped on a definition's line slides along it into the nearest place, and a definition dragged into the legend's layout brings its fragments into their places too
  - Shift+drag from a bond moves the structure freely
  - Shift keeps two meanings, each worded the same way everywhere: starting a drag from empty space, or inside a ring, adds a rectangle to the selection, as Shift+click adds an item; while moving or drawing something, it turns snapping off
  - Help → How to Do What? says the rule in one sentence: dragging an atom draws, dragging anything else moves what it grabs, holding first moves just that piece, and dragging from empty space selects
- [x] One geometry for rows, gaps, captions and Align, shared so they agree: an item's box is everything drawn, labels, charges, stacked hydrogens and the brackets around a structure, so pluses, arrows and captions stand clear of a complex ion's brackets; its middle is the letters alone, and a text counts as its first line. A plus or arrow beside one item stands level with its middle, so it sits at mid-height beside a tall ring with no atom there. Bare atoms measure half a line width around their spot, as drawn, so a plus between benzene and CH₃⁺ stands halfway
- [x] The icon: a fishhook arrow curling from a single electron, drawn as SVG in `design/icon/` (`chemkova.svg`, `chemkova-dark.svg` for dark backgrounds, `chemkova-document.svg`): ink `#16222C`, electron green `#1F8A5B`, on a white rounded square. It's the website's favicon and header mark, and the window's icon on Linux
- [x] The website is ready for the first release: a Download button linking to the latest GitHub release, an email address in the Impressum, and the privacy notice written out with legal bases, email contact, GitHub downloads, hosting at Contabo (region EU) with its data processing agreement, the check for new versions and how to turn it off, and the rights under the GDPR. Server logs rotate daily and keep 14 old files, so the notice says they're deleted after at most 15 days
- [x] Free text that's neither an element nor a known group, such as Pol, is a placeholder like R, X and Ar, sharing their code: Add Definition and Expand, SMILES `*`, molfiles `*` with its label, RGfiles, stereo telling labels apart. Its warning stays until a definition names it, offering Save as Group… and Add Definition. Placeholders take any number of bonds, warning only when a definition's attachment points don't match, and Add Definition draws a carbon with as many attachment points as bonds
- [x] New versions and other notices without a mailing list: ChemKova fetches `https://chemkova.com/notices.json` on start and hourly, asking the server at most once a day, with a plain GET without its version or any ID. A bell right of undo and redo lists the notices for this version, newest first, grey with nothing unread, green with a dot when something is, and crossed out when the check failed or Settings → Check for New Versions is off, its tooltip saying why. A new notice also shows once on a card below the view controls until drawing starts. Read and announced notices are kept in the settings, so all windows agree; texts are plain, and links open only to chemkova.com or the GitHub repository
- [x] A stats page at chemkova.com/stats, written nightly by `website/stats/update_stats.py` on the server from Apache's logs and GitHub's download counts: totals per day only, of running copies, website visitors and downloads, as plain HTML with SVG charts, noindex and linked from nowhere. To split copies by version and platform, the check for new versions names both in its User-Agent, as in `ChemKova/1.1.0 (Windows)`, from the version after 1.0.1 on, while 1.0.0 and 1.0.1 count together as "1.0.0/1.0.1"; the privacy notice says so and has a Statistik section
- [x] The app's identity comes from its domain, `chemkova.com`, which the website, `notices.json` and Flathub's check of the app ID use too. The Windows runner's `CompanyName` is `com.chemkova` and the Linux `APPLICATION_ID` is `com.chemkova.ChemKova`, instead of `io.github.emxxina`. It can never change once published, as on Flathub, so `chemkova.com` has to be kept
- [x] Pluses and arrows beside one item stand at any angle round it, snapping across, down or to 45° within 10° of one. Free arrow ends and plus sides join what they come up to whatever moves: in a dragged selection, carried along by what they join, or with a new item placed, pasted or typed beside them, such as an atom clicked beside a plus. Everything that would join while dragging or typing is highlighted. Arrows stretched or dropped join by what's drawn ahead of their ends rather than boxes and middles, and stretching one end keeps what the other joins. A plus or arrow beside a large structure reads it as before or after by its nearest part, not its middle, so one above a molecule rising to the right points down at it, and one beside a labelled atom lines up with the label's middle, so an arrow down to CH₄ points at CH₄, not its C
- [x] Snapping to the reaction's gap d: a plus beside one item stands d from it, an item dragged up to a plus's free side snaps so its gap matches the plus's other side, one dragged up to an arrow's free end snaps so the arrow keeps its length, and one dragged along a plus it's joined by snaps its gap to the d the reaction's other pluses use, or half a bond length without one
- [x] A text typed at a plus's free side or an arrow's free end snaps as a dragged one does once it's typed, and a selection dragged so it joins a reaction spaces its own pluses and arrows to that reaction's gap, live while it's dragged; Shift keeps it as it is
- [x] A text of just ->, <-, <->, <=>, => or <= becomes that arrow, as a lone + is a plus
- [x] Even spacing in reactions is complete. Space Evenly in the popups of pluses and arrows was dropped: snapping keeps gaps even, and selecting a row and using Distribute fixes the rest
- [x] An item dropped onto an arrow between its free end and its middle joins that end, which goes past it, as one dropped beyond the end does

### Saturday, 5 December 2026

- [x] Linux release builds as a `.tar.gz` for any distribution, built in an Ubuntu 22.04 Docker container so they run on Ubuntu 22.04 and newer; without Arial's widths, the font warning names the command that installs Liberation Sans
- [x] Pluses and arrows join by one rule (`joined_items.dart`), measured from what's drawn rather than items' boxes, so long slanting structures no longer win from far away: between the two nearest items where one is drawn within 30° of straight away from the other, up to 6 bond lengths away, or else beside the nearest within 3 bond lengths, by the atom nearest it. A plus or an arrow beside one item stands by that atom, across, down or at 45°, so it can be taken round an atom or a text, and an arrow placed or dragged by its line turns to suit while it's dragged; one stretched by an end keeps its angle
- [x] Pluses behave like arrows: they stay on their side when turned or mirrored, and an item dragged up to a plus snaps onto its line as onto an arrow's. Pluses and arrows' ends join items within the same reach, 3 bond lengths (arrows had 2), arrows joined at one end, like pluses, aren't items for Align, as they follow what they join, and an arrow stretched by an end joins an item it points within 15° of, as its 15° steps rarely point straight at a slanting one
- [x] Joined arrows keep their ends as far from what they join as the reaction's pluses are from theirs: everything joined by pluses and arrows is one reaction, in rows and columns alike, and the tightest plus between two items sets its gap, between a quarter of a bond length and the plus's reach, or half a bond length without such a plus (a bond length before). Captions an arrow crosses get the same gap

### Friday, 4 December 2026

- [x] Distribute works row by row, or column by column, for items that overlap across, so a rectangle of reactions doesn't mix its rows, and counts reaction pluses and arrows joining the row's items as blocks, so the gaps either side of a plus or an arrow match the rest; arrows across the row follow. Items that share no row, as in a staircase, are still one row. In grids, equal gaps can leave the middle items of rows out of column
- [x] Item boxes as drawn, for pluses, joined arrows, captions, brackets, Align and Distribute: a structure's takes in its charges and measures its labels with the font's widths, a text's ends where its last sign is drawn, and both follow Settings → Circled Charges (`LabelMetrics`), which lays the drawing out again when changed. Middles leave charges out, so Na and Na⁺ stand level and a plus after Na⁺ stands halfway from its charge. The selection's box, which places its rotation handle and popup, takes in charges too
- [x] Arrows join free texts as they join structures, such as Na → Na⁺ + e⁻ written as texts: placed or dropped between them, a text dragged or typed at a free end, snapping, lining up, flipping and highlighting alike. `.chemkova` files save them as `fromText` and `toText`, without a new version. A text typed beside a plus's free side joins it too, as a dragged one did

### Thursday, 3 December 2026

- [x] ^ and _ in texts raise or lower what comes after them once the word ends, as in LaTeX, so c^2 becomes c²
- [x] ^ and _ in labels raise or lower what comes after them, so R2 stays R² while R_2 is two R groups, R₂, and R2_2 or R_2^2 two R² groups, with the ² stacked over the ₂, still placeholders with Add Definition and Expand to labels
- [x] Two letters typed quickly over an atom make the label they spell, as the label field reads it, so N then A is Na rather than nitrogen and a moved view, and Al, Mg, Zn, Me, Et or Ph work too; K is potassium
- [x] Braces after ^ or _ keep punctuation in the word, so e-_{solv.} gives e⁻ with solv. under it (Natrtium)
- [x] A subscript and a superscript right after each other are stacked, in either order, as in e⁻ with solv. below it or SO₄²⁻, and the caret in texts is drawn small and raised or lowered in them, centred on charges, stepping from the end of the first to the start of the second with the arrow keys
- [x] A click on a subscript and a superscript stacked in a text puts the caret in the one clicked, above or below
- [x] Italic and small capitals (Kapitälchen) in texts, as in *in vivo* or ᴅ-glucose: Italic and Small Caps in the text's popup, after Bold, or Ctrl+I and Ctrl+Shift+Q, carried on while typing as bold is, drawn the same on screen and in every export, and saved in `.chemkova` files without a new version
- [x] Turn Off Auto-Formatting in the text's popup is a co2 picture, marked while off, and Format as Formula is gone, as the style buttons and the formatting as typed do everything it did
- [x] T and A over an atom start two-letter labels such as Ti, Ts or Al; elsewhere T starts a text and A places a reaction arrow. W, A, S and D no longer move the view
- [x] Keys 3 to 8 place the unsaturated ring of their size, such as benzene for 6, and the same key again places another ring instead of stepping through the ring's double bonds, which the ring's popup still does
- [x] Aromatise also works on rings that are only aromatic as ions, such as the C₅H₅ ring of ferrocene or tropylium's, drawing the circle with a warning that asks for the missing charge

### Tuesday, 1 December 2026

- [x] LaTeX commands for Greek letters, such as \alpha or \Delta, become the letters in texts and labels as soon as they're typed
- [x] Arrows and the plus from the popup of empty canvas, as pictures: each kind of arrow placed where the popup opened and joined at once to the structures beside it, as a plus is, pointing right, or down between structures above and below it. The Templates panel's Arrows section, with its dragging and clicking, is gone
- [x] Reaction pluses, as in Na → Na⁺ + e⁻ (Natrtium): + over empty canvas or Plus in its popup places one, which joins the structures or texts on either side as an arrow joins structures, staying halfway between them as they move, and snapping a structure or text dragged level with the item on its other side, as arrows do, never becomes a caption or arrow text, and has a popup with Select and the trash can
- [x] Joining the other way round: a structure dragged up to an arrow's free end snaps onto its line and joins it, and a structure or text dragged beside a plus's free side snaps level with it and joins it, so an arrow or plus can be placed first

### Monday, 30 November 2026

- [x] Curved arrows, first as free arcs for mechanisms: any arrow bends by a handle in its middle, the Templates panel has a fishhook arrow, and bends are arcs of circles, so reaction cycles can build on them
- [x] Telling compounds apart for compound numbers (`sameStructure`) takes every aromatic ring as aromatic, fused ones too, so naphthalene in any Kekulé form is one compound
- [x] Compound numbers for texts, such as NADH and NAD⁺ written on an arrow (Reaktionsgleichung1): Add Number in the selection's popup and in the text's popup puts a bold number under the text, the same for texts with the same name without their + or −, counted together with the structures' numbers. On an arrow, the text and its number stack as one block, so a number above the arrow stands between its text and the line. A whole number typed under a text becomes its number, and it moves, copies and is deleted with its text
- [x] Brackets: Add Brackets in the selection's popup puts square brackets around it, such as resonance structures (Mechanismus3), a complex ion or a polymer's repeating unit, which follow what they enclose as it moves and changes, worked out from its boxes like Align's. Its popup makes them round, square or curly, shown as pictures, or deletes them, and dragging them moves what they enclose. Clicking Add Brackets again turns them round, then curly, then square, instead of adding another pair. Hovering them or opening their popup highlights what they enclose, as for definitions. Align and Distribute line up what they enclose as one item, by the brackets' box, when the selection reaches beyond them, and the items inside when it lies within them. Text typed or dropped at the top or bottom right corner, such as a charge or n, stands there. `.chemkova` files went to version 6
- [x] Conjugation and aromaticity: Aromatise in the ring's popup makes a ring aromatic, by Hückel's rule and including charged ones such as the cyclopentadienyl anion and tropylium, with alternating double bonds if needed, and draws it with a circle; conjugated bonds, such as an allyl cation's, an enolate's or a carboxylate's, can be drawn with a curve, or an arc of the ring's circle as for the cyclohexadienyl cation, each bond only when chosen: from Delocalised in the bond's popup, or Delocalise in the selection's popup for several. The Kekulé structure stays underneath, and SMILES writes circled rings with lower-case aromatic atoms
- [x] Delocalised bonds' curves are solid, or dashed with Settings → Dashed Delocalisation, and a charge on them sits in the middle of their curve or circle, where a dragged charge snaps back
- [x] The ring's popup says Saturate and Unsaturate, what its buttons do, instead of Saturated and Unsaturated
- [x] Choosing the marked Unsaturate again in the ring's popup rotates the double bonds, as the marked Double switches a bond's side, instead of a Rotate Double Bonds button
- [x] Add Number in the selection's popup adds a bold compound number under each selected structure without one: the number of the same compound elsewhere in the drawing (compared as SMILES would read it, with stereo, groups written out and benzene rings in either Kekulé form), or the next after the highest. A number typed over stays bold
- [x] Align and Distribute: pictures in the selection's popup, like the bond popup's, lines up items by their boxes (left, centre, right, top, middle, bottom) or spaces them evenly across or down, each one undo step, with groups and definitions with their fragments as one item and captions and joined arrows following
- [x] Dragging an R-group definition's text moves its fragments with it, as captions move with their structure, without snapping or merging them onto atoms they pass; a fragment dragged by itself still moves alone, and Shift moves the text alone. Fragments dragged near a definition snap into place after its text or its other fragments, and definitions snap into line with one another, left edges and lines, or stacked half a bond length apart as Add Definition stacks them
- [x] A Settings menu holds every setting under View, Style and Files headings, replacing the View and Style menus and the closing question in the File menu, so it's clear what can be changed
- [x] Help → How to Do What? lists every way to work with the app, such as clicking a wedge or hash to turn it around, in sections by what it acts on that open and close, with a search field
- [x] Arrows down to a second row start below the captions they'd cross, and texts beside an upright arrow are stacked down, centred on its middle, instead of side by side
- [x] Arrows between structures: an arrow placed, dropped or dragged between two structures joins them, sitting on the line through their middles with its ends a bond length from each, so it's at their middle height when they stand side by side, and follows them as they change. Moving one of them snaps it to a 15° step from the other, such as level, so a row of a scheme lines up without an Align command; Shift places it freely. An arrow beside one structure joins it alone, keeping its direction and length. Dragging the arrow away frees it, and a highlighted arrow highlights its structures
- [x] An arrow joined at one end runs through the middle of what it joins, as one joined at both ends does, rather than through the atom it was placed by, so it's already in line before the other end joins
- [x] Add Formula in the selection's popup adds a caption under each structure with its molecular formula in Hill order and its molar mass, as in Reaktionsgleichung1 and Reaktionsgleichung4, worked out by the core from IUPAC's standard atomic weights with groups such as OMe as their atoms. It stays up to date as the structure changes, until it's retyped, and says why when the molar mass is left out, such as for an R group. A formula caption opens its own popup, saying it's worked out from its structure, with Unlink and Edit, instead of the text field, and the text's Formula button is now called Format as Formula, set apart from the trash can with the other styles
- [x] The text's popup is laid out like the bond's, with pictures of what each style makes (a bold B, X₂, X², CO₂ for Format as Formula) and tooltips naming them and their shortcuts
- [x] The atom's popup shows Charge + and Charge − as pictures too, the atom's element with the sign raised, as in C⁺, set apart from the trash can
- [x] The selection's popup keeps its shape: Group, Ungroup, Add Formula and Mirror are greyed out when they don't apply instead of disappearing, with dividers between Copy and Cut, the grouping, and the rest
- [x] Popups keep their shape as options come and go, and show pictures where they say more than words: bonds, rings, arrows, text styles and charges. The atom popup's second row, with the readings of Ac, Pr, Ts and Ar, Expand and Add Definition, still follows the typed label, as those buttons only make sense for some labels
- [x] Wedges a line width wide at the stereocentre, and hashes as square-ended bars cut from that outline, so the first is a dash, not a dot, with at least three hashes and half-waves and gaps of two to four bond widths, as IUPAC's 2008 recommendations ask
- [x] A centred double bond's lines run on to meet the bonds beside an unlabelled atom, so a carbonyl's C=O leaves no notch where it meets the chain
- [x] Export As → Save JPG image…, a 300 dpi picture always on white, for forms and programs that take only JPG
- [x] Text on arrows: text typed or dropped above or below an arrow attaches centred and stacked, such as reagents, conditions and yield (Reaktionsgleichung1, Glykolyse), the arrow grows to fit it, and a highlighted text highlights its arrow. Shift keeps text free
- [x] Captions: text typed or dropped under a structure attaches to it, stays centred under it as it changes, moves with it and stacks with its other captions in their order. Captions of structures side by side share a line, so numbers line up under structures of different heights (Reaktionsgleichung4). Shift keeps text free, and so does dragging it away. A highlighted caption highlights its structure, as R-group definitions do

### Sunday, 29 November 2026

- [x] Linux, developed in WSL and checked on a real distribution: the window title, the clipboard (PNG, SVG and ChemKova's own format), the window size kept across sessions (Wayland doesn't let apps set their position), the mouse wheel, cursors and links. Labels ask for Arial, then Liberation Sans, then any sans-serif, and a warning bar, also in Export As, says when the font found doesn't have Arial's widths, which PDF and SVG exports rely on, with the command that installs Liberation Sans on Ubuntu, Debian, Fedora and Arch
- [x] Words such as Me, Ac or Ph in labels have their first or last letter on the atom instead of being centred, so a slanted bond to Me no longer nearly touches its e, and bonds stop the ACS margin short of each letter of a symbol such as Cl
- [x] Nudging a selection merges atoms it lands on, as dropping it does
- [x] A paste that would overlap the drawing goes to the nearest free space in view, to be dragged on and merged from there
- [x] Ac, Pr and Ts typed in lower case are acetyl, propyl and tosyl with a charge too, as in ac+, which was still actinium
- [x] Holding Delete or Backspace deletes every atom, bond, charge, text and arrow the pointer passes over, like rubbing them out, in one undo step
- [x] Shorter details for the export options, and none about a transparent background for PNG, which the background toggle chooses
- [x] A new drawing is called "New drawing" in the window title instead of "Untitled.chemkova", which looked like a file that exists, and the unsaved-changes dialogs say it hasn't been saved
- [x] Fit keeps the zoom where the drawing fits at it, zooming out only when it doesn't, instead of going back to 200%
- [x] Fit places the drawing a little above centre, which looks centred, as an exactly centred drawing looks low
- [x] A ring template clicked in the panel, or a paste with the pointer off the canvas, goes to free space: the middle of the view if it's clear of structures, texts and arrows, else the nearest clear spot in view, else right of the drawing with the view following, as a clicked arrow now does too
- [x] Open RGfiles, reading their definitions back into a legend below the structure, with written labels such as Me back in the text, as RGfiles now mark them as superatoms
- [x] Rings placed by a number key or from the Templates panel, and arrows from it, are selected lightly instead of following the pointer while the key is held: they move, turn and mirror as any selection, a click on them draws on at once and a click beside them only clears them, and the same key over a ring still steps through its variants
- [x] Ring templates' tooltips name the number key that places them, as in Benzene (6 twice)
- [x] Holding a bond or a ring's inside picks up just that, as holding an atom does, so it can be dragged on its own
- [x] Selectable warning texts, so users can copy them somewhere else, for example to look them up
- [x] A connected structure moves as one item: dragging a bond or a ring's inside moves all of it, and Group in the selection's popup joins items such as an ion pair (SDS with Na⁺), with Ungroup to split them
- [x] The arrow and ring popups are laid out like the bond's, as one row of pictures with tooltips, the current one marked; the ring popup keeps its shape, greying out what doesn't apply
- [x] Mirror, a ⟵|⟶ button in the selection's popup, replaces the ⟵|⟶ handle beside the rotation handle; holding an atom picks it up, shown selected, to drag it, opening its label only when let go without moving, and the move handles above popups are gone
- [x] Placeholders with two bonds take definitions with two attachment points, which Expand puts in with what comes after moved along; definitions show what belongs with them while edited; definitions, their attachment points and R groups light up together when one is hovered, dragged or edited; a fragment whose attachment points don't match its R group's bonds, or a definition nothing uses, gets a warning; a dragged fragment shows the text it would belong to; R1 in texts becomes R¹; Add Definition stays beside Expand, goes close below the definitions there and brings itself into view
- [x] R-group definitions: Add Definition writes R¹ = with an attachment point, drawn as a wavy line across its bond, to draw a fragment on from; definitions written as labels or drawn after the text; Expand puts one in, or offers each; SMILES and molfiles leave the legend out, and Save molfile with R groups… writes an RGfile; R and Ar may have two bonds
- [x] R, R¹ to R⁹, R′ and R″, X and Ar are placeholders: R and X keys over an atom, R then a digit or apostrophe for R¹ or R′, Ar switching to argon like Ac; SMILES writes `[*:1]` and `*`, molfiles R# with `M  RGP`, X and `*` with an alias
- [x] A ⟵|⟶ handle beside the selection's rotation handle reflects it left to right, giving its mirror image
- [x] The view moves with the arrow keys while nothing is selected, with W, A, S and D, and with small arrows below the zoom percentage
- [x] Labels typed in lower case are read as they're meant, such as ch4 as CH₄, ome as OMe or nh4+ as NH₄⁺
- [x] Formulas typed in lower case in texts get their capitals once their word ends, such as ch3 as CH₃ or thf as THF, with Backspace to put them back; Formula in the text's popup formats any word as one
- [x] Hyphens in texts become minus signs in charges (Cl⁻), before numbers (−78 °C) and at the start of a line (− NAD⁺), en dashes between numbers, spaces and two people's names (0–5 °C, Diels–Alder), and em dashes between formulas for bonds (C—H, CH₃—CH₂—OH) and for two hyphens, with Backspace to put them back; PDF exports draw all three
- [x] Focus on Drawing in the canvas's upper right corner is now called Fit, as testers looking for it skipped the longer name
- [x] The bond's popup shows pictures of the bonds instead of their names, in one row grouped into orders, stereo bonds and bonds that only show depth; the selected double bond again switches its side, a picture of the crossing replaces Bring to Front and Move to Back, and a bold or perspective bond where a wedge would make a stereocentre gets a warning
- [x] Unwedged hashed bonds, back edges showing depth in rings and elsewhere read from the end with more neighbours as IUPAC accepts them, and dashed partial bonds for transition states and hydrogen bonds, which don't count towards valence and which SMILES and molfiles leave out; `.chemkova` version 5
- [x] Two-letter element keys: O then H typed quickly makes OH, B then R Br, and F then E Fe; B alone is now boron

### Saturday, 28 November 2026

- [x] Help → Report a Problem opens a new GitHub issue with the version and operating system filled in
- [x] Help → Report a Problem opens the bug report form on chemkova.com/roadmap instead, so no GitHub account is needed, and Help → Suggest an Idea opens the form for ideas there
- [x] Legal, in the menu bar after Help, with Licenses, and Privacy Notice and Impressum opening the website's pages
- [x] Licenses, under Legal, shows ChemKova's license and every third-party one, Material Icons' and the Visual C++ runtime's included, and the release builds put the license texts beside the program
- [x] ChemKova is licensed under GPL-3.0-or-later, with a `LICENSE` file and an SPDX header in every source file
- [x] The ⟵|⟶ button beside Double in the bond's popup switches the side of a double bond's second line, which then stays there; a double bond shared by fused rings, as in naphthalene, can be drawn inside either ring
- [x] Double bonds in a ring draw their second line inside it even with substituents on both atoms, as in hexafluorobenzene
- [x] Hydrogens go below the symbol when bonds leave no room beside it, such as NH in the middle of a chain, or above when the bonds go down
- [x] The atom's popup shows whether Ac, Pr or Ts means the group or the element, and switches it; Expand Label is now called Expand
- [x] Typing a link in a chain, such as CO₂, moves what comes after along by the label's width, so its onward bond keeps its length and angle; expanding it turns or mirrors what comes after so the chain zigzags on the way it went, keeping its stereocentres
- [x] Molfile exports mark groups such as OMe as superatoms, so ChemDraw shows the label while RDKit reads the atoms, and keep other free text as atom aliases; opening a molfile turns them back into labels
- [x] Ac, Pr and Ts are acetyl, propyl and tosyl rather than the elements
- [x] A link in a chain, such as CO₂, starts its onward bond at the far end of its label, and expanding it carries the chain on in a zigzag instead of laying its atoms over the bond before it
- [x] Labels are read as condensed formulas too, such as CH₂OH, CONHMe, C(O)Me, CH(OH)Me, B(OH)₂ or CH₂CO₂Me, typed either way round (HOH₂C, HOCH₂, MeOCH₂), and written the other way round when their bond comes from the right, keeping the spelling they were typed with for that way. Links in a chain, such as CO₂, CO, SO₂, NMe or (CH₂)₃, form two bonds and pass the second on to their last atom in exports, with a warning when a bond is missing or double. New groups: Cy, Mes, PMP, PMB, Tr, Piv, Alloc, Troc, MOM, SEM, THP, Ns, TBDPS, Bpin, N₃ and PO₃H₂
- [x] Expand Label in the atom's popup draws a group as its atoms, in one undo step; groups are laid out clear of other atoms, here and in molfile exports, and what comes after a link in a chain moves on to make room
- [x] Stereo warnings check the structure with known groups expanded, as SMILES does, so a Me label and a drawn CH₃ count as identical neighbours
- [x] The warning for wedges and hashes that contradict each other says IUPAC recommends against drawing them like this, with a link to IUPAC's 2006 recommendations on drawing stereochemistry
- [x] Arrows from the Templates panel: reaction, equilibrium, resonance and retrosynthesis, dragged onto the canvas or clicked for one to the right of the drawing. Dragging an arrow moves it, and dragging the round handle on one of its ends stretches and turns it in 15° steps; a click opens a popup with the four kinds and the trash can. Arrows are selected, moved, turned, copied and exported with the rest, and saved in `.chemkova` version 4
- [x] Common groups such as Me, OMe, CO₂Me, COOH, NO₂, Boc or OTBS are recognised in labels: written the other way round when their bond comes from the right (MeO, MeO₂C, HOOC, O₂N), without a warning unless they have too many bonds, and expanded into their atoms in SMILES and molfile exports, so the exported structure is the one drawn
- [x] Show Drawing in the canvas's upper right corner is now called Focus on Drawing
- [x] Text objects for reagents, conditions and compound numbers, with several centred lines: T at the pointer or Text in the popup of empty canvas starts one, and a click edits it. Formulas are formatted as typed, as in K₂CO₃, Pd(PPh₃)₄ or Cu²⁺, and Bold, Subscript and Superscript in the text's popup or Ctrl+B, Ctrl+# and Ctrl++ change them. Enter applies a text and Esc leaves it as it was, as for labels, and Shift+Enter starts a new line; the pointer shows that a text can be dragged. Texts are dragged, selected, copied, deleted and exported with the drawing, and saved in `.chemkova` version 3

### Tuesday, 24 November 2026

- [x] Select parts of a drawing by dragging a rectangle from empty space, adding to the selection with Shift, or everything with Ctrl+A, highlighted as one smooth light blue shape
- [x] Move a selection by dragging it, snapping like ring templates onto nearby bonds and atoms and giving bonds to the rest of the drawing the usual length and angle; atoms dropped onto atoms merge with them, and the selection stays on the canvas
- [x] Turn a selection with its handle, a curved double arrow that moves aside at the canvas's edges
- [x] Shift turns snapping off everywhere: for bonds being drawn, templates, and moving and turning selections
- [x] Where two bonds cross, a gap in the one behind, the ACS margin width on either side of the one in front, on screen and in every export
- [x] Zoom and moving the view: Ctrl and the wheel, Ctrl and + or −, − and + buttons beside a zoom percentage in the upper right, where 100% is the size people draw at and 50% print size, the wheel and the middle mouse button to move it, two fingers on a trackpad, and Fit to find the drawing again; the session keeps the view
- [x] Free text starts at its atom, or ends there when its bonds go to the right, instead of being centred on it
- [x] While a label is typed, hydrogen counts of 1 and 0 show as typed, such as BH₁ or NH₀
- [x] Bonds snap to 15° steps instead of 30°, as in ChemDraw, both when drawn and when joining a dragged selection to the rest
- [x] Save beside Don't Save and Cancel when New or Open would replace unsaved changes, in the same dialog as when closing
- [x] Copy, cut and paste selections, within ChemKova and between its windows: Copy and Cut in the selection's popup, Paste from holding or right-clicking empty canvas, and Ctrl+C, Ctrl+X and Ctrl+V; copies paste into Word and PowerPoint as pictures
- [x] Element keys such as O or N change every selected atom at once, keeping their charges
- [x] Bring to Front and Move to Back in the bond's popup, for a bond crossing others; otherwise the bond drawn later is in front
- [x] 1,5-Cyclooctadiene template redrawn with both double bonds upright on the right, one behind the other, and mirrored too
- [x] Delete a selection with its trash can, Delete or Backspace; nudge it with the arrow keys; Esc drops a drag in progress, then clears the selection; undo and redo keep it

### Friday, 13 November 2026

- [x] Conformations in the Templates panel: the chair and boat of cyclohexane (Sessel, Wanne), the envelope of cyclopentane (Briefumschlag), and 1,5-cyclooctadiene drawn as a bidentate ligand, placed freely and sharing an atom they land on
- [x] Icons in the Templates panel line up with their headings
- [x] Bold and perspective bonds, from the bond's popup, that only show depth and carry no stereo: bold as wide as a wedge's wide end all along, perspective widening from a plain line towards the bold edge, turned around by clicking it
- [x] Every conformation also with a bold front edge and perspective bonds beside it, as sugars are often drawn, and the chair and envelope mirrored too
- [x] Warnings about the number of bonds name the atom's charge, such as "C with a charge of 2−", as it changes how many bonds the atom forms

### Tuesday, 10 November 2026

- [x] Ring templates in a Templates panel, docked to the right and movable to any edge of the window by dragging its heading or from View → Templates Panel: three- to eight-membered rings, saturated and unsaturated, dragged onto an atom, a bond or empty space, or clicked for one in the middle of the canvas
- [x] Keys 3 to 8 place a ring at the pointer, which follows the pointer while the key is held; the same key again switches between the saturated and unsaturated ring
- [x] Sections in the Templates panel that open and close with an arrow beside their subheading
- [x] A popup inside a ring, opened by clicking, double-clicking, holding or right-clicking there, with Saturated or Unsaturated, whichever the ring isn't yet (both for a partly unsaturated one), Rotate Double Bonds where they can move, and Delete
- [x] Pressing a ring's key again steps through its double-bond arrangements, back to saturated in at most four presses
- [x] Rings placed by a key or dragged snap onto nearby bonds and atoms, keeping the usual angles and bond lengths
- [x] Positive and negative charges on atoms: typed in the label (NH4+, O-, Fe2+), Charge + and Charge − in the atom's popup, or + and − over an atom; a bare charge beside unlabelled carbons, placed upper right clear of bonds, and draggable around its atom
- [x] Style → Circled Charges, as many German textbooks draw them; ACS style leaves them plain
- [x] Settings → Bond Ends shows the free ends of carbon chains as nothing (skeletal, the default), their hydrogens (CH₃, CH₂, CH) or Me for methyls with the other ends' hydrogens, such as =CH₂ or CH₂⁺, without changing the structure
- [x] Wedge, hash and wavy bonds (German "Keile"), from the bond's popup; clicking a wedge or hash, or choosing it again in the popup, turns it around
- [x] Warn when SMILES leaves out a wedge or hash, with the reason, such as a wedge drawn from the wrong end or an atom with two identical neighbours, and an orange highlight on the marks
- [x] Show all for a single warning too long for its line; the full list wraps long warnings
- [x] Popups stay inside the window: moved sideways at its edges, and above what they act on when there's no room below

### Monday, 9 November 2026

- [x] A remembered toggle in Export As between Transparent background and White background, for dark slides, chats in dark mode and uploads that expect an opaque picture; images are transparent otherwise
- [x] Clicking anywhere outside a label being edited keeps the typed text, like pressing Enter; an emptied label, on Enter too, leaves the atom as it was
- [x] Export As → Save PNG image…: 300 dpi with a transparent background, painted like the screen
- [x] Export As → Save PDF…: one page cropped to the drawing, in vectors at ACS sizes, with labels in Helvetica, which every PDF reader has built in
- [x] Export As → Copy image: an EMF, which Word and PowerPoint paste as a vector image, and a 300 dpi PNG for programs that only take pictures
- [x] Export As → Save SVG image…, sized in points so the ACS sizes hold in documents, with labels placed by the screen's font measurements
- [x] Export As → Copy SMILES, for use from Python
- [x] Change elements with the keyboard: hover over an atom and press C, H, N, O, S, P, F or I, or B for Br and L for Cl
- [x] File → Ask About Unsaved Changes When Closing, for people who'd rather decide themselves, and for computers that wipe the user's profile at logout and with it the session, such as university lab PCs
- [x] A session file that can't be written, such as a read-only one, moves to a new file, and out-of-date sessions are never reopened
- [x] Ask to save changes when the window is closed, but only if the session couldn't be saved or isn't kept on this platform, because otherwise ChemKova reopens with them
- [x] Say below the canvas when the session can't be saved, so unsaved changes would be lost on closing or in a crash
- [x] Each running ChemKova has a session of its own, so several windows don't overwrite each other's drawings
- [x] Reopen as ChemKova was closed: the drawing with unsaved changes and undo history, its file, the warnings setting, and the window's position, size and maximized state
- [x] Hydrogens on the side of the label away from the bonds (HO vs OH, H₃C vs CH₃); typed labels can put them first too, such as HO or H2N
- [x] Light green highlight behind the atom or bond under the pointer

### Sunday, 8 November 2026

- [x] Delete atoms, bonds and rings: hover and press Delete or Backspace, or use the red trash can in the popup that holding, double-clicking or right-clicking opens, or press Delete or Backspace while a bond's or ring's popup is open; bonds' popups also offer Single, Double and Triple
- [x] Undo and redo: arrow buttons at the right of the menu bar, Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z
- [x] File name in the window title, such as "*Untitled.chemkova - ChemKova", with * for unsaved changes
- [x] Warn about hydrogens with more than one bond

### Saturday, 7 November 2026

- [x] Format `packages/chemkova_core` with the current Dart formatter
- [x] Hovering over an unlabelled carbon shows its label with the hydrogens it implies, such as CH₂
- [x] Holding on or double-clicking an atom makes its label editable, with the text selected so typing replaces it (for example C → O)
- [x] Explain each warning in a panel at the bottom of the window, for users who don't see the problem at once or are new to chemistry
- [x] Warn about too few bonds as well as too many, such as CH₂ typed on a chain end
- [x] Warning bar at the bottom: the first or all warnings, or "Warnings are deactivated." (no orange highlights); also View → Show Warnings
- [x] Hovering over a highlighted atom or bond shows its warnings below it
- [x] Text that's there to be read can be selected and copied: warnings, Export As, dialogs, error messages and the session error bar
- [x] Export As shows the warnings about SMILES and molfiles differing from the drawing at its top
- [x] The pointer shows the move cursor over a charge, as over texts and arrows
- [x] Dragging from inside a ring moves it, snapping and merging as a dragged selection does, with the move cursor over it
- [x] Dragging a bond moves it with both its atoms; holding an atom and dragging on moves it, as does a green four-arrow handle above its open label, and above a bond's or ring's popup for those, whose tooltip names the other ways
- [x] Free text as an atom label, such as COOH or R, kept as typed with a warning that it isn't an element
- [x] `tool/check.ps1`: runs analyze, test and the app, and logs the output for Claude
- [x] File menu: open and save ChemKova drawings (`.chemkova`), open molfiles, export molfiles via Export As (Ctrl+E), with optional shortcuts
- [x] App shell that opens straight onto a blank canvas
- [x] Draw carbon skeletons: place atoms, extend chains, drag bonds in 30° steps, cycle bond orders
- [x] Clicking anywhere on a label hits its atom
- [x] Light orange highlight on atoms with too many bonds

### Friday, 6 November 2026

- [x] Chemistry core: molecules, valence, SMILES with tetrahedral and double-bond stereochemistry, and molfiles
