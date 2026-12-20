// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'number_keys.dart';

/// The version [Settings.encode] writes. [Settings.decode] must keep reading
/// every earlier version.
const settingsFormatVersion = 1;

/// The edge of the window a panel is docked to.
enum PanelSide { left, right, top, bottom }

/// Where presentation mode shows the keys pressed, on the canvas, or
/// [none] for the pointer's halo alone.
enum PresentationKeysPlace {
  topLeft,
  middleLeft,
  bottomLeft,
  topRight,
  middleRight,
  bottomRight,
  none,
}

/// How large recordings are, by their shorter side in pixels. They're
/// drawn at that size, not scaled, so a larger one is sharper.
enum RecordingResolution {
  p1080(1080),
  p1440(1440),
  p2160(2160);

  const RecordingResolution(this.shorterSide);

  final int shorterSide;
}

/// What recordings show: the window as it is, the window in a shape it
/// takes while recording, such as 9:16 for YouTube Shorts, or a frame on
/// the canvas, which keeps the window as it is.
enum RecordingArea {
  window(null),
  short(9 / 16),
  square(1),
  wide(16 / 9),
  frame(null);

  const RecordingArea(this.aspect);

  /// The shape the window takes, width divided by height, or null where it
  /// keeps its own.
  final double? aspect;
}

/// What the free end of a carbon chain shows: nothing, as skeletal
/// formulas draw it, its hydrogens, as CH₃, CH₂ or CH, or Me for a methyl.
enum BondEnds { nothing, hydrogens, methyl }

/// Preferences shared by every ChemKova window of a user, unlike the
/// session, which each window has for itself.
final class Settings {
  const Settings({
    this.showWarnings = true,
    this.exportWarningsOnCanvas = true,
    this.askAboutUnsavedChangesWhenClosing = false,
    this.whiteExportBackground = true,
    this.exportOnlyFrames = false,
    this.circledCharges = false,
    this.dashedDelocalisation = false,
    this.electronPairLines = false,
    this.bondEnds = BondEnds.nothing,
    this.templatesSide = PanelSide.right,
    this.presentationKeysPlace = PresentationKeysPlace.bottomLeft,
    this.recordingResolution = RecordingResolution.p1080,
    this.recordingArea = RecordingArea.window,
    this.endCardOnShorts = true,
    this.groupsShown = false,
    this.templatesHidden = false,
    this.addGroupsFromDrawings = true,
    this.closedTemplateSections = const {},
    this.closedFontWarning,
    this.libraryFolder,
    this.templatesWidth,
    this.templatesHeight,
    this.canvasKeys = defaultCanvasKeys,
    this.atomKeys = defaultAtomKeys,
    this.checkForNewVersions = true,
    this.readNotices = const {},
    this.freePlacementsWithShift = 0,
    this.freePlacementsWithTouch = 0,
  });

  /// Whether the canvas shows drawing warnings, about likely mistakes, such
  /// as an atom with more bonds than it can form.
  final bool showWarnings;

  /// Whether the canvas also shows warnings about SMILES and molfile exports
  /// differing from the drawing, such as a wedge SMILES leaves out. Export
  /// As shows them either way.
  final bool exportWarningsOnCanvas;

  /// ChemKova normally closes without asking, because it reopens with the
  /// unsaved changes. Some people would rather decide themselves, and some
  /// computers lose the session, such as lab PCs that wipe the user's
  /// profile at logout.
  final bool askAboutUnsavedChangesWhenClosing;

  /// Image exports are on white by default, as black bonds on dark slides,
  /// in chats in dark mode, or in uploads that expect an opaque picture need
  /// a background behind them. Transparent suits pictures laid over a page.
  final bool whiteExportBackground;

  /// Whether image exports and Copy image cut at the drawing's frames
  /// rather than taking the whole drawing. It only counts while the drawing
  /// has frames; Export As shows it greyed out otherwise.
  final bool exportOnlyFrames;

