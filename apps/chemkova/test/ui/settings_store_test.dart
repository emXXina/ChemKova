// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova/src/editor/settings.dart';
import 'package:chemkova/src/ui/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('chemkova_settings');
  });

  tearDown(() => folder.delete(recursive: true));

  test('gives the defaults before anything was saved', () async {
    expect(await FileSettingsStore(folder).load(), const Settings());
  });

  test('every window reads what one of them saved', () async {
    const settings = Settings(askAboutUnsavedChangesWhenClosing: true);

    await FileSettingsStore(folder).save(settings);

    expect(await FileSettingsStore(folder).load(), settings);
  });

  test('creates its folder when saving', () async {
    final store = FileSettingsStore(Directory('${folder.path}/ChemKova'));

    await store.save(const Settings(askAboutUnsavedChangesWhenClosing: true));

    expect(await store.file.exists(), isTrue);
  });
}
