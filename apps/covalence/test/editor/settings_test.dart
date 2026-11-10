import 'dart:convert';

import 'package:covalence/src/editor/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('round-trips every setting', () {
    for (final settings in const [
      Settings(askAboutUnsavedChangesWhenClosing: true),
      Settings(whiteExportBackground: true),
      Settings(circledCharges: true),
    ]) {
      expect(Settings.decode(settings.encode()), settings);
    }
  });

  test('the defaults close without asking and export transparently', () {
    expect(const Settings().askAboutUnsavedChangesWhenClosing, isFalse);
    expect(const Settings().whiteExportBackground, isFalse);
    expect(const Settings().circledCharges, isFalse);
  });

  test('a missing or damaged setting keeps its default', () {
    for (final value in [null, 'yes', 1]) {
      final text = jsonEncode({
        'format': 'covalence-settings',
        'version': 1,
        'askAboutUnsavedChangesWhenClosing': ?value,
        'whiteExportBackground': ?value,
        'circledCharges': ?value,
      });

      expect(Settings.decode(text), const Settings());
    }
  });

  test('refuses other files and newer versions', () {
    expect(
      () => Settings.decode('{"format": "covalence-session", "version": 1}'),
      throwsFormatException,
    );
    expect(() => Settings.decode('not json'), throwsFormatException);
    expect(
      () => Settings.decode(
        jsonEncode({
          'format': 'covalence-settings',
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
