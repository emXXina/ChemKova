// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show AppExitResponse;

import 'package:chemkova_core/chemkova_core.dart'
    show
        ArrowPart,
        Document,
        Frame,
        GroupDefinition,
        GroupSpelling,
        Point2,
        drawingGroupFor,
        drawingGroups,
        drawnGroup,
        findLibraryAbbreviation,
        readChemKovaGroupDefinitions,
        useDrawingGroups,
        useDrawnGroups,
        writeSmiles;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../editor/atom_label.dart' show keyedLabel;
import '../editor/build_info.dart';
import '../editor/custom_groups.dart' show definesSame, forgetGroupPictures;
import '../editor/editor.dart';
import '../editor/file_format.dart';
import '../editor/frames.dart';
import '../editor/geometry.dart';
import '../editor/legal_pages.dart';
import '../editor/legend.dart';
import '../editor/notices.dart';
import '../editor/number_keys.dart';
import '../editor/pdf_export.dart';
import '../editor/problem_report.dart';
import '../editor/renderer.dart' show bondEndLabels;
import '../editor/ring_template.dart';
import '../editor/session.dart';
import '../editor/settings.dart';
import '../editor/svg_export.dart';
import '../editor/view.dart';
import '../editor/warnings.dart';
import 'clipboard_image.dart';
import 'drawing_canvas.dart';
import 'drawing_painter.dart';
import 'export_font_files.dart';
import 'file_names.dart';
import 'frame_size_dialog.dart';
import 'help_dialog.dart';
import 'group_choice_dialog.dart';
import 'frame_library.dart';
import 'group_library.dart';
import 'label_font.dart';
import 'library_dialog.dart';
import 'licenses.dart';
import 'notice_bell.dart';
import 'notice_check.dart';
import 'number_keys_dialog.dart';
import 'outgoing_link.dart';
import 'png_export.dart';
import 'popup_buttons_dialog.dart';
import 'presentation.dart';
import 'presentation_caption_dialog.dart';
import 'recording/recorder.dart';
import 'recording/recording_scope.dart';
import 'recording/save_recording.dart';
import 'save_group_dialog.dart';
import 'session_store.dart';
import 'settings_store.dart';
import 'template_library.dart';
import 'template_panel.dart';
import 'template_place_dialog.dart';
import 'copyable_area.dart';
import 'new_window.dart';
import 'shortcut_keys.dart';
import 'theme.dart';
import 'window_title.dart';

/// How long the drawing rests before the warnings that wait for it to go
/// on show (`Editor.settleWarnings`), as they do when it goes on somewhere
/// else: long enough to place the next bond without them, short enough that
/// a pause to look shows them.
const warningSettleDelay = Duration(seconds: 3);