  /// Draws charges in circles, as ⊕ and ⊖, which many German textbooks do.
  /// ACS style writes them plain, so that's the default.
  final bool circledCharges;

  /// Draws electron pairs as lines, as German textbooks do, rather than as
  /// pairs of dots, as ACS style and English textbooks do.
  final bool electronPairLines;

  /// Draws delocalised bonds' curves dashed, as many textbooks do for a
  /// partly delocalised system, such as an allyl cation, rather than solid,
  /// as chemists often sketch them. Aromatic rings' circles stay solid.
  final bool dashedDelocalisation;

  /// Some teachers and journals want methyls written out, as CH₃ or Me,
  /// rather than left as a bare line end, where students miss them.
  final BondEnds bondEnds;

  /// Where the Templates panel sits. Wide screens have room beside the
  /// canvas more than above it, so it starts on the right.
  final PanelSide templatesSide;

  /// Where presentation mode showed the keys pressed.
  /// Read only for a window whose session has no recording setup yet
  /// (`RecordingSetup.fromSettings`); the setup is per window since
  /// 20 December 2026, and nothing changes this any more.
  final PresentationKeysPlace presentationKeysPlace;

  /// The recordings' size by their shorter side.
  /// Read only for a window whose session has no recording setup yet
  /// (`RecordingSetup.fromSettings`); the setup is per window since
  /// 20 December 2026, and nothing changes this any more.
  final RecordingResolution recordingResolution;

  /// The recordings' shape.
  /// Read only for a window whose session has no recording setup yet
  /// (`RecordingSetup.fromSettings`); the setup is per window since
  /// 20 December 2026, and nothing changes this any more.
  final RecordingArea recordingArea;

  /// Whether Shorts end on the end card.
  /// Read only for a window whose session has no recording setup yet
  /// (`RecordingSetup.fromSettings`); the setup is per window since
  /// 20 December 2026, and nothing changes this any more.
  final bool endCardOnShorts;

  /// Whether the panel shows its Groups tab rather than its Templates.
  final bool groupsShown;

  /// Whether the Templates panel is hidden behind its handle, leaving the
  /// canvas the whole window, as for a narrow Short.
  final bool templatesHidden;

  /// Whether opening or pasting a drawing adds the custom groups it
  /// carries that the library doesn't know, so groups spread through a
  /// team.
  final bool addGroupsFromDrawings;

  /// The sections of the Templates panel shown closed, such as "rings".
  final Set<String> closedTemplateSections;

  /// The widths measured for the label font whose warning was closed, so the
  /// warning comes back once the fonts change (`lib/src/ui/label_font.dart`).
  final String? closedFontWarning;

  /// The folder holding the user's templates, such as a network drive a
  /// team shares, or null for the default one beside the settings.
  final String? libraryFolder;

  /// The Templates panel's width when it stands upright, and its height
  /// when it lies along the top or bottom, as dragged by its edge, or null
  /// while it fits what it shows. Kept apart, so docking it elsewhere and
  /// back keeps both.
  final double? templatesWidth;
  final double? templatesHeight;

  /// The template each number key places over empty canvas or a bond, as
  /// [templateId] or [customTemplateId] names it, and the group it writes
  /// over an atom, as typed into a label. A key left out does nothing
  /// there, so a key cleared in Number Keys… stays cleared.
  final Map<int, String> canvasKeys;
  final Map<int, String> atomKeys;

  /// Whether ChemKova fetches `notices.json` to learn of new versions and
  /// other news, as there's no mailing list.
  final bool checkForNewVersions;

  /// The ids of notices opened in the bell's popup, or closed on their
  /// card, so every window shows them as read.
  final Set<String> readNotices;

  /// How many drags Shift, or a second finger or the hint strip on a touch
  /// screen, placed freely, up to a few: the hint during drags shows until
  /// it has been used that often, each way learned apart, as a laptop with
  /// a touch screen is dragged on with both.
  final int freePlacementsWithShift;
  final int freePlacementsWithTouch;

