// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'src/editor/recording_setup.dart';
import 'src/editor/session.dart';
import 'src/editor/settings.dart';
import 'src/ui/app_folder.dart';
import 'src/ui/editor_screen.dart';
import 'src/ui/export_font_files.dart';
import 'src/ui/file_names.dart';
import 'src/ui/label_font.dart';
import 'src/ui/licenses.dart';
import 'src/ui/new_window.dart';
import 'src/ui/notice_check.dart';
import 'src/ui/recording/recording_scope.dart';
import 'src/ui/session_store.dart';
import 'src/ui/settings_store.dart';
import 'src/ui/theme.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  registerExtraLicenses();
  exportFontLoader = loadExportFonts;
  // Read while the window opens, so the first copy or export doesn't wait.
  unawaited(exportFonts());
  final appFolder = appFolderForCurrentUser();
  final sessionStore = appFolder == null
      ? null
      : await FileSessionStore.claim(
          Directory('${appFolder.path}${Platform.pathSeparator}sessions'),
        );
  Session? session;
  String? restoreError;
  try {
    session = await sessionStore?.load();
  } on FormatException catch (error) {
    restoreError = 'Couldn\'t reopen the last drawing: ${error.message}';
  } on FileSystemException catch (error) {
    restoreError = 'Couldn\'t reopen the last drawing: ${reasonOf(error)}';
  }
  final settingsStore = appFolder == null ? null : FileSettingsStore(appFolder);
  var settings = const Settings();
  String? settingsError;
  try {
    settings = await settingsStore?.load() ?? settings;
  } on FormatException catch (error) {
    settingsError = 'Couldn\'t read the settings: ${error.message}';
  } on FileSystemException catch (error) {
    settingsError = 'Couldn\'t read the settings: ${reasonOf(error)}';
  }
  runApp(
    ChemKovaApp(
      session: session,
      sessionStore: sessionStore,
      restoreError: restoreError,
      recording: recordingFromArguments(arguments),
      settings: settings,
      settingsError: settingsError,
      settingsStore: settingsStore,
      labelFontWarning: checkLabelFont(),
      defaultLibraryFolder: defaultLibraryFolder(),
      noticeChecker: appFolder == null ? null : NoticeChecker(appFolder),
    ),
  );
}

class ChemKovaApp extends StatelessWidget {
  const ChemKovaApp({
    super.key,
    this.session,
    this.sessionStore,
    this.restoreError,
    this.recording,
    this.settings = const Settings(),
    this.settingsError,
    this.settingsStore,
    this.labelFontWarning,
    this.defaultLibraryFolder,
    this.noticeChecker,
  });

  final Session? session;

  /// The Presenting and Recording setup of the window that opened this one,
  /// for a window without a session of its own.
  final RecordingSetup? recording;
  final SessionStore? sessionStore;
  final String? restoreError;
  final Settings settings;
  final String? settingsError;
  final SettingsStore? settingsStore;
  final LabelFontWarning? labelFontWarning;
  final Directory? defaultLibraryFolder;
  final NoticeChecker? noticeChecker;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ChemKova',
      debugShowCheckedModeBanner: false,
      theme: chemKovaTheme,
      // The arrow keys move the drawing's view or selection, so they don't
      // move focus between buttons. Text fields and open menus handle them
      // closer to the focus, so they still get them. Left out rather than
      // overridden, as activators have no equality, so both would be kept
      // and the default found first.
      shortcuts: {
        for (final MapEntry(key: activator, value: intent)
            in WidgetsApp.defaultShortcuts.entries)
          if (intent is! DirectionalFocusIntent) activator: intent,
      },
      builder: (context, child) => RecordingScope(child: child!),
      home: EditorScreen(
        session: session,
        sessionStore: sessionStore,
        restoreError: restoreError,
        recording: recording,
        settings: settings,
        settingsError: settingsError,
        settingsStore: settingsStore,
        labelFontWarning: labelFontWarning,
        defaultLibraryFolder: defaultLibraryFolder,
        noticeChecker: noticeChecker,
      ),
    );
  }
}