class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    this.session,
    this.sessionStore,
    this.restoreError,
    this.settings = const Settings(),
    this.settingsError,
    this.settingsStore,
    this.labelFontWarning,
    this.defaultLibraryFolder,
    this.noticeChecker,
  });

  /// The session to reopen, as ChemKova was when it was last closed.
  final Session? session;

  /// Keeps the session up to date while drawing, or nothing without one,
  /// such as in tests.
  final SessionStore? sessionStore;

  /// Why the last session couldn't be reopened, shown once on starting.
  final String? restoreError;

  /// As last saved by any ChemKova window.
  final Settings settings;

  /// Why the settings couldn't be read, shown once on starting.
  final String? settingsError;

  /// Keeps changed settings, or nothing without one, such as in tests.
  final SettingsStore? settingsStore;

  /// Why labels may look different on other computers, or nothing when they
  /// have Arial's widths, or in tests, whose font doesn't.
  final LabelFontWarning? labelFontWarning;

  /// The library of templates unless the settings name another folder, or
  /// nothing on systems without an app folder, and in tests.
  final Directory? defaultLibraryFolder;

  /// Learns of new versions and other notices, or nothing on systems without
  /// an app folder, and in tests, which never go online.
  final NoticeChecker? noticeChecker;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  static final _openTypes = [
    XTypeGroup(
      label: 'ChemKova drawings and molfiles',
      extensions: [for (final format in FileFormat.values) format.extension],
    ),
    for (final format in FileFormat.values) _typeGroup(format),
  ];

  static XTypeGroup _typeGroup(FileFormat format) =>
      XTypeGroup(label: format.label, extensions: [format.extension]);

  static const _pdfLabel = 'PDF document';
  static const _pdfExtension = 'pdf';
  static const _pngLabel = 'PNG image';
  static const _pngExtension = 'png';
  static const _jpgLabel = 'JPG image';
  static const _jpgExtension = 'jpg';
  static const _svgLabel = 'SVG image';
  static const _svgExtension = 'svg';

  final _editor = Editor();
  final _canvasKey = GlobalKey<DrawingCanvasState>();
  final _ringDragOverCanvas = ValueNotifier(false);
  final _templateLibrary = TemplateLibrary(DrawingPainter.spanWidth);
  final _groupLibrary = GroupLibrary();
  final _frameLibrary = FrameLibrary();

  /// Counts the times the library was read, whatever made it: the window
  /// getting the focus back, a save, or a change in the Library dialog, so
  /// that dialog shows what the panel does at the same moment.
  final _libraryRead = ValueNotifier(0);
  var _customGroups = <CustomGroup>[];
  var _customSections = <TemplateSection>[];
  var _savedFrames = <SavedFrame>[];

  /// While the Templates panel is dragged by its heading, the edge it would
  /// dock to, or null over the middle of the window.
  bool _movingTemplates = false;

  PanelSide? _templatesDropSide;

  final _templatesKey = GlobalKey();

  /// While the Templates panel's edge is dragged, its width or height,
  /// saved once it's let go, and where the pointer has taken it, which may
  /// be beyond the panel's limits.
  double? _resizedTemplates;
  double _resizeReach = 0;

  /// The `.chemkova` file the drawing is saved in, or null until it has one.
  /// Opening another format leaves it null, so Save never overwrites a file
  /// in a format that loses information.
  String? _path;

  /// Names the drawing while it has no `.chemkova` file, and suggests names
  /// for saving and exporting.
  String _baseName = 'Untitled';

  /// The file an unsaved drawing was opened from, in a format ChemKova
  /// doesn't save, such as a molfile.
  String? _importedFrom;
  late Document _savedDocument = _editor.document;

  /// The empty drawing that stands in for the saved one after reopening a
  /// session whose history no longer holds it, so every step shows unsaved
  /// changes; null once the saved drawing is known.
  Document? _savedStandIn;

  var _warningDisplay = WarningDisplay.compact;
  late var _settings = widget.settings;

  /// What the last check of `notices.json` found, kept when a later check
  /// fails.
  Notices? _notices;

  /// Why the last check failed, which crosses out the bell.
  String? _noticeFailure;
  Timer? _noticeTimer;

  /// The canvas receives a click on it before an open menu closes, so it
  /// checks this to keep that click from drawing.
  var _menuOpen = false;

  /// Set while Settings → Presentation Mode is on, for this window only.
  PresentationController? _presentation;

  /// Presentation mode's caption, kept while the window is open.
  var _presentationCaption = const PresentationCaption();

  /// The window's recorder, from the `RecordingScope` above the navigator.
  RecordingController? _recorder;
  var _savingRecording = false;

  late final Map<ShortcutActivator, VoidCallback> _shortcuts = {
    _newShortcut: _new,
    _newWindowShortcut: _newWindow,
    _openShortcut: _open,
    _saveShortcut: _save,
    _saveAsShortcut: _saveAs,
    _exportShortcut: _exportAs,
    _undoShortcut: _undo,
    _redoShortcut: _redo,
    _redoAlternativeShortcut: _redo,
    _selectAllShortcut: _selectAll,
    _copyShortcut: _copy,
    _cutShortcut: _cut,
    _pasteShortcut: _paste,
    _deleteShortcut: _deleteHovered,
    _backspaceShortcut: _deleteHovered,
  };

  /// Left to a text field being typed in, such as an atom label, so they act
  /// on the typing there instead of the drawing.
  static final _textEditingShortcuts = <ShortcutActivator>{
    _undoShortcut,
    _redoShortcut,
    _redoAlternativeShortcut,
    _selectAllShortcut,
    _copyShortcut,
    _cutShortcut,
    _pasteShortcut,
    _deleteShortcut,
    _backspaceShortcut,
  };

  /// Selected text, such as a warning, counts too, so Ctrl+C copies it
  /// rather than the drawing.
  static bool get _isTyping =>
      CopyableArea.holdsFocus ||
      FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>() !=
          null;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _applySettings();
    if (widget.session case final session?) _restore(session);
    _savedSessionKey = _sessionKey;
    _lifecycle = AppLifecycleListener(
      onExitRequested: _onExitRequested,
      onResume: _onResume,
    );
    _scanLibrary();
    if (widget.session case final session?) {
      _takeInGroups(
        session.groupDefinitions,
        session.baseName,
        replacing: true,
      );
    }
    for (final error in [?widget.restoreError, ?widget.settingsError]) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showMessage(error));
    }
    if (widget.noticeChecker != null) {
      _checkNotices();
      _noticeTimer = Timer.periodic(
        _noticeCheckInterval,
        (_) => _checkNotices(),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final recorder = RecordingScope.maybeOf(context);
    if (recorder == _recorder) return;
    _recorder?.removeListener(_onRecorderChanged);
    _recorder = recorder
      ?..addListener(_onRecorderChanged)
      ..chooseRegion = _recordedFrame
      ..tidyForEnding = _forgetHoverForEnding
      ..shorterSide = _settings.recordingResolution.shorterSide
      ..aspect = _settings.recordingArea.aspect
      ..endCardOnShorts = _settings.endCardOnShorts;
  }

  /// The frame Settings → Recording Area chose in this window, kept for the
  /// window rather than as a setting, as each drawing has frames of its
  /// own; null, or a frame since deleted, records the window as it is.
  int? _recordingFrameId;

  /// The frame chosen for recordings, while the drawing still has it.
  int? get _recordingFrame =>
      _settings.recordingArea == RecordingArea.frame &&
          _editor.document.frames.containsKey(_recordingFrameId)
      ? _recordingFrameId
      : null;

  /// The drawing's frames in reading order, for Settings → Recording Area,
  /// named as they're named on the canvas, or else by their size, such as
  /// "Frame: 120 × 80 mm", and numbered where two read alike.
  List<(int, String)> get _recordingFrameChoices {
    final ids = Map<Frame, int>.identity()
      ..addEntries(
        _editor.document.frames.entries.map((e) => MapEntry(e.value, e.key)),
      );
    final named = [
      for (final frame in framesInReadingOrder(_editor.document))
        (
          ids[frame]!,
          'Frame: ${frame.name ?? '${frame.unit.format(frame.width)} × '
                  '${frame.unit.format(frame.height)} ${frame.unit.symbol}'}',
        ),
    ];
    final seen = <String, int>{};
    return [
      for (final (id, name) in named)
        switch (seen[name] = (seen[name] ?? 0) + 1) {
          1 => (id, name),
          final count => (id, '$name ($count)'),
        },
    ];
  }

  void _chooseRecordingFrame(int id) {
    _recordingFrameId = id;
    if (_settings.recordingArea == RecordingArea.frame) {
      setState(() {});
    } else {
      _changeSettings(_settings.copyWith(recordingArea: RecordingArea.frame));
    }
  }

  /// The frame a take shows, as chosen under Settings → Recording Area,
  /// followed through the take as the view moves: its cutting edge, as
  /// exports of only frames cut there. The video shows the canvas there,
  /// without the view controls, and the drawing as the canvas paints it
  /// where the frame reaches past the canvas, rather than the panels and
  /// bars there. Null without one, so the window is recorded as it is.
  RecordedRegion? _recordedFrame() {
    final id = _recordingFrame;
    if (id == null || _canvasKey.currentState == null) return null;
    return RecordedRegion(
      () {
        final frame = _editor.document.frames[id];
        final canvas = _canvasKey.currentState;
        if (frame == null || canvas == null) return null;
        final area = canvas.windowRectOf(frameCutBox(frame));
        final shown = canvas.windowRect;
        if (area == null || shown == null) return null;
        return (
          area: area,
          // A pixel inside, as the bars beside the canvas left a faint line
          // at its edge, which the drawing below covers.
          shown: shown.deflate(1),
          hidden: canvas.viewControlsWindowRect,
        );
      },
      drawing: () => _canvasKey.currentState?.drawingPicture(),
    );
  }

  /// Leaves out the highlight of what's under the pointer for a take's
  /// clean ending, as the pointer is left out, and gives back how to show
  /// it again.
  VoidCallback? _forgetHoverForEnding() {
    if (!_editor.hover(null)) return null;
    setState(() {});
    return () => _canvasKey.currentState?.refreshHover();
  }

  /// What [_frameBeingRecorded] was when the recorder last changed.
  Frame? _unlinedFrame;

  /// Whether a take is counting down or recording, during which the
  /// caption hides Fit, the zoom and the arrows instead of showing them
  /// over its title.
  bool _takeUnderWay = false;

  /// The frame recorded alone just now, whose lines the canvas leaves out,
  /// from the countdown to the end of the take.
  Frame? get _frameBeingRecorded {
    final recorder = _recorder;
    if (recorder == null || recorder.region == null || !recorder.isUnderWay) {
      return null;
    }
    return _editor.document.frames[_recordingFrameId];
  }

  /// Asks where to save a recording as soon as it's stopped.
  void _onRecorderChanged() {
    // The canvas leaves the recorded frame's lines out from the countdown
    // on, and draws them again after the take.
    final unlined = _frameBeingRecorded;
    if (unlined != _unlinedFrame && mounted) {
      setState(() => _unlinedFrame = unlined);
    }
    final underWay = _recorder?.isUnderWay ?? false;
    if (underWay != _takeUnderWay && mounted) {
      setState(() => _takeUnderWay = underWay);
    }
    final recorder = _recorder;
    if (recorder == null ||
        recorder.phase != RecordingPhase.stopped ||
        _savingRecording ||
        !mounted) {
      return;
    }
    _savingRecording = true;
    saveRecording(
      context,
      recorder,
    ).whenComplete(() => _savingRecording = false);
  }

  @override
  void dispose() {
    _recorder?.removeListener(_onRecorderChanged);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _lifecycle.dispose();
    _sessionTimer?.cancel();
    _settleTimer?.cancel();
    _noticeTimer?.cancel();
    _elementKeyTimer?.cancel();
    _numberKeyTimer?.cancel();
    _ringDragOverCanvas.dispose();
    _libraryRead.dispose();
    if (_presentation != null) _recorder?.overButton.value = null;
    _presentation?.dispose();
    super.dispose();
  }

  void _restore(Session session) {
    _editor.loadHistory(session.history, session.historyIndex);
    // When no entry matches the file, a new document stands in for it, so
    // every step of the history shows unsaved changes.
    _savedStandIn = session.savedIndex == null ? Document() : null;
    _savedDocument = switch (session.savedIndex) {
      final index? => session.history[index],
      null => _savedStandIn!,
    };
    _path = session.path;
    _importedFrom = session.importedFrom;
    _baseName = session.baseName;
    _warningDisplay = session.warningDisplay;
    _editor.view = session.view;
  }

  /// Has the drawing shown as [_settings] say. Circled charges and pairs
  /// as lines lay the texts beside them out again, which changes nothing
  /// the user drew, so a saved drawing stays saved.
  void _applySettings() {
    final before = _editor.document;
    _editor
      ..showWarnings = _settings.showWarnings
      ..showExportWarnings = _settings.exportWarningsOnCanvas
      ..circledCharges = _settings.circledCharges
      ..dashedDelocalisation = _settings.dashedDelocalisation
      ..electronPairLines = _settings.electronPairLines;
    bondEndLabels = _settings.bondEnds;
    if (identical(_savedDocument, before)) _savedDocument = _editor.document;
  }

  late final AppLifecycleListener _lifecycle;
  Timer? _sessionTimer;

  /// Shows the warnings that wait after [warningSettleDelay] without an
  /// edit; [_settleWatched] is the drawing it was started for.
  Timer? _settleTimer;
  Document? _settleWatched;

  /// Starts [_settleTimer] over when the drawing has changed since, while a
  /// warning waits, so a pause shows it. Called from [build], which every
  /// edit reaches.
  void _watchHeldWarnings() {
    final document = _editor.document;
    if (identical(document, _settleWatched)) return;
    _settleWatched = document;
    _settleTimer?.cancel();
    if (!_editor.holdsWarnings) return;
    _settleTimer = Timer(warningSettleDelay, () {
      if (mounted) setState(_editor.settleWarnings);
    });
  }

  Object? _savedSessionKey;

  /// Why the session couldn't be saved the last time, or null if it could.
  /// Shown below the canvas, because unsaved changes then wouldn't come back.
  String? _sessionError;

  /// Changes whenever something the session holds does. Documents compare by
  /// identity, and every edit creates a new one.
  Object get _sessionKey => (
    _editor.document,
    _editor.historyIndex,
    _savedDocument,
    _path,
    _importedFrom,
    _baseName,
    _warningDisplay,
    _editor.view,
  );

  /// Every change to the drawing or its file goes through here, so the
  /// session is saved after each one. It waits for a short pause, because
  /// dragging a bond changes nothing until it's released but still redraws.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    if (widget.sessionStore == null || _sessionKey == _savedSessionKey) return;
    _sessionTimer?.cancel();
    _sessionTimer = Timer(_sessionSaveDelay, _saveSession);
  }

  static const _sessionSaveDelay = Duration(milliseconds: 300);

  /// A failed save is tried again after this even without changes, because
  /// problems such as a file briefly locked by a virus scanner go away.
  static const _sessionRetryDelay = Duration(seconds: 5);

  /// The last session save, which closing waits for while it's under way,
  /// so the window never closes on a session one change behind.
  Future<void>? _sessionSaving;

  Future<void> _saveSession() => _sessionSaving = _writeSession();

  Future<void> _writeSession() async {
    _sessionTimer?.cancel();
    _sessionTimer = null;
    final store = widget.sessionStore;
    if (store == null) return;
    _savedSessionKey = _sessionKey;
    final history = _editor.history;
    final saved = _savedIndexIn(history);
    String? error;
    try {
      await store.save(_session(history, _editor.historyIndex, saved));
    } on FileSystemException catch (exception) {
      error = reasonOf(exception);
      if (mounted && _sessionTimer == null) {
        _sessionTimer = Timer(_sessionRetryDelay, _saveSession);
      }
    }
    if (mounted && error != _sessionError) {
      setState(() => _sessionError = error);
    }
  }

  int? _savedIndexIn(List<Document> history) {
    final index = history.indexWhere(
      (document) => identical(document, _savedDocument),
    );
    return index < 0 ? null : index;
  }

  Session _session(List<Document> history, int index, int? savedIndex) =>
      Session(
        history: history,
        historyIndex: index,
        savedIndex: savedIndex,
        path: _path,
        importedFrom: _importedFrom,
        baseName: _baseName,
        warningDisplay: _warningDisplay,
        view: _editor.view,
      );

  /// As if the unsaved changes had been undone: the drawing as last saved,
  /// with the undo history up to there. Changes that could be redone are
  /// left out too, because the user chose not to keep them.
  ///
  /// Where the history no longer holds the saved drawing and only an empty
  /// one stands in for it ([_savedStandIn]), the file is read again, as
  /// reopening empty under the file's name would look like the saved
  /// drawing and the next Save would write over it. A file that can't be
  /// read gives a new drawing without a file.
  Session _sessionWithoutUnsavedChanges() {
    final history = _editor.history;
    final path = _path;
    if (_savedIndexIn(history) == null &&
        path != null &&
        identical(_savedDocument, _savedStandIn)) {
      try {
        final onDisk = FileFormat.chemkova.read(
          textOf(File(path).readAsBytesSync()),
          widthOf: DrawingPainter.spanWidth,
        );
        return _session([onDisk], 0, 0);
      } on FormatException {
        return _newSession();
      } on FileSystemException {
        return _newSession();
      }
    }
    final kept = switch (_savedIndexIn(history)) {
      final saved? => history.sublist(0, saved + 1),
      null => [_savedDocument],
    };
    return _session(kept, kept.length - 1, kept.length - 1);
  }

  Session _newSession() => Session(
    history: [Document()],
    historyIndex: 0,
    savedIndex: 0,
    path: null,
    importedFrom: null,
    baseName: 'Untitled',
    warningDisplay: _warningDisplay,
    view: _editor.view,
  );

  /// Set while closing is being decided, so closing the window again in the
  /// meantime doesn't ask twice.
  Future<AppExitResponse>? _exitRequest;

  Future<AppExitResponse> _onExitRequested() =>
      _exitRequest ??= _decideExit().whenComplete(() => _exitRequest = null);

  /// ChemKova normally closes without asking, because it reopens with the
  /// unsaved changes. It asks when the session couldn't keep them, or when
  /// the settings say to ask about unsaved changes.
  Future<AppExitResponse> _decideExit() async {
    // Saves a change still waiting for its pause, and retries a failed save.
    if (_sessionTimer != null) {
      await _saveSession();
    } else {
      await _sessionSaving;
    }
    await _reloadSettings();
    if (!mounted) return AppExitResponse.exit;
    final store = widget.sessionStore;
    final sessionKept = store != null && _sessionError == null;
    var discarded = false;
    if (_hasUnsavedChanges &&
        (!sessionKept || _settings.askAboutUnsavedChangesWhenClosing)) {
      switch (await _askToSaveOnClosing(sessionKept: sessionKept)) {
        case _UnsavedChoice.save:
          // Cancelling the file dialog or failing to write keeps the window
          // open.
          if (!await _save()) return AppExitResponse.cancel;
        case _UnsavedChoice.discard:
          discarded = true;
        case _UnsavedChoice.cancel || null:
          return AppExitResponse.cancel;
      }
    }
    if (store == null) return AppExitResponse.exit;
    if (discarded) {
      _sessionTimer?.cancel();
      _sessionTimer = null;
      try {
        await store.save(_sessionWithoutUnsavedChanges());
        return AppExitResponse.exit;
      } on FileSystemException {
        // Reopening the discarded changes would undo the user's choice.
        await store.markOutOfDate();
        return AppExitResponse.exit;
      }
    }
    // Saving the drawing changed the session, so it gets one more try.
    if (_sessionError != null) await _saveSession();
    // An unsaved session is older than the drawing.
    if (_sessionError != null) {
      _sessionTimer?.cancel();
      _sessionTimer = null;
      await store.markOutOfDate();
    }
    return AppExitResponse.exit;
  }

  Future<_UnsavedChoice?> _askToSaveOnClosing({required bool sessionKept}) {
    final unsaved = _unsavedMessage;
    final String message;
    if (sessionKept) {
      message = unsaved;
    } else {
      final reason = widget.sessionStore == null
          ? 'it doesn\'t keep sessions on this system'
          : 'it couldn\'t save the current session';
      message = '$unsaved ChemKova can\'t reopen with them, because $reason.';
    }
    return _askToSave('Save changes before closing?', message);
  }

  Future<_UnsavedChoice?> _askToSave(String title, String message) {
    return showDialog<_UnsavedChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: CopyableArea(child: Text(title)),
        content: CopyableArea(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _UnsavedChoice.cancel),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _UnsavedChoice.discard),
            child: const Text('Don\'t Save'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _UnsavedChoice.save),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  /// Picks up a change made in another ChemKova window. Settings that can't
  /// be read keep their current values here; starting ChemKova says why.
  Future<void> _reloadSettings() async {
    final store = widget.settingsStore;
    if (store == null) return;
    final before = _settings;
    final Settings settings;
    try {
      settings = await store.load();
    } on FormatException {
      return;
    } on FileSystemException {
      return;
    }
    // A setting changed here while the file was read is newer than what
    // was read, and is on its way into the file.
    if (!mounted || !identical(before, _settings)) return;
    if (settings != _settings) _useSettings(settings);
  }

  /// Settings that change the drawing go to the editor, which draws it.
  void _useSettings(Settings settings) {
    final otherLibrary = settings.libraryFolder != _settings.libraryFolder;
    _recorder
      ?..shorterSide = settings.recordingResolution.shorterSide
      ..aspect = settings.recordingArea.aspect
      ..endCardOnShorts = settings.endCardOnShorts;
    // The window takes the recording's shape as soon as it's chosen; a
    // frame on the canvas leaves it as it is.
    if (settings.recordingArea != _settings.recordingArea &&
        settings.recordingArea != RecordingArea.frame) {
      _recorder?.fitWindow();
    }
    setState(() {
      _settings = settings;
      _applySettings();
    });
    if (otherLibrary) _scanLibrary();
  }

  /// Another window, or a file manager, may have changed the settings or
  /// the templates while this window wasn't the active one.
  Future<void> _onResume() async {
    await _reloadSettings();
    await _scanLibrary();
  }

  Directory? get _libraryFolder => switch (_settings.libraryFolder) {
    final folder? => Directory(folder),
    null => widget.defaultLibraryFolder,
  };

  Directory? get _templatesFolder => switch (_libraryFolder) {
    final library? => TemplateLibrary.templatesFolder(library),
    null => null,
  };

  Future<void> _scanLibrary() =>
      Future.wait([_scanTemplates(), _scanGroups(), _scanFrames()]);

  /// Every window reads the same groups, so a label means one thing in all
  /// of them; a folder that can't be read gives none.
  Future<void> _scanGroups() async {
    final library = _libraryFolder;
    List<CustomGroup> groups;
    var unchanged = false;
    try {
      groups = library == null ? const [] : await _groupLibrary.scan(library);
      unchanged = library != null && _groupLibrary.unchanged;
    } on FileSystemException {
      groups = const [];
    }
    // Coming back to the window scans again, mostly to find nothing new,
    // and new groups would have everything kept about labels worked out
    // afresh.
    if (unchanged && identical(groups, _customGroups)) {
      _libraryRead.value++;
      return;
    }
    useDrawnGroups([for (final group in groups) ?group.group]);
    forgetGroupPictures();
    if (!mounted) return;
    setState(() => _customGroups = groups);
    _libraryRead.value++;
  }

  /// Adds the custom groups a drawing opened, pasted or restored carries
  /// that the library doesn't know, unless the setting is off, so groups
  /// spread through a team; the Library dialog marks them as new, from
  /// [source].
  Future<void> _importGroups(
    List<GroupDefinition> definitions,
    String source,
  ) async {
    final library = _libraryFolder;
    if (definitions.isEmpty || library == null) return;
    await _reloadSettings();
    if (!_settings.addGroupsFromDrawings) return;
    await _scanGroups();
    try {
      if (await GroupLibrary.import(library, definitions, source)) {
        await _scanGroups();
      }
    } on FileSystemException {
      // A library that can't be written keeps what it has; the drawing
      // shows its labels as unknown, as on any other computer.
    }
  }

  /// Adds what [definitions] define that the library doesn't know, unless
  /// the setting is off, and keeps the rest that the library doesn't read
  /// the same way as the drawing's own, so their labels read as neither
  /// until the user chooses in their warnings, and saving keeps them.
  /// [replacing] forgets those of the drawing shown before, as for a
  /// drawing opened rather than pasted.
  Future<void> _takeInGroups(
    List<GroupDefinition> definitions,
    String source, {
    bool replacing = false,
  }) async {
    await _importGroups(definitions, source);
    bool known(GroupDefinition definition) =>
        switch (findLibraryAbbreviation(definition.label)) {
          final group? => definesSame(definition, group),
          null => false,
        };
    useDrawingGroups(
      {
        if (!replacing)
          for (final definition in drawingGroups) definition.label: definition,
        for (final definition in definitions)
          if (!known(definition)) definition.label: definition,
      }.values,
    );
    if (mounted) setState(() {});
  }

  /// Choose… in the warning about a drawing's own definition of a group,
  /// which shows both versions and the choices.
  Future<void> _fixGroup(WarningAction action) async {
    final theirs = drawingGroupFor(action.label);
    if (theirs == null) return;
    final fix = await showDialog<GroupFix>(
      context: context,
      builder: (context) => GroupChoiceDialog(
        theirs: theirs,
        mine: findLibraryAbbreviation(theirs.label),
      ),
    );
    if (fix == null || !mounted) return;
    switch (fix) {
      case GroupFix.useMine:
        break;
      case GroupFix.drawOut:
        // The definition stays, so undoing brings its warning back.
        setState(
          () => _editor.drawOut(
            drawnGroup(theirs.label, theirs.backwards, theirs.drawing),
          ),
        );
        return;
      case GroupFix.addFromFile:
        final library = _libraryFolder;
        if (library == null) {
          _showMessage('ChemKova keeps no library on this system yet.');
          return;
        }
        try {
          await GroupLibrary.import(library, [theirs], _fileName);
        } on FileSystemException catch (error) {
          final reason = reasonOf(error);
          _showMessage('Couldn\'t add ${theirs.label}: $reason');
          return;
        }
      case GroupFix.replaceMine:
        if (!await _replaceGroup(theirs)) return;
    }
    useDrawingGroups([
      for (final definition in drawingGroups)
        if (definition.label != theirs.label) definition,
    ]);
    await _scanGroups();
  }

  /// Overwrites the user's group's file with [theirs], which the choice
  /// dialog has said changes it in all drawings. Returns whether it did.
  Future<bool> _replaceGroup(GroupDefinition theirs) async {
    final label = findLibraryAbbreviation(theirs.label)?.name;
    CustomGroup? mine;
    for (final group in _customGroups) {
      if (group.group != null && group.label == label) mine = group;
    }
    if (mine == null) return false;
    try {
      await GroupLibrary.save(File(mine.path), theirs.drawing, (
        label: mine.label,
        backwards: theirs.backwards,
      ));
    } on FileSystemException catch (error) {
      final reason = reasonOf(error);
      _showMessage('Couldn\'t replace ${mine.label}: $reason');
      return false;
    }
    return true;
  }

  /// Saves the selection as a group of the user's own, asking for its
  /// label, so typing the label into an atom reads it from then on.
  Future<void> _saveAsGroup() async {
    final group = _editor.selectionAsGroup.group;
    final library = _libraryFolder;
    if (group == null) return;
    if (library == null) {
      _showMessage('ChemKova keeps no library on this system yet.');
      return;
    }
    await _scanGroups();
    if (!mounted) return;
    final spelling = await showDialog<GroupSpelling>(
      context: context,
      builder: (context) => SaveGroupDialog(
        taken: [
          for (final custom in _customGroups)
            if (custom.group != null) ...[custom.label, ?custom.backwards],
        ],
      ),
    );
    if (spelling == null) return;
    try {
      final file = await GroupLibrary.newFile(library, spelling.label);
      await GroupLibrary.save(file, group, spelling);
    } on FileSystemException catch (error) {
      final reason = reasonOf(error);
      _showMessage('Couldn\'t save the group: $reason');
      return;
    }
    await _scanGroups();
  }

  /// A folder that can't be read, such as a network drive that's offline,
  /// shows no custom templates rather than an error each time the window
  /// gets the focus; Library… in the Settings panel says why.
  Future<void> _scanTemplates() async {
    final library = _libraryFolder;
    List<TemplateSection> sections;
    try {
      sections = library == null
          ? const []
          : await _templateLibrary.scan(library);
    } on FileSystemException {
      sections = const [];
    }
    if (!mounted) return;
    setState(() => _customSections = sections);
    _libraryRead.value++;
  }

  /// The saved frames File → Add Frame offers; a folder that can't be read
  /// gives none.
  Future<void> _scanFrames() async {
    final library = _libraryFolder;
    List<SavedFrame> frames;
    try {
      frames = library == null ? const [] : await _frameLibrary.scan(library);
    } on FileSystemException {
      frames = const [];
    }
    if (!mounted) return;
    setState(() => _savedFrames = frames);
    _libraryRead.value++;
  }

  void _addCustomTemplate(CustomTemplate template) {
    final document = template.document;
    if (document == null) {
      _showMessage('Couldn\'t place ${template.name}: ${template.error}');
      return;
    }
    final page = _editor.visiblePage;
    if (page == null) return;
    setState(
      () => _editor.addTemplateAt(
        document,
        (page.topLeft + page.bottomRight) * 0.5,
      ),
    );
    _showSelection();
    unawaited(_takeInGroupsOf(document));
  }

  /// A template placed in any way, clicked, dragged or by a number key,
  /// takes in the custom groups it carries, as opening or pasting a
  /// drawing does: unknown ones are added, and one that means something
  /// else here becomes the drawing's own, with Choose… in its warning.
  Future<void> _takeInGroupsOf(Document document) async {
    for (final section in _customSections) {
      for (final template in section.templates) {
        if (identical(template.document, document)) {
          await _takeInGroups(template.definitions, template.fileName);
          return;
        }
      }
    }
  }

  /// A group clicked in the panel's Groups tab labels the selected atoms,
  /// as an element key does, or else goes on its own where there's room.
  void _addGroup(String label) {
    if (_editor.setSelectedElement(label)) {
      setState(() {});
      return;
    }
    final page = _editor.visiblePage;
    if (page == null) return;
    final middle = (page.topLeft + page.bottomRight) * 0.5;
    if (!_editor.placeLabel(label, middle, findRoom: true)) return;
    setState(() {});
    _showSelection();
  }

  Future<void> _openTemplatesFolder() => _openFolder(_templatesFolder);

  /// Makes [folder] if it's missing, as Templates and Groups are only made
  /// when something is saved in them.
  Future<void> _openFolder(Directory? folder) async {
    if (folder == null) {
      _showMessage('ChemKova keeps no library on this system yet.');
      return;
    }
    var opened = false;
    try {
      await folder.create(recursive: true);
      opened = await launchUrl(
        Uri.directory(folder.path, windows: Platform.isWindows),
      );
    } on FileSystemException {
      opened = false;
    } on PlatformException {
      opened = false;
    }
    if (!opened) _showMessage('Couldn\'t open ${folder.path}.');
  }

  /// The section Save as Template… saved in last, which it offers again,
  /// null for Custom.
  String? _lastTemplateSubfolder;

  /// Saves the drawing, or with [selection] the selection, as a template in
  /// the library, asking for its name and section, and opens that section
  /// in the panel if it's closed, so the template shows there.
  Future<void> _saveAsTemplate({required bool selection}) async {
    final document = selection ? _editor.selectedPart : _editor.document;
    final library = _libraryFolder;
    if (document == null || document.isEmpty) return;
    if (library == null) {
      _showMessage('ChemKova keeps no library on this system yet.');
      return;
    }
    List<String> subfolders;
    try {
      subfolders = await TemplateLibrary.subfolders(library);
    } on FileSystemException {
      subfolders = const [];
    }
    if (!mounted) return;
    final hasName = _path != null || _importedFrom != null;
    final place = await showDialog<TemplatePlace>(
      context: context,
      builder: (context) => TemplatePlaceDialog(
        title: 'Save as Template',
        action: 'Save',
        place: (
          name: selection || !hasName ? '' : _baseName,
          subfolder: _lastTemplateSubfolder,
        ),
        subfolders: subfolders,
      ),
    );
    if (place == null) return;
    final file = TemplateLibrary.fileFor(library, place.subfolder, place.name);
    try {
      if (await file.exists() && !await _confirmReplacingTemplate(place)) {
        return;
      }
      await TemplateLibrary.save(file, document);
    } on FileSystemException catch (error) {
      final reason = reasonOf(error);
      _showMessage('Couldn\'t save the template: $reason');
      return;
    }
    _lastTemplateSubfolder = place.subfolder;
    final section = switch (place.subfolder) {
      final subfolder? => 'custom/$subfolder',
      null => 'custom',
    };
    if (_settings.closedTemplateSections.contains(section)) {
      await _toggleTemplateSection(section);
    }
    await _scanTemplates();
  }

  Future<bool> _confirmReplacingTemplate(TemplatePlace place) {
    final section = switch (place.subfolder) {
      final subfolder? => '$subfolder – Custom',
      null => 'Custom',
    };
    return _confirmReplacing(
      place.name,
      '$section already has a template called ${place.name}.',
    );
  }

  /// Saves [frame]'s size, margins, cutting edge and unit in the library's
  /// Frames folder under a name it asks for, so File → Add Frame offers it
  /// in every window, asking before replacing a saved frame of that name.
  Future<void> _saveAsPreset(Frame frame) async {
    final library = _libraryFolder;
    if (library == null) return;
    final place = await showDialog<TemplatePlace>(
      context: context,
      builder: (context) => TemplatePlaceDialog(
        title: 'Save as Preset',
        action: 'Save',
        place: (name: frame.name ?? '', subfolder: null),
      ),
    );
    if (place == null) return;
    final file = FrameLibrary.fileFor(library, place.name);
    try {
      if (await file.exists() &&
          !await _confirmReplacing(
            place.name,
            'The library already has a frame called ${place.name}.',
          )) {
        return;
      }
      await FrameLibrary.save(file, FramePresets.of(frame, name: place.name));
    } on FileSystemException catch (error) {
      final reason = reasonOf(error);
      _showMessage('Couldn\'t save the frame: $reason');
      return;
    }
    await _scanFrames();
  }

  Future<bool> _confirmReplacing(String name, String reason) async {
    final replace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: CopyableArea(child: Text('Replace $name?')),
        content: CopyableArea(child: Text(reason)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    return replace ?? false;
  }

  /// Settings → Library…: where templates are read from, with a way to
  /// choose another folder, such as a network drive a team shares, and the
  /// templates to tidy up.
  Future<void> _showLibraryDialog() async {
    await _reloadSettings();
    final view = await _libraryView();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => LibraryDialog(
        view: view,
        canChangeFolder: widget.defaultLibraryFolder != null,
        keyFor: _keyForTemplate,
        groupKeyFor: _keyForGroup,
        onChangeFolder: _changeLibraryFolder,
        onUseDefaultFolder: () async {
          await _changeSettings(_settings.withLibraryFolder(null));
          return _libraryView();
        },
        onTemplateMoved: (oldPath, newPath) async {
          await _templateMoved(oldPath, newPath);
          return _libraryView();
        },
        onGroupChanged: (group, spelling) async {
          await _groupChanged(group, spelling);
          return _libraryView();
        },
        onFrameChanged: _libraryView,
        onOpenFolder: _openFolder,
        addGroupsFromDrawings: _settings.addGroupsFromDrawings,
        onAddGroupsFromDrawingsChanged: (add) =>
            _changeSettings(_settings.copyWith(addGroupsFromDrawings: add)),
        libraryRead: _libraryRead,
        shownLibrary: _shownLibrary,
      ),
    );
    // Groups added from drawings are marked new until shown here once.
    try {
      await GroupLibrary.markSeen(view.groups);
    } on FileSystemException {
      return;
    }
    await _scanGroups();
  }

  Future<LibraryView> _libraryView() async {
    await _scanLibrary();
    return _shownLibrary();
  }

  /// The library as last read, as the panel shows it.
  Future<LibraryView> _shownLibrary() async {
    return (
      library: _libraryFolder,
      usesDefault: _settings.libraryFolder == null,
      readable: await _libraryReadable(),
      sections: _customSections,
      groups: _customGroups,
      frames: _savedFrames,
    );
  }

  /// Opens a native dialog, such as a file dialog, which is a window of its
  /// own, so recordings don't show it: the take leaves out the time it's
  /// open, and presentation mode shows what [said] makes of its answer,
  /// such as ('Opened', 'aspirin.chemkova'), or nothing when cancelled.
  Future<T> _nativeDialog<T>(
    Future<T> Function() open,
    (String, String)? Function(T answer) said,
  ) async {
    final recorder = _recorder;
    final answer = recorder == null
        ? await open()
        : await recorder.pauseFor(open);
    if (said(answer) case (final done, final chosen)?) {
      _presentation?.dialogDone(done, chosen);
    }
    return answer;
  }

  /// Cancelling the choice keeps the folder.
  Future<LibraryView> _changeLibraryFolder() async {
    final folder = await _nativeDialog(
      () => getDirectoryPath(
        initialDirectory: _libraryFolder?.path,
        confirmButtonText: 'Use as Library',
      ),
      (folder) => folder == null ? null : ('Library', _nameOf(folder)),
    );
    if (folder != null) {
      final library = await TemplateLibrary.libraryFor(Directory(folder));
      await _changeSettings(
        _settings.withLibraryFolder(
          library.path == widget.defaultLibraryFolder?.path
              ? null
              : library.path,
        ),
      );
    }
    return _libraryView();
  }

  int? _keyForTemplate(String pathInTemplates) {
    final id = customTemplateId(pathInTemplates);
    for (final key in numberKeyOrder) {
      if (_settings.canvasKeys[key] == id) return key;
    }
    return null;
  }

  int? _keyForGroup(CustomGroup group) {
    for (final key in numberKeyOrder) {
      final label = _settings.atomKeys[key];
      if (label == group.label || label == group.backwards) return key;
    }
    return null;
  }

  /// Number keys over an atom follow a group the Library gave another
  /// label, and write nothing once it's deleted, for [spelling] null.
  Future<void> _groupChanged(CustomGroup group, GroupSpelling? spelling) async {
    await _reloadSettings();
    final keys = _settings.atomKeys;
    bool wasGroup(String label) =>
        label == group.label || label == group.backwards;
    if (!keys.values.any(wasGroup)) return;
    await _changeSettings(
      _settings.copyWith(
        atomKeys: {
          for (final MapEntry(:key, :value) in keys.entries)
            if (!wasGroup(value))
              key: value
            else if (spelling != null)
              key: spelling.label,
        },
      ),
    );
  }

  /// Number keys follow a template the Library renamed or moved, and place
  /// nothing once it's deleted, for [newPath] null.
  Future<void> _templateMoved(String oldPath, String? newPath) async {
    await _reloadSettings();
    final oldId = customTemplateId(oldPath);
    final keys = _settings.canvasKeys;
    if (keys.containsValue(oldId)) {
      await _changeSettings(
        _settings.copyWith(
          canvasKeys: {
            for (final MapEntry(:key, :value) in keys.entries)
              if (value != oldId)
                key: value
              else if (newPath != null)
                key: customTemplateId(newPath),
          },
        ),
      );
    }
  }

  /// A folder that doesn't exist yet counts as readable, as it's made when
  /// opened.
  Future<bool> _libraryReadable() async {
    final library = _libraryFolder;
    if (library == null || !await library.exists()) return true;
    return _canList(library);
  }

  static Future<bool> _canList(Directory folder) async {
    try {
      await folder.list().isEmpty;
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _setAskAboutUnsavedChangesWhenClosing(bool ask) =>
      _changeSettings(
        _settings.copyWith(askAboutUnsavedChangesWhenClosing: ask),
      );

  Future<void> _setWhiteExportBackground(bool white) =>
      _changeSettings(_settings.copyWith(whiteExportBackground: white));

  Future<void> _setExportOnlyFrames(bool onlyFrames) =>
      _changeSettings(_settings.copyWith(exportOnlyFrames: onlyFrames));

  /// Where image exports cut, a box per frame in reading order, or null for
  /// the whole drawing: while Only frames is off, or there's no frame.
  List<PageBox>? get _exportCuts {
    if (!_settings.exportOnlyFrames) return null;
    final cuts = frameCutBoxes(_editor.document);
    return cuts.isEmpty ? null : cuts;
  }

  Future<void> _setShowWarnings(bool on) =>
      _changeSettings(_settings.copyWith(showWarnings: on));

  Future<void> _setExportWarningsOnCanvas(bool on) =>
      _changeSettings(_settings.copyWith(exportWarningsOnCanvas: on));

  Future<void> _setCircledCharges(bool circled) =>
      _changeSettings(_settings.copyWith(circledCharges: circled));

  Future<void> _setDashedDelocalisation(bool dashed) =>
      _changeSettings(_settings.copyWith(dashedDelocalisation: dashed));

  Future<void> _setElectronPairLines(bool lines) =>
      _changeSettings(_settings.copyWith(electronPairLines: lines));

  Future<void> _setBondEnds(BondEnds ends) =>
      _changeSettings(_settings.copyWith(bondEnds: ends));

  Future<void> _closeFontWarning() => _changeSettings(
    _settings.copyWith(closedFontWarning: widget.labelFontWarning?.fingerprint),
  );

  /// Unless it was closed for the same fonts.
  LabelFontWarning? get _shownFontWarning => switch (widget.labelFontWarning) {
    final warning? when warning.fingerprint != _settings.closedFontWarning =>
      warning,
    _ => null,
  };

  /// Shows the panel there, also when it was hidden.
  Future<void> _setTemplatesSide(PanelSide side) => _changeSettings(
    _settings.copyWith(templatesSide: side, templatesHidden: false),
  );

  Future<void> _hideTemplates(bool hidden) =>
      _changeSettings(_settings.copyWith(templatesHidden: hidden));

  Future<void> _toggleTemplateSection(String id) {
    final closed = {..._settings.closedTemplateSections};
    if (!closed.remove(id)) closed.add(id);
    return _changeSettings(_settings.copyWith(closedTemplateSections: closed));
  }

  /// Hourly, so a window left open for days still hears of a new version,
  /// and one that failed tries again; [NoticeChecker] asks the server at
  /// most once a day.
  static const _noticeCheckInterval = Duration(hours: 1);

  Future<void> _checkNotices() async {
    final checker = widget.noticeChecker;
    if (checker == null) return;
    await _reloadSettings();
    if (!mounted || !_settings.checkForNewVersions) return;
    final check = await checker.check();
    if (!mounted || !_settings.checkForNewVersions) return;
    setState(() {
      _notices = check.notices ?? _notices;
      _noticeFailure = check.failure;
    });
  }

  List<Notice> get _noticesForThisVersion =>
      _notices?.forVersion(Version.parse(appVersion)) ?? const [];

  /// Opening the bell's popup marks everything in it read.
  Future<void> _readNotices() async {
    await _reloadSettings();
    final ids = {for (final notice in _noticesForThisVersion) notice.id};
    if (_settings.readNotices.containsAll(ids)) return;
    await _changeSettings(
      _settings.copyWith(readNotices: {..._settings.readNotices, ...ids}),
    );
  }

  /// [Notices.decode] already left out other links; checked again here, as
  /// nothing else may be opened from a notice.
  Future<void> _openNoticeLink(Uri link) async {
    if (!isSafeLink(link)) return;
    await _openWebPage(link);
  }

  Future<void> _openWebPage(Uri link) async {
    var opened = false;
    try {
      opened = await launchUrl(link);
    } on PlatformException {
      opened = false;
    }
    if (!opened) _showMessage("Couldn't open $link in the browser.");
  }

  Future<void> _setCheckForNewVersions(bool check) async {
    if (!check) setState(() => _noticeFailure = null);
    await _changeSettings(_settings.copyWith(checkForNewVersions: check));
    if (check) await _checkNotices();
  }

  void _setPresenting(bool on) {
    if (on == (_presentation != null)) return;
    if (on) {
      final presentation = PresentationController();
      setState(() => _presentation = presentation);
      _recorder?.overButton.value = PointerHighlights(controller: presentation);
      return;
    }
    // Once the frame without it is built, so nothing listens any more.
    final presentation = _presentation!;
    setState(() => _presentation = null);
    _recorder?.overButton.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => presentation.dispose());
  }

  Future<void> _editPresentationCaption() async {
    final caption = await showDialog<PresentationCaption>(
      context: context,
      builder: (_) => PresentationCaptionDialog(caption: _presentationCaption),
    );
    if (caption == null || !mounted) return;
    setState(() => _presentationCaption = caption);
  }

  /// Not in tests, nor where there's no app folder to keep what was read.
  Widget? _noticeBell() {
    if (widget.noticeChecker == null) return null;
    return NoticeBell(
      notices: _noticesForThisVersion,
      unread: unreadNotices(_notices, _settings.readNotices).length,
      latestVersion: _notices?.latestVersion,
      failure: _noticeFailure,
      checking: _settings.checkForNewVersions,
      onOpened: _readNotices,
      onLinkOpened: _openNoticeLink,
      onOpenChanged: (open) => _menuOpen = open,
    );
  }

  Future<void> _changeSettings(Settings settings) async {
    _useSettings(settings);
    try {
      await widget.settingsStore?.save(settings);
    } on FileSystemException catch (error) {
      final reason = reasonOf(error);
      _showMessage(
        'Couldn\'t save the setting, so it only lasts until this window '
        'closes: $reason',
      );
    }
  }

  /// A key that acts on the drawing takes focus from a button clicked
  /// before it, as a key press would otherwise show that button's focus
  /// ring, as if the key had gone to it.
  bool _onKey(KeyEvent event) {
    final handled = _handleKey(event);
    if (handled && !_isTyping && !_menuOpen) {
      final focus = FocusManager.instance.primaryFocus;
      if (focus?.context?.findAncestorWidgetOfExactType<InkWell>() != null) {
        focus!.unfocus();
      }
    }
    return handled;
  }

  /// Handles shortcuts wherever keyboard focus is, because clicks on the
  /// canvas and closed menus or text fields can leave nothing focused, and
  /// shortcut widgets only see keys while something below them has focus.
  bool _handleKey(KeyEvent event) {
    // Esc ends a recording or its countdown, and does nothing else then,
    // such as closing a popup or a dialog the video shows.
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        (_recorder?.isUnderWay ?? false)) {
      if (event is KeyDownEvent) _recorder?.toggle();
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.shiftLeft ||
        event.logicalKey == LogicalKeyboardKey.shiftRight) {
      // Shows a dragged selection with or without snapping at once, without
      // waiting for the pointer to move.
      final snaps = !HardwareKeyboard.instance.isShiftPressed;
      if (_editor.snaps != snaps) setState(() => _editor.snaps = snaps);
      return false;
    }
    if (_nudges[event.logicalKey] case final offset?
        when event is! KeyUpEvent &&
            !_isTyping &&
            !_menuOpen &&
            ModalRoute.of(context)?.isCurrent != false) {
      if (_editor.nudgeSelection(offset)) {
        setState(() {});
        return true;
      }
      if (_canvasKey.currentState case final canvas?) {
        canvas.panView(offset);
        return true;
      }
    }
    if (event is KeyUpEvent &&
        (event.logicalKey == LogicalKeyboardKey.delete ||
            event.logicalKey == LogicalKeyboardKey.backspace)) {
      _editor.stopRubbing();
    }
    if (event is! KeyDownEvent) return false;
    // Also over a dialog, as recordings show dialogs too.
    if (_recordShortcut.accepts(event, HardwareKeyboard.instance)) {
      _recorder?.toggle();
      return true;
    }
    // Dialogs on top, such as "Save changes first?", pause shortcuts.
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    if (!_isTyping && !_menuOpen) _canvasKey.currentState?.refreshHover();
    for (final MapEntry(key: activator, value: action) in _shortcuts.entries) {
      if (_textEditingShortcuts.contains(activator) && _isTyping) continue;
      if (activator.accepts(event, HardwareKeyboard.instance)) {
        action();
        return true;
      }
    }
    if (event.logicalKey == LogicalKeyboardKey.escape && !_isTyping) {
      // Drops what's being dragged, such as a bond or a moved selection,
      // leaving the drawing as it was, and otherwise the selection, and
      // shows the warnings that wait either way.
      final settled = _editor.holdsWarnings;
      _editor.settleWarnings();
      if (_editor.hasPress) {
        setState(_editor.cancel);
        return true;
      }
      if (_editor.clearSelection() || settled) {
        setState(() {});
        return true;
      }
    }

    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyUpEvent &&
        isPrimaryModifierPressed &&
        !keyboard.isAltPressed &&
        !_isTyping &&
        !_menuOpen) {
      // + and − by the character they type, so Ctrl and + works on every
      // keyboard layout, with or without the number pad.
      final canvas = _canvasKey.currentState;
      if (_zoomInKeys.contains(event.logicalKey) && canvas != null) {
        canvas.zoomIn(aroundPointer: true);
        return true;
      }
      if (_zoomOutKeys.contains(event.logicalKey) && canvas != null) {
        canvas.zoomOut(aroundPointer: true);
        return true;
      }
    }
    if (!_isDrawingKey) return false;
    // A over a bond, electron pair, radical, charge or atom starts a
    // mechanism arrow there, unless it's the second letter of a label, as
    // in Na. Over an atom it may still be the first letter of Al or Ar, so
    // the arrow waits for the second letter as long as letters wait for
    // each other, and comes once none has made the A a label.
    if (event.logicalKey == LogicalKeyboardKey.keyA &&
        _combinedLabel(_elementLabel, _typedLetter, event) == null) {
      // A second A over where the electrons go anchors the open arrow's
      // head there, at once even over an atom, as the arrow is what's
      // meant.
      if (_editor.anchorOpenArrowAtPointer()) {
        _forgetElementKey();
        setState(() {});
        return true;
      }
      if (_editor.hoveredAtomId case final atomId?) {
        _forgetElementKey();
        _typedLetter = _letter(event);
        _arrowAtomId = atomId;
        _elementKeyTimer = Timer(_elementKeyPause, () {
          final atomId = _arrowAtomId;
          _forgetElementKey();
          if (atomId != null &&
              _editor.addMechanismArrowFrom(ArrowPart.atom(atomId))) {
            setState(() {});
          }
        });
        return true;
      }
      if (_editor.addMechanismArrowAtPointer()) {
        _forgetElementKey();
        setState(() {});
        return true;
      }
    }
    if (_onElementKey(event)) return true;
    if (_chargeChange(event) case final change?) {
      if ((_canvasKey.currentState?.changeEditedCharge(change) ?? false) ||
          _editor.changeHoveredCharge(change) ||
          (change > 0
              ? _editor.placePlusAtPointer()
              : _editor.placeMinusAtPointer())) {
        setState(() {});
        return true;
      }
    }
    // Whichever key types a colon on the keyboard's layout, as for + and −.
    if (event.character == ':' && _editor.addHoveredElectronPair()) {
      setState(() {});
      return true;
    }
    if (event.character == '.' && _editor.addHoveredRadical()) {
      setState(() {});
      return true;
    }
    if (_digit(event) case final digit?) {
      if (_typeOnNumber(digit) || _placeForNumberKey(digit)) {
        setState(() {});
        return true;
      }
    }
    // T starts a text at the pointer, or edits the text under it.
    if (event.logicalKey == LogicalKeyboardKey.keyT &&
        (_canvasKey.currentState?.startTextAtPointer() ?? false)) {
      return true;
    }
    // A places a reaction arrow, as the popup of empty canvas does.
    if (event.logicalKey == LogicalKeyboardKey.keyA &&
        _editor.placeArrowAtPointer()) {
      setState(() {});
      return true;
    }
    return false;
  }

  /// Whether a key without Ctrl, Alt or the Windows key goes to the drawing,
  /// rather than to a field or menu being typed in.
  bool get _isDrawingKey {
    final keyboard = HardwareKeyboard.instance;
    return !_isTyping &&
        !_menuOpen &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed &&
        ModalRoute.of(context)?.isCurrent != false;
  }

  /// Changes the selected atoms, or else the atom under the pointer, to the
  /// element of the event's key. A letter typed right after another on the
  /// same atoms makes one label of both instead, as the label field reads
  /// them, such as Br from B and R or Na from N and A, in the same undo
  /// step ([keyedLabel]). Other letters, such as the T of Ti, change
  /// nothing until the second; T, which starts a text, waits only over an
  /// atom, and so does A, which starts a mechanism arrow at the atom once
  /// the pause has passed without a second letter making a label, as in Al.
  bool _onElementKey(KeyEvent event) {
    final previous = _elementLabel;
    final typed = _typedLetter;
    final arrowAtomId = _arrowAtomId;
    _forgetElementKey();
    if (_combinedLabel(previous, typed, event) case final label?) {
      // The A of Al was waiting to start an arrow at the atom; the label
      // was meant, so it starts none.
      final applied = previous != null
          ? _editor.combineElement(label)
          : _editor.setSelectedElement(label) ||
                _editor.setHoveredElement(label) ||
                (arrowAtomId != null &&
                    _editor.setElementOf(arrowAtomId, label));
      if (applied) {
        _rememberElementKey(label, null);
        setState(() {});
        return true;
      }
    }
    final letter = _letter(event);
    final symbol = _elementKeys[event.logicalKey];
    if (symbol == null) {
      final placesItem =
          event.logicalKey == LogicalKeyboardKey.keyT ||
          event.logicalKey == LogicalKeyboardKey.keyA;
      if (letter == null ||
          !(placesItem ? _editor.isOverAtom : _editor.hasElementTarget)) {
        return false;
      }
      _rememberElementKey(null, letter);
      return true;
    }
    // A selection wins over the atom under the pointer, which may be
    // outside it.
    if (!_editor.setSelectedElement(symbol) &&
        !_editor.setHoveredElement(symbol)) {
      return false;
    }
    _rememberElementKey(symbol, letter);
    setState(() {});
    return true;
  }

  void _rememberElementKey(String? label, String? letter) {
    _elementLabel = label;
    _typedLetter = letter;
    _elementKeyTimer = Timer(_elementKeyPause, _forgetElementKey);
  }

  void _forgetElementKey() {
    _elementLabel = null;
    _typedLetter = null;
    _arrowAtomId = null;
    _elementKeyTimer?.cancel();
  }

  /// The label that the key of [event] makes after the label [previous]
  /// and the letter [typed], typed just before, if any: the two letters as
  /// [keyedLabel] reads them, or for R a digit from 1 to 9 for R¹ to R⁹,
  /// which wins over the ring that digit places, or an apostrophe for R′,
  /// and another for R″.
  static String? _combinedLabel(
    String? previous,
    String? typed,
    KeyEvent event,
  ) {
    if (typed != null) {
      if (_letter(event) case final letter?) {
        if (keyedLabel(typed, letter) case final label?) return label;
      }
    }
    if (previous == 'R') {
      if (_digit(event) case final digit? when digit > 0) return 'R^$digit';
    }
    if ((previous == 'R' || previous == "R'") && event.character == "'") {
      return "$previous'";
    }
    return null;
  }

  /// The letter the key of [event] types, in lower case, or null for any
  /// other key.
  static String? _letter(KeyEvent event) {
    final character = event.character;
    if (character == null || !_letterPattern.hasMatch(character)) return null;
    return character.toLowerCase();
  }

  static final _letterPattern = RegExp(r'^[A-Za-z]$');

  /// The label the element key pressed last made, or null when it was a
  /// letter that changed nothing, until [_elementKeyPause] has passed.
  String? _elementLabel;

  /// The letter the key pressed last typed, until [_elementKeyPause] has
  /// passed, or null after a combined label, which doesn't combine again.
  String? _typedLetter;

  /// The atom A was pressed over, where a mechanism arrow starts once
  /// [_elementKeyPause] has passed without a second letter making the A a
  /// label such as Al.
  int? _arrowAtomId;
  Timer? _elementKeyTimer;

  /// How long after a letter key a second one still joins it.
  static const _elementKeyPause = Duration(milliseconds: 500);

  /// The arrow keys move the selection by a point on the page, or the view
  /// while nothing is selected, and repeat while held.
  static final _nudges = {
    LogicalKeyboardKey.arrowLeft: const Point2(-1, 0),
    LogicalKeyboardKey.arrowRight: const Point2(1, 0),
    LogicalKeyboardKey.arrowUp: const Point2(0, -1),
    LogicalKeyboardKey.arrowDown: const Point2(0, 1),
  };

  /// + and − change the charge of the atom or bracket under the pointer, or
  /// of the bracket whose popup is open, whichever key
  /// types them on the keyboard's layout, and on the number pad.
  static int? _chargeChange(KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.numpadAdd) return 1;
    if (event.logicalKey == LogicalKeyboardKey.numpadSubtract) return -1;
    return switch (event.character) {
      '+' => 1,
      '-' || '−' => -1,
      _ => null,
    };
  }

  /// Retypes the compound number under the pointer as [digit], or adds it
  /// to the digits typed on it within [_numberKeyPause] before. Returns
  /// whether the pointer was over a number.
  bool _typeOnNumber(int digit) {
    final continues = _numberKeyTimer?.isActive ?? false;
    _numberKeyTimer?.cancel();
    if (!_editor.typeOnHoveredNumber(digit, continues: continues)) {
      return false;
    }
    _numberKeyTimer = Timer(_numberKeyPause, () {});
    return true;
  }

  Timer? _numberKeyTimer;

  /// How long after a digit on a compound number the next one still adds
  /// to it, longer than [_elementKeyPause], as nothing else waits on it.
  static const _numberKeyPause = Duration(seconds: 1);

  /// 3 to 8 place a ring of that size: whatever key types the digit on the
  /// keyboard's layout, such as Shift+3 on French keyboards, or the digit
  /// key itself, or the number pad.
  /// Over an atom, writes the group chosen for [digit] as its label, as
  /// typing it would; elsewhere, places the template chosen for it at the
  /// pointer. Returns whether it did either.
  bool _placeForNumberKey(int digit) {
    if (_editor.isOverAtom) {
      final label = _settings.atomKeys[digit];
      return label != null && _editor.setHoveredElement(label);
    }
    final id = _settings.canvasKeys[digit];
    if (id == null) return false;
    if (ringTemplateOf(id) case final ring?) {
      return _editor.placeRingTemplateAtPointer(ring);
    }
    if (customTemplatePath(id) case final path?) {
      final document = TemplateLibrary.find(_customSections, path)?.document;
      if (document == null || !_editor.placeTemplateAtPointer(document)) {
        return false;
      }
      unawaited(_takeInGroupsOf(document));
      return true;
    }
    return false;
  }

  Future<void> _showNumberKeysDialog() async {
    await _reloadSettings();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => NumberKeysDialog(
        canvasKeys: _settings.canvasKeys,
        atomKeys: _settings.atomKeys,
        customSections: _customSections,
        customGroups: [
          for (final custom in _customGroups)
            if (custom.group != null) custom.label,
        ],
        onChanged: (canvasKeys, atomKeys) => _changeSettings(
          _settings.copyWith(canvasKeys: canvasKeys, atomKeys: atomKeys),
        ),
      ),
    );
  }

  /// The digit whatever key types it on the keyboard's layout, or the digit
  /// key itself, or the number pad.
  static int? _digit(KeyEvent event) =>
      switch (_digitKeys.indexOf(event.logicalKey)) {
        -1 => int.tryParse(event.character ?? ''),
        final index => index % 10,
      };

  static final _digitKeys = [
    LogicalKeyboardKey.digit0,
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
    LogicalKeyboardKey.numpad0,
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
    LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6,
    LogicalKeyboardKey.numpad7,
    LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];

  void _addRing(RingTemplate template) {
    final page = _editor.visiblePage;
    if (page == null) return;
    setState(
      () =>
          _editor.addRingAt(template, (page.topLeft + page.bottomRight) * 0.5),
    );
    _showSelection();
  }

  /// Brings what was just placed without a position into view, as it goes
  /// right of the drawing when there's no room in view.
  void _showSelection() {
    if (_editor.selectionBounds case final box?) {
      _canvasKey.currentState?.bringIntoView(box);
    }
  }

  void _undo() => setState(_editor.undo);

  void _redo() => setState(_editor.redo);

  void _selectAll() => setState(_editor.selectAll);

  /// Returns whether the selection is on the clipboard.
  Future<bool> _copy() async {
    setState(_editor.settleWarnings);
    final part = _editor.selectedPart;
    if (part == null) return false;
    try {
      await copyPart(
        part,
        circledCharges: _settings.circledCharges,
        dashedDelocalisation: _settings.dashedDelocalisation,
        electronPairLines: _settings.electronPairLines,
        whiteBackground: _settings.whiteExportBackground,
      );
      return true;
    } on PlatformException catch (error) {
      _showMessage('Couldn\'t copy: ${error.message}');
      return false;
    }
  }

  /// Deletes the selection only once it's on the clipboard, so a failed
  /// copy loses nothing.
  Future<void> _cut() async {
    if (await _copy()) setState(() => _editor.deleteSelection());
  }

  /// [at] is where the canvas's popup was opened; without it, the copy goes
  /// to the pointer, or where a ring chosen without a place does.
  Future<void> _paste([Point2? at]) async {
    final ({Document part, List<GroupDefinition> definitions})? read;
    try {
      read = await readCopiedPart();
    } on FormatException catch (error) {
      _showMessage('Couldn\'t paste the drawing: ${error.message}');
      return;
    }
    final copied = read;
    if (copied == null || !mounted) return;
    await _takeInGroups(copied.definitions, 'a pasted drawing');
    if (!mounted) return;
    setState(() => _editor.paste(copied.part, at: at));
    _showSelection();
  }

  void _deleteHovered() {
    _editor.startRubbing();
    if (_canvasKey.currentState?.deleteEdited() ?? false) return;
    if (_editor.deleteHovered()) setState(() {});
  }

  void _setWarningDisplay(WarningDisplay display) {
    setState(() => _warningDisplay = display);
  }

  /// From the panel's Turn off and Turn on, which start it again from its
  /// first warning.
  Future<void> _setShownFromPanel(Settings settings) {
    setState(() => _warningDisplay = WarningDisplay.compact);
    return _changeSettings(settings);
  }

  /// Every edit creates a new immutable document, so any change since the last
  /// save shows up as a different object.
  bool get _hasUnsavedChanges => !identical(_editor.document, _savedDocument);

  /// A drawing that was never saved or opened has no name or file, so
  /// it's not given one that could pass for a file.
  String get _fileName => switch ((_path, _importedFrom)) {
    (final path?, _) => _nameOf(path),
    (null, final imported?) => '$imported (imported, not saved)',
    (null, null) => 'New drawing',
  };

  String get _unsavedMessage => _path == null && _importedFrom == null
      ? 'The new drawing hasn\'t been saved.'
      : '$_fileName has changes that haven\'t been saved.';

  void _show(
    Document document, {
    String? path,
    String? importedFrom,
    required String baseName,
  }) {
    setState(() {
      _editor.load(document);
      _savedDocument = document;
      _path = path;
      _importedFrom = importedFrom;
      _baseName = baseName;
    });
  }

  Future<void> _new() async {
    if (!await _saveOrDiscardFirst()) return;
    useDrawingGroups(const []);
    _show(Document(), baseName: 'Untitled');
    setState(() => _editor.view = const CanvasView());
  }

  Future<void> _newWindow() async {
    try {
      await startAnotherWindow();
    } on ProcessException catch (error) {
      _showMessage('Couldn\'t open another window: ${error.message}');
    }
  }

  Future<void> _open() async {
    final file = await _nativeDialog(
      () => openFile(acceptedTypeGroups: _openTypes),
      (file) => file == null ? null : ('Opened', file.name),
    );
    if (file == null) return;
    final format = FileFormat.forPath(file.path);
    if (format == null) {
      _showMessage('ChemKova can\'t open ${file.name}.');
      return;
    }
    try {
      final text = textOf(await file.readAsBytes());
      final document = format.read(text, widthOf: DrawingPainter.spanWidth);
      // Asked only now, as there's nothing to decide for a file that
      // wasn't chosen or can't be opened.
      if (!mounted || !await _saveOrDiscardFirst()) return;
      await _takeInGroups(
        format == FileFormat.chemkova
            ? readChemKovaGroupDefinitions(text)
            : const [],
        file.name,
        replacing: true,
      );
      if (!mounted) return;
      _show(
        document,
        path: format == FileFormat.chemkova ? file.path : null,
        importedFrom: format == FileFormat.chemkova ? null : file.name,
        baseName: _withoutExtension(file.name),
      );
      _canvasKey.currentState?.fitDrawing();
    } on FormatException catch (error) {
      _showMessage('Couldn\'t open ${file.name}: ${error.message}');
    } on FileSystemException catch (error) {
      _showMessage('Couldn\'t open ${file.name}: ${reasonOf(error)}');
    }
  }

  /// Whether the drawing was saved, rather than cancelled or failed.
  Future<bool> _save() async {
    setState(_editor.settleWarnings);
    final path = _path;
    if (path == null) return _saveAs();
    return _saveTo(path);
  }

  Future<bool> _saveAs() async {
    setState(_editor.settleWarnings);
    final path = await _askForPath(
      FileFormat.chemkova.label,
      FileFormat.chemkova.extension,
      'Save',
    );
    return path != null && await _saveTo(path);
  }

  Future<bool> _saveTo(String path) async {
    final document = _editor.document;
    if (!await _write(path, FileFormat.chemkova.write(document))) {
      return false;
    }
    if (!mounted) return true;
    setState(() {
      _path = path;
      _importedFrom = null;
      _baseName = _withoutExtension(_nameOf(path));
      _savedDocument = document;
    });
    return true;
  }

  void _showHelp() =>
      showDialog<void>(context: context, builder: (_) => const HelpDialog());

  Future<void> _reportProblem() async {
    final link = problemReportUrl(
      version: versionWithNote(debug: kDebugMode),
      system: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    );
    var opened = false;
    try {
      opened = await launchUrl(link);
    } on PlatformException {
      opened = false;
    }
    if (!opened) {
      _showMessage(
        "Couldn't open the browser. Please report the problem at "
        'chemkova.com/roadmap.',
      );
    }
  }

  /// Copies or writes the drawing in another format. The drawing keeps its
  /// own file and unsaved changes, because exports can lose information.
  /// Each option says what it's for first, and then what exactly it makes,
  /// for people who want to know.
  Future<void> _exportAs() async {
    setState(_editor.settleWarnings);
    // Another window may have changed the background since.
    await _reloadSettings();
    final fonts = await exportFonts();
    if (!mounted) return;
    final export = await showDialog<Future<void> Function()>(
      context: context,
      builder: (context) => _ExportDialog(
        footer: _ExportToggles(
          white: _settings.whiteExportBackground,
          onWhiteChanged: _setWhiteExportBackground,
          onlyFrames: _settings.exportOnlyFrames,
          hasFrames: _editor.document.frames.isNotEmpty,
          onOnlyFramesChanged: _setExportOnlyFrames,
        ),
        children: [
          const _ExportSection('For documents and slides'),
          if ([
                ?widget.labelFontWarning?.message,
                ?pdfWarning(
                  _editor.exportDrawing,
                  DrawingPainter.spanWidth,
                  fonts: fonts,
                ),
              ]
              case final warnings when warnings.isNotEmpty)
            _ExportWarnings(warnings),
          _ExportOption(
            icon: Icons.content_copy_outlined,
            title: 'Copy image',
            details: Platform.isMacOS
                ? 'Copies a vector image (PDF) and a 300 dpi PNG, for Pages, '
                      'Keynote, Word and similar programs.'
                : Platform.isLinux
                ? 'Copies a vector image (SVG) and a 300 dpi PNG, for '
                      'LibreOffice, Inkscape and similar programs.'
                : 'Copies a vector image (EMF), a 300 dpi PNG and a bitmap '
                      'on white, for Word, PowerPoint, Discord and similar '
                      'programs. Only frames: the first frame, reading '
                      'across the canvas.',
            onPressed: () => Navigator.pop(context, _copyImage),
          ),
          _ExportOption(
            icon: Icons.save_outlined,
            title: 'Save PDF…',
            details:
                'Saves one page the size of the drawing, in vectors at ACS '
                'sizes, with labels in Arial, embedded. For LaTeX, printing '
                'and documents. Only frames: a page per frame.',
            onPressed: () => Navigator.pop(context, _exportPdf),
          ),
          _ExportOption(
            icon: Icons.save_outlined,
            title: 'Save SVG image…',
            details:
                'Saves a vector image at ACS sizes, with labels as text in '
                'Arial. For websites, Inkscape and documents. Only frames: '
                'a numbered file per frame.',
            onPressed: () => Navigator.pop(context, _exportSvg),
          ),
          _ExportOption(
            icon: Icons.save_outlined,
            title: 'Save PNG image…',
            details:
                'Saves a ${pngDotsPerInch.round()} dpi picture, for '
                'websites, chats and programs that take neither PDF nor '
                'SVG. Only frames: a numbered file per frame.',
            onPressed: () => Navigator.pop(context, _exportPng),
          ),
          _ExportOption(
            icon: Icons.save_outlined,
            title: 'Save JPG image…',
            details:
                'Saves a ${pngDotsPerInch.round()} dpi picture, always on '
                'white, for forms and programs that take only JPG. PNG keeps '
                'lines sharper. Only frames: a numbered file per frame.',
            onPressed: () => Navigator.pop(context, _exportJpg),
          ),
          const _ExportSection('For chemistry programs and code'),
          if (_editor.exportWarnings case final warnings
              when warnings.isNotEmpty)
            _ExportWarnings(warnings),
          _ExportOption(
            icon: Icons.content_copy_outlined,
            title: 'Copy SMILES',
            details:
                'Copies the structure as one line of text, such as '
                'CC(=O)O, for Python and RDKit. Groups such as OMe go in as '
                'their atoms, other free-text labels as their element. Texts, '
                'arrows and brackets are left out.',
            onPressed: () => Navigator.pop(context, _copySmiles),
          ),
          _ExportOption(
            icon: Icons.save_outlined,
            title: 'Save molfile…',
            details:
                'Saves the structure with its 2D coordinates as an MDL '
                'V2000 molfile, for ChemDraw, ChemSketch and RDKit. Groups '
                'such as OMe go in as their atoms, other free-text labels '
                'as their element, R groups as R# atoms. Texts, arrows, '
                'brackets and R group definitions are left out.',
            onPressed: () =>
                Navigator.pop(context, () => _export(FileFormat.molfile)),
          ),
          if (_editor.legend.definitions.isNotEmpty)
            _ExportOption(
              icon: Icons.save_outlined,
              title: 'Save molfile with R groups…',
              details:
                  'Saves an MDL RGfile: the structure with its R groups as '
                  'R# atoms, then their definitions, for ChemDraw and '
                  'ChemAxon Marvin. RDKit can\'t read it. X and Ar with '
                  'definitions count as R groups.',
              onPressed: () => Navigator.pop(context, _exportRGroupMolfile),
            ),
        ],
      ),
    );
    await export?.call();
  }

  Future<void> _copyImage() async {
    try {
      await copyDrawingAsImage(
        _editor.exportDrawing,
        whiteBackground: _settings.whiteExportBackground,
        cutAt: _exportCuts?.first,
      );
    } on MissingPluginException {
      _showMessage('Copying images isn\'t available on this system yet.');
    } on PlatformException catch (error) {
      _showMessage('Couldn\'t copy the image: ${error.message}');
    }
  }

  /// Groups such as OMe go in as their atoms; other free-text labels go in
  /// as their element, as the warnings explain.
  Future<void> _copySmiles() async {
    try {
      await Clipboard.setData(
        ClipboardData(text: writeSmiles(_editor.expandedMolecule)),
      );
    } on PlatformException catch (error) {
      _showMessage('Couldn\'t copy SMILES: ${error.message}');
    } on StateError catch (error) {
      _showMessage('Couldn\'t copy SMILES: ${error.message}');
    }
  }

  Future<void> _export(FileFormat format) async {
    final path = await _askForPath(format.label, format.extension, 'Export');
    if (path == null) return;
    await _writeExport(
      path,
      () => format.write(_editor.document, widthOf: DrawingPainter.spanWidth),
    );
  }

  /// Writes what [contents] gives to [path], or says why the drawing
  /// can't be written in that format.
  Future<void> _writeExport(String path, String Function() contents) async {
    final String text;
    try {
      text = contents();
    } on StateError catch (error) {
      _showMessage('Couldn\'t write ${_nameOf(path)}: ${error.message}');
      return;
    }
    await _write(path, text);
  }

  Future<void> _exportRGroupMolfile() async {
    final format = FileFormat.molfile;
    final path = await _askForPath(format.label, format.extension, 'Export');
    if (path == null) return;
    await _writeExport(
      path,
      () => writeRGroupMolfile(_editor.document, DrawingPainter.spanWidth),
    );
  }

  /// The PDF takes every frame as a page, so it's one file either way.
  Future<void> _exportPdf() async {
    final path = await _askForPath(_pdfLabel, _pdfExtension, 'Export');
    if (path == null) return;
    final pdf = writePdf(
      _editor.exportDrawing,
      DrawingPainter.spanWidth,
      whiteBackground: _settings.whiteExportBackground,
      fonts: await exportFonts(),
      cutAt: _exportCuts,
    );
    await _writeBytes(path, pdf);
  }

  Future<void> _exportPng() async {
    final cuts = _exportCuts;
    final paths = await _askForPaths(_pngLabel, _pngExtension, cuts);
    if (paths == null) return;
    for (final (i, path) in paths.indexed) {
      final png = await writePng(
        _editor.exportDrawing,
        whiteBackground: _settings.whiteExportBackground,
        cutAt: cuts?[i],
      );
      if (!await _writeBytes(path, png)) return;
    }
  }

  Future<void> _exportJpg() async {
    final cuts = _exportCuts;
    final paths = await _askForPaths(
      _jpgLabel,
      _jpgExtension,
      cuts,
      otherExtensions: const ['jpeg'],
    );
    if (paths == null) return;
    for (final (i, path) in paths.indexed) {
      final jpg = await writeJpg(_editor.exportDrawing, cutAt: cuts?[i]);
      if (!await _writeBytes(path, jpg)) return;
    }
  }

  Future<void> _exportSvg() async {
    final cuts = _exportCuts;
    final paths = await _askForPaths(_svgLabel, _svgExtension, cuts);
    if (paths == null) return;
    final fonts = await exportFonts();
    for (final (i, path) in paths.indexed) {
      final svg = writeSvg(
        _editor.exportDrawing,
        DrawingPainter.spanWidth,
        whiteBackground: _settings.whiteExportBackground,
        fonts: fonts,
        cutAt: cuts?[i],
      );
      if (!await _write(path, svg)) return;
    }
  }

  /// The files an image export writes: one, at the path asked for, or with
  /// [cuts] for several frames one per frame, numbered before the
  /// extension, Scheme-1.png, Scheme-2.png, …, asking before replacing any
  /// of those, as the file dialog can't know they're meant. Null when the
  /// dialog was cancelled.
  Future<List<String>?> _askForPaths(
    String label,
    String extension,
    List<PageBox>? cuts, {
    List<String> otherExtensions = const [],
  }) async {
    String? suggested;
    while (true) {
      final path = await _askForPath(
        label,
        extension,
        'Export',
        otherExtensions: otherExtensions,
        suggestedName: suggested,
      );
      if (path == null) return null;
      if (cuts == null || cuts.length == 1) return [path];
      final paths = [
        for (var i = 1; i <= cuts.length; i++) _numberedPath(path, i),
      ];
      final existing = <String>[];
      for (final each in paths) {
        if (await existingFileName(each) case final name?) existing.add(name);
      }
      if (existing.isEmpty || !mounted) return paths;
      if (await _confirmReplacingFiles(existing)) return paths;
      suggested = _nameOf(path);
    }
  }

  /// [path] with -[number] before its extension.
  static String _numberedPath(String path, int number) {
    final dot = path.lastIndexOf('.');
    final slash = math.max(path.lastIndexOf('/'), path.lastIndexOf('\\'));
    return dot > slash
        ? '${path.substring(0, dot)}-$number${path.substring(dot)}'
        : '$path-$number';
  }

  /// Adds [extension] to a name typed without it, or without one of
  /// [otherExtensions], such as jpeg for jpg. The file dialog asks before
  /// replacing the file named, but a name typed without its extension, such
  /// as Untitled, names no file there, so ChemKova asks itself before
  /// replacing Untitled.pdf, and opens the dialog again for another name,
  /// as the dialog does.
  Future<String?> _askForPath(
    String label,
    String extension,
    String confirmText, {
    List<String> otherExtensions = const [],
    String? suggestedName,
  }) async {
    final extensions = [extension, ...otherExtensions];
    var suggested = suggestedName ?? '$_baseName.$extension';
    while (true) {
      bool named(String path) {
        final lower = path.toLowerCase();
        return extensions.any((each) => lower.endsWith('.$each'));
      }

      final location = await _nativeDialog(
        () => getSaveLocation(
          acceptedTypeGroups: [
            XTypeGroup(label: label, extensions: extensions),
          ],
          suggestedName: suggested,
          confirmButtonText: confirmText,
        ),
        (location) => location == null
            ? null
            : (
                confirmText == 'Save' ? 'Saved as' : 'Exported as',
                _nameOf(
                  named(location.path)
                      ? location.path
                      : '${location.path}.$extension',
                ),
              ),
      );
      if (location == null) return null;
      final typed = location.path;
      if (named(typed)) return typed;
      final path = '$typed.$extension';
      final existing = await existingFileName(path);
      if (existing == null || !mounted) return path;
      if (await _confirmReplacingFiles([existing])) return path;
      suggested = _nameOf(path);
    }
  }

  /// As the file dialog asks, for files it didn't know were meant.
  Future<bool> _confirmReplacingFiles(List<String> names) async {
    final listed = names.length == 1
        ? names.single
        : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
    final replace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: CopyableArea(child: Text('Replace $listed?')),
        content: CopyableArea(
          child: Text(
            names.length == 1
                ? '$listed already exists in this folder. Replacing it '
                      'overwrites what it holds.'
                : '$listed already exist in this folder. Replacing them '
                      'overwrites what they hold.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Choose Another Name'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    return replace ?? false;
  }

  /// Text goes in as UTF-8.
  Future<bool> _write(String path, String contents) =>
      _writeBytes(path, utf8.encode(contents));

  Future<bool> _writeBytes(String path, List<int> contents) async {
    try {
      await writeWhole(path, contents);
    } on FileSystemException catch (error) {
      _showMessage('Couldn\'t write ${_nameOf(path)}: ${reasonOf(error)}');
      return false;
    }
    try {
      await writtenWithChosenName(path);
    } on FileSystemException catch (error) {
      _showMessage(
        'Saved ${_nameOf(path)}, but under the name of the file it replaced, '
        'which couldn\'t be renamed: ${reasonOf(error)}',
      );
    }
    return true;
  }

  /// Before New or Open replaces a drawing with unsaved changes: Save,
  /// Don't Save or Cancel, as when closing. Returns whether to go on, which
  /// a cancelled or failed save doesn't.
  Future<bool> _saveOrDiscardFirst() async {
    if (!_hasUnsavedChanges) return true;
    final choice = await _askToSave('Save changes first?', _unsavedMessage);
    return switch (choice) {
      _UnsavedChoice.save => await _save(),
      _UnsavedChoice.discard => true,
      _UnsavedChoice.cancel || null => false,
    };
  }

  Future<void> _openLink(WarningLink link) async {
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(link.url));
    } on PlatformException {
      opened = false;
    }
    if (!opened) _showMessage("Couldn't open ${link.url} in the browser.");
  }

  /// The last custom frame's size, margins and unit, which Custom Frame…
  /// starts from again, for this window.
  FramePreset _lastCustomFrame = FramePresets.custom;

  /// Adds the frame; a custom one opens the Frame Size dialog on it at
  /// once, and Cancel takes it away again.
  void _addFrame(FramePreset preset) {
    final canvas = _canvasKey.currentState;
    if (canvas == null) return;
    if (!identical(preset, FramePresets.custom)) {
      canvas.addFrame(preset);
      return;
    }
    final before = _editor.document;
    final id = canvas.addFrame(_lastCustomFrame);
    _editFrameSize(id, addedOver: before);
  }

  /// Opens the Frame Size dialog on frame [frameId], showing every change
  /// on the canvas as it's made; OK keeps them as one undo step, Cancel
  /// puts the frame back, and takes it away when it was just added over
  /// [addedOver].
  Future<void> _editFrameSize(int frameId, {Document? addedOver}) async {
    final frame = _editor.document.frames[frameId];
    if (frame == null) return;
    _editor.startEditingFrame(frameId);
    final kept = await showFrameSizeDialog(
      context,
      frame: frame,
      onChanged: (frame) => setState(() => _editor.previewFrame(frame)),
      onSaveAsPreset: _libraryFolder == null ? null : _saveAsPreset,
    );
    if (!mounted) return;
    setState(() {
      if (kept != null) {
        _editor.finishPreview();
        if (addedOver != null) _lastCustomFrame = FramePresets.of(kept);
      } else {
        _editor.cancelPreview();
        if (addedOver != null) _editor.revertTo(addedOver);
      }
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: CopyableArea(child: Text(message))));
  }

  @override
  Widget build(BuildContext context) {
    _watchHeldWarnings();
    final unsaved = _hasUnsavedChanges ? '*' : '';
    return WindowTitle(
      title: '$unsaved$_fileName - ChemKova',
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              Positioned.fill(child: _editorBody(constraints)),
              if (_presentation case final presentation?)
                Positioned.fill(
                  child: PointerHighlights(controller: presentation),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _editorBody(BoxConstraints constraints) => Column(
    children: [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: _shortsMargin),
        child: _AppMenuBar(
          onNew: _new,
          onNewWindow: _newWindow,
          onOpen: _open,
          onSave: _save,
          onSaveAs: _saveAs,
          onSaveAsTemplate: _editor.document.isEmpty
              ? null
              : () => _saveAsTemplate(selection: false),
          onExportAs: _exportAs,
          onAddFrame: _addFrame,
          savedFrames: _savedFrames,
          askAboutUnsavedChangesWhenClosing:
              _settings.askAboutUnsavedChangesWhenClosing,
          onAskAboutUnsavedChangesWhenClosingChanged:
              _setAskAboutUnsavedChangesWhenClosing,
          presenting: _presentation != null,
          onPresentingChanged: _setPresenting,
          onEditPresentationCaption: _presentation == null
              ? null
              : _editPresentationCaption,
          presentationKeysPlace: _settings.presentationKeysPlace,
          onPresentationKeysPlaceChanged: (place) =>
              _changeSettings(_settings.copyWith(presentationKeysPlace: place)),
          recordingResolution: _settings.recordingResolution,
          onRecordingResolutionChanged: (resolution) => _changeSettings(
            _settings.copyWith(recordingResolution: resolution),
          ),
          recordingArea: _settings.recordingArea,
          onRecordingAreaChanged: (area) {
            _recordingFrameId = null;
            _changeSettings(_settings.copyWith(recordingArea: area));
          },
          recordingFrames: _recordingFrameChoices,
          recordingFrame: _recordingFrame,
          onRecordingFrameChosen: _chooseRecordingFrame,
          endCardOnShorts: _settings.endCardOnShorts,
          onEndCardOnShortsChanged: (on) =>
              _changeSettings(_settings.copyWith(endCardOnShorts: on)),
          checkForNewVersions: _settings.checkForNewVersions,
          onCheckForNewVersionsChanged: widget.noticeChecker == null
              ? null
              : _setCheckForNewVersions,
          noticeBell: _noticeBell(),
          onUndo: _editor.canUndo ? _undo : null,
          onRedo: _editor.canRedo ? _redo : null,
          warningsOn: _settings.showWarnings,
          onWarningsChanged: _setShowWarnings,
          exportWarningsOnCanvas: _settings.exportWarningsOnCanvas,
          onExportWarningsOnCanvasChanged: _setExportWarningsOnCanvas,
          templatesSide: _settings.templatesSide,
          onTemplatesSideChanged: _setTemplatesSide,
          templatesHidden: _settings.templatesHidden,
          onTemplatesHiddenChanged: _hideTemplates,
          circledCharges: _settings.circledCharges,
          onCircledChargesChanged: _setCircledCharges,
          dashedDelocalisation: _settings.dashedDelocalisation,
          onDashedDelocalisationChanged: _setDashedDelocalisation,
          electronPairLines: _settings.electronPairLines,
          onElectronPairLinesChanged: _setElectronPairLines,
          bondEnds: _settings.bondEnds,
          onBondEndsChanged: _setBondEnds,
          onSettingsMenuOpened: _reloadSettings,
          onLibrary: _showLibraryDialog,
          onNumberKeys: _showNumberKeysDialog,
          onHelp: _showHelp,
          onReportProblem: _reportProblem,
          onOpenWebPage: _openWebPage,
          onOpenChanged: (open) => _menuOpen = open,
        ),
      ),
      const Divider(height: 1),
      Expanded(child: _canvasWithTemplates()),
      // A very short window has no room for it next to the menu.
      if (_sessionError case final error?) _SessionErrorBar(error),
      if (constraints.maxHeight >= _minimumHeightForWarnings) ...[
        if (_shownFontWarning case final warning?)
          _FontWarningBar(warning.message, onClosed: _closeFontWarning),
        _WarningPanel(
          warnings: _editor.warnings,
          showWarnings: _settings.showWarnings,
          exportWarningsOnCanvas: _settings.exportWarningsOnCanvas,
          onShownChanged: ({drawing, exports}) => _setShownFromPanel(
            _settings.copyWith(
              showWarnings: drawing,
              exportWarningsOnCanvas: exports,
            ),
          ),
          onMenuOpenChanged: (open) => _menuOpen = open,
          display: _warningDisplay,
          onDisplayChanged: _setWarningDisplay,
          onLinkOpened: _openLink,
          onAction: _fixGroup,
        ),
      ],
    ],
  );

  static const _minimumHeightForWarnings = 200.0;

  bool get _templatesUpright =>
      _settings.templatesSide == PanelSide.left ||
      _settings.templatesSide == PanelSide.right;

  /// Up to half the window, so the canvas keeps room.
  double get _templatesMaxExtent {
    final window = MediaQuery.sizeOf(context);
    return _templatesUpright
        ? math.max(TemplatePanel.minWidthOf(context), window.width / 2)
        : math.max(TemplatePanel.minHeight, window.height / 2);
  }

  double get _templatesMinExtent => _templatesUpright
      ? TemplatePanel.minWidthOf(context)
      : TemplatePanel.minHeight;

  /// The width or height the Templates panel is shown at, or null while it
  /// fits what it shows. A size saved in a larger window shrinks to fit.
  double? get _templatesExtent {
    final extent =
        _resizedTemplates ??
        (_templatesUpright
            ? _settings.templatesWidth
            : _settings.templatesHeight);
    return extent?.clamp(_templatesMinExtent, _templatesMaxExtent);
  }

  void _startResizingTemplates() {
    final size = _templatesKey.currentContext?.size;
    if (size == null) return;
    // A Short's margin beside the panel isn't part of its width.
    final margin =
        _settings.templatesSide == PanelSide.left ||
            _settings.templatesSide == PanelSide.right
        ? _shortsMargin
        : 0;
    _resizeReach =
        _templatesExtent ??
        (_templatesUpright ? size.width - margin : size.height);
    setState(() => _resizedTemplates = _resizeReach);
  }

  /// [delta] is how far the pointer moved along the panel's width or
  /// height, towards the canvas growing it.
  void _resizeTemplates(double delta) {
    if (_resizedTemplates == null) return;
    final grows = switch (_settings.templatesSide) {
      PanelSide.left || PanelSide.top => delta,
      PanelSide.right || PanelSide.bottom => -delta,
    };
    _resizeReach += grows;
    setState(
      () => _resizedTemplates = _resizeReach.clamp(
        _templatesMinExtent,
        _templatesMaxExtent,
      ),
    );
  }

  Future<void> _stopResizingTemplates() async {
    final extent = _resizedTemplates;
    if (extent == null) return;
    setState(() => _resizedTemplates = null);
    await _setTemplatesExtent(extent);
  }

  /// Null fits the panel to what it shows again.
  Future<void> _setTemplatesExtent(double? extent) => _changeSettings(
    _templatesUpright
        ? _settings.withTemplatesSize(extent, _settings.templatesHeight)
        : _settings.withTemplatesSize(_settings.templatesWidth, extent),
  );

  /// Dragging [child] changes the panel's width or height, and a
  /// double-click fits it to what it shows again.
  Widget _templatesResizer(Widget child) {
    final upright = _templatesUpright;
    return MouseRegion(
      cursor: upright
          ? SystemMouseCursors.resizeLeftRight
          : SystemMouseCursors.resizeUpDown,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: upright
            ? (_) => _startResizingTemplates()
            : null,
        onHorizontalDragUpdate: upright
            ? (details) => _resizeTemplates(details.delta.dx)
            : null,
        onHorizontalDragEnd: upright ? (_) => _stopResizingTemplates() : null,
        onVerticalDragStart: upright ? null : (_) => _startResizingTemplates(),
        onVerticalDragUpdate: upright
            ? null
            : (details) => _resizeTemplates(details.delta.dy),
        onVerticalDragEnd: upright ? null : (_) => _stopResizingTemplates(),
        onDoubleTap: () => _setTemplatesExtent(null),
        child: child,
      ),
    );
  }

  /// How far the panel's edge can be grabbed inside it, beside the line
  /// between it and the canvas.
  static const _templatesEdgeReach = 5.0;

  bool get _showsCaption =>
      _presentation != null && !_presentationCaption.isEmpty;

  Widget _drawingCanvas() => DrawingCanvas(
    key: _canvasKey,
    showsViewControls: !_showsCaption,
    sideMargins: _canvasEdges,
    fitsAtTop: _settings.recordingArea == RecordingArea.short,
    popupMargins: EdgeInsets.symmetric(horizontal: _shortsMargin),
    recordedFrame: _frameBeingRecorded,
    onLongPressMoves: () => _presentation?.pickedUp(),
    editor: _editor,
    onChanged: () => setState(() {}),
    isInputBlocked: () => _menuOpen,
    ringDragOverCanvas: _ringDragOverCanvas,
    onCopy: _copy,
    onCut: _cut,
    onPaste: _paste,
    onSaveAsTemplate: () => _saveAsTemplate(selection: true),
    onSaveAsGroup: _saveAsGroup,
    onFrameSize: _editFrameSize,
    onTemplateDropped: _takeInGroupsOf,
    // A drawing that can't be read still offers Paste, which says why.
    canPaste: () async {
      try {
        return await readCopiedPart() != null;
      } on FormatException {
        return true;
      }
    },
  );

  /// How far in from the window's left and right edges a Short keeps what's
  /// read, the menus, the Templates panel's contents and the key caps,
  /// while their backgrounds reach the edges: YouTube's Shorts player fills
  /// a phone's screen, taller than 9:16, and cuts the video's sides, which
  /// left only "ile" of File in the first Shorts. Nothing for other areas.
  double get _shortsMargin => _settings.recordingArea == RecordingArea.short
      ? (MediaQuery.sizeOf(context).width * 0.05).roundToDouble()
      : 0;

  /// [_shortsMargin] where the canvas meets the window's sides, beside the
  /// Templates panel, or at both while it's hidden.
  EdgeInsets get _canvasEdges {
    final margin = _shortsMargin;
    if (_settings.templatesHidden) {
      return EdgeInsets.symmetric(horizontal: margin);
    }
    return switch (_settings.templatesSide) {
      PanelSide.left => EdgeInsets.only(right: margin),
      PanelSide.right => EdgeInsets.only(left: margin),
      PanelSide.top ||
      PanelSide.bottom => EdgeInsets.symmetric(horizontal: margin),
    };
  }

  Widget _canvasWithTemplates() {
    final side = _settings.templatesSide;
    final upright = _templatesUpright;
    final extent = _templatesExtent;
    final margin = _shortsMargin;
    // Where the panel meets the window's sides.
    final panelEdges = switch (side) {
      PanelSide.left => EdgeInsets.only(left: margin),
      PanelSide.right => EdgeInsets.only(right: margin),
      PanelSide.top ||
      PanelSide.bottom => EdgeInsets.symmetric(horizontal: margin),
    };
    final canvasEdges = _canvasEdges;
    final panel = TemplatePanel(
      side: side,
      extent: extent,
      numberKeys: {
        for (final MapEntry(key: digit, value: id)
            in _settings.canvasKeys.entries)
          id: digit,
      },
      closedSections: _settings.closedTemplateSections,
      onSectionToggled: _toggleTemplateSection,
      onPressed: _addRing,
      customSections: _customSections,
      onCustomPressed: _addCustomTemplate,
      onOpenTemplatesFolder: _openTemplatesFolder,
      showsGroups: _settings.groupsShown,
      onShowGroups: (shown) =>
          _changeSettings(_settings.copyWith(groupsShown: shown)),
      groupKeys: {
        for (final MapEntry(key: digit, value: label)
            in _settings.atomKeys.entries)
          label: digit,
      },
      customGroups: _customGroups,
      onGroupPressed: _addGroup,
      onOpenGroupsFolder: () => _openFolder(switch (_libraryFolder) {
        final library? => GroupLibrary.groupsFolder(library),
        null => null,
      }),
      overCanvas: _ringDragOverCanvas,
      onMoveStarted: () => setState(() => _movingTemplates = true),
      onMoveEnded: () => setState(() {
        _movingTemplates = false;
        _templatesDropSide = null;
      }),
    );
    final hidden = _settings.templatesHidden;
    final handle = _TemplatesHandle(
      side: side,
      hidden: hidden,
      onPressed: () => _hideTemplates(!hidden),
    );
    final drawing = Stack(
      children: [
        Positioned.fill(child: _drawingCanvas()),
        switch (side) {
          PanelSide.left => Align(
            alignment: Alignment.centerLeft,
            child: handle,
          ),
          PanelSide.right => Align(
            alignment: Alignment.centerRight,
            child: handle,
          ),
          PanelSide.top => Align(
            alignment: Alignment.topCenter,
            child: handle,
          ),
          PanelSide.bottom => Align(
            alignment: Alignment.bottomCenter,
            child: handle,
          ),
        },
        if (_presentation case final presentation?
            when _settings.presentationKeysPlace != PresentationKeysPlace.none)
          Positioned.fill(
            child: Padding(
              padding: canvasEdges,
              child: PresentationPanel(
                controller: presentation,
                place: _settings.presentationKeysPlace,
              ),
            ),
          ),
      ],
    );
    // The caption spans the canvas alone, so the Templates panel stays as
    // tall as ever, and Fit, the zoom and the arrows stay in the canvas's
    // corner, over the caption, except during a take, where in a window as
    // narrow as a Short they covered its title.
    const inset = DrawingCanvasState.viewControlsInset;
    final canvas = Expanded(
      child: _showsCaption
          ? Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PresentationCaptionStrip(
                        caption: _presentationCaption,
                        onPressed: _editPresentationCaption,
                      ),
                      Expanded(child: drawing),
                    ],
                  ),
                ),
                if (!_takeUnderWay)
                  Positioned(
                    top: inset,
                    right: inset + canvasEdges.right,
                    child:
                        _canvasKey.currentState?.viewControls() ??
                        const SizedBox.shrink(),
                  ),
              ],
            )
          : drawing,
    );
    final edge = _templatesResizer(
      upright ? const VerticalDivider(width: 1) : const Divider(height: 1),
    );
    final grip = _templatesResizer(const SizedBox.expand());
    const reach = _templatesEdgeReach;
    final sizedPanel = SizedBox(
      key: _templatesKey,
      // Wider by the margin, so its contents keep their room.
      width: upright && extent != null ? extent + panelEdges.horizontal : null,
      height: upright ? null : extent,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          ColoredBox(
            color: TemplatePanel.background,
            child: Padding(padding: panelEdges, child: panel),
          ),
          switch (side) {
            PanelSide.left => Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: reach,
              child: grip,
            ),
            PanelSide.right => Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: reach,
              child: grip,
            ),
            PanelSide.top => Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: reach,
              child: grip,
            ),
            PanelSide.bottom => Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: reach,
              child: grip,
            ),
          },
        ],
      ),
    );
    final docked = switch (side) {
      _ when hidden => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [canvas],
      ),
      PanelSide.left => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [sizedPanel, edge, canvas],
      ),
      PanelSide.right => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [canvas, edge, sizedPanel],
      ),
      PanelSide.top => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [sizedPanel, edge, canvas],
      ),
      PanelSide.bottom => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [canvas, edge, sizedPanel],
      ),
    };
    return Stack(
      children: [
        Positioned.fill(child: docked),
        if (_movingTemplates)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) => DragTarget<TemplatePanelMove>(
                onMove: (details) {
                  final box = context.findRenderObject()! as RenderBox;
                  final side = _nearestSide(
                    box.globalToLocal(details.offset),
                    constraints.biggest,
                  );
                  if (side != _templatesDropSide) {
                    setState(() => _templatesDropSide = side);
                  }
                },
                onLeave: (_) => setState(() => _templatesDropSide = null),
                onAcceptWithDetails: (_) {
                  if (_templatesDropSide case final side?) {
                    _setTemplatesSide(side);
                  }
                },
                builder: (context, candidates, rejected) =>
                    _DockPreview(_templatesDropSide),
              ),
            ),
          ),
      ],
    );
  }

  /// The edge [point] is closest to, within a third of the area's width or
  /// height of it, so dropping in the middle leaves the panel where it is.
  static PanelSide? _nearestSide(Offset point, Size size) {
    final distances = {
      PanelSide.left: point.dx / size.width,
      PanelSide.right: 1 - point.dx / size.width,
      PanelSide.top: point.dy / size.height,
      PanelSide.bottom: 1 - point.dy / size.height,
    };
    final nearest = distances.entries.reduce(
      (a, b) => a.value <= b.value ? a : b,
    );
    return nearest.value < 1 / 3 ? nearest.key : null;
  }
}