  Settings copyWith({
    bool? showWarnings,
    bool? exportWarningsOnCanvas,
    bool? askAboutUnsavedChangesWhenClosing,
    bool? whiteExportBackground,
    bool? exportOnlyFrames,
    bool? circledCharges,
    bool? dashedDelocalisation,
    bool? electronPairLines,
    BondEnds? bondEnds,
    PanelSide? templatesSide,
    PresentationKeysPlace? presentationKeysPlace,
    RecordingResolution? recordingResolution,
    RecordingArea? recordingArea,
    bool? endCardOnShorts,
    bool? groupsShown,
    bool? templatesHidden,
    bool? addGroupsFromDrawings,
    Set<String>? closedTemplateSections,
    String? closedFontWarning,
    Map<int, String>? canvasKeys,
    Map<int, String>? atomKeys,
    bool? checkForNewVersions,
    Set<String>? readNotices,
    int? freePlacementsWithShift,
    int? freePlacementsWithTouch,
  }) => Settings(
    showWarnings: showWarnings ?? this.showWarnings,
    exportWarningsOnCanvas:
        exportWarningsOnCanvas ?? this.exportWarningsOnCanvas,
    askAboutUnsavedChangesWhenClosing:
        askAboutUnsavedChangesWhenClosing ??
        this.askAboutUnsavedChangesWhenClosing,
    whiteExportBackground: whiteExportBackground ?? this.whiteExportBackground,
    exportOnlyFrames: exportOnlyFrames ?? this.exportOnlyFrames,
    circledCharges: circledCharges ?? this.circledCharges,
    dashedDelocalisation: dashedDelocalisation ?? this.dashedDelocalisation,
    electronPairLines: electronPairLines ?? this.electronPairLines,
    bondEnds: bondEnds ?? this.bondEnds,
    templatesSide: templatesSide ?? this.templatesSide,
    presentationKeysPlace: presentationKeysPlace ?? this.presentationKeysPlace,
    recordingResolution: recordingResolution ?? this.recordingResolution,
    recordingArea: recordingArea ?? this.recordingArea,
    endCardOnShorts: endCardOnShorts ?? this.endCardOnShorts,
    groupsShown: groupsShown ?? this.groupsShown,
    templatesHidden: templatesHidden ?? this.templatesHidden,
    addGroupsFromDrawings: addGroupsFromDrawings ?? this.addGroupsFromDrawings,
    closedTemplateSections:
        closedTemplateSections ?? this.closedTemplateSections,
    closedFontWarning: closedFontWarning ?? this.closedFontWarning,
    libraryFolder: libraryFolder,
    templatesWidth: templatesWidth,
    templatesHeight: templatesHeight,
    canvasKeys: canvasKeys ?? this.canvasKeys,
    atomKeys: atomKeys ?? this.atomKeys,
    checkForNewVersions: checkForNewVersions ?? this.checkForNewVersions,
    readNotices: readNotices ?? this.readNotices,
    freePlacementsWithShift:
        freePlacementsWithShift ?? this.freePlacementsWithShift,
    freePlacementsWithTouch:
        freePlacementsWithTouch ?? this.freePlacementsWithTouch,
  );

  /// With the Templates panel sized [width] and [height], null fitting what
  /// it shows, which [copyWith] can't set.
  Settings withTemplatesSize(double? width, double? height) => _withNullable(
    libraryFolder: libraryFolder,
    templatesWidth: width,
    templatesHeight: height,
  );

  /// With [folder] as the library folder, or the default one for null,
  /// which [copyWith] can't set.
  Settings withLibraryFolder(String? folder) => _withNullable(
    libraryFolder: folder,
    templatesWidth: templatesWidth,
    templatesHeight: templatesHeight,
  );

