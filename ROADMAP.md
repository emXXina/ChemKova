# Roadmap

Features planned for Covalence, roughly in order. Move items between sections as priorities change, and tick them off when they're done.

## Now

- [ ] Element labels: select an atom and choose an element from a toolbar, with keyboard shortcuts as an optional extra
- [ ] Hydrogens on the side of the label away from the bonds (OH vs HO)

## Next

- [ ] Undo and redo
- [ ] Delete atoms and bonds
- [ ] Export: copy SMILES to the clipboard
- [ ] Export: save as SVG

## Later

### Drawing

- [ ] Ring templates (benzene, cyclohexane, cyclopentane, …)
- [ ] Wedge, hash and wavy bonds
- [ ] Warn when a drawn wedge or hash can't be read as stereochemistry, because `analyzeStereo` leaves those marks out of the SMILES
- [ ] Charges, isotopes and radicals in labels
- [ ] Select, move and rotate parts of a drawing
- [ ] Zoom and pan

### Files and export

- [ ] Open and save molfiles
- [ ] Export: PDF
- [ ] Export: PNG and JPG

### Chemistry core

- [ ] Stereochemistry of allenes
- [ ] Stereochemistry of atropisomers
- [ ] Stereochemistry of square-planar metals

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