/// A tab on the canvas's edge beside the Templates panel, its colour, that
/// hides the panel, or, at the window's edge, shows it again; its arrow
/// points the way the panel goes. A tab rather than a menu item alone, so
/// the panel is out of the way in two clicks without the keyboard, as for a
/// narrow Short.
class _TemplatesHandle extends StatelessWidget {
  const _TemplatesHandle({
    required this.side,
    required this.hidden,
    required this.onPressed,
  });

  final PanelSide side;
  final bool hidden;
  final VoidCallback onPressed;

  static const _length = 48.0;
  static const _thickness = 16.0;
  static const _corner = Radius.circular(6);

  @override
  Widget build(BuildContext context) {
    final upright = side == PanelSide.left || side == PanelSide.right;
    // Towards the panel's side hides it; away from it shows it.
    final outwards = switch (side) {
      PanelSide.left => Icons.chevron_left,
      PanelSide.right => Icons.chevron_right,
      PanelSide.top => Icons.expand_less,
      PanelSide.bottom => Icons.expand_more,
    };
    final inwards = switch (side) {
      PanelSide.left => Icons.chevron_right,
      PanelSide.right => Icons.chevron_left,
      PanelSide.top => Icons.expand_more,
      PanelSide.bottom => Icons.expand_less,
    };
    // Rounded on the side away from the panel, so it reads as part of it.
    final radius = switch (side) {
      PanelSide.left => const BorderRadius.horizontal(right: _corner),
      PanelSide.right => const BorderRadius.horizontal(left: _corner),
      PanelSide.top => const BorderRadius.vertical(bottom: _corner),
      PanelSide.bottom => const BorderRadius.vertical(top: _corner),
    };
    final line = BorderSide(color: Theme.of(context).dividerColor);
    final border = switch (side) {
      PanelSide.left => Border(top: line, right: line, bottom: line),
      PanelSide.right => Border(top: line, left: line, bottom: line),
      PanelSide.top => Border(left: line, right: line, bottom: line),
      PanelSide.bottom => Border(left: line, right: line, top: line),
    };
    return Tooltip(
      message: hidden
          ? 'Show the Templates Panel'
          : 'Hide the Templates Panel',
      child: SizedBox(
        width: upright ? _thickness : _length,
        height: upright ? _length : _thickness,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: TemplatePanel.background,
            border: border,
            borderRadius: radius,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onPressed,
              borderRadius: radius,
              child: Icon(
                hidden ? inwards : outwards,
                size: _thickness,
                color: const Color(0xFF666666),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A tinted band on the edge the Templates panel would dock to.
class _DockPreview extends StatelessWidget {
  const _DockPreview(this.side);

  final PanelSide? side;

  static const _thickness = 96.0;

  @override
  Widget build(BuildContext context) {
    final side = this.side;
    if (side == null) return const SizedBox.expand();
    final band = Container(
      width: side == PanelSide.left || side == PanelSide.right
          ? _thickness
          : null,
      height: side == PanelSide.top || side == PanelSide.bottom
          ? _thickness
          : null,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
        ),
      ),
    );
    return Align(
      alignment: switch (side) {
        PanelSide.left => Alignment.centerLeft,
        PanelSide.right => Alignment.centerRight,
        PanelSide.top => Alignment.topCenter,
        PanelSide.bottom => Alignment.bottomCenter,
      },
      child: band,
    );
  }
}

// The menu and tooltips only display these; EditorScreen._onKey handles them.
// Ctrl, or Command on a Mac, with the key (see shortcut_keys.dart).
final _newShortcut = primaryShortcut(LogicalKeyboardKey.keyN);
final _newWindowShortcut = primaryShortcut(
  LogicalKeyboardKey.keyN,
  shift: true,
);
final _openShortcut = primaryShortcut(LogicalKeyboardKey.keyO);
final _saveShortcut = primaryShortcut(LogicalKeyboardKey.keyS);
final _exportShortcut = primaryShortcut(LogicalKeyboardKey.keyE);
final _saveAsShortcut = primaryShortcut(LogicalKeyboardKey.keyS, shift: true);
final _undoShortcut = primaryShortcut(LogicalKeyboardKey.keyZ);
final _redoShortcut = primaryShortcut(LogicalKeyboardKey.keyY);
final _selectAllShortcut = primaryShortcut(LogicalKeyboardKey.keyA);
final _copyShortcut = primaryShortcut(LogicalKeyboardKey.keyC);
final _cutShortcut = primaryShortcut(LogicalKeyboardKey.keyX);
final _pasteShortcut = primaryShortcut(LogicalKeyboardKey.keyV);
final _recordShortcut = primaryShortcut(LogicalKeyboardKey.keyR, shift: true);
const _deleteShortcut = SingleActivator(LogicalKeyboardKey.delete);

/// Ctrl and one of these zooms in; = shares its key with + on US keyboards.
final _zoomInKeys = {
  LogicalKeyboardKey.add,
  LogicalKeyboardKey.equal,
  LogicalKeyboardKey.numpadAdd,
};
final _zoomOutKeys = {
  LogicalKeyboardKey.minus,
  LogicalKeyboardKey.numpadSubtract,
};
const _backspaceShortcut = SingleActivator(LogicalKeyboardKey.backspace);
final _redoAlternativeShortcut = primaryShortcut(
  LogicalKeyboardKey.keyZ,
  shift: true,
);

/// Pressed over an atom, with or without Shift, these change its element.
/// Only elements with an obvious key are here. L is chlorine, as C is
/// carbon; bromine and iron are two keys, as [keyedLabel] reads them. R
/// and X aren't elements, but placeholders for an R group and a halogen.
final _elementKeys = {
  LogicalKeyboardKey.keyC: 'C',
  LogicalKeyboardKey.keyH: 'H',
  LogicalKeyboardKey.keyN: 'N',
  LogicalKeyboardKey.keyO: 'O',
  LogicalKeyboardKey.keyS: 'S',
  LogicalKeyboardKey.keyP: 'P',
  LogicalKeyboardKey.keyF: 'F',
  LogicalKeyboardKey.keyI: 'I',
  LogicalKeyboardKey.keyK: 'K',
  LogicalKeyboardKey.keyB: 'B',
  LogicalKeyboardKey.keyL: 'Cl',
  LogicalKeyboardKey.keyR: 'R',
  LogicalKeyboardKey.keyX: 'X',
};

enum _UnsavedChoice { save, discard, cancel }

/// Like a [SimpleDialog], but anchored at the top, so opening details only
/// makes it grow downwards and every ⓘ stays where it was. When the options
/// don't fit, the bottom edge fades out with a ⌄ button on it until the end
/// is reached, so it's clear that there's more; the button scrolls down.
class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.footer, required this.children});