  /// With the settings that null means something for as given, since
  /// [copyWith] reads null as keeping what's set.
  Settings _withNullable({
    required String? libraryFolder,
    required double? templatesWidth,
    required double? templatesHeight,
  }) => Settings(
    showWarnings: showWarnings,
    exportWarningsOnCanvas: exportWarningsOnCanvas,
    askAboutUnsavedChangesWhenClosing: askAboutUnsavedChangesWhenClosing,
    whiteExportBackground: whiteExportBackground,
    exportOnlyFrames: exportOnlyFrames,
    circledCharges: circledCharges,
    dashedDelocalisation: dashedDelocalisation,
    electronPairLines: electronPairLines,
    bondEnds: bondEnds,
    templatesSide: templatesSide,
    presentationKeysPlace: presentationKeysPlace,
    recordingResolution: recordingResolution,
    recordingArea: recordingArea,
    endCardOnShorts: endCardOnShorts,
    groupsShown: groupsShown,
    templatesHidden: templatesHidden,
    addGroupsFromDrawings: addGroupsFromDrawings,
    closedTemplateSections: closedTemplateSections,
    closedFontWarning: closedFontWarning,
    libraryFolder: libraryFolder,
    templatesWidth: templatesWidth,
    templatesHeight: templatesHeight,
    canvasKeys: canvasKeys,
    atomKeys: atomKeys,
    checkForNewVersions: checkForNewVersions,
    readNotices: readNotices,
    freePlacementsWithShift: freePlacementsWithShift,
    freePlacementsWithTouch: freePlacementsWithTouch,
  );

  @override
  bool operator ==(Object other) =>
      other is Settings &&
      other.showWarnings == showWarnings &&
      other.exportWarningsOnCanvas == exportWarningsOnCanvas &&
      other.askAboutUnsavedChangesWhenClosing ==
          askAboutUnsavedChangesWhenClosing &&
      other.whiteExportBackground == whiteExportBackground &&
      other.exportOnlyFrames == exportOnlyFrames &&
      other.circledCharges == circledCharges &&
      other.dashedDelocalisation == dashedDelocalisation &&
      other.electronPairLines == electronPairLines &&
      other.bondEnds == bondEnds &&
      other.templatesSide == templatesSide &&
      other.presentationKeysPlace == presentationKeysPlace &&
      other.recordingResolution == recordingResolution &&
      other.recordingArea == recordingArea &&
      other.endCardOnShorts == endCardOnShorts &&
      other.groupsShown == groupsShown &&
      other.templatesHidden == templatesHidden &&
      other.addGroupsFromDrawings == addGroupsFromDrawings &&
      _sameIds(other.closedTemplateSections, closedTemplateSections) &&
      other.closedFontWarning == closedFontWarning &&
      other.libraryFolder == libraryFolder &&
      other.templatesWidth == templatesWidth &&
      other.templatesHeight == templatesHeight &&
      _sameKeys(other.canvasKeys, canvasKeys) &&
      _sameKeys(other.atomKeys, atomKeys) &&
      other.checkForNewVersions == checkForNewVersions &&
      _sameIds(other.readNotices, readNotices) &&
      other.freePlacementsWithShift == freePlacementsWithShift &&
      other.freePlacementsWithTouch == freePlacementsWithTouch;

