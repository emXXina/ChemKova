// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:chemkova/src/editor/number_keys.dart';
import 'package:chemkova/src/editor/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('round-trips every setting', () {
    for (final settings in const [
      Settings(askAboutUnsavedChangesWhenClosing: true),
      Settings(whiteExportBackground: false),
      Settings(exportOnlyFrames: true),
      Settings(circledCharges: true),
      Settings(dashedDelocalisation: true),
      Settings(bondEnds: BondEnds.hydrogens),
      Settings(bondEnds: BondEnds.methyl),
      Settings(templatesSide: PanelSide.left),
      Settings(templatesSide: PanelSide.bottom),
      Settings(presentationKeysPlace: PresentationKeysPlace.middleLeft),
      Settings(presentationKeysPlace: PresentationKeysPlace.topRight),
      Settings(presentationKeysPlace: PresentationKeysPlace.none),
      Settings(recordingResolution: RecordingResolution.p1440),
      Settings(recordingResolution: RecordingResolution.p2160),
      Settings(recordingArea: RecordingArea.short),
      Settings(recordingArea: RecordingArea.wide),
      Settings(recordingArea: RecordingArea.frame),
      Settings(endCardOnShorts: false),
      Settings(groupsShown: true),
      Settings(templatesHidden: true),
      Settings(addGroupsFromDrawings: false),
      Settings(closedTemplateSections: {'rings'}),
      Settings(closedFontWarning: '72.2,72.2'),
      Settings(libraryFolder: r'\\server\chemistry\ChemKova'),
      Settings(templatesWidth: 180.5),
      Settings(templatesHeight: 140),
      Settings(canvasKeys: {1: 'file:Reagents/Boc.chemkova', 6: 'ring:6'}),
      Settings(atomKeys: {}),
      Settings(checkForNewVersions: false),
      Settings(readNotices: {'0.2.0', 'survey-2027'}),
      Settings(freePlacementsWithShift: 3),
      Settings(freePlacementsWithTouch: 5),
    ]) {
      expect(Settings.decode(settings.encode()), settings);
    }
  });

  test('the library folder can go back to the default', () {
    const shared = Settings(circledCharges: true, libraryFolder: 'L:/Shared');

    expect(
      shared.copyWith(bondEnds: BondEnds.methyl).libraryFolder,
      'L:/Shared',
    );
    expect(
      shared.withLibraryFolder(null),
      const Settings(circledCharges: true),
    );
  });

  test('the panel can fit what it shows again, keeping its other size', () {
    const sized = Settings(templatesWidth: 200, templatesHeight: 150);

    expect(sized.copyWith(circledCharges: true).templatesWidth, 200);
    expect(
      sized.withTemplatesSize(null, 150),
      const Settings(templatesHeight: 150),
    );
  });

  test('a panel size that makes no sense fits the panel instead', () {
    for (final size in [0, -20, 'wide']) {
      final text = jsonEncode({
        'format': 'chemkova-settings',
        'version': settingsFormatVersion,
        'templatesWidth': size,
      });
      expect(Settings.decode(text).templatesWidth, isNull);
    }
  });

  test('number keys place rings and groups until chosen otherwise', () {
    expect(const Settings().canvasKeys, defaultCanvasKeys);
    expect(const Settings().atomKeys, defaultAtomKeys);
    expect(
      const Settings(canvasKeys: {6: 'ring:6'}),
      isNot(const Settings(canvasKeys: {6: 'ring:6:saturated'})),
    );
  });

  test('number keys that make no sense are left out', () {
    final text = jsonEncode({
      'format': 'chemkova-settings',
      'version': settingsFormatVersion,
      'canvasKeys': {'6': 'ring:6', '12': 'ring:5', 'x': 'ring:4', '2': ''},
      'atomKeys': 'OH',
    });

    final settings = Settings.decode(text);

    expect(settings.canvasKeys, {6: 'ring:6'});
    expect(settings.atomKeys, defaultAtomKeys);
  });

  test('the defaults close without asking and export on white', () {
    expect(const Settings().askAboutUnsavedChangesWhenClosing, isFalse);
    expect(const Settings().whiteExportBackground, isTrue);
    expect(const Settings().exportOnlyFrames, isFalse);
    expect(const Settings().circledCharges, isFalse);
    expect(const Settings().dashedDelocalisation, isFalse);
    expect(const Settings().electronPairLines, isFalse);
    expect(const Settings().bondEnds, BondEnds.nothing);
    expect(const Settings().templatesSide, PanelSide.right);
    expect(
      const Settings().presentationKeysPlace,
      PresentationKeysPlace.bottomLeft,
    );
    expect(const Settings().recordingResolution, RecordingResolution.p1080);
    expect(const Settings().recordingArea, RecordingArea.window);
    expect(const Settings().endCardOnShorts, isTrue);
    expect(const Settings().closedTemplateSections, isEmpty);
    expect(const Settings().closedFontWarning, isNull);
    expect(const Settings().libraryFolder, isNull);
    expect(const Settings().templatesWidth, isNull);
    expect(const Settings().templatesHeight, isNull);
  });

  test('a missing or damaged setting keeps its default', () {
    for (final value in [null, 'yes', 1]) {
      final text = jsonEncode({
        'format': 'chemkova-settings',
        'version': 1,
        'askAboutUnsavedChangesWhenClosing': ?value,
        'whiteExportBackground': ?value,
        'exportOnlyFrames': ?value,
        'circledCharges': ?value,
        'dashedDelocalisation': ?value,
        'electronPairLines': ?value,
        'bondEnds': ?value,
        'templatesSide': ?value,
        'presentationKeysPlace': ?value,
        'recordingResolution': ?value,
        'recordingArea': ?value,
        'endCardOnShorts': ?(value == 1 ? value : null),
        'closedTemplateSections': ?value,
        'closedFontWarning': ?(value == 1 ? value : null),
      });

      expect(Settings.decode(text), const Settings());
    }
  });

  test('refuses other files and newer versions', () {
    expect(
      () => Settings.decode('{"format": "chemkova-session", "version": 1}'),
      throwsFormatException,
    );
    expect(() => Settings.decode('not json'), throwsFormatException);
    expect(
      () => Settings.decode(
        jsonEncode({
          'format': 'chemkova-settings',
          'version': settingsFormatVersion + 1,
        }),
      ),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('newer version'),
        ),
      ),
    );
  });
}