  /// Below the options, outside their scroll area, so it's always in view.
  final Widget footer;
  final List<Widget> children;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  final _scroll = ScrollController();
  var _moreBelow = false;

  static const _fadeHeight = 48.0;
  static const _scrollbarMargin = 16.0;
  static const _scrollDuration = Duration(milliseconds: 250);

  /// Of the visible height, so the last option seen stays in view.
  static const _scrollFraction = 0.8;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollDown() {
    final position = _scroll.position;
    final target =
        position.pixels + position.viewportDimension * _scrollFraction;
    _scroll.animateTo(
      target < position.maxScrollExtent ? target : position.maxScrollExtent,
      duration: _scrollDuration,
      curve: Curves.easeOut,
    );
  }

  void _update() {
    if (!mounted || !_scroll.hasClients) return;
    final moreBelow = _scroll.position.extentAfter > 0;
    if (moreBelow != _moreBelow) setState(() => _moreBelow = moreBelow);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.fromLTRB(40, 96, 40, 24),
      clipBehavior: Clip.antiAlias,
      child: CopyableArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Text('Export As', style: theme.textTheme.headlineSmall),
            ),
            Flexible(
              // Metrics notifications come when opening details changes how
              // much there is, scroll notifications when the user scrolls.
              child: NotificationListener<Notification>(
                onNotification: (notification) {
                  if (notification is ScrollNotification ||
                      notification is ScrollMetricsNotification) {
                    _update();
                  }
                  return false;
                },
                // The usual scrollbar, shown while scrolling or hovering, on
                // every platform; Flutter only adds one by itself on desktops,
                // and that one is turned off, or there would be two.
                child: ScrollbarTheme(
                  // Kept off the dialog's rounded bottom corner.
                  data: ScrollbarTheme.of(context)
                      .copyWith(mainAxisMargin: _scrollbarMargin),
                  child: Scrollbar(
                    controller: _scroll,
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context)
                          .copyWith(scrollbars: false),
                      child: Stack(
                        children: [
                          ShaderMask(
                            blendMode: BlendMode.dstIn,
                            shaderCallback: (bounds) => LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black,
                                _moreBelow ? Colors.transparent : Colors.black,
                              ],
                              stops: [
                                bounds.height > _fadeHeight
                                    ? 1 - _fadeHeight / bounds.height
                                    : 0.0,
                                1,
                              ],
                            ).createShader(bounds),
                            child: SingleChildScrollView(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: widget.children,
                              ),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            // Room for its shadow.
                            bottom: 8,
                            child: Center(
                              child: AnimatedOpacity(
                                opacity: _moreBelow ? 1 : 0,
                                duration: _scrollDuration,
                                child: IgnorePointer(
                                  ignoring: !_moreBelow,
                                  // An icon alone, as an exception to naming
                                  // everything in text: it only scrolls, and
                                  // everyone knows it. A step lighter than the
                                  // dialog and raised, so it floats above the
                                  // list and doesn't look like an option.
                                  child: IconButton(
                                    onPressed: _scrollDown,
                                    tooltip: 'Scroll down',
                                    visualDensity: VisualDensity.compact,
                                    style: IconButton.styleFrom(
                                      backgroundColor:
                                          colors.surfaceContainerLow,
                                      foregroundColor: colors.primary,
                                      elevation: 3,
                                      shadowColor: colors.shadow,
                                    ),
                                    icon: const Icon(Icons.keyboard_arrow_down),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            widget.footer,
          ],
        ),
      ),
    );
  }
}

/// Fixed rather than as wide as a row's text, so the popup keeps its width
/// when details open, and narrower only in small windows.
double _exportRowWidth(BuildContext context) {
  const width = 440.0;
  // The dialog's insets of 40 on each side, and some room to spare.
  const dialogMargins = 112.0;
  final available = MediaQuery.sizeOf(context).width - dialogMargins;
  return available < width ? available : width;
}

/// How a section's exports will differ from the drawing, such as SMILES
/// leaving out a wedge or PDFs spacing labels for another font, below its
/// heading and above its options, so it's read before choosing one, and
/// not for the other section's formats. In the warnings' orange, as some
/// are the warnings below the canvas that concern exports.
class _ExportWarnings extends StatelessWidget {
  const _ExportWarnings(this.messages);

  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: _exportRowWidth(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Material(
          color: warningBackground,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final message in messages)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF222222),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The choices below the options, settings that change at once: a
/// transparent or a white background for image exports, and the entire
/// drawing or only its frames, greyed out while the drawing has none. Each
/// keeps its own state, because the dialog isn't rebuilt when a setting
/// changes.
class _ExportToggles extends StatefulWidget {
  const _ExportToggles({
    required this.white,
    required this.onWhiteChanged,
    required this.onlyFrames,
    required this.hasFrames,
    required this.onOnlyFramesChanged,
  });

  final bool white;
  final ValueChanged<bool> onWhiteChanged;
  final bool onlyFrames;
  final bool hasFrames;
  final ValueChanged<bool> onOnlyFramesChanged;

  @override
  State<_ExportToggles> createState() => _ExportTogglesState();
}

class _ExportTogglesState extends State<_ExportToggles> {
  late var _white = widget.white;
  late var _onlyFrames = widget.onlyFrames && widget.hasFrames;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: _exportRowWidth(context),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      // The segments name the choices themselves, so no label is needed.
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                label: Text('Transparent background'),
              ),
              ButtonSegment(value: true, label: Text('White background')),
            ],
            selected: {_white},
            onSelectionChanged: (selection) {
              setState(() => _white = selection.single);
              widget.onWhiteChanged(_white);
            },
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
          ),
          SegmentedButton<bool>(
            segments: [
              const ButtonSegment(value: false, label: Text('Entire drawing')),
              ButtonSegment(
                value: true,
                label: const Text('Only frames'),
                enabled: widget.hasFrames,
              ),
            ],
            selected: {_onlyFrames},
            onSelectionChanged: (selection) {
              setState(() => _onlyFrames = selection.single);
              widget.onOnlyFramesChanged(_onlyFrames);
            },
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
          ),
        ],
      ),
    ),
  );
}

