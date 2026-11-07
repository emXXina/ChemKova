# Roadmap

Features planned for Covalence, roughly in order. Move items between sections as priorities change, and tick them off when they're done.

## Now

- [ ] PowerShell script that runs `flutter analyze`, `flutter test` and `flutter run -d windows` in `apps/covalence` and makes the output available to Claude, for example by writing it to a log file in the project that Claude can read from WSL, instead of copying it by hand
- [ ] Element labels: select an atom and choose an element from a toolbar, with keyboard shortcuts as an optional extra
- [ ] Hydrogens on the side of the label away from the bonds (OH vs HO)

## Next

- [ ] Undo and redo
- [ ] Ask to save changes when the window is closed
- [ ] Delete atoms and bonds
- [ ] Export: copy SMILES to the clipboard
- [ ] Export As → SVG

## Later

### Drawing

- [ ] Ring templates (benzene, cyclohexane, cyclopentane, …)
- [ ] Wedge, hash and wavy bonds
- [ ] Warn when a drawn wedge or hash can't be read as stereochemistry, because `analyzeStereo` leaves those marks out of the SMILES
- [ ] Charges, isotopes and radicals in labels
- [ ] Select, move and rotate parts of a drawing
- [ ] Zoom and pan

### Warnings

- [ ] Show or hide warnings, such as the red circle on atoms with too many bonds
- [ ] Explain what caused a warning, for users who don't see it at once or are new to chemistry (for example: "Carbon can form at most 4 bonds; this one has 5")

### Files and export

- [ ] Export As → PDF
- [ ] Export As → PNG and JPG
- [ ] Open CDXML and Export As → CDXML, for exchange with ChemDraw
- [ ] Show the file name in the window title

### Chemistry core

- [ ] Stereochemistry of allenes
- [ ] Stereochemistry of atropisomers
- [ ] Stereochemistry of square-planar metals

### Languages

- [ ] German translation, with a way to switch between English and German

### Platforms and release

- [ ] Touch support
- [ ] Platforms beyond Windows
- [ ] Windows installer
- [ ] Review the licenses of the third-party libraries in Flutter's engine before the first release
- [ ] Choose a license for Covalence

## Known limitations

- Label sizes for hit testing are estimated from average character widths, because the editor has no font metrics.
- Bonds stop short of labels by a fixed distance, so a bond can touch the hydrogens of a label like "CH₄" when it comes from their side.

## Done

- [x] Chemistry core: molecules, valence, SMILES with tetrahedral and double-bond stereochemistry, and molfiles
- [x] App shell that opens straight onto a blank canvas
- [x] Draw carbon skeletons: place atoms, extend chains, drag bonds in 30° steps, cycle bond orders
- [x] Clicking anywhere on a label hits its atom
- [x] Red warning circle on atoms with too many bonds
- [x] File menu: open and save Covalence drawings (`.covalence`), open molfiles, export molfiles via Export As (Ctrl+E), with optional shortcuts
