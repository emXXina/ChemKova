// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:chemkova/src/editor/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('round-trips every setting', () {
    for (final settings in const [
      Settings(askAboutUnsavedChangesWhenClosing: true),
      Settings(whiteExportBackground: true),
      Settings(circledCharges: true),
      Settings(dashedDelocalisation: true),
      Settings(bondEnds: BondEnds.hydrogens),
      Settings(bondEnds: BondEnds.methyl),
      Settings(templatesSide: PanelSide.left),
      Settings(templatesSide: PanelSide.bottom),
      Settings(closedTemplateSections: {'rings'}),
      Settings(closedFontWarning: '72.2,72.2'),
      Settings(libraryFolder: r'\\server\chemistry\ChemKova'),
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

  test('the defaults close without asking and export transparently', () {
    expect(const Settings().askAboutUnsavedChangesWhenClosing, isFalse);
    expect(const Settings().whiteExportBackground, isFalse);
    expect(const Settings().circledCharges, isFalse);
    expect(const Settings().dashedDelocalisation, isFalse);
    expect(const Settings().bondEnds, BondEnds.nothing);
    expect(const Settings().templatesSide, PanelSide.right);
    expect(const Settings().closedTemplateSections, isEmpty);
    expect(const Settings().closedFontWarning, isNull);
    expect(const Settings().libraryFolder, isNull);
  });

  test('a missing or damaged setting keeps its default', () {
    for (final value in [null, 'yes', 1]) {
      final text = jsonEncode({
        'format': 'chemkova-settings',
        'version': 1,
        'askAboutUnsavedChangesWhenClosing': ?value,
        'whiteExportBackground': ?value,
        'circledCharges': ?value,
        'dashedDelocalisation': ?value,
        'bondEnds': ?value,
        'templatesSide': ?value,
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
