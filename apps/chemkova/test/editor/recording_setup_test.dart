// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/recording_setup.dart';
import 'package:chemkova/src/editor/session.dart';
import 'package:chemkova/src/editor/settings.dart';
import 'package:chemkova/src/editor/warnings.dart';
import 'package:chemkova/src/ui/new_window.dart';
import 'package:chemkova_core/chemkova_core.dart' show Document;
import 'package:flutter_test/flutter_test.dart';

void main() {
  const setup = RecordingSetup(
    area: RecordingArea.short,
    captionLine: 'Aspirin · 4/10',
    title: 'Three molecules.\nOne reaction.',
    keys: PresentationKeysPlace.topRight,
    halo: false,
    resolution: RecordingResolution.p1440,
    hideTemplates: true,
    endCard: false,
  );

  Session session({RecordingSetup? recording}) => Session(
    history: [Document()],
    historyIndex: 0,
    savedIndex: 0,
    path: '/a.chemkova',
    importedFrom: null,
    baseName: 'a',
    warningDisplay: WarningDisplay.compact,
    recording: recording,
  );

  test('keys and halo show by default, the window as it is', () {
    const fresh = RecordingSetup();
    expect(fresh.area, RecordingArea.window);
    expect(fresh.keys, PresentationKeysPlace.bottomLeft);
    expect(fresh.halo, isTrue);
    expect(fresh.hideTemplates, isFalse);
  });

  test('every field survives the session', () {
    expect(Session.decode(session(recording: setup).encode()).recording, setup);
  });

  test('a session from before the panel has none', () {
    expect(Session.decode(session().encode()).recording, isNull);
  });

  test('fields that can\'t be read take their defaults', () {
    expect(
      RecordingSetup.fromJson({'area': 'round', 'halo': 'yes', 'title': 3}),
      const RecordingSetup(),
    );
    expect(RecordingSetup.fromJson('nonsense'), const RecordingSetup());
  });

  test('the settings windows shared before are read once, None as Keys '
      'Off with the halo on', () {
    final old = RecordingSetup.fromSettings(
      const Settings(
        recordingArea: RecordingArea.square,
        presentationKeysPlace: PresentationKeysPlace.none,
        recordingResolution: RecordingResolution.p2160,
        endCardOnShorts: false,
      ),
    );
    expect(old.area, RecordingArea.square);
    expect(old.showsKeys, isFalse);
    expect(old.halo, isTrue);
    expect(old.resolution, RecordingResolution.p2160);
    expect(old.endCard, isFalse);
    expect(old.title, isEmpty);
  });

  test('a new window gets a copy through its arguments', () {
    // What startAnotherWindow passes, read back as main does.
    final argument = argumentFor(setup);
    expect(recordingFromArguments(['--other', argument]), setup);
    expect(recordingFromArguments(['--chemkova-recording=???']), isNull);
    expect(recordingFromArguments(const []), isNull);
  });
}