class _ExportSection extends StatelessWidget {
  const _ExportSection(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 2),
      child: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// [title] says what the export does, with "…" when a file dialog follows.
/// Its tonal background makes it look like the button it is. The ⓘ button
/// shows [details], what exactly it makes, below it, for people who want to
/// know; a click rather than hover, so it works with touch.
class _ExportOption extends StatefulWidget {
  const _ExportOption({
    required this.icon,
    required this.title,
    required this.details,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String details;
  final VoidCallback onPressed;

  @override
  State<_ExportOption> createState() => _ExportOptionState();
}

class _ExportOptionState extends State<_ExportOption> {
  var _showsDetails = false;

  static const _radius = BorderRadius.all(Radius.circular(8));

  /// Holds the title, and the leading icon and ⓘ button centred on it.
  static const _lineHeight = 40.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      width: _exportRowWidth(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
        child: Material(
          color: colors.secondaryContainer,
          borderRadius: _radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPressed,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              // Aligned to the title's line, so opening the details only adds
              // room below it, and the ⓘ stays put for closing them again.
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: _lineHeight,
                    child: Icon(widget.icon, size: 20, color: colors.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: _lineHeight,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              widget.title,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ),
                        if (_showsDetails) ...[
                          Text(
                            widget.details,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                      ],
                    ),
                  ),
                  // An icon alone, as an exception to naming everything in
                  // text: it only shows more text, and everyone knows it.
                  SizedBox(
                    height: _lineHeight,
                    child: Center(
                      child: IconButton(
                        onPressed: () =>
                            setState(() => _showsDetails = !_showsDetails),
                        tooltip: _showsDetails
                            ? 'Hide details'
                            : 'Show details',
                        isSelected: _showsDetails,
                        visualDensity: VisualDensity.compact,
                        iconSize: 20,
                        icon: const Icon(Icons.info_outline),
                        selectedIcon: const Icon(Icons.info),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// As wide as the menu's name, as Flutter's minimum width of 64 pads short
/// names such as File, so the gaps between names differ.
final _topLevelMenuStyle = SubmenuButton.styleFrom(
  minimumSize: const Size(0, 48),
);

class _AppMenuBar extends StatelessWidget {
  const _AppMenuBar({
    required this.onNew,
    required this.onNewWindow,
    required this.onOpen,
    required this.onSave,
    required this.onSaveAs,
    required this.onSaveAsTemplate,
    required this.onExportAs,
    required this.onAddFrame,
    required this.savedFrames,
    required this.askAboutUnsavedChangesWhenClosing,
    required this.presenting,
    required this.onPresentingChanged,
    required this.onEditPresentationCaption,
    required this.presentationKeysPlace,
    required this.onPresentationKeysPlaceChanged,
    required this.recordingResolution,
    required this.onRecordingResolutionChanged,
    required this.recordingArea,
    required this.onRecordingAreaChanged,
    required this.recordingFrames,
    required this.recordingFrame,
    required this.onRecordingFrameChosen,
    required this.endCardOnShorts,
    required this.onEndCardOnShortsChanged,
    required this.onAskAboutUnsavedChangesWhenClosingChanged,
    required this.checkForNewVersions,
    required this.onCheckForNewVersionsChanged,
    required this.noticeBell,
    required this.onUndo,
    required this.onRedo,
    required this.warningsOn,
    required this.onWarningsChanged,
    required this.exportWarningsOnCanvas,
    required this.onExportWarningsOnCanvasChanged,
    required this.circledCharges,
    required this.onCircledChargesChanged,
    required this.dashedDelocalisation,
    required this.onDashedDelocalisationChanged,
    required this.electronPairLines,
    required this.onElectronPairLinesChanged,
    required this.bondEnds,
    required this.onBondEndsChanged,
    required this.templatesSide,
    required this.onTemplatesSideChanged,
    required this.templatesHidden,
    required this.onTemplatesHiddenChanged,
    required this.onSettingsMenuOpened,
    required this.onLibrary,
    required this.onNumberKeys,
    required this.onHelp,
    required this.onReportProblem,
    required this.onOpenWebPage,
    required this.onOpenChanged,
  });

  final VoidCallback onNew;
  final VoidCallback onNewWindow;
  final VoidCallback onOpen;
  final VoidCallback onSave;
  final VoidCallback onSaveAs;

  /// Null for an empty drawing, which greys it out.
  final VoidCallback? onSaveAsTemplate;
  final VoidCallback onExportAs;
  final ValueChanged<FramePreset> onAddFrame;

  /// The library's frames, listed after the built-in ones; one that can't
  /// be used is greyed out.
  final List<SavedFrame> savedFrames;
  final bool askAboutUnsavedChangesWhenClosing;
  final bool presenting;
  final ValueChanged<bool> onPresentingChanged;

  /// Null, greying the item out, while presentation mode is off.
  final VoidCallback? onEditPresentationCaption;
  final PresentationKeysPlace presentationKeysPlace;
  final ValueChanged<PresentationKeysPlace> onPresentationKeysPlaceChanged;
  final RecordingResolution recordingResolution;
  final ValueChanged<RecordingResolution> onRecordingResolutionChanged;
  final RecordingArea recordingArea;
  final ValueChanged<RecordingArea> onRecordingAreaChanged;

  /// The drawing's frames, by id, with their names in the menu.
  final List<(int, String)> recordingFrames;

  /// The frame chosen for recordings in this window, while it's there.
  final int? recordingFrame;
  final ValueChanged<int> onRecordingFrameChosen;

  /// What Settings → Recording Area shows chosen: the frame, or else the
  /// area, the window as it is when no frame is chosen in this window.
  Object get _recordingChoice =>
      recordingFrame ??
      (recordingArea == RecordingArea.frame
          ? RecordingArea.window
          : recordingArea);
  final bool endCardOnShorts;
  final ValueChanged<bool> onEndCardOnShortsChanged;
  final ValueChanged<bool> onAskAboutUnsavedChangesWhenClosingChanged;
  final bool checkForNewVersions;

  /// Null where ChemKova can't check, which greys it out.
  final ValueChanged<bool>? onCheckForNewVersionsChanged;

  /// Null where ChemKova can't check.
  final Widget? noticeBell;

  /// Null while there is nothing to undo, which disables the command.
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final bool warningsOn;
  final ValueChanged<bool> onWarningsChanged;
  final bool exportWarningsOnCanvas;
  final ValueChanged<bool> onExportWarningsOnCanvasChanged;
  final bool circledCharges;
  final ValueChanged<bool> onCircledChargesChanged;
  final bool dashedDelocalisation;
  final ValueChanged<bool> onDashedDelocalisationChanged;
  final bool electronPairLines;
  final ValueChanged<bool> onElectronPairLinesChanged;
  final BondEnds bondEnds;
  final ValueChanged<BondEnds> onBondEndsChanged;
  final PanelSide templatesSide;
  final ValueChanged<PanelSide> onTemplatesSideChanged;
  final bool templatesHidden;
  final ValueChanged<bool> onTemplatesHiddenChanged;

  /// Lets the menu show a setting changed in another window.
  final VoidCallback onSettingsMenuOpened;
  final VoidCallback onLibrary;
  final VoidCallback onNumberKeys;
  final VoidCallback onHelp;
  final VoidCallback onReportProblem;
  final ValueChanged<Uri> onOpenWebPage;
  final ValueChanged<bool> onOpenChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: MenuBar(
            style: const MenuStyle(
              elevation: WidgetStatePropertyAll(0),
              backgroundColor: WidgetStatePropertyAll(Colors.transparent),
            ),
            children: [
              SubmenuButton(
                style: _topLevelMenuStyle,
                onOpen: () => onOpenChanged(true),
                onClose: () => onOpenChanged(false),
                menuChildren: [
                  MenuItemButton(
                    shortcut: _newShortcut,
                    onPressed: onNew,
                    child: const Text('New'),
                  ),
                  MenuItemButton(
                    shortcut: _newWindowShortcut,
                    onPressed: onNewWindow,
                    child: const Text('New Window'),
                  ),
                  MenuItemButton(
                    shortcut: _openShortcut,
                    onPressed: onOpen,
                    child: const Text('Open…'),
                  ),
                  const Divider(height: 1),
                  MenuItemButton(
                    shortcut: _saveShortcut,
                    onPressed: onSave,
                    child: const Text('Save'),
                  ),
                  MenuItemButton(
                    shortcut: _saveAsShortcut,
                    onPressed: onSaveAs,
                    child: const Text('Save As…'),
                  ),
                  MenuItemButton(
                    onPressed: onSaveAsTemplate,
                    child: const Text('Save as Template…'),
                  ),
                  const Divider(height: 1),
                  MenuItemButton(
                    shortcut: _exportShortcut,
                    onPressed: onExportAs,
                    child: const Text('Export As…'),
                  ),
                  // Below Export As, as frames are about what's exported.
                  SubmenuButton(
                    menuChildren: [
                      // The presets add a frame at once; Custom Frame…
                      // opens a dialog, so it stands apart below a line.
                      for (final (preset, name) in [
                        (FramePresets.a4InWord, 'A4 in Word'),
                        (FramePresets.a4Page, 'A4 Page'),
                      ])
                        MenuItemButton(
                          onPressed: () => onAddFrame(preset),
                          child: Text(name),
                        ),
                      for (final frame in savedFrames)
                        MenuItemButton(
                          onPressed: switch (frame.preset) {
                            final preset? => () => onAddFrame(preset),
                            null => null,
                          },
                          child: Text(frame.name),
                        ),
                      const Divider(height: 1),
                      MenuItemButton(
                        onPressed: () => onAddFrame(FramePresets.custom),
                        child: const Text('Custom Frame…'),
                      ),
                    ],
                    child: const Text('Add Frame'),
                  ),
                ],
                child: const Text('File'),
              ),
              // All settings in one panel, which stays open while they're
              // changed, so several can be changed in one go, each showing on
              // the drawing at once.
              SubmenuButton(
                style: _topLevelMenuStyle,
                // No taller than the room below the menu bar, scrolling in a
                // low window, as Flutter otherwise moves a tall menu up over
                // the bar, where it would cover Settings while it stays open.
                menuStyle: MenuStyle(
                  maximumSize: WidgetStatePropertyAll(
                    Size(
                      double.infinity,
                      math.max(200, MediaQuery.sizeOf(context).height - 56),
                    ),
                  ),
                ),
                onOpen: () {
                  onOpenChanged(true);
                  onSettingsMenuOpened();
                },
                onClose: () => onOpenChanged(false),
                menuChildren: [
                  const _MenuHeading('View'),
                  _SettingCheckbox(
                    value: warningsOn,
                    onChanged: (on) => onWarningsChanged(on ?? false),
                    child: const Text('Show Drawing Warnings'),
                  ),
                  _SettingCheckbox(
                    value: exportWarningsOnCanvas,
                    onChanged: (on) =>
                        onExportWarningsOnCanvasChanged(on ?? false),
                    child: const Text('Show Export Warnings on the Canvas'),
                  ),
                  _SettingChoices<PanelSide?>(
                    title: 'Templates Panel',
                    choices: const [
                      (PanelSide.left, 'Left'),
                      (PanelSide.right, 'Right'),
                      (PanelSide.top, 'Top'),
                      (PanelSide.bottom, 'Bottom'),
                      (null, 'Hidden'),
                    ],
                    chosen: templatesHidden ? null : templatesSide,
                    onChosen: (side) => side == null
                        ? onTemplatesHiddenChanged(true)
                        : onTemplatesSideChanged(side),
                  ),
                  const Divider(height: 1),
                  const _MenuHeading('Presenting and Recording'),
                  _SettingCheckbox(
                    value: presenting,
                    onChanged: (on) => onPresentingChanged(on ?? false),
                    child: const Text('Presentation Mode'),
                  ),
                  MenuItemButton(
                    leadingIcon: const SizedBox(width: Checkbox.width),
                    onPressed: onEditPresentationCaption,
                    child: const Text('Presentation Caption…'),
                  ),
                  SubmenuButton(
                    // Lines its name up with the checkboxes' labels.
                    leadingIcon: const SizedBox(width: Checkbox.width),
                    menuChildren: [
                      for (final (place, name) in const [
                        (PresentationKeysPlace.topLeft, 'Top Left'),
                        (PresentationKeysPlace.middleLeft, 'Middle Left'),
                        (PresentationKeysPlace.bottomLeft, 'Bottom Left'),
                        (PresentationKeysPlace.topRight, 'Top Right'),
                        (PresentationKeysPlace.middleRight, 'Middle Right'),
                        (PresentationKeysPlace.bottomRight, 'Bottom Right'),
                        (PresentationKeysPlace.none, 'None'),
                      ])
                        RadioMenuButton(
                          value: place,
                          groupValue: presentationKeysPlace,
                          onChanged: (place) {
                            if (place != null) {
                              onPresentationKeysPlaceChanged(place);
                            }
                          },
                          child: Text(name),
                        ),
                    ],
                    child: const Text('Presentation Keys'),
                  ),
                  SubmenuButton(
                    leadingIcon: const SizedBox(width: Checkbox.width),
                    menuChildren: [
                      for (final (resolution, name) in const [
                        (RecordingResolution.p1080, '1080p (Full HD)'),
                        (RecordingResolution.p1440, '1440p'),
                        (RecordingResolution.p2160, '2160p (4K)'),
                      ])
                        RadioMenuButton(
                          value: resolution,
                          groupValue: recordingResolution,
                          onChanged: (resolution) {
                            if (resolution != null) {
                              onRecordingResolutionChanged(resolution);
                            }
                          },
                          child: Text(name),
                        ),
                    ],
                    child: const Text('Recording Resolution'),
                  ),
                  SubmenuButton(
                    leadingIcon: const SizedBox(width: Checkbox.width),
                    menuChildren: [
                      for (final (area, name) in const [
                        (RecordingArea.window, 'Window as It Is'),
                        (RecordingArea.short, 'Short (9:16)'),
                        (RecordingArea.square, 'Square (1:1)'),
                        (RecordingArea.wide, 'Wide (16:9)'),
                      ])
                        RadioMenuButton<Object>(
                          value: area,
                          groupValue: _recordingChoice,
                          onChanged: (_) => onRecordingAreaChanged(area),
                          child: Text(name),
                        ),
                      const Divider(height: 1),
                      // Greyed out without frames, to show they can be.
                      if (recordingFrames.isEmpty)
                        const RadioMenuButton<Object>(
                          value: RecordingArea.frame,
                          groupValue: null,
                          onChanged: null,
                          child: Text('Frame on the Canvas'),
                        ),
                      for (final (id, name) in recordingFrames)
                        RadioMenuButton<Object>(
                          value: id,
                          groupValue: _recordingChoice,
                          onChanged: (_) => onRecordingFrameChosen(id),
                          child: Text(name),
                        ),
                    ],
                    child: const Text('Recording Area'),
                  ),
                  _SettingCheckbox(
                    value: endCardOnShorts,
                    onChanged: (on) => onEndCardOnShortsChanged(on ?? false),
                    child: const Text('End Card on Shorts'),
                  ),
                  const Divider(height: 1),
                  const _MenuHeading('Style'),
                  _SettingCheckbox(
                    value: circledCharges,
                    onChanged: (on) => onCircledChargesChanged(on ?? false),
                    child: const Text('Circled Charges'),
                  ),
                  _SettingCheckbox(
                    value: dashedDelocalisation,
                    onChanged: (on) =>
                        onDashedDelocalisationChanged(on ?? false),
                    child: const Text('Dashed Delocalisation'),
                  ),
                  _SettingCheckbox(
                    value: electronPairLines,
                    onChanged: (on) => onElectronPairLinesChanged(on ?? false),
                    child: const Text('Electron Pairs as Lines'),
                  ),
                  _SettingChoices<BondEnds>(
                    title: 'Bond Ends',
                    choices: const [
                      (BondEnds.nothing, 'Nothing'),
                      (BondEnds.hydrogens, 'CH₃, CH₂ or CH'),
                      (BondEnds.methyl, 'Me for Methyl'),
                    ],
                    chosen: bondEnds,
                    onChosen: onBondEndsChanged,
                  ),
                  const Divider(height: 1),
                  const _MenuHeading('Files'),
                  _SettingCheckbox(
                    value: askAboutUnsavedChangesWhenClosing,
                    onChanged: (ask) =>
                        onAskAboutUnsavedChangesWhenClosingChanged(
                          ask ?? false,
                        ),
                    child: const Text('Ask About Unsaved Changes When Closing'),
                  ),
                  _SettingCheckbox(
                    value: checkForNewVersions,
                    onChanged: switch (onCheckForNewVersionsChanged) {
                      final changed? => (check) => changed(check ?? false),
                      null => null,
                    },
                    child: const Text('Check for New Versions'),
                  ),
                  const Divider(height: 1),
                  _SettingsButtons([
                    ('Number Keys…', onNumberKeys),
                    ('Library…', onLibrary),
                  ]),
                ],
                child: const Text('Settings'),
              ),
              SubmenuButton(
                style: _topLevelMenuStyle,
                onOpen: () => onOpenChanged(true),
                onClose: () => onOpenChanged(false),
                menuChildren: [
                  MenuItemButton(
                    onPressed: onHelp,
                    child: const Text(HelpDialog.title),
                  ),
                  MenuItemButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const PopupButtonsDialog(),
                    ),
                    child: const Text(PopupButtonsDialog.title),
                  ),
                  MenuItemButton(
                    onPressed: onReportProblem,
                    trailingIcon: const OutgoingLinkIcon(),
                    child: const Text('Report a Problem'),
                  ),
                  MenuItemButton(
                    onPressed: () => onOpenWebPage(ideaUrl),
                    trailingIcon: const OutgoingLinkIcon(),
                    child: const Text('Suggest an Idea'),
                  ),
                ],
                child: const Text('Help'),
              ),
              SubmenuButton(
                style: _topLevelMenuStyle,
                onOpen: () => onOpenChanged(true),
                onClose: () => onOpenChanged(false),
                menuChildren: [
                  MenuItemButton(
                    onPressed: () => showLicenses(context),
                    child: const Text('Licenses'),
                  ),
                  MenuItemButton(
                    onPressed: () => onOpenWebPage(privacyNoticeUrl),
                    trailingIcon: const OutgoingLinkIcon(),
                    child: const Text('Privacy Notice'),
                  ),
                  MenuItemButton(
                    onPressed: () => onOpenWebPage(impressumUrl),
                    trailingIcon: const OutgoingLinkIcon(),
                    child: const Text('Impressum'),
                  ),
                ],
                child: const Text('Legal'),
              ),
            ],
          ),
        ),
        // The arrows, the record button and the bell alone, as exceptions
        // to always naming commands in text: everyone knows them and looks
        // for them.
        IconButton(
          onPressed: onUndo,
          tooltip: keyNames('Undo (Ctrl+Z)'),
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.undo),
        ),
        IconButton(
          onPressed: onRedo,
          tooltip: keyNames('Redo (Ctrl+Y)'),
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.redo),
        ),
        ?noticeBell,
        const RecordButtonSlot(),
        const SizedBox(width: 8),
      ],
    );
  }
}

