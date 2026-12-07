# Roadmap

Features planned for ChemKova, roughly in order. Move items between sections as priorities change, and tick them off when they're done, moving them to that day's group in Done.

## Now


## Next

- [ ] Alignment of molecules, text and arrows, so reaction schemes and catalytic cycles look tidy with little effort (examples in `Beispielbilder/`). Nearly all alignment in the examples comes from what belongs to what: captions to their molecule, reagents and conditions to their arrow, arrows to the molecules beside them, captions in a row to each other and intermediates to their cycle. So ChemKova lays these out itself once it knows what belongs together, and commands handle what's left. Smart guides while dragging were tried and dropped: lining up each text by hand until it caught the right one of many nearby lines was fiddly, and it redid by hand what the drawing could know. A molecule aligns by its box with labels, without its captions. In order:
  - [x] Curved arrows, first as free arcs for mechanisms (Mechanismus3, Palladiumreduktion): any arrow bends by a handle in its middle, the Templates panel has a fishhook arrow, and bends are arcs of circles, so cycles can build on them
  - [ ] Mechanism arrows (Elektronenschiebepfeile): curved arrows, full-headed for an electron pair and fishhooks for one electron, that belong to the structure rather than being free arcs. In order:
    - [x] Electron pairs on atoms, added like charges, in two styles: a pair of dots or a line, chosen in Settings as for Circled Charges. They can be moved around their atom, and too many for the atom's valence electrons get a warning, as too many bonds do
    - [x] Radicals: a single dot on an atom, added and moved around it like charges and electron pairs
    - [ ] Arrows that start and end at parts of a structure, snapping to the nearest one while an end is dragged. Whether an end joins a whole structure or one of its parts is decided for each end by where it's dropped, never by the arrow's shape or kind, as a cycle's curved arcs join whole intermediates: on a part, within a small reach of an atom, bond, lone pair, radical's electron or charge, it anchors to that part; in the open beside a structure, within the join reach, it joins the whole structure, as now. Reaction arrows' ends are laid out a gap away from what they join, so they never sit on a part. While an end is dragged, the highlight shows which it would be, the part or the whole structure, and a structure dragged onto a free end joins as a whole, as arranging a scheme isn't pointing at one of its bonds. The two ends are independent, so an arrow can start at a lone pair and end at a whole structure. An end joined to a whole keeps today's layout, a gap away along the line between middles; an anchored end follows its part, without a gap. Anchored arrows follow the structure when it's moved, turned or mirrored, keeping their curve. Dragging one moves its structure, as a joined arrow moves its reaction; held first, it moves alone, its ends anchoring to the nearest parts where it's dropped. ChemKova shapes the curve from what it joins, so most need no shaping by hand: it leaves a lone pair, radical or charge along that mark's direction, out from its atom, and a bond square to it from the side facing the target; it arrives at an atom from its open side, short of its label, and at a bond square to it from the side it comes from; and it bulges to the side with more room near it, which is inside a ring for a π bond shifting round it (Mechanismus6's 5), and round the far side of the oxygen for a C=O breaking onto it. Mechanism arrows are often shorter than a bond, so the shortest length of other arrows doesn't hold for them. Many join two structures (Mechanismus4, 6 and 8), so dragging one moves both, with whatever reaction they're in. A direction changed by its handle is kept as a turn from ChemKova's own, so the arrow keeps following its parts as they change, and the handle snaps back to ChemKova's direction near it, unless Shift is held, so no command is needed to undo a change. They can start at a bond (σ or π, as for a π bond shifting or a bond breaking), a lone pair, a radical's electron or a negative charge, standing in for a lone pair not drawn, as on HO⁻. They can end at an atom, where the electrons become a lone pair or charge (C=O to O⁻); at a bond, which gains an order (a lone pair on O⁻ into C–O, giving C=O), the head just off the bond's middle on the side it comes from; or between two atoms, where a new bond forms, stored as the two atoms, the head near the middle of the line between them, a little off it, following both. Reagents such as H₂O or H⊕ on a reaction arrow (Mechanismus3, Mechanismus8's 9) are small structures joined to it, so arrows reach them as they reach any structure. Homolysis is drawn as two fishhooks from one bond, one to each atom. Done so far: anchoring by where an end is dropped, the ends' places, ChemKova's curve and the turns kept from it, highlighting, moving, deleting, copying and files. Still to come: an arrow anchored at one end following a whole structure it joins at the other, and placing an arrow from the popups of bonds, pairs, radicals and charges
  - [ ] Reaction cycles: Arrange in Cycle places the selected items evenly around a circle in their order and joins them with arcs of it that stop short of each item; an item dragged near the circle snaps onto it, and dragging the circle's edge resizes it. Side arrows attach to an arc and curl in or out, with a substrate or product at their end (Katalysezyklus, Katalysecyclus5, Mechanismus7). Entry branches outside the cycle, such as I → II → III above it, use ordinary arrows with their attached text. Intermediates in a cycle can take Roman numerals (I, II, III), and Renumber counts round a cycle from the top