  static bool _sameIds(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  static bool _sameKeys(Map<int, String> a, Map<int, String> b) =>
      a.length == b.length &&
      a.entries.every((entry) => b[entry.key] == entry.value);

  @override
  int get hashCode => Object.hashAll([
    showWarnings,
    exportWarningsOnCanvas,
    askAboutUnsavedChangesWhenClosing,
    whiteExportBackground,
    exportOnlyFrames,
    circledCharges,
    dashedDelocalisation,
    electronPairLines,
    bondEnds,
    templatesSide,
    presentationKeysPlace,
    recordingResolution,
    recordingArea,
    endCardOnShorts,
    groupsShown,
    templatesHidden,
    addGroupsFromDrawings,
    Object.hashAllUnordered(closedTemplateSections),
    closedFontWarning,
    libraryFolder,
    templatesWidth,
    templatesHeight,
    Object.hashAllUnordered([
      for (final MapEntry(:key, :value) in canvasKeys.entries) (key, value),
    ]),
    Object.hashAllUnordered([
      for (final MapEntry(:key, :value) in atomKeys.entries) (key, value),
    ]),
    checkForNewVersions,
    Object.hashAllUnordered(readNotices),
    freePlacementsWithShift,
    freePlacementsWithTouch,
  ]);

  String encode() => jsonEncode({
    'format': 'chemkova-settings',
    'version': settingsFormatVersion,
    'showWarnings': showWarnings,
    'exportWarningsOnCanvas': exportWarningsOnCanvas,
    'askAboutUnsavedChangesWhenClosing': askAboutUnsavedChangesWhenClosing,
    'whiteExportBackground': whiteExportBackground,
    'exportOnlyFrames': exportOnlyFrames,
    'circledCharges': circledCharges,
    'dashedDelocalisation': dashedDelocalisation,
    'electronPairLines': electronPairLines,
    'bondEnds': bondEnds.name,
    'templatesSide': templatesSide.name,
    'presentationKeysPlace': presentationKeysPlace.name,
    'recordingResolution': recordingResolution.shorterSide,
    'recordingArea': recordingArea.name,
    'endCardOnShorts': endCardOnShorts,
    'groupsShown': groupsShown,
    'templatesHidden': templatesHidden,
    'addGroupsFromDrawings': addGroupsFromDrawings,
    'closedTemplateSections': closedTemplateSections.toList(),
    'closedFontWarning': ?closedFontWarning,
    'libraryFolder': ?libraryFolder,
    'templatesWidth': ?templatesWidth,
    'templatesHeight': ?templatesHeight,
    'canvasKeys': {
      for (final MapEntry(:key, :value) in canvasKeys.entries) '$key': value,
    },
    'atomKeys': {
      for (final MapEntry(:key, :value) in atomKeys.entries) '$key': value,
    },
    'checkForNewVersions': checkForNewVersions,
    'readNotices': readNotices.toList(),
    'freePlacementsWithShift': freePlacementsWithShift,
    'freePlacementsWithTouch': freePlacementsWithTouch,
  });

  /// Throws a [FormatException] if [text] isn't ChemKova settings or was
  /// written by a newer version. A missing or damaged setting keeps its
  /// default, so one bad entry doesn't reset the others.
  static Settings decode(String text) {
    final Object? document;
    try {
      document = jsonDecode(text);
    } on FormatException {
      throw const FormatException('Not ChemKova settings');
    }
    if (document is! Map<String, Object?> ||
        document['format'] != 'chemkova-settings') {
      throw const FormatException('Not ChemKova settings');
    }
    final version = document['version'];
    if (version is! int || version < 1) {
      throw FormatException('Unknown settings version $version');
    }
    if (version > settingsFormatVersion) {
      throw FormatException(
        'They need a newer version of ChemKova (settings version $version)',
      );
    }
    const defaults = Settings();
    final shorterSide = document['recordingResolution'];
    // Settings added later are simply missing from older files, so they
    // need no new version.
    return Settings(
      showWarnings: switch (document['showWarnings']) {
        final bool value => value,
        _ => defaults.showWarnings,
      },
      exportWarningsOnCanvas: switch (document['exportWarningsOnCanvas']) {
        final bool value => value,
        _ => defaults.exportWarningsOnCanvas,
      },
      askAboutUnsavedChangesWhenClosing:
          switch (document['askAboutUnsavedChangesWhenClosing']) {
            final bool value => value,
            _ => defaults.askAboutUnsavedChangesWhenClosing,
          },
      whiteExportBackground: switch (document['whiteExportBackground']) {
        final bool value => value,
        _ => defaults.whiteExportBackground,
      },
      exportOnlyFrames: switch (document['exportOnlyFrames']) {
        final bool value => value,
        _ => defaults.exportOnlyFrames,
      },
      circledCharges: switch (document['circledCharges']) {
        final bool value => value,
        _ => defaults.circledCharges,
      },
      dashedDelocalisation: switch (document['dashedDelocalisation']) {
        final bool value => value,
        _ => defaults.dashedDelocalisation,
      },
      electronPairLines: switch (document['electronPairLines']) {
        final bool value => value,
        _ => defaults.electronPairLines,
      },
      bondEnds:
          BondEnds.values.asNameMap()[document['bondEnds']] ??
          defaults.bondEnds,
      templatesSide:
          PanelSide.values.asNameMap()[document['templatesSide']] ??
          defaults.templatesSide,
      presentationKeysPlace:
          PresentationKeysPlace.values
              .asNameMap()[document['presentationKeysPlace']] ??
          defaults.presentationKeysPlace,
      recordingResolution: RecordingResolution.values.firstWhere(
        (resolution) => resolution.shorterSide == shorterSide,
        orElse: () => defaults.recordingResolution,
      ),
      recordingArea:
          RecordingArea.values.asNameMap()[document['recordingArea']] ??
          defaults.recordingArea,
      endCardOnShorts: switch (document['endCardOnShorts']) {
        final bool value => value,
        _ => defaults.endCardOnShorts,
      },
      groupsShown: switch (document['groupsShown']) {
        final bool value => value,
        _ => defaults.groupsShown,
      },
      templatesHidden: switch (document['templatesHidden']) {
        final bool value => value,
        _ => defaults.templatesHidden,
      },
      addGroupsFromDrawings: switch (document['addGroupsFromDrawings']) {
        final bool value => value,
        _ => defaults.addGroupsFromDrawings,
      },
      closedTemplateSections: _ids(document['closedTemplateSections']),
      closedFontWarning: switch (document['closedFontWarning']) {
        final String fingerprint => fingerprint,
        _ => defaults.closedFontWarning,
      },
      libraryFolder: switch (document['libraryFolder']) {
        final String folder when folder.isNotEmpty => folder,
        _ => defaults.libraryFolder,
      },
      templatesWidth: _size(document['templatesWidth']),
      templatesHeight: _size(document['templatesHeight']),
      canvasKeys: _keys(document['canvasKeys']) ?? defaults.canvasKeys,
      atomKeys: _keys(document['atomKeys']) ?? defaults.atomKeys,
      checkForNewVersions: switch (document['checkForNewVersions']) {
        final bool value => value,
        _ => defaults.checkForNewVersions,
      },
      // Files written before 11 December 2026 also hold announcedNotices,
      // for the card that showed a new notice once, which is left out.
      readNotices: _ids(document['readNotices']),
      freePlacementsWithShift: _count(document['freePlacementsWithShift']),
      freePlacementsWithTouch: _count(document['freePlacementsWithTouch']),
    );
  }

  /// Number keys from 0 to 9 with what they place, leaving out entries that
  /// make no sense, or null if no keys are written, as before there were
  /// any to choose.
  static Map<int, String>? _keys(Object? value) {
    if (value is! Map<String, Object?>) return null;
    return {
      for (final MapEntry(:key, :value) in value.entries)
        if ((int.tryParse(key), value) case (
          final digit?,
          final String what,
        ) when digit >= 0 && digit <= 9 && what.isNotEmpty)
          digit: what,
    };
  }

  static Set<String> _ids(Object? value) => switch (value) {
    final List<Object?> ids => ids.whereType<String>().toSet(),
    _ => const {},
  };

  static int _count(Object? value) => switch (value) {
    final int count when count >= 0 => count,
    _ => 0,
  };

  /// A panel size, or null for one that's missing or makes no sense.
  static double? _size(Object? value) => switch (value) {
    final num size when size.isFinite && size > 0 => size.toDouble(),
    _ => null,
  };
}