/// Names a group of items in a menu. It can't be clicked or reached by
/// keys. Grey and small, lined up with the items' left edge, and close
/// above its items with more room above, so it reads as their title rather
/// than as one of them.
class _MenuHeading extends StatelessWidget {
  const _MenuHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The items' own padding, as Flutter works it out for the density.
    final left = math.max(8.0, 12 + theme.visualDensity.baseSizeAdjustment.dx);
    return Padding(
      padding: EdgeInsets.fromLTRB(left, 12, left, 2),
      child: Text(
        title,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// A checkbox in the Settings panel, which keeps it open. Its box is drawn
/// at 16 pixels rather than Flutter's 18, as the full size looked heavy
/// beside the text and the design's 15 a little small.
class _SettingCheckbox extends StatelessWidget {
  const _SettingCheckbox({
    required this.value,
    required this.onChanged,
    required this.child,
  });

  final bool value;
  final ValueChanged<bool?>? onChanged;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MenuItemButton(
      closeOnActivate: false,
      onPressed: switch (onChanged) {
        final changed? => () => changed(!value),
        null => null,
      },
      leadingIcon: ExcludeFocus(
        child: IgnorePointer(
          child: SizedBox.square(
            dimension: Checkbox.width,
            // Centred on the label's line box, the box sat a pixel above
            // the letters, as Segoe UI's line box reaches further above
            // them than below.
            child: Transform.translate(
              offset: const Offset(0, 1),
              child: Transform.scale(
                scale: 16 / Checkbox.width,
                child: Checkbox(value: value, onChanged: onChanged),
              ),
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}

/// A setting with a few choices in the Settings panel: its name, with the
/// choices joined in one bar below it, the chosen one filled, so every choice
/// shows at once rather than in a submenu, and choosing keeps the panel open.
/// Lined up with the checkboxes.
class _SettingChoices<T> extends StatelessWidget {
  const _SettingChoices({
    required this.title,
    required this.choices,
    required this.chosen,
    required this.onChosen,
  });

  final String title;
  final List<(T, String)> choices;
  final T chosen;
  final ValueChanged<T> onChosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final left = math.max(8.0, 12 + theme.visualDensity.baseSizeAdjustment.dx);
    final label = theme.textTheme.labelLarge;
    const radius = BorderRadius.all(Radius.circular(6));
    return Padding(
      padding: EdgeInsets.fromLTRB(left, 6, left, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: label),
          const SizedBox(height: 6),
          DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: Border.all(color: colors.outline),
              borderRadius: radius,
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    for (final (i, (value, name)) in choices.indexed) ...[
                      if (i > 0) VerticalDivider(width: 1, thickness: 1, color: colors.outline),
                      // Widths follow the names, so the bar fills the panel
                      // without making the panel wider than its longest name
                      // needs.
                      Expanded(
                        flex: name.length + 4,
                        child: Semantics(
                          button: true,
                          selected: value == chosen,
                          inMutuallyExclusiveGroup: true,
                          child: Material(
                            color: value == chosen ? colors.primary : Colors.transparent,
                            child: InkWell(
                              onTap: () => onChosen(value),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                child: Text(
                                  name,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: label?.copyWith(
                                    color: value == chosen ? colors.onPrimary : colors.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The Settings panel's buttons that open a dialog, at its bottom. Each
/// closes the panel first, as the dialog takes over.
class _SettingsButtons extends StatelessWidget {
  const _SettingsButtons(this.buttons);

  final List<(String, VoidCallback)> buttons;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final left = math.max(8.0, 12 + theme.visualDensity.baseSizeAdjustment.dx);
    return Padding(
      padding: EdgeInsets.fromLTRB(left, 8, left, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (name, onPressed) in buttons)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
              ),
              onPressed: () {
                MenuController.maybeOf(context)?.close();
                onPressed();
              },
              child: Text(name),
            ),
        ],
      ),
    );
  }
}

/// A slim status bar below the canvas, tinted orange while it shows warnings.
/// In [WarningDisplay.full], the list of warnings opens above it.
class _WarningPanel extends StatelessWidget {
  const _WarningPanel({
    required this.warnings,
    required this.showWarnings,
    required this.exportWarningsOnCanvas,
    required this.onShownChanged,
    required this.onMenuOpenChanged,
    required this.onLinkOpened,
    required this.display,
    required this.onDisplayChanged,
    required this.onAction,
  });

  /// Those shown, of the kinds the settings show.
  final List<AtomWarning> warnings;

  /// Whether drawing warnings, about likely mistakes, and export warnings
  /// are shown, which Turn off and Turn on change through [onShownChanged],
  /// a setting left null staying as it is.
  final bool showWarnings;
  final bool exportWarningsOnCanvas;
  final void Function({bool? drawing, bool? exports}) onShownChanged;

  /// While Turn off's or Turn on's choice is open, so keys don't reach the
  /// drawing.
  final ValueChanged<bool> onMenuOpenChanged;
  final ValueChanged<WarningAction> onAction;
  final WarningDisplay display;
  final ValueChanged<WarningDisplay> onDisplayChanged;
  final ValueChanged<WarningLink> onLinkOpened;

  static const _offBackground = Color(0xFFF3F3F3);
  static const _textColor = Color(0xFF222222);

  /// Blue, unlike the panel's own actions, because it leaves ChemKova.
  static const _linkColor = Color(0xFF1A56C4);

  @override
  Widget build(BuildContext context) {
    if (showWarnings && warnings.isEmpty) return const SizedBox.shrink();
    return DefaultTextStyle(
      style: const TextStyle(fontSize: 13, color: _textColor),
      child: CopyableArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (warnings.isNotEmpty)
              Material(
                color: warningBackground,
                child: _content(display == WarningDisplay.full),
              ),
            // Below any export warnings too, as they'd otherwise hide that
            // drawing warnings are off. Export warnings turned off need no
            // reminder, as Export As still shows them.
            if (!showWarnings)
              Material(color: _offBackground, child: _bar(_offRow())),
          ],
        ),
      ),
    );
  }

  Widget _bar(List<Widget> children) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(height: 1),
      SizedBox(
        height: 30,
        child: Padding(
          padding: const EdgeInsets.only(left: 12, right: 4),
          child: Row(children: children),
        ),
      ),
    ],
  );

  Widget _content(bool full) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(height: 1),
      if (full)
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 160),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final warning in warnings) _wrappedLine(warning)],
            ),
          ),
        ),
      _bar(_warningRow(full)),
    ],
  );

  /// Right-aligned, so "Turn on" takes the place of "Turn off".
  List<Widget> _offRow() => [
    const Spacer(),
    const Text(
      'Drawing warnings are hidden.',
      style: TextStyle(color: warningText, fontWeight: FontWeight.w600),
    ),
    const SizedBox(width: 4),
    // With export warnings off too, either or both can be turned on.
    _choice('Turn on', [
      ('Turn On Drawing Warnings', () => onShownChanged(drawing: true)),
      if (!exportWarningsOnCanvas) ...[
        (
          'Show Export Warnings on the Canvas',
          () => onShownChanged(exports: true),
        ),
        ('Turn On Both', () => onShownChanged(drawing: true, exports: true)),
      ],
    ]),
  ];

  List<Widget> _warningRow(bool full) => [
    Expanded(
      child: full
          ? Text(
              warnings.length == 1
                  ? '1 warning'
                  : '${warnings.length} warnings',
            )
          : warnings.length == 1
          ? _lineOrShowAll(warnings.single.message)
          : _line(warnings.first.message),
    ),
    // Outside the line, so cutting a long message short never hides it.
    if (warnings.first.link case final link? when !full) _link(link),
    if (!full)
      for (final action in warnings.first.actions) _fixButton(action),
    if (full)
      _action('Show less', WarningDisplay.compact)
    else if (warnings.length > 1)
      _action('Show all ${warnings.length}', WarningDisplay.full),
    _turnOff(),
  ];

  Widget _line(String message, {bool wrap = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: wrap
        ? Text(message)
        : Text(message, maxLines: 1, overflow: TextOverflow.ellipsis),
  );

  Widget _wrappedLine(AtomWarning warning) {
    final buttons = [
      if (warning.link case final link?) _link(link),
      for (final action in warning.actions) _fixButton(action),
    ];
    if (buttons.isEmpty) return _line(warning.message, wrap: true);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '${warning.message} '),
            for (final button in buttons)
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: button,
              ),
          ],
        ),
      ),
    );
  }

  /// A button that settles the warning, such as Use My Fmoc, bold so it
  /// stands apart from the panel's own Show all and Turn off.
  Widget _fixButton(WarningAction action) => SelectionContainer.disabled(
    child: TextButton(
      onPressed: () => onAction(action),
      style: TextButton.styleFrom(
        foregroundColor: _textColor,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.underline,
        ),
      ),
      child: Text(action.title),
    ),
  );

  Widget _link(WarningLink link) =>
      SelectionContainer.disabled(child: _linkButton(link));

  Widget _linkButton(WarningLink link) => Tooltip(
    message: link.url,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => onLinkOpened(link),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: OutgoingLinkLabel(
            Text(
              link.label,
              style: const TextStyle(
                color: _linkColor,
                decoration: TextDecoration.underline,
                decorationColor: _linkColor,
              ),
            ),
            color: _linkColor,
          ),
        ),
      ),
    ),
  );

  /// A single warning too long for its line gets a Show all button right
  /// after it, where several warnings have theirs, so it can be read whole.
  Widget _lineOrShowAll(String message) => LayoutBuilder(
    builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(
          text: message,
          style: DefaultTextStyle.of(context).style,
        ),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout(maxWidth: constraints.maxWidth);
      final fits = !painter.didExceedMaxLines;
      painter.dispose();
      if (fits) return _line(message);
      return Row(
        children: [
          Expanded(child: _line(message)),
          _action('Show all', WarningDisplay.full),
        ],
      );
    },
  );

  /// Underlined like a link, so it reads as clickable without a colour. Left
  /// out of the selection, which is for copying warnings.
  Widget _action(String label, WarningDisplay target) =>
      SelectionContainer.disabled(child: _actionButton(label, target));

  /// Turns off the kind of warnings listed, each having its own setting:
  /// at once when the list holds one kind, or as chosen, either or both,
  /// when it holds both. Warnings shown only in Export As don't count.
  Widget _turnOff() {
    final mistakes = warnings.any((warning) => !warning.aboutExports);
    final exports = warnings.any((warning) => warning.aboutExports);
    return _choice('Turn off', [
      if (mistakes)
        ('Turn Off Drawing Warnings', () => onShownChanged(drawing: false)),
      if (exports)
        (
          'Show Export Warnings Only in Export As',
          () => onShownChanged(exports: false),
        ),
      if (mistakes && exports)
        ('Turn Off Both', () => onShownChanged(drawing: false, exports: false)),
    ]);
  }

  /// A button doing the one of [options] there is, or opening a menu of
  /// them to choose from, named so each says what it does.
  Widget _choice(String label, List<(String, VoidCallback)> options) {
    if (options case [(_, final onPressed)]) {
      return SelectionContainer.disabled(child: _textButton(label, onPressed));
    }
    return SelectionContainer.disabled(
      child: MenuAnchor(
        onOpen: () => onMenuOpenChanged(true),
        onClose: () => onMenuOpenChanged(false),
        menuChildren: [
          for (final (title, onPressed) in options)
            MenuItemButton(onPressed: onPressed, child: Text(title)),
        ],
        builder: (context, controller, child) => _textButton(
          label,
          () => controller.isOpen ? controller.close() : controller.open(),
        ),
      ),
    );
  }

  Widget _actionButton(String label, WarningDisplay target) =>
      _textButton(label, () => onDisplayChanged(target));

  Widget _textButton(String label, VoidCallback onPressed) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: _textColor,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      textStyle: const TextStyle(
        fontSize: 13,
        decoration: TextDecoration.underline,
      ),
    ),
    child: Text(label),
  );
}