- [x] Custom templates and groups, so users place their own structures with a click, a drag or a number key, and name their own abbreviations, such as Fmoc or CO₂Bn, which ChemKova then reads like Me or Boc. Templates are drawn out where they're placed; groups are labels on an atom. Templates come first, as groups build on the label reader and the exports. In order:
  - [x] A library folder holding `Templates/` and `Groups/`, by default in the app folder (`%APPDATA%\ChemKova`; on Linux `$XDG_DATA_HOME/chemkova`, not the state folder the session uses, as templates and groups are the user's own work). Settings → Files → Library… moves it (at first in a Library Folder… of its own), such as to a network drive a team shares, or a USB stick on lab PCs that wipe the profile at logout. Every window reads it again when it gets focus and after a change, so all windows agree
  - [x] Custom templates in the Templates panel: every `.chemkova` file and molfile in `Templates/` is a template, shown as a picture of its drawing in a section headed Custom. Each subfolder is a section of its own on the same level, such as Reagents – Custom, holding the files at any depth below it without further sections, with their path inside the section in the tooltip. Clicking one places it in free space and dragging places it under the pointer, as a whole drawing with its texts, arrows and brackets, selected lightly. Dragging one moves it as a dragged selection, so it snaps and merges as one does. A file that can't be read is greyed out, with the reason on hover and on click
  - [x] The Templates panel's width, or its height along the top or bottom, can be changed by dragging its edge, and is kept as a setting, so more custom templates show at once
  - [x] Save as Template… in the File menu for the whole drawing, and in the selection's popup for the selection, asking for a name and a section: Custom, an existing subfolder, or New Subfolder…
  - [x] Settings → Number Keys…, a dialog with a row for each key from 0 to 9 and two columns, each cell showing the chosen picture and name with Choose… and Clear, and Reset to Defaults. Stored in `settings.json`. Pressing a key again places another one. Assigning keys by pressing them over the panel was suggested and rejected: the dialog is the only way.
    - **On empty canvas** (also over a bond, so rings still fuse onto bonds): any built-in or custom template. The defaults are the unsaturated rings for 3 to 8, as now
    - **Over an atom:** built-in and custom groups only, never rings, to avoid confusion; rings on an atom are dragged there instead. The defaults are common groups, such as 1 OH, 2 NH₂, 3 COOH, 4 CHO, 5 OMe, 6 Ph, 7 NO₂, 8 CN, 9 CF₃ and 0 CO₂Me, each checked against the group table and added to it if missing. Expand turns Ph into the drawn ring
    - A key whose template file is gone does nothing, and its row in the dialog says the file wasn't found
  - [x] Settings → Library…, a dialog for tidying up without a file manager: the templates by section with their pictures, Rename, Move to Section and Delete, and Open Folder
  - [x] The Library's Groups tab, beside its templates: each group's picture, label and backwards spelling, Edit and Delete, coming with custom groups
  - [x] Custom groups: Save as Group… in the selection's popup, for a selection joined to the rest of its structure by exactly one bond, which becomes the group's attachment point; otherwise it's greyed out, with the reason in its tooltip.
    - **The dialog:** a Label field and a Written Backwards field, such as Fmoc and Fmoc, or CO₂Bn and BnO₂C, showing the group joined from the left and from the right. An empty Written Backwards means the label isn't turned round and ends at its atom, as free text does. Labels already taken are refused: elements, built-in groups, readings such as Ac, and other custom groups
    - **The files:** `.chemkova` only, as a molfile can't mark the attachment point. The label and backwards spelling are saved inside the file, without a new version, since labels can hold characters file names can't; the file name defaults to the label and stands in for it in files made by hand. A file in `Groups/` without exactly one attachment point is greyed out in the Library dialog, with the reason
    - **Reading them:** as built-in groups are read, typed into labels in either spelling and written backwards when their bond comes from the right. Expand draws them from their own drawing, so fused groups such as Fmoc work, which the built-in table can't do yet. SMILES, molfiles (as superatoms), formula captions and valence warnings see their atoms
    - The warning about free text that isn't an element suggests drawing it and making it a group with Save as Group…
  - [x] A Groups tab beside Templates in the panel's dock, so groups never mix with templates: built-in and custom groups in sections as text buttons showing their labels, with their structure in the tooltip. Dragging one onto an atom gives the atom that label; clicking one changes the selected atoms, as element keys do, or places it in free space with nothing selected
  - [x] Group definitions in drawings, so groups spread through a team, and come back on lab PCs with the next drawing that uses them. `.chemkova` files, sessions and clipboard copies carry the definitions of the custom groups they use, only to import them: a drawing is always read with the user's own library, so a label means one thing in every window, never sometimes this and sometimes that.
    - [x] **Already known:** a definition whose label and structure are in the library already (compared with `sameStructure`, so a different layout doesn't count) changes nothing
    - [x] **Unknown, with Settings → Files → Add Custom Groups from Opened Drawings on** (the default; pasting counts as opening): it's added to the library quietly, marked "New, from Ester.chemkova" in the Library dialog until that's opened, and every window reads it from then on
    - [x] **Unknown, with the setting off:** the label is unknown like any other, and its warning offers Add to My Groups From File, the same import chosen by hand, and Draw It Out, which expands it with the file's definition
    - [x] **A label that already means something else,** built-in or custom: the import never replaces it, and the label is read as neither, so nothing wrong reaches SMILES or exports. Its warning, such as "Fmoc in this drawing isn't your Fmoc", offers Use My Fmoc, Replace My Fmoc (saying that this changes Fmoc in all drawings) and Draw It Out. A warning rather than a dialog on opening, so opening isn't interrupted; Export As lists it at its top, as it does every warning
    - [x] **A later ChemKova adding a built-in group with a custom group's label:** the custom group quietly drops out if its structure is the same, and otherwise asks the same three questions
- [x] One meaning for each gesture, everywhere. Testers drag an atom to move it, since dragging moves everything else, and draw a bond instead; holding opens texts, arrows and brackets at once but picks atoms up; and Shift frees placement in some places and changes what's dragged or selected in others. In order:
  - [x] Dragging an atom keeps drawing a bond, as drawing is what people do most and is fastest that way, as in ChemDraw, and atoms show the precise cursor where bonds and rings show the move cursor, so the difference shows before the press; the help for dragging from an atom says how to move the structure instead. Tried and dropped: dragging an atom to move its structure, drawing instead from a faint bond shown on every hovered atom, which suggested a bond that wasn't there, cluttered the drawing and clashed with the hover preview's hydrogens, or from a small handle on the atom's highlight, which didn't work well in use. Telling drawing from moving by how far the drag goes was rejected, as people overshoot when drawing and nudge structures a short way, and the meaning would change mid-drag and with the zoom
  - [x] Holding acts only once the pointer moves or lets go, everywhere: the held item shows it's lifted, letting go opens its popup, label or editor, and moving moves it alone. Texts, arrows, pluses, brackets and empty canvas opened on the timer before. A held bracket moves what it encloses, as dragging it does, and held empty canvas selects when dragged on
  - [x] Dragging a caption, a joined plus or a joined arrow moves its whole reaction, everything joined through pluses and arrows, with a caption's structure, so it all stays joined; holding first moves only the item, as a plain drag did before for pluses and arrows, and Shift+drag of a caption, a joined plus or a joined arrow is the same drag with snapping off
  - [x] A definition's text, such as "R¹ = Me", moves alone by holding then dragging instead of with Shift, which now carries its fragments like a plain drag and only frees where it's dropped, as snapping is off; the held text dragged near any attachment point snaps before it, as Add Definition places it, so any definition's text and any fragment can be put together
  - [x] A fragment dropped on a definition's line slides along it into the nearest place, after the text or after another fragment, as structures slide along a plus's line to the gap; it used to keep its own distance unless dropped right at the place, which left a large fragment, grabbed far from its attachment point, level with its text but a stray gap after it; a definition dragged into the legend's layout brings its fragments into their places too, so two definitions end up alike
  - [x] Shift+drag from a bond moves the structure freely; it did nothing before
  - [x] Shift keeps two meanings, each worded the same way wherever it's described in the help and `docs/editor-reference.md`: starting a drag from empty space, or inside a ring, adds a rectangle to the selection, as Shift+click adds an item; while moving or drawing something, it turns snapping off, so nothing snaps to angles or onto anything, and only what's exactly under the pointer joins
  - [x] Help → How to Do What? says the rule in one sentence, above the list: dragging an atom draws, dragging anything else moves what it grabs, holding first moves just that piece, and dragging from empty space selects
- [x] One geometry for rows, gaps, captions and Align, shared so they agree (`JoinedItem`, `structureBounds`, `textRowBox`, `besideLine`): an item's box is everything drawn, labels, charges, hydrogens stacked above or below a label, and the brackets around a structure with the texts at their corners, so pluses, arrows and captions stand clear of a complex ion's brackets; its middle is the letters alone, without charges or subscripts, and a text counts as its first line, in rows and in Align's Middle alike. A plus or arrow beside one item in the level band through the item's middle stands level with the middle, where the line between two items would run, so it sits at mid-height beside a tall ring with no atom there; elsewhere it keeps standing by the nearest atom, as a plus above or below a wide structure should. Bare atoms measure half a line width around their spot, as drawn, so the air beside a vertex matches the air beside a label; they measured the hover highlight's 5 pt, which stood a plus between benzene and CH₃⁺ visibly nearer the CH₃⁺
- [x] Telling compounds apart for compound numbers (`sameStructure`) takes every aromatic ring of `aromaticRings` as aromatic, fused ones too, so naphthalene in any Kekulé form is one compound

## Later

### Drawing

- [ ] Ferrocene and other sandwich and half-sandwich complexes, such as (η⁶-C₆H₆)Cr(CO)₃, drawn as usual: a line from the middle of each ring to the metal, with the rings circled and no charges. The line can be drawn by dragging from the ring's middle, as a bond from an atom, while the rest of the ring's inside still moves the structure, and Shift frees its length and angle. It holds the complex together when moved, copied and saved, and exports that can't hold it say so. A ring joined to a metal this way gets no warning about its missing charge, as the metal makes up for it
- [ ] Isotopes in labels (radicals are planned with mechanism arrows)
- [ ] Show the width and height of an A4 page on the canvas, so structures and reactions can be laid out to fit
- [ ] Save PDF on an A4 page, placed as it sits in the A4 page shown on the canvas; it only makes sense together with that page
- [ ] Haworth projections: furanose and pyranose rings as templates, lying flat with a bold front edge and perspective bonds beside it, the ring oxygen at the back right, and substituents as straight lines up or down. The all-carbon rings are in the Conformations section already; still to come are templates with the ring oxygen and their substituents. SMILES reads the stereo from up and down: α or β at the anomeric carbon from its OH, and an unknown anomer for a wavy bond there. Uses the bold and perspective bonds
- [ ] Fischer projections: carbon chains drawn as crossing lines, as in ChemSketch's Carbohydrates templates, with D- and L-sugars as templates. SMILES reads the stereo from the convention that horizontal bonds point towards the viewer and vertical ones away
- [ ] Marking which atoms Haworth and Fischer stereo applies to, instead of guessing from the drawing, since a quaternary carbon drawn at right angles or a flat ring with vertical substituents can look like a projection without being one, and one drawing can mix projections with wedges:
  - Templates mark their atoms, the mark is saved in `.chemkova` files, and SMILES reads only marked atoms by the projection's convention; all others keep being read from wedges
  - Users can mark and unmark hand-drawn or opened structures, from the ring's popup (Read as Haworth Projection) and a carbon's popup (Read as Fischer Projection)
  - Marks stay when atoms are dragged, but a marked projection that no longer fits, such as a Fischer centre whose bonds aren't at right angles any more or a wedge inside a Haworth ring, gets a warning with the reason, as ignored wedges do
  - Possibly a quiet hint for structures that look like an unmarked projection, offering to mark them, if it turns out to help
  - Molfile exports turn marked projections into wedges, as molfiles have no way to say a ring is a Haworth projection and other programs would read it as flat

### Interface

- [ ] Rework the selection's popup, which has grown long with Add Number, Renumber, Add Formula, Add Brackets, Group, Ungroup, Mirror and the align and distribute pictures, and wraps onto more rows in small windows
- [ ] A way to add to the selection and take out of it on touch screens, the touch counterpart of Shift+click and Shift+drag with a keyboard
- [ ] Restructure the Templates panel along the top or bottom of the window, so opening or closing a section moves the others around less

### Files and export

- [ ] Open CDXML and Export As → CDXML, for exchange with ChemDraw
- [ ] Double-clicking a drawing opens it in ChemKova, on Windows and Linux: ChemKova opens a `.chemkova` file or molfile passed when it starts, in a new window instead of reopening a session, and the packages register `.chemkova` as a file type (the Windows installer in the registry, the Linux packages with a MIME type in their `.desktop` file). ChemKova ignores files passed to it so far

### Chemistry core

- [ ] Stereochemistry of allenes
- [ ] Stereochemistry of atropisomers
- [ ] Stereochemistry of square-planar metals

### Languages

- [ ] German translation, with a way to switch between English and German, including molar masses with a decimal comma, as in M = 116,12 g/mol

### Platforms and release

- [ ] Touch support
- [ ] A way to turn snapping off on touch screens, the touch counterpart of holding Shift: bonds drawn at any angle, templates and selections placed freely, the rotation and arrow handles turned freely, texts and arrows kept free of structures
- [ ] A way to remove a single electron pair or radical electron without keys, as only Delete over it, or rubbing with Delete held, removes one now, and the atom's popup only deletes the whole atom, so touch screens can't take a pair off: a trash can in a popup of the mark itself, or Delete in the atom's popup listing its marks
- [ ] A touch counterpart for tooltips that explain something, since touch screens have no hover: the names of the bond, arrow, ring, text and charge popups' pictures, and what handles such as the four-arrow one do. Tooltips that only name keyboard shortcuts don't need one. Flutter's `Tooltip` shows on a long press on touch devices by default, which may be enough, as long as a long press doesn't already do something else there
- [ ] Two-finger rotation on touch screens to turn a template while placing it, and a selection the same way, as its handle turns it
- [ ] Platforms beyond Windows
- [ ] Linux, developed and tested in WSL (WSLg) from a separate clone in WSL's own filesystem, such as `~/chemkova`, because `pub get` writes absolute paths into `.dart_tool/package_config.json` that Windows can't read, both sides would overwrite each other's `build/` and generated plugin files, and builds under `/mnt/c` are slow. Check once on a real distribution, such as Ubuntu with GNOME on Wayland, before a release:
  - [x] The Linux runner (`flutter create --platforms=linux .`)
  - [x] Window title through the `chemkova/window` channel (`gtk_window_set_title`)
  - [x] Clipboard through the `chemkova/clipboard` channel: PNG, SVG and the private ChemKova Drawing format
  - [x] Window size kept across sessions; Wayland doesn't let apps set their position, so only the size comes back
  - [x] Labels ask for Arial, then Liberation Sans, then any sans-serif. At startup, a test string such as `CHNOSPFClBrI0123456789+−` is measured and compared with Arial's widths, which the PDF export already assumes as Helvetica's, because Flutter can't say which font it picked; this accepts Arimo and any other font with Arial's widths, and also catches a Windows without Arial. If the widths differ, a warning bar below the canvas, shown even with warnings turned off, says something like: "Arial isn't installed, so labels are spaced for a different font. Drawing here is unaffected, but files and PDF or SVG exports shared with other computers may show labels too close to their bonds. Install Arial, Liberation Sans or another font with the same widths to fix this: …", with the install command for the system read from `/etc/os-release` (`sudo apt install fonts-liberation` on Ubuntu and Debian, `sudo dnf install liberation-sans-fonts` on Fedora, `sudo pacman -S ttf-liberation` on Arch) or a general sentence for others. It can be closed, which a setting remembers until the fonts change. The same warning shows in the Export As popup, where it matters most. PNG exports and drawing on the same computer aren't affected
  - [x] On the real distribution, check what WSLg can't show: the mouse wheel (in WSL, zooming and scrolling feel irregular and laggy, likely because WSLg draws in software; Flutter may also count a notch as fewer pixels than on Windows, so Ctrl+wheel would zoom less per notch), the IUPAC link in the warnings panel (opened through `xdg-open`, which WSL has no browser for), the mouse cursors (in WSL none change, not even Flutter's I-beam over text fields, over X11 or Wayland alike, so WSLg doesn't pass them on; on a real desktop, bonds, rings, texts and charges should show the move cursor, arrow handles the crosshair, and the rotation and reflect handles a hand), and the window's icon (generic in WSL; it comes from the `.desktop` file packaging adds)
  - [ ] Packaging, without bundling a font, released on GitHub first: a `.deb`, which recommends Liberation Sans (`fonts-liberation`), so apt installs it by default while ChemKova still runs without it, and adds ChemKova to the app menu with a `.desktop` file and an icon, and a `.tar.gz` of the release build for other distributions, where the font warning names the command that installs the fonts. Flathub (Flatpak) later, once the app ID is settled, as it can never change there; it needs AppStream metadata with a description and screenshots, and passes Flathub's review. Flatpak, AppImage and Snap use the system's fonts, so none of them needs to bundle one. Release builds come from `apps/chemkova/tool/build-linux-release.sh`, which builds in an Ubuntu 22.04 Docker container, the oldest distribution supported (the first build needs at most GLIBC_2.34, which RHEL 9 and its clones also have; whether their older GLib 2.68 is enough is untested), never in the Ubuntu 26.04 WSL clone directly: a runner compiled against GLib 2.80 or newer calls `g_once_init_enter_pointer`, so on Ubuntu 22.04 (GLib 2.72) it stops at startup with "undefined symbol: g_once_init_enter_pointer"
- [ ] An icon for ChemKova, used by the program, the website and `.chemkova` files, before the first release:
  - [x] **Design:** a fishhook arrow curling from a single electron, drawn as SVG in `design/icon/` (`chemkova.svg`, `chemkova-dark.svg` for dark backgrounds, `chemkova-document.svg`): ink `#16222C`, electron green `#1F8A5B`, on a white rounded square. Whether it stays "all rights reserved" goes with the website's license (see "Website"), so its files carry a copyright line but no license yet.
  - [ ] **Program:** `windows/runner/resources/app_icon.ico` is replaced, with sizes from 16 to 256 px. The Linux icons are in `linux/icons/hicolor/` under the app ID; the window takes them from the icon theme, or from `data/chemkova.png` beside the program when nothing is installed, as with the tar.gz. The Linux package still has to install them with a `.desktop` file, which GNOME under Wayland needs to show any icon.
  - [x] **Website:** `assets/icon.svg` as the favicon, with `icon-32.png` and `apple-touch-icon.png` as fallbacks, and the mark in the header beside the name, on every page.
  - [ ] **Files:** `windows/runner/resources/chemkova_document.ico`, a page with the mark, is ready for `.chemkova` files; the Windows installer still has to register it along with opening them in ChemKova.
- [ ] Windows installer, released on GitHub with the Linux packages; a zip of the release build will do for a first release. Unsigned, Windows SmartScreen warns about an unknown publisher, which the release notes should say; signing costs money every year, so it waits
- [ ] Machine-wide default for Ask About Unsaved Changes When Closing (registry under `HKEY_LOCAL_MACHINE\Software\ChemKova`), so IT can turn it on for lab PCs that wipe the user's profile, and with it the per-user setting, at logout, and one for Check for New Versions, so IT can turn the check off on lab PCs
- [ ] Review the licenses of the third-party libraries in Flutter's engine before the first release

### Website

A landing page in `website/public/`, hosted on the user's own Apache server, a VPS rented from Contabo, without a signup. The English and German pages are drafted with placeholders.

- [ ] Record the screenshots and clips on Windows and put them in `website/public/assets/`, replacing the placeholders: SVG exports from ChemKova for structures, and short muted looping MP4 or WebM videos rather than GIFs for interactions
- [ ] An email address in the Impressum: § 5 DDG asks for a way to reach the site's owner quickly by electronic means, which in practice means an email address. A separate address for the site keeps the personal one private
- [x] Server logs in the privacy notice: check what the Apache server actually logs and how long it keeps it (`CustomLog` in the site's configuration, and the logrotate rules, often in `/etc/logrotate.d/apache2`), then write that number of days into the notice. 7 to 14 days is common. Shortening the IP addresses in the log or leaving them out would make the notice simpler still
- [x] Once the app checks `notices.json` (see "Platforms and release"), say in the privacy notice that it does, what the server sees (IP address and user agent, as for any page), how long the logs keep it, and how to turn the check off
- [ ] Have the Impressum and the privacy notice checked before the site goes live
- [x] Ready for the first release: a Download button linking to the latest GitHub release, and the privacy notice written out with legal bases, email contact, GitHub downloads and the rights under the GDPR. Logs rotate daily and keep 14 old files (`/etc/logrotate.d/apache2`), so the notice says they're deleted after at most 15 days
- [x] Hosting at Contabo (region EU) in the privacy notice, with its data processing agreement (AVV, Art. 28 GDPR) for IP addresses and usage data of users and website visitors
- [ ] A preview image for link previews (`og:image`), once the domain is known
- [ ] Decide on a license for the site's texts and pictures, such as CC BY 4.0, and whether the name and logo stay "all rights reserved"
- [ ] Deploy with `rsync` to the server, over HTTPS

## Known limitations

- Curved arrows are arcs of circles, so S-shaped ones can't be drawn, and an arrow longer than two bonds bends rather than moves when grabbed by its middle.
- Label sizes for hit testing are estimated from average character widths, because the editor has no font metrics. Charges beside labels are hit where those estimates put them, which can be a little off from where they're drawn.
- Charges placed automatically keep clear of their own atom's label and bonds, but not of neighbouring atoms, their labels or other charges. A charge that was dragged keeps its direction when bonds are added later, even if one runs into it.
- While a label is typed, the cursor and selection come from a text field with transparent text over the drawn preview. The field doesn't lower subscripts, so they sit slightly off for digits, and for text the drawing changes, such as a lower-case "o" or "H0".
- The session is saved 0.3 s after each change, so a crash in that moment loses the last change. On platforms other than Windows, macOS and Linux it isn't saved at all, because finding the folder for it needs a plugin there.
- After closing several ChemKova windows, each later start reopens one of their drawings, newest first, rather than all of them at once.
- If the window is moved to a screen with a different scaling while hidden at startup, Windows scales its restored size.
- Hydrogens go on the side away from the bonds, but a bond at a steep angle on their side, such as in the middle of a chain, can still come close to them.
- Brackets around several structures, as around resonance forms, count towards none of them alone, so a plus beside the pair can still reach into them.
- Export As → Copy image only works on Windows and Linux so far. Elsewhere the option is still offered, but only says that copying images isn't available on the system yet. Each platform's runner has to put images on the clipboard itself, in the formats its programs paste: PDF and PNG on macOS, and PNG on mobile and the web, since EMF is Windows-only.
- PDF labels can only hold the characters of the Western European Windows code page, because Helvetica isn't embedded; others, such as Greek letters in free text, become "?", except μ, written as the micro sign.
- Crossed double bonds (unknown E/Z) from molfiles are drawn as plain double bonds, and the bond popup can't make them; wavy single bonds are the way IUPAC recommends today.
- ACS settings don't size wavy bonds, so their wave follows ChemDraw's look: as wide as a wedge's wide end, with crests about a hash spacing apart.
- The Templates panel scrolls when the window is too small for it, and on touch screens a swipe there may scroll instead of dragging a ring.
- Up and down on the chair, boat and envelope templates aren't read as stereo, so substituents drawn on them need wedges or hashes to count in SMILES.
- Molfiles have no bold or perspective bonds, so molfile exports write them as plain bonds.
- Ring templates are carbon only; heterocycles such as pyridine or furan need their atoms relabelled after placing.
- Rings of more than 12 atoms have no popup inside them, because the search for rings stops there. Clicking inside a ring opens its popup and dragging from there moves the ring, so an atom can't be placed there with a click.
- The gap where bonds cross is as wide as the front bond at its widest, so a wedge in front leaves the gap its wide end needs all along.
- Copying a selection carries the structure and a picture only on Windows so far. Every platform's clipboard takes PNG, which ChemKova already makes in shared Dart code, but Flutter's clipboard only takes text, so each platform's runner needs a few lines of native code to put the PNG and ChemKova's own format there, as `windows/runner/clipboard_image.cpp` does. Until then, a copy goes on as plain text, which only ChemKova can paste.
- Hit distances and the selection's handle are sized on the page, so they shrink on screen when zoomed out and grow when zoomed in; at small zooms, atoms and bonds are harder to hit.
- Dragging a bond, selection or template to the edge of the canvas stops there instead of scrolling the view along.
- On touch screens, moving and zooming the view with two fingers comes with touch support; touch screens have only the − and + buttons, the arrows below them and Fit so far.
- SMILES exports aren't canonical: the same structure drawn in a different order gives a different string. Rings are written as drawn: in Kekulé form, or with lower-case aromatic atoms where they have a circle.
- Aromaticity is read from the Kekulé structure as drawn, by Hückel's rule for each ring and for pairs of fused rings. Larger systems that are only aromatic round three or more rings together, and antiaromaticity, aren't recognised.
- Texts are formatted as typed from the characters before each one, which guesses wrong now and then: SO42− becomes SO⁴²⁻ rather than SO₄²⁻, and E2 or SN2 get subscripts; Bold, Subscript and Superscript in the text's popup fix them.
- While a text is typed, its caret comes from a text field over the drawn text, which can't lower subscripts or raise superscripts, so the caret sits on the line beside them.
- Texts stay upright and unmirrored when a selection turns or is reflected, so only their places move, and a selection of texts alone has no rotation or reflect handle.
- Molfile and SMILES exports leave texts, arrows and brackets out. Molfiles could hold a polymer's repeating unit as an SRU Sgroup with its bracket and n, which isn't written yet.
- Texts beside an upright arrow keep their lines centred, where ChemDraw lines them up against the arrow.
- An arrow joining two structures too close for its texts reaches into them, as the layout doesn't push structures apart.
- Formula captions have no molar mass for structures with isotopes, as the table holds only standard atomic weights, and write labels that aren't elements or known groups, such as R, as they are, after the elements.
- Free text that isn't a known group or formula isn't written the other way round when its bonds go to the right, since ChemKova can't tell how it reads backwards; it only ends at its atom.
- Reading a molfile turns superatoms back into labels only for end groups; links in a chain, such as CO₂, keep their atoms.
- Groups with fused rings, such as Fmoc or adamantyl, aren't known yet, because the group layout draws only separate rings.
- Formulas read the bonds of oxygen and sulfur from what fits, which suits CO₂Me and SO₂Ph but would give P(=O)(=O) for PO₃H₂, so groups like it need an entry in the table. A ligand such as PPh₃ on a metal counts as a link in a chain, as P can form five bonds, so it's warned about.
- Formulas with brackets are written the other way round bracket by bracket, as in Me(HO)HC for CH(OH)Me, which chemists would rather write as MeCH(OH).
- Expanding a link in a chain that's part of a ring, by Expand Label or in molfile exports, stretches its onward bond, as the ring can't move apart.
- A link's onward bond starts at its label's far letter as measured letter by letter, without kerning, so it can sit a little off that letter's middle.
- Drawings saved before links made room for their labels keep their short onward bonds until the label is typed again.

## Done

Grouped by the day they were finished, newest first. A day ends at 5 am, so work after midnight counts for the evening before.

### Monday, 7 December 2026

- [x] Curves shaped in the arrow's popup instead of by a handle in its middle, which sat where an arrow is grabbed to move it, and could only make symmetric arcs. A curve is cubic Bézier pieces, tangent at each end to a line shown while the popup is open, whose handle turns it and sets how far the curve keeps that way, so a mechanism arrow can leave a lone pair straight outward, swing out wide and arrive at a bond from its side. Add Point in the popup adds a point on the curve, with a tangent of its own whose two sides reach their own lengths, always smooth, and its own popup with the trash can. Snapping makes an end straight near the line between the ends, the curve an arc near the other end's angle mirrored, and a tangent's length the arc's near it; Shift turns snapping off. Two arcs joined smoothly, set by the angles alone, and lever handles beside the ends were tried first. Dragging an arrow works the same, straight or curved, and curved arrows join structures and texts as straight ones do, each end what lies ahead of the way it points there, so curving a joined arrow no longer frees it. `.chemkova` files and sessions went to version 8, and read version 7's bends as single arcs

### Sunday, 6 December 2026

- [x] New versions and other notices without a mailing list: ChemKova fetches `https://chemkova.com/notices.json` on start and hourly, asking the server at most once a day, with a plain GET without its version or any ID. A bell right of undo and redo lists the notices for this version, newest first, grey with nothing unread, green with a dot when something is, and crossed out when the check failed or Settings → Check for New Versions is off, its tooltip saying why. A new notice also shows once on a card below the view controls until drawing starts. Read and announced notices are kept in the settings, so all windows agree; texts are plain, and links open only to chemkova.com or the GitHub repository
- [x] The app's identity comes from its domain, `chemkova.com`, which the website, `notices.json` and Flathub's check of the app ID use too. The Windows runner's `CompanyName` is `com.chemkova` and the Linux `APPLICATION_ID` is `com.chemkova.ChemKova`, instead of `io.github.emxxina`. It can never change once published, as on Flathub, so `chemkova.com` has to be kept
- [x] Pluses and arrows beside one item stand at any angle round it, snapping across, down or to 45° within 10° of one. Free arrow ends and plus sides join what they come up to whatever moves: in a dragged selection, carried along by what they join, or with a new item placed, pasted or typed beside them, such as an atom clicked beside a plus. Everything that would join while dragging or typing is highlighted. Arrows stretched or dropped join by what's drawn ahead of their ends rather than boxes and middles, and stretching one end keeps what the other joins. A plus or arrow beside a large structure reads it as before or after by its nearest part, not its middle, so one above a molecule rising to the right points down at it, and one beside a labelled atom lines up with the label's middle, so an arrow down to CH₄ points at CH₄, not its C
- [x] Snapping to the reaction's gap d: a plus beside one item stands d from it, an item dragged up to a plus's free side snaps so its gap matches the plus's other side, one dragged up to an arrow's free end snaps so the arrow keeps its length, and one dragged along a plus it's joined by snaps its gap to the d the reaction's other pluses use, or half a bond length without one
- [x] A text typed at a plus's free side or an arrow's free end snaps as a dragged one does once it's typed, and a selection dragged so it joins a reaction spaces its own pluses and arrows to that reaction's gap, live while it's dragged; Shift keeps it as it is
- [x] Even spacing in reactions is complete. Space Evenly in the popups of pluses and arrows was dropped: snapping keeps gaps even, and selecting a row and using Distribute fixes the rest
- [x] An item dropped onto an arrow between its free end and its middle joins that end, which goes past it, as one dropped beyond the end does

### Saturday, 5 December 2026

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

- [x] Compound numbers for texts, such as NADH and NAD⁺ written on an arrow (Reaktionsgleichung1): Add Number in the selection's popup and in the text's popup puts a bold number under the text, the same for texts with the same name without their + or −, counted together with the structures' numbers and renumbered with them in reading order. On an arrow, the text and its number stack as one block, so a number above the arrow stands between its text and the line. A whole number typed under a text becomes its number, and it moves, copies and is deleted with its text
- [x] Brackets: Add Brackets in the selection's popup puts square brackets around it, such as resonance structures (Mechanismus3), a complex ion or a polymer's repeating unit, which follow what they enclose as it moves and changes, worked out from its boxes like Align's. Its popup makes them round, square or curly, shown as pictures, or deletes them, and dragging them moves what they enclose. Clicking Add Brackets again turns them round, then curly, then square, instead of adding another pair. Hovering them or opening their popup highlights what they enclose, as for definitions. Align and Distribute line up what they enclose as one item, by the brackets' box, when the selection reaches beyond them, and the items inside when it lies within them. Text typed or dropped at the top or bottom right corner, such as a charge or n, stands there. `.chemkova` files went to version 6
- [x] Conjugation and aromaticity: Aromatise in the ring's popup makes a ring aromatic, by Hückel's rule and including charged ones such as the cyclopentadienyl anion and tropylium, with alternating double bonds if needed, and draws it with a circle; conjugated bonds, such as an allyl cation's, an enolate's or a carboxylate's, can be drawn with a curve, or an arc of the ring's circle as for the cyclohexadienyl cation, each bond only when chosen: from Delocalised in the bond's popup, or Delocalise in the selection's popup for several. The Kekulé structure stays underneath, and SMILES writes circled rings with lower-case aromatic atoms
- [x] Delocalised bonds' curves are solid, or dashed with Settings → Dashed Delocalisation, and a charge on them sits in the middle of their curve or circle, where a dragged charge snaps back
- [x] The ring's popup says Saturate and Unsaturate, what its buttons do, instead of Saturated and Unsaturated
- [x] Choosing the marked Unsaturate again in the ring's popup rotates the double bonds, as the marked Double switches a bond's side, instead of a Rotate Double Bonds button
- [x] Add Number in the selection's popup adds a bold compound number under each selected structure without one: the number of the same compound elsewhere in the drawing (compared as SMILES would read it, with stereo, groups written out and benzene rings in either Kekulé form), or the next after the highest. Renumber numbers the selected compounds again in reading order, row by row from the top and left to right, starting from their lowest number, so numbers that count on across a thesis keep their start, and closing gaps; all other numbers, and numbers such as 3a, stay as they are, and a selected compound drawn elsewhere with a number takes that one. A number typed over stays bold
- [x] Align and Distribute: pictures in the selection's popup, like the bond popup's, lines up items by their boxes (left, centre, right, top, middle, bottom) or spaces them evenly across or down, each one undo step, with groups and definitions with their fragments as one item and captions and joined arrows following
- [x] Dragging an R-group definition's text moves its fragments with it, as captions move with their structure, without snapping or merging them onto atoms they pass; a fragment dragged by itself still moves alone, and Shift moves the text alone. Fragments dragged near a definition snap into place after its text or its other fragments, and definitions snap into line with one another, left edges and lines, or stacked half a bond length apart as Add Definition stacks them
- [x] A Settings menu holds every setting under View, Style and Files headings, replacing the View and Style menus and the closing question in the File menu, so it's clear what can be changed
- [x] Help → How to Do What? lists every way to work with the app, such as clicking a wedge or hash to turn it around, in sections by what it acts on that open and close, with a search field
- [x] Arrows down to a second row start below the captions they'd cross, and texts beside an upright arrow are stacked down, centred on its middle, instead of side by side
- [x] Arrows between structures: an arrow placed, dropped or dragged between two structures joins them, sitting on the line through their middles with its ends a bond length from each, so it's at their middle height when they stand side by side, and follows them as they change. Moving one of them snaps it to a 15° step from the other, such as level, so a row of a scheme lines up without an Align command; Shift places it freely. An arrow beside one structure joins it alone, keeping its direction and length. Dragging the arrow away frees it, and a highlighted arrow highlights its structures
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

- [x] Help → Licenses shows ChemKova's license and every third-party one, Material Icons' and the Visual C++ runtime's included, and the release builds put the license texts beside the program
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
- [x] Zoom and moving the view: Ctrl and the wheel, Ctrl and + or −, − and + buttons beside a percentage of print size in the upper right, the wheel and the middle mouse button to move it, two fingers on a trackpad, and Fit to find the drawing again; the session keeps the view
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