/// Shown even with warnings turned off, because it's about losing the
/// drawing, not about its chemistry.
class _SessionErrorBar extends StatelessWidget {
  const _SessionErrorBar(this.reason);

  /// As the operating system words it, in its own language, which may not be
  /// ChemKova's. It's labelled as coming from there, so the mix reads as
  /// intended, and it helps when looking up the problem.
  final String reason;

  static final _system = Platform.isWindows ? 'Windows' : 'the system';

  @override
  Widget build(BuildContext context) {
    return Material(
      color: errorBackground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: CopyableArea(
              child: Text(
                'ChemKova can\'t save the current session, so unsaved changes '
                'will be lost on closing the window or during a crash. Save '
                'your changes regularly to be safe. '
                '(Reason given by $_system: $reason)',
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Below the canvas, in the warnings' orange, as it's about how labels may
/// look elsewhere. Shown even with warnings turned off, which are about
/// mistakes in the drawing, and closed with its button until the fonts
/// change.
class _FontWarningBar extends StatelessWidget {
  const _FontWarningBar(this.message, {required this.onClosed});

  final String message;
  final VoidCallback onClosed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: warningBackground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 4),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: CopyableArea(
                      child: Text(
                        message,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF222222),
                        ),
                      ),
                    ),
                  ),
                ),
                TextButton(onPressed: onClosed, child: const Text('Close')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _nameOf(String path) => path.split(RegExp(r'[\\/]')).last;

String _withoutExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}
