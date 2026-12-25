// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show AppExitResponse;

import 'package:chemkova/main.dart';
import 'package:chemkova/src/editor/coordinates.dart';
import 'package:chemkova/src/editor/drawing.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/frames.dart';
import 'package:chemkova/src/editor/geometry.dart';
import 'package:chemkova/src/editor/session.dart';
import 'package:chemkova/src/editor/view.dart';
import 'package:chemkova/src/editor/settings.dart';
import 'package:chemkova/src/editor/warnings.dart';
import 'package:chemkova/src/ui/session_store.dart';
import 'package:chemkova/src/ui/settings_store.dart';
import 'package:chemkova/src/ui/clipboard_image.dart';
import 'package:chemkova/src/ui/copyable_area.dart';
import 'package:chemkova/src/ui/drawing_canvas.dart';
import 'package:chemkova/src/ui/drawing_painter.dart';
import 'package:chemkova/src/ui/editor_screen.dart' show warningSettleDelay;
import 'package:chemkova/src/ui/label_font.dart';
import 'package:chemkova/src/ui/popup_buttons.dart';
import 'package:chemkova/src/ui/popup_buttons_dialog.dart';
import 'package:chemkova/src/ui/popup_pictures.dart';
import 'package:chemkova/src/ui/template_panel.dart';
import 'package:chemkova/src/ui/text_editing.dart';
import 'package:chemkova/src/ui/text_style_picture.dart';
import 'package:chemkova/src/ui/window_title.dart';
import 'package:chemkova_core/chemkova_core.dart'
    show
        Arrow,
        ArrowKind,
        Atom,
        Bond,
        BondOrder,
        BondStereo,
        BracketKind,
        ChemicalElement,
        Document,
        ItemRef,
        Molecule,
        Point2,
        Radical,
        TextRun,
        TextScript,
        chemKovaFormatVersion,
        expandAbbreviations,
        writeChemKovaFile,
        writeSmiles;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> click(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump();
}

/// The last title the app gave the window.
String? windowTitle;

final class MemorySessionStore implements SessionStore {
  final saved = <Session>[];

  /// While true, saving fails as on a disk that refuses the file.
  var failing = false;

  @override
  Future<void> save(Session session) async {
    if (failing) {
      throw const FileSystemException(
        'Cannot rename file',
        'session.json',
        OSError('Access is denied.', 5),
      );
    }
    saved.add(session);
  }

  var markedOutOfDate = false;

  @override
  Future<void> markOutOfDate() async => markedOutOfDate = true;
}

final class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([this.settings = const Settings()]);

  /// As last saved, by this window or another one.
  Settings settings;

  @override
  Future<Settings> load() async => settings;

  @override
  Future<void> save(Settings settings) async => this.settings = settings;
}

/// The options of the Export As popup.
const imageOption = 'Copy image';
const pdfOption = 'Save PDF…';
const svgOption = 'Save SVG image…';
const pngOption = 'Save PNG image…';
const smilesOption = 'Copy SMILES';
const molfileOption = 'Save molfile…';

const savedTitle = 'New drawing - ChemKova';
const unsavedTitle = '*New drawing - ChemKova';

const doubleTooltip =
    'Double bond (click again to put the second line on the other side)';
const wedgeTooltip =
    'Wedge, for stereochemistry: bond pointing towards you, from the '
    'stereocentre at its narrow end (click again to turn it around)';

/// The tooltip of the ring popup's Rotate Double Bonds picture.
const unsaturate = 'Unsaturate (click again to rotate the double bonds)';

void main() {
  setUp(() {
    windowTitle = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(windowChannel, (call) async {
          if (call.method == 'setTitle') windowTitle = call.arguments as String;
          return null;
        });
  });

  testWidgets('opens straight onto the drawing canvas', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());

    expect(find.byType(DrawingCanvas), findsOneWidget);
    expect(windowTitle, savedTitle);
  });

  testWidgets('the File menu lists its commands with their shortcuts', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());

    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();

    for (final command in ['New', 'Open…', 'Save', 'Save As…', 'Export As…']) {
      expect(find.text(command), findsOneWidget);
    }
    expect(find.text('Ctrl+Shift+S'), findsOneWidget);
  });

  testWidgets('one Settings menu holds every setting, under headings', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    expect(find.text('View'), findsNothing);
    expect(find.text('Style'), findsNothing);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final items = [
      'View',
      'Show Drawing Warnings',
      'Show Export Warnings on the Canvas',
      'Templates Panel',
      'Style',
      'Circled Charges',
      'Dashed Delocalisation',
      'Files',
      'Ask About Unsaved Changes When Closing',
    ];
    final tops = [
      for (final item in items) tester.getTopLeft(find.text(item)).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
  });

  testWidgets('Help → Popup Buttons lists the popups\' pictures by name', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());

    await tester.tap(find.text('Help'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(PopupButtonsDialog.title));
    await tester.pumpAndSettle();

    Finder inDialog(String text) => find.descendant(
      of: find.byType(PopupButtonsDialog),
      matching: find.text(text),
    );
    for (final section in popupButtonSections()) {
      expect(inDialog(section.title), findsOneWidget);
    }
    expect(
      inDialog(PopupButtons.bondStereo(BondStereo.wedge).tooltip),
      findsOneWidget,
    );
    expect(inDialog(PopupButtons.copy.tooltip), findsOneWidget);

    await tester.tap(inDialog('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(PopupButtonsDialog), findsNothing);
  });

  testWidgets('the undo and redo arrows line up with the menus', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());

    final menu = tester.getCenter(find.text('File')).dy;
    for (final icon in [Icons.undo, Icons.redo]) {
      expect(tester.getCenter(find.byIcon(icon)).dy, closeTo(menu, 1));
    }
  });

  testWidgets('Export As in the File menu asks for the file type', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());

    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();
    expect(find.text('Ctrl+E'), findsOneWidget);
    await tester.tap(find.text('Export As…'));
    await tester.pumpAndSettle();

    // Grouped by where the export goes, each saying what it does.
    final titles = [
      'For documents and slides',
      imageOption,
      pdfOption,
      svgOption,
      pngOption,
      'For chemistry programs and code',
      smilesOption,
      molfileOption,
    ];
    final tops = [
      for (final title in titles) tester.getTopLeft(find.text(title)).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));

    // The details stay hidden until the option's info button is clicked.
    expect(find.textContaining('300 dpi PNG'), findsNothing);
    final width = tester.getSize(find.byType(Dialog)).width;
    final info = tester.getCenter(find.byIcon(Icons.info_outline).first);
    await tester.tap(find.byIcon(Icons.info_outline).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('300 dpi PNG'), findsOneWidget);
    // The popup keeps its width, and the button stays under the pointer, so
    // it closes the details again with a second click.
    expect(tester.getSize(find.byType(Dialog)).width, width);
    expect(tester.getCenter(find.byIcon(Icons.info)), info);
    expect(find.textContaining('V2000'), findsNothing);
    await tester.tap(find.byIcon(Icons.info));
    await tester.pumpAndSettle();
    expect(find.textContaining('300 dpi PNG'), findsNothing);
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('Export As remembers the background for images', (tester) async {
    final settings = MemorySettingsStore();
    await tester.pumpWidget(ChemKovaApp(settingsStore: settings));
    Future<void> openExportAs() async {
      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export As…'));
      await tester.pumpAndSettle();
    }

    bool white() => tester
        .widget<SegmentedButton<bool>>(
          find.ancestor(
            of: find.text('White background'),
            matching: find.byType(SegmentedButton<bool>),
          ),
        )
        .selected
        .single;

    await openExportAs();
    expect(white(), isTrue);
    await tester.tap(find.text('Transparent background'));
    await tester.pumpAndSettle();
    expect(white(), isFalse);
    expect(settings.settings.whiteExportBackground, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await openExportAs();
    expect(white(), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    // Another window switched back to white.
    settings.settings = const Settings();
    await openExportAs();
    expect(white(), isTrue);
  });

  testWidgets('Export As greys out Only frames until the drawing has one', (
    tester,
  ) async {
    final settings = MemorySettingsStore();
    await tester.pumpWidget(ChemKovaApp(settingsStore: settings));
    Future<void> openExportAs() async {
      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export As…'));
      await tester.pumpAndSettle();
    }

    SegmentedButton<bool> frames() => tester.widget<SegmentedButton<bool>>(
      find.ancestor(
        of: find.text('Only frames'),
        matching: find.byType(SegmentedButton<bool>),
      ),
    );

    await openExportAs();
    expect(frames().segments.last.enabled, isFalse);
    expect(frames().selected.single, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    final editor = tester
        .widget<DrawingCanvas>(find.byType(DrawingCanvas))
        .editor;
    editor.addFrame(FramePresets.a4InWord);
    await tester.pump();

    await openExportAs();
    expect(frames().segments.last.enabled, isTrue);
    await tester.tap(find.text('Only frames'));
    await tester.pumpAndSettle();
    expect(frames().selected.single, isTrue);
    expect(settings.settings.exportOnlyFrames, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  });

  group('the label font warning', () {
    const warning = LabelFontWarning(
      message: 'Arial isn\'t installed.',
      fingerprint: '80.0,80.0',
    );

    testWidgets('shows below the canvas, even with warnings turned off', (
      tester,
    ) async {
      await tester.pumpWidget(
        ChemKovaApp(
          settings: const Settings(showWarnings: false),
          labelFontWarning: warning,
        ),
      );
      expect(find.text('Drawing warnings are hidden.'), findsOneWidget);
      expect(find.text(warning.message), findsOneWidget);
    });

    testWidgets('stays closed until the fonts change', (tester) async {
      final settings = MemorySettingsStore();
      await tester.pumpWidget(
        ChemKovaApp(settingsStore: settings, labelFontWarning: warning),
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text(warning.message), findsNothing);
      expect(settings.settings.closedFontWarning, warning.fingerprint);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ChemKovaApp(
          settings: settings.settings,
          settingsStore: settings,
          labelFontWarning: warning,
        ),
      );
      expect(find.text(warning.message), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ChemKovaApp(
          settings: settings.settings,
          settingsStore: settings,
          labelFontWarning: const LabelFontWarning(
            message: 'Arial isn\'t installed.',
            fingerprint: '90.0,90.0',
          ),
        ),
      );
      expect(find.text(warning.message), findsOneWidget);
    });

    testWidgets('shows in Export As even when closed', (tester) async {
      final settings = Settings(closedFontWarning: warning.fingerprint);
      await tester.pumpWidget(
        ChemKovaApp(
          settings: settings,
          settingsStore: MemorySettingsStore(settings),
          labelFontWarning: warning,
        ),
      );
      expect(find.text(warning.message), findsNothing);
      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export As…'));
      await tester.pumpAndSettle();
      expect(find.text(warning.message), findsOneWidget);
      // Above the images, whose labels it concerns.
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      expect(
        top(find.text(warning.message)),
        lessThan(top(find.text('Copy image'))),
      );
    });
  });

  testWidgets('Export As shows that there is more in a small window', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ChemKovaApp());
    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export As…'));
    await tester.pumpAndSettle();

    // The usual scrollbar, shown only while scrolling or hovering, and a ⌄
    // button that scrolls down until the end, where it goes away.
    final scrollbars = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(Scrollbar),
    );
    expect(scrollbars, findsOneWidget);
    expect(tester.widget<Scrollbar>(scrollbars).thumbVisibility, isNot(true));
    final arrow = find.byIcon(Icons.keyboard_arrow_down).hitTestable();
    expect(find.text(molfileOption).hitTestable(), findsNothing);
    for (var i = 0; i < 10 && arrow.evaluate().isNotEmpty; i++) {
      await tester.tap(arrow);
      await tester.pumpAndSettle();
    }
    expect(arrow, findsNothing);
    expect(find.text(molfileOption).hitTestable(), findsOneWidget);
  });

  testWidgets('Ctrl+E asks for the export file type', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.text(molfileOption), findsOneWidget);
  });

  group('SMILES export', () {
    /// What was put on the clipboard, or null for nothing.
    String? copied;

    setUp(() {
      copied = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String;
            }
            return null;
          });
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    /// Ethane, drawn by placing an atom and clicking it.
    Future<void> drawEthane(
      WidgetTester tester, {
      Settings settings = const Settings(),
    }) async {
      await tester.pumpWidget(
        ChemKovaApp(settingsStore: MemorySettingsStore(settings)),
      );
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await click(tester, centre);
      await click(tester, centre);
      await tester.pump();
    }

    Future<void> exportAsSmiles(WidgetTester tester) async {
      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export As…'));
      await tester.pumpAndSettle();
      // Warnings at the top can push it out of view in the test's window.
      await tester.ensureVisible(find.text(smilesOption));
      await tester.pumpAndSettle();
      await tester.tap(find.text(smilesOption));
      await tester.pumpAndSettle();
    }

    testWidgets('Export As copies the drawing as SMILES', (tester) async {
      await drawEthane(tester);

      await exportAsSmiles(tester);

      expect(copied, 'CC');
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(windowTitle, unsavedTitle);
    });

    /// What Export As → Copy image gives the clipboard channel.
    Future<Map<Object?, Object?>> copyImage(WidgetTester tester) async {
      Map<Object?, Object?>? image;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(clipboardChannel, (call) async {
            if (call.method == 'copyImage') {
              image = call.arguments as Map<Object?, Object?>;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(clipboardChannel, null),
      );
      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export As…'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(imageOption));
      // Drawing the PNG takes real time, which pumping doesn't give, and the
      // code around it only runs while pumping.
      for (var i = 0; i < 100 && image == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      return image!;
    }

    /// The types of the records in [emf], in order.
    List<int> recordTypes(Uint8List emf) {
      final data = ByteData.sublistView(emf);
      return [
        for (
          var offset = 0;
          offset < emf.length;
          offset += data.getUint32(offset + 4, Endian.little)
        )
          data.getUint32(offset, Endian.little),
      ];
    }

    const emfRectangle = 43;

    testWidgets('Export As copies the drawing as an EMF, an SVG, a PNG and a '
        'bitmap', (tester) async {
      await drawEthane(
        tester,
        settings: const Settings(whiteExportBackground: false),
      );

      final image = await copyImage(tester);

      final emf = image['emf']! as Uint8List;
      final png = image['png']! as Uint8List;
      expect(String.fromCharCodes(emf.sublist(40, 44)), ' EMF');
      expect(png.sublist(1, 4), 'PNG'.codeUnits);
      expect(image['svg']! as String, contains('<svg'));
      final dib = ByteData.sublistView(image['dib']! as Uint8List);
      expect(dib.getUint32(0, Endian.little), 40);
      expect(dib.getUint16(14, Endian.little), 24);
      expect(recordTypes(emf), isNot(contains(emfRectangle)));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('the image gets a white background by default', (
      tester,
    ) async {
      await drawEthane(tester);

      final image = await copyImage(tester);

      expect(recordTypes(image['emf']! as Uint8List), contains(emfRectangle));
    });

    testWidgets('the image is cut at the frame when Only frames is set', (
      tester,
    ) async {
      await drawEthane(
        tester,
        settings: const Settings(exportOnlyFrames: true),
      );
      final editor = tester
          .widget<DrawingCanvas>(find.byType(DrawingCanvas))
          .editor;
      editor.addFrame(FramePresets.a4InWord);
      await tester.pump();

      final image = await copyImage(tester);

      const intersectClipRect = 30;
      final emf = image['emf']! as Uint8List;
      expect(recordTypes(emf), contains(intersectClipRect));
      // The text area of A4 in Word: 451.28 by 697.89 points, in
      // hundredths of a millimetre, less the edge the header leaves out.
      final header = ByteData.sublistView(emf);
      expect(header.getInt32(24 + 8, Endian.little), 15920 - 1);
      expect(header.getInt32(24 + 12, Endian.little), 24620 - 1);
      expect(image['svg']! as String, contains('clip-path="url(#cut)"'));
    });

    testWidgets('known groups go in as their atoms', (tester) async {
      await drawEthane(tester);
      final editor = tester
          .widget<DrawingCanvas>(find.byType(DrawingCanvas))
          .editor;
      editor.setAtomLabel(1, 'COOH');
      await tester.pump();

      await exportAsSmiles(tester);

      expect(copied, writeSmiles(expandAbbreviations(editor.molecule)));
      expect(copied, contains('O'));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('other free-text labels go in as their element', (
      tester,
    ) async {
      await drawEthane(tester);
      final editor = tester
          .widget<DrawingCanvas>(find.byType(DrawingCanvas))
          .editor;
      editor.setAtomLabel(1, 'COQ');
      await tester.pump();

      await exportAsSmiles(tester);

      expect(copied, writeSmiles(editor.molecule));
      expect(copied, isNot(contains('COQ')));
    });

    testWidgets('Export As shows how exports differ from the drawing', (
      tester,
    ) async {
      await drawEthane(tester);
      final editor = tester
          .widget<DrawingCanvas>(find.byType(DrawingCanvas))
          .editor;
      editor.setAtomLabel(1, 'COQ');
      await tester.pump();

      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export As…'));
      await tester.pumpAndSettle();

      final warning = find.descendant(
        of: find.byType(Dialog),
        matching: find.textContaining('"COQ" isn\'t an element'),
      );
      expect(warning, findsOneWidget);
      // With the formats it concerns, not above the images.
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      expect(
        top(warning),
        greaterThan(top(find.text('For chemistry programs and code'))),
      );
      expect(top(warning), lessThan(top(find.text(smilesOption))));
      // Like all of Export As, so it can be copied.
      expect(
        find.ancestor(of: warning, matching: find.byType(CopyableArea)),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.text(smilesOption),
          matching: find.byType(CopyableArea),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Export As shows no warnings for a plain drawing', (
      tester,
    ) async {
      await drawEthane(tester);

      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export As…'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.textContaining('SMILES and molfile exports'),
        ),
        findsNothing,
      );
    });
  });

  group('holding an atom', () {
    /// From an atom to the chain end that a click on it adds, one bond length
    /// (38.4 pixels) away at 30°.
    const toEnd = Offset(33.26, -19.2);

    /// Places a methane carbon at the canvas centre and returns its position.
    Future<Offset> placeAtom(WidgetTester tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await click(tester, centre);
      await tester.pump();
      return centre;
    }

    Future<void> holdOn(WidgetTester tester, Offset position) async {
      final gesture = await tester.startGesture(position);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    TextEditingController fieldController(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!;

    testWidgets('opens its label with the text selected', (tester) async {
      final atom = await placeAtom(tester);

      await holdOn(tester, atom);

      final value = fieldController(tester).value;
      expect(value.text, 'C');
      expect(value.selection.start, 0);
      expect(value.selection.end, value.text.length);
    });

    testWidgets('typing a symbol and Enter changes the element', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.enterText(find.byType(TextField), 'O');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      await holdOn(tester, atom);
      expect(fieldController(tester).text, 'O');
    });

    testWidgets('dragging the atom moves it while its popup stays open', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);
      await tester.enterText(find.byType(TextField), 'O');
      await tester.pump();
      final editor = tester
          .widget<DrawingCanvas>(find.byType(DrawingCanvas))
          .editor;
      final atomId = editor.molecule.atoms.keys.single;
      final before = editor.pagePositionOf(atomId);
      const pixelsPerPoint = 2 * 96 / 72;

      final drag = await tester.startGesture(
        atom,
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 4; i++) {
        await drag.moveBy(const Offset(20, 10) * pixelsPerPoint);
        await tester.pump();
      }
      await drag.up();
      await tester.pumpAndSettle();

      expect(fieldController(tester).text, 'O');
      final after = editor.pagePositionOf(atomId);
      expect(after.x - before.x, closeTo(80, 3));
      expect(after.y - before.y, closeTo(40, 3));
      expect(editor.molecule.atoms[atomId]!.element.symbol, 'O');

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('its field is in the popup below it and keeps the text as '
        'typed, while the atom shows what applying it gives', (tester) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.enterText(find.byType(TextField), r'ch2oh');
      await tester.pump();

      expect(fieldController(tester).text, 'ch2oh');
      final field = tester.getRect(find.byType(TextField));
      expect(field.top, greaterThan(atom.dy));
      final trash = tester.getRect(find.byTooltip(PopupButtons.deleteTooltip));
      expect(field.bottom, lessThanOrEqualTo(trash.top));
      final painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((paint) => paint.painter)
          .whereType<DrawingPainter>()
          .single;
      final label = painter.ops.whereType<LabelOp>().last;
      expect(label.spans.map((span) => span.text).join(), 'CH2OH');

      await tester.enterText(find.byType(TextField), r'\mu-Cl');
      await tester.pump();
      expect(fieldController(tester).text, r'\mu-Cl');
    });

    testWidgets('Esc applies the label, as Enter does', (tester) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.enterText(find.byType(TextField), 'O');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      await holdOn(tester, atom);
      expect(fieldController(tester).text, 'O');
    });

    testWidgets('free text is kept and explained below the canvas', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.enterText(find.byType(TextField), 'COQ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('"COQ" isn\'t an element'), findsOneWidget);
    });

    testWidgets('Expand Label draws a typed group as its atoms', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);
      expect(find.text('Expand'), findsNothing);

      await tester.enterText(find.byType(TextField), 'OMe');
      await tester.pump();
      await tester.tap(find.text('Expand'));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      final molecule = tester
          .widget<DrawingCanvas>(find.byType(DrawingCanvas))
          .editor
          .molecule;
      expect(
        molecule.atoms.values.map((atom) => atom.alias),
        everyElement(isNull),
      );
      expect(
        molecule.atoms.values.map((atom) => atom.element.symbol).toList()
          ..sort(),
        ['C', 'O'],
      );
    });

    testWidgets('Expand draws R_2 at a bond\'s end as two R atoms', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await tester.pump();
      await holdOn(tester, atom + toEnd);
      await tester.enterText(find.byType(TextField), 'R_2');
      await tester.pump();
      await tester.tap(find.text('Expand'));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      final molecule = tester
          .widget<DrawingCanvas>(find.byType(DrawingCanvas))
          .editor
          .molecule;
      expect(molecule.bonds, hasLength(2));
      expect(
        molecule.atoms.values.map((atom) => atom.alias).toList()
          ..sort((a, b) => (a ?? '').compareTo(b ?? '')),
        [null, 'R', 'R'],
      );
    });

    testWidgets('Enter on an emptied label leaves the atom as it was', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      final editor = tester
          .widget<DrawingCanvas>(find.byType(DrawingCanvas))
          .editor;
      final before = editor.molecule;
      await holdOn(tester, atom);

      await tester.enterText(find.byType(TextField), '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(editor.molecule, same(before));
    });

    testWidgets('impossible hydrogens are explained below the canvas', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await tester.pump();
      expect(find.textContaining('normally forms'), findsNothing);
      // The chain end, one bond length (38.4 pixels) away at 30°.
      final end = atom + const Offset(33.26, -19.2);

      await holdOn(tester, end);
      await tester.enterText(find.byType(TextField), 'CH2');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      // Drawing on could give the carbon its bonds, so it waits for a pause.
      expect(find.textContaining('normally forms'), findsNothing);
      await tester.pump(warningSettleDelay);
      expect(
        find.textContaining('C has 3 bonds, but normally forms 4.'),
        findsOneWidget,
      );
    });

    testWidgets('a warning that waits doesn\'t show in the middle of a drag '
        'longer than the pause', (tester) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await tester.pump();
      final end = atom + const Offset(33.26, -19.2);
      await holdOn(tester, end);
      await tester.enterText(find.byType(TextField), 'CH2');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      final drag = await tester.startGesture(
        atom,
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(atom + const Offset(-30, 30));
      await tester.pump(warningSettleDelay);
      expect(find.textContaining('normally forms'), findsNothing);

      await drag.up();
      await tester.pump();
      expect(find.textContaining('normally forms'), findsNothing);
      await tester.pump(warningSettleDelay);
      expect(find.textContaining('normally forms'), findsOneWidget);
    });

    /// Also pauses long enough for a warning that waits to show.
    Future<void> setLabel(WidgetTester tester, Offset atom, String text) async {
      await holdOn(tester, atom);
      await tester.enterText(find.byType(TextField), text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.pump(warningSettleDelay);
    }

    Future<void> pressCtrlE(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    testWidgets('shortcuts still work after editing a label', (tester) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await pressCtrlE(tester);

      expect(find.text(molfileOption), findsOneWidget);
    });

    testWidgets('shortcuts still work after clicking the canvas', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await click(tester, atom + const Offset(200, 100));
      await tester.pump();

      await pressCtrlE(tester);

      expect(find.text(molfileOption), findsOneWidget);
    });

    testWidgets('warnings can be compact, listed in full or turned off', (
      tester,
    ) async {
      // Two separate chains whose ends get impossible hydrogen counts.
      final first = await placeAtom(tester);
      final second = first + const Offset(0, 120);
      await click(tester, first);
      await click(tester, second);
      await click(tester, second);
      await tester.pump();
      await setLabel(tester, first + toEnd, 'CH2');
      await setLabel(tester, second + toEnd, 'CH');
      final message = find.textContaining('but normally forms 4');

      expect(message, findsOneWidget);
      await tester.tap(find.text('Show all 2'));
      await tester.pumpAndSettle();
      expect(message, findsNWidgets(2));

      // Both are likely mistakes, so it turns them off without asking.
      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      expect(find.text('Turn Off Drawing Warnings'), findsNothing);
      expect(message, findsNothing);
      expect(find.text('Drawing warnings are hidden.'), findsOneWidget);

      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(message, findsOneWidget);
    });

    testWidgets('Turn off asks which kind when both are listed', (
      tester,
    ) async {
      final first = await placeAtom(tester);
      final second = first + const Offset(0, 120);
      await click(tester, first);
      await click(tester, second);
      await click(tester, second);
      await tester.pump();
      await setLabel(tester, first + toEnd, 'CH2');
      await setLabel(tester, second + toEnd, 'Pol');
      final mistake = find.textContaining('but normally forms 4');
      final export = find.textContaining('"Pol" isn\'t an element');
      await tester.tap(find.text('Show all 2'));
      await tester.pumpAndSettle();
      expect(mistake, findsOneWidget);
      expect(export, findsOneWidget);

      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show Export Warnings Only in Export As'));
      await tester.pumpAndSettle();
      expect(mistake, findsOneWidget);
      expect(export, findsNothing);

      // Only a likely mistake is listed now, so it doesn't ask.
      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      expect(mistake, findsNothing);
      expect(find.text('Drawing warnings are hidden.'), findsOneWidget);
    });

    testWidgets('says drawing warnings are hidden beside export warnings', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await tester.pump();
      await setLabel(tester, atom + toEnd, 'Pol');
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show Drawing Warnings'));
      await tester.pumpAndSettle();

      expect(find.textContaining('"Pol" isn\'t an element'), findsOneWidget);
      expect(find.text('Drawing warnings are hidden.'), findsOneWidget);
    });

    testWidgets('Turn on lets either or both be chosen when both are off', (
      tester,
    ) async {
      const off = Settings(showWarnings: false, exportWarningsOnCanvas: false);
      final store = MemorySettingsStore(off);
      await tester.pumpWidget(ChemKovaApp(settings: off, settingsStore: store));
      const reminder = 'Drawing warnings are hidden.';
      expect(find.text(reminder), findsOneWidget);

      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(find.text('Turn On Drawing Warnings'), findsOneWidget);
      expect(find.text('Show Export Warnings on the Canvas'), findsOneWidget);
      await tester.tap(find.text('Turn On Both'));
      await tester.pumpAndSettle();

      expect(find.text(reminder), findsNothing);
      expect(store.settings.showWarnings, isTrue);
      expect(store.settings.exportWarningsOnCanvas, isTrue);
    });

    testWidgets('Turn off can turn off both kinds listed', (tester) async {
      final store = MemorySettingsStore();
      await tester.pumpWidget(ChemKovaApp(settingsStore: store));
      final atom = tester.getCenter(find.byType(DrawingCanvas));
      final other = atom + const Offset(0, 120);
      for (final position in [atom, atom, other, other]) {
        await click(tester, position);
      }
      await tester.pump();
      await setLabel(tester, atom + toEnd, 'CH2');
      await setLabel(tester, other + toEnd, 'Pol');

      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turn Off Both'));
      await tester.pumpAndSettle();

      expect(find.textContaining('but normally forms 4'), findsNothing);
      expect(find.textContaining('"Pol" isn\'t an element'), findsNothing);
      expect(store.settings.showWarnings, isFalse);
      expect(store.settings.exportWarningsOnCanvas, isFalse);
    });

    testWidgets('warnings can be selected for copying', (tester) async {
      final atom = await placeAtom(tester);
      await setLabel(tester, atom, 'CH2');

      expect(
        find.ancestor(
          of: find.textContaining('but normally forms 4'),
          matching: find.byType(SelectionArea),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a single warning too long for its line can be shown whole', (
      tester,
    ) async {
      // Test fonts draw each letter a square, so it overflows 800 pixels.
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await tester.pump();
      await holdOn(tester, atom + toEnd / 2);
      await tester.tap(find.byTooltip(wedgeTooltip));
      await tester.pumpAndSettle();
      await tester.pump(warningSettleDelay);
      final message = find.textContaining('The wedge at C doesn\'t mark');
      expect(tester.widget<Text>(message).maxLines, 1);

      await tester.tap(find.text('Show all'));
      await tester.pumpAndSettle();

      expect(tester.widget<Text>(message).maxLines, isNull);
      expect(find.text('1 warning'), findsOneWidget);
    });

    testWidgets('two quick clicks on an atom add two bonds', (tester) async {
      final atom = await placeAtom(tester);

      await tester.tapAt(atom);
      await tester.tapAt(atom);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(
        tester
            .widget<DrawingCanvas>(find.byType(DrawingCanvas))
            .editor
            .molecule
            .atoms,
        hasLength(3),
      );
    });

    Future<void> pressCtrl(
      WidgetTester tester,
      LogicalKeyboardKey key, {
      bool shift = false,
    }) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    testWidgets('Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z undo and redo', (
      tester,
    ) async {
      await placeAtom(tester);
      expect(windowTitle, unsavedTitle);

      await pressCtrl(tester, LogicalKeyboardKey.keyZ);
      // Back at the saved drawing, so nothing is unsaved.
      expect(windowTitle, savedTitle);

      await pressCtrl(tester, LogicalKeyboardKey.keyY);
      expect(windowTitle, unsavedTitle);

      await pressCtrl(tester, LogicalKeyboardKey.keyZ);
      await pressCtrl(tester, LogicalKeyboardKey.keyZ, shift: true);
      expect(windowTitle, unsavedTitle);
    });

    testWidgets('the arrow buttons undo and redo', (tester) async {
      await placeAtom(tester);
      IconButton button(IconData icon) =>
          tester.widget<IconButton>(find.widgetWithIcon(IconButton, icon));

      await tester.tap(find.byIcon(Icons.undo));
      await tester.pump();
      expect(windowTitle, savedTitle);
      expect(button(Icons.undo).onPressed, isNull);

      await tester.tap(find.byIcon(Icons.redo));
      await tester.pump();
      expect(windowTitle, unsavedTitle);
      expect(button(Icons.redo).onPressed, isNull);
    });

    testWidgets('Ctrl+Z in a label leaves the drawing alone', (tester) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await pressCtrl(tester, LogicalKeyboardKey.keyZ);

      expect(find.byType(TextField), findsOneWidget);
      expect(windowTitle, unsavedTitle);
    });

    testWidgets('the undo button closes the label of a removed atom', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.tap(find.byIcon(Icons.undo));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(windowTitle, savedTitle);
    });

    Molecule drawnMolecule(WidgetTester tester) => tester
        .widget<DrawingCanvas>(find.byType(DrawingCanvas))
        .editor
        .molecule;

    testWidgets('clicking away keeps the typed label, like Enter', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);
      await tester.enterText(find.byType(TextField), 'O');

      await click(tester, atom + const Offset(200, 100));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      // The click only closed the label, without placing an atom.
      expect(drawnMolecule(tester).atoms, hasLength(1));
      expect(drawnMolecule(tester).atoms.values.single.element.symbol, 'O');
    });

    testWidgets('clicking a menu keeps the typed label too', (tester) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);
      await tester.enterText(find.byType(TextField), 'N');

      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(drawnMolecule(tester).atoms.values.single.element.symbol, 'N');
    });

    testWidgets('clicking away from an emptied label changes nothing', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      final before = drawnMolecule(tester);
      await holdOn(tester, atom);
      await tester.enterText(find.byType(TextField), '');

      await click(tester, atom + const Offset(200, 100));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(drawnMolecule(tester), same(before));
    });

    testWidgets('the label popup deletes its atom', (tester) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(drawnMolecule(tester).atoms, isEmpty);
    });

    testWidgets('holding an atom and dragging on moves it', (tester) async {
      final atom = await placeAtom(tester);
      final before = drawnMolecule(tester).atoms.values.single.position;

      final gesture = await tester.startGesture(atom);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      // Picked up, shown selected, and the label only opens on letting go.
      expect(find.byType(TextField), findsNothing);
      expect(
        tester
            .widget<DrawingCanvas>(find.byType(DrawingCanvas))
            .editor
            .selectedAtomIds,
        hasLength(1),
      );
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      final molecule = drawnMolecule(tester);
      expect(find.byType(TextField), findsNothing);
      expect(molecule.atoms, hasLength(1));
      expect(molecule.bonds, isEmpty);
      expect(molecule.atoms.values.single.position.x, greaterThan(before.x));
    });

    testWidgets('letting go of a held atom leaves it where it was', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      final before = drawnMolecule(tester);

      await holdOn(tester, atom);

      expect(find.byType(TextField), findsOneWidget);
      expect(drawnMolecule(tester), same(before));
      expect(
        tester
            .widget<DrawingCanvas>(find.byType(DrawingCanvas))
            .editor
            .selectedAtomIds,
        isEmpty,
      );
    });

    testWidgets('holding a bond offers its orders and Delete', (tester) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await tester.pump();

      await holdOn(tester, atom + toEnd / 2);
      for (final tooltip in ['Single bond', doubleTooltip, 'Triple bond']) {
        expect(find.byTooltip(tooltip), findsOneWidget);
      }
      expect(find.byTooltip('Delete'), findsOneWidget);
      await tester.tap(find.byTooltip('Triple bond'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Triple bond'), findsNothing);
      expect(drawnMolecule(tester).bonds.values.single.order, BondOrder.triple);
    });

    testWidgets('Wedge in the popup makes a wedge, and again turns it', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await tester.pump();

      // The popup stays open, so the same button turns it around.
      await holdOn(tester, atom + toEnd / 2);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip(wedgeTooltip));
        await tester.pumpAndSettle();
      }

      final wedge = drawnMolecule(tester).bonds.values.single;
      expect(wedge.stereo, BondStereo.wedge);
      expect(wedge.begin, 1);
    });

    testWidgets('the dashed double and triple bonds in the popup dash a '
        'line, and again dash the other or more', (tester) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await click(tester, atom + toEnd);
      await tester.pump();
      final dashedDouble = PopupButtons.dashedBond(BondOrder.double).tooltip;
      final dashedTriple = PopupButtons.dashedBond(BondOrder.triple).tooltip;

      await holdOn(tester, atom + toEnd / 2);
      await tester.tap(find.byTooltip(dashedDouble));
      await tester.pumpAndSettle();
      var bond = drawnMolecule(tester).bonds[0]!;
      expect(bond.order, BondOrder.double);
      expect(bond.dashedLines, 1);
      expect(bond.doubleBondSide, isNull);

      // The popup stays open, so the same button switches the side.
      await tester.tap(find.byTooltip(dashedDouble));
      await tester.pumpAndSettle();
      bond = drawnMolecule(tester).bonds[0]!;
      expect(bond.dashedLines, 1);
      expect(bond.doubleBondSide, isNotNull);

      // One outer line, the other, both, all three, then one again.
      for (final dashed in [1, 1, 2, 3, 1]) {
        await tester.tap(find.byTooltip(dashedTriple));
        await tester.pumpAndSettle();
        bond = drawnMolecule(tester).bonds[0]!;
        expect(bond.order, BondOrder.triple);
        expect(bond.dashedLines, dashed);
      }

      await tester.tap(find.byTooltip('Triple bond'));
      await tester.pumpAndSettle();
      expect(drawnMolecule(tester).bonds[0]!.dashedLines, 0);
    });

    testWidgets('Double in the popup of a double bond switches its side', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await click(tester, atom + toEnd);
      await tester.pump();
      await holdOn(tester, atom + toEnd / 2);
      await tester.tap(find.byTooltip(doubleTooltip));
      await tester.pumpAndSettle();
      expect(drawnMolecule(tester).bonds[0]!.doubleBondSide, isNull);

      // The popup stays open, so the same button switches the side.
      await tester.tap(find.byTooltip(doubleTooltip));
      await tester.pumpAndSettle();

      final bond = drawnMolecule(tester).bonds[0]!;
      expect(bond.order, BondOrder.double);
      expect(bond.doubleBondSide, isNotNull);
      // The popup stays open, so it can be switched back.
      expect(find.byTooltip(doubleTooltip), findsOneWidget);
    });

    testWidgets('a bond popup stays inside the window at its corner', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final canvas = tester.getRect(find.byType(DrawingCanvas));
      final atom = Offset(canvas.right - 20, canvas.bottom - 10);
      await click(tester, atom);
      await click(tester, atom);
      await tester.pump();

      await holdOn(tester, atom + toEnd / 2);

      for (final part in [
        find.byTooltip('Single bond'),
        find.byTooltip('Delete'),
      ]) {
        final rect = tester.getRect(part);
        expect(canvas.contains(rect.topLeft), isTrue);
        expect(canvas.contains(rect.bottomRight), isTrue);
      }
      // Above the bond, as there's no room below.
      expect(
        tester.getRect(find.byTooltip('Single bond')).bottom,
        lessThan((atom + toEnd / 2).dy),
      );
    });

    testWidgets('two quick clicks on a bond raise its order twice', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await tester.pump();

      await tester.tapAt(atom + toEnd / 2);
      await tester.tapAt(atom + toEnd / 2);
      await tester.pumpAndSettle();

      expect(find.byTooltip('Delete'), findsNothing);
      expect(drawnMolecule(tester).bonds.values.single.order, BondOrder.triple);
    });

    Future<void> rightClick(WidgetTester tester, Offset position) async {
      await tester.tapAt(
        position,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a bond crossing another can go in front or behind', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = tester
          .widget<DrawingCanvas>(find.byType(DrawingCanvas))
          .editor;
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      const pixelsPerPoint = 2 * 96 / 72;
      // An X of two bonds crossing at (100, 100) on the page.
      Atom at(double x, double y) =>
          Atom(ChemicalElement.parse('C'), position: pageToModel(Point2(x, y)));
      editor.load(
        Document(
          molecule: Molecule(
            atoms: {
              0: at(70, 70),
              1: at(130, 130),
              2: at(70, 130),
              3: at(130, 70),
            },
            bonds: {0: const Bond(0, 1), 1: const Bond(2, 3)},
          ),
        ),
      );
      await tester.pump();
      final firstBond = origin + const Offset(85, 85) * pixelsPerPoint;

      await rightClick(tester, firstBond);
      expect(find.byTooltip('Move to back'), findsNothing);
      await tester.tap(find.byTooltip('Bring to front'));
      await tester.pumpAndSettle();
      expect(editor.molecule.bonds.keys, [1, 0]);

      // The popup closes, so it's opened again for the other way.
      expect(find.byTooltip('Move to back'), findsNothing);
      await rightClick(tester, firstBond);
      expect(find.byTooltip('Bring to front'), findsNothing);
      await tester.tap(find.byTooltip('Move to back'));
      await tester.pumpAndSettle();
      expect(editor.molecule.bonds.keys, [0, 1]);

      editor.undo();
      expect(editor.molecule.bonds.keys, [1, 0]);
    });

    testWidgets('right-clicking opens the atom and bond popups', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await click(tester, atom + toEnd);
      await tester.pump();
      final before = drawnMolecule(tester);
      // The label field opens to the right of its atom, so the first bond
      // stays clear of the far end's field. Tests draw every letter as a
      // square, which makes the field wider than in the app.
      final farEnd = atom + Offset(2 * toEnd.dx, 0);

      await rightClick(tester, farEnd);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byTooltip('Delete'), findsOneWidget);

      await rightClick(tester, atom + toEnd / 2);
      expect(find.byType(TextField), findsNothing);
      expect(find.byTooltip(doubleTooltip), findsOneWidget);

      await rightClick(tester, atom + const Offset(-150, 100));
      expect(find.byTooltip('Delete'), findsNothing);
      expect(drawnMolecule(tester), same(before));
    });

    testWidgets('Esc closes the bond popup', (tester) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await tester.pump();
      await holdOn(tester, atom + toEnd / 2);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byTooltip('Delete'), findsNothing);
    });

    Future<void> hoverOver(WidgetTester tester, Offset position) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(position);
      await tester.pump();
    }

    testWidgets('Delete deletes the bond the pointer is over', (tester) async {
      final atom = await placeAtom(tester);
      await click(tester, atom);
      await click(tester, atom + toEnd);
      await tester.pump();

      await hoverOver(tester, atom + toEnd / 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();

      // The bond's lone end went too, the other end is still bonded.
      expect(drawnMolecule(tester).atoms, hasLength(2));
      expect(drawnMolecule(tester).bonds, hasLength(1));
    });

    testWidgets('Backspace deletes the atom the pointer is over', (
      tester,
    ) async {
      final atom = await placeAtom(tester);

      await hoverOver(tester, atom);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();

      expect(drawnMolecule(tester).atoms, isEmpty);
    });

    testWidgets(
      'a letter changes the element of the atom the pointer is over',
      (tester) async {
        final atom = await placeAtom(tester);
        await hoverOver(tester, atom);

        await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
        await tester.pump();
        expect(drawnMolecule(tester).atoms.values.single.element.symbol, 'O');

        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expect(drawnMolecule(tester).atoms.values.single.element.symbol, 'Cl');

        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
        await tester.pump();
        expect(drawnMolecule(tester).atoms.values.single.element.symbol, 'Cl');
      },
    );

    testWidgets('two letters typed quickly make a two-letter element', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await hoverOver(tester, atom);
      String symbol() =>
          drawnMolecule(tester).atoms.values.single.element.symbol;

      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pump();
      expect(symbol(), 'B');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pump();
      expect(symbol(), 'Br');

      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pump(const Duration(seconds: 1));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.pump();
      expect(symbol(), 'F');

      await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.pump();
      expect(symbol(), 'O');
      final molecule = drawnMolecule(tester);
      expect(molecule.hydrogenCount(molecule.atoms.keys.single), 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
      await tester.pump(const Duration(seconds: 1));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.pump();
      expect(symbol(), 'H');
    });

    testWidgets('a letter typed in a label doesn\'t change the atom', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
      await tester.pump();

      expect(find.byType(TextField), findsOneWidget);
      expect(drawnMolecule(tester).atoms.values.single.element.symbol, 'C');
    });

    testWidgets('Charge + and Charge − in the popup step the charge', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);
      int charge() => drawnMolecule(tester).atoms.values.single.charge;

      await tester.tap(find.byTooltip('Charge + (key +)'));
      await tester.pumpAndSettle();
      expect(charge(), 1);
      // The label stays open with the new charge, ready for another step.
      expect(fieldController(tester).text, 'C+');
      await tester.tap(find.byTooltip('Charge + (key +)'));
      await tester.pumpAndSettle();
      expect(charge(), 2);
      await tester.tap(find.byTooltip('Charge − (key −)'));
      await tester.pumpAndSettle();
      expect(charge(), 1);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(charge(), 1);
      expect(drawnMolecule(tester).atoms.values.single.element.symbol, 'C');
    });

    testWidgets('+ and − change the charge of the atom under the pointer', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await hoverOver(tester, atom);
      int charge() => drawnMolecule(tester).atoms.values.single.charge;

      await tester.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
      await tester.pump();
      expect(charge(), 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.minus);
      await tester.sendKeyEvent(LogicalKeyboardKey.minus);
      await tester.pump();
      expect(charge(), -1);
    });

    group('a charge, electron pair or radical', () {
      Editor editorOf(WidgetTester tester) =>
          tester.widget<DrawingCanvas>(find.byType(DrawingCanvas)).editor;

      /// Where [chargeAtomId]'s charge or [electronMark] is on the screen.
      Offset markOnScreen(
        WidgetTester tester, {
        int? chargeAtomId,
        ElectronMarkRef? electronMark,
      }) {
        final editor = editorOf(tester);
        final (:topLeft, :bottomRight) = editor.markBounds(
          chargeAtomId: chargeAtomId,
          electronMark: electronMark,
        )!;
        final centre = editor.view.toScreen(
          Point2(
            (topLeft.x + bottomRight.x) / 2,
            (topLeft.y + bottomRight.y) / 2,
          ),
        );
        return tester.getTopLeft(find.byType(DrawingCanvas)) +
            Offset(centre.x, centre.y);
      }

      testWidgets('opens its popup with a click, whose trash can takes the '
          'charge off', (tester) async {
        final atom = await placeAtom(tester);
        await hoverOver(tester, atom);
        await tester.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
        await tester.pump();
        final atomId = drawnMolecule(tester).atoms.keys.single;

        await click(tester, markOnScreen(tester, chargeAtomId: atomId));
        await tester.pumpAndSettle();

        // The click neither added a bond nor opened the atom's label.
        expect(drawnMolecule(tester).atoms, hasLength(1));
        expect(find.byType(TextField), findsNothing);
        await tester.tap(find.byTooltip('Delete'));
        await tester.pumpAndSettle();
        expect(drawnMolecule(tester).atoms.values.single.charge, 0);
        expect(find.byTooltip('Delete'), findsNothing);
      });

      testWidgets('a double click leaves its popup open', (tester) async {
        final atom = await placeAtom(tester);
        await hoverOver(tester, atom);
        expect(editorOf(tester).addHoveredRadical(), isTrue);
        await tester.pump();
        final atomId = drawnMolecule(tester).atoms.keys.single;
        final dot = markOnScreen(
          tester,
          electronMark: (atomId: atomId, index: 0),
        );

        await tester.tapAt(dot);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(dot);
        await tester.pumpAndSettle();

        expect(find.byTooltip('Delete'), findsOneWidget);
      });

      testWidgets('right-clicking an electron pair opens its popup, and '
          'Delete takes that pair off', (tester) async {
        final atom = await placeAtom(tester);
        await hoverOver(tester, atom);
        final editor = editorOf(tester);
        expect(editor.addHoveredElectronPair(), isTrue);
        expect(editor.addHoveredElectronPair(), isTrue);
        await tester.pump();
        final atomId = drawnMolecule(tester).atoms.keys.single;

        await rightClick(
          tester,
          markOnScreen(tester, electronMark: (atomId: atomId, index: 1)),
        );
        expect(find.byType(TextField), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();

        expect(
          drawnMolecule(tester).atoms.values.single.electronPairs,
          hasLength(1),
        );
        expect(find.byTooltip('Delete'), findsNothing);
      });

      testWidgets('holding a radical electron and letting go opens its '
          'popup', (tester) async {
        final atom = await placeAtom(tester);
        await hoverOver(tester, atom);
        expect(editorOf(tester).addHoveredRadical(), isTrue);
        await tester.pump();
        final atomId = drawnMolecule(tester).atoms.keys.single;

        await holdOn(
          tester,
          markOnScreen(tester, electronMark: (atomId: atomId, index: 0)),
        );
        await tester.tap(find.byTooltip('Delete'));
        await tester.pumpAndSettle();

        expect(
          drawnMolecule(tester).atoms.values.single.radical,
          Radical.none,
        );
      });
    });

    testWidgets('Backspace in a label only deletes text', (tester) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();

      expect(find.byType(TextField), findsOneWidget);
      expect(drawnMolecule(tester).atoms, hasLength(1));
    });

    testWidgets('a short click still extends the atom', (tester) async {
      final atom = await placeAtom(tester);

      await click(tester, atom);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(windowTitle, unsavedTitle);
    });
  });

  testWidgets('Settings → Circled Charges is a setting of every window', (
    tester,
  ) async {
    final settings = MemorySettingsStore();
    await tester.pumpWidget(ChemKovaApp(settingsStore: settings));
    final editor = tester
        .widget<DrawingCanvas>(find.byType(DrawingCanvas))
        .editor;
    Future<void> openSettings() async {
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
    }

    await openSettings();
    // Below the bottom of the test's window, as the panel scrolls.
    await tester.ensureVisible(find.text('Circled Charges'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Circled Charges'));
    await tester.pumpAndSettle();
    expect(settings.settings.circledCharges, isTrue);
    expect(editor.circledCharges, isTrue);
    // A second click on Settings closes the panel, which stays open after a
    // change.
    await openSettings();
    expect(find.text('Circled Charges'), findsNothing);

    // Another window switched it off.
    settings.settings = const Settings();
    await openSettings();
    expect(editor.circledCharges, isFalse);
  });

  testWidgets('Settings → Show Drawing Warnings turns them off and on', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    Future<void> toggle() async {
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show Drawing Warnings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
    }

    const reminder = 'Drawing warnings are hidden.';
    await toggle();
    expect(find.text(reminder), findsOneWidget);

    await toggle();
    expect(find.text(reminder), findsNothing);
  });

  testWidgets('clicking the canvas to close a menu draws nothing', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    // Clear of the open File menu, which reaches down into the canvas.
    final point =
        tester.getRect(find.byType(DrawingCanvas)).centerRight -
        const Offset(100, 0);
    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();

    await click(tester, point);
    await tester.pumpAndSettle();
    expect(find.text('New'), findsNothing);
    expect(windowTitle, savedTitle);

    await click(tester, point);
    await tester.pump();
    expect(windowTitle, unsavedTitle);
  });

  group('New with unsaved changes', () {
    Future<void> chooseNew(WidgetTester tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      await click(tester, tester.getCenter(find.byType(DrawingCanvas)));
      await tester.pump();
      await tester.tap(find.text('File'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New'));
      await tester.pumpAndSettle();
    }

    DrawingCanvas canvas(WidgetTester tester) =>
        tester.widget<DrawingCanvas>(find.byType(DrawingCanvas));

    testWidgets('offers Save, Don\'t Save and Cancel', (tester) async {
      await chooseNew(tester);
      expect(find.text('Save changes first?'), findsOneWidget);
      for (final choice in ['Save', 'Don\'t Save', 'Cancel']) {
        expect(find.widgetWithText(TextButton, choice), findsOneWidget);
      }
    });

    testWidgets('Cancel keeps the drawing', (tester) async {
      await chooseNew(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(canvas(tester).editor.molecule.atoms, hasLength(1));
      expect(windowTitle, unsavedTitle);
    });

    testWidgets('Don\'t Save starts a new drawing', (tester) async {
      await chooseNew(tester);
      await tester.tap(find.text('Don\'t Save'));
      await tester.pumpAndSettle();
      expect(canvas(tester).editor.molecule.atoms, isEmpty);
      expect(windowTitle, savedTitle);
    });
  });

  testWidgets('the click that activates the window draws nothing', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    final centre = tester.getCenter(find.byType(DrawingCanvas));
    final binding = tester.binding;

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await click(tester, centre);
    await tester.pump();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await click(tester, centre);
    await tester.pump();

    expect(windowTitle, savedTitle);
  });

  testWidgets('a lost mouse release does not block drawing', (tester) async {
    await tester.pumpWidget(const ChemKovaApp());
    final centre = tester.getCenter(find.byType(DrawingCanvas));
    const mouse = PointerDeviceKind.mouse;
    await tester.sendEventToBinding(
      PointerAddedEvent(device: 7, kind: mouse, position: centre),
    );

    // This press is never released, as when a file dialog closes on a
    // double-click.
    await tester.sendEventToBinding(
      PointerDownEvent(
        pointer: 1,
        device: 7,
        kind: mouse,
        buttons: kPrimaryMouseButton,
        position: centre,
      ),
    );
    final elsewhere = centre + const Offset(100, 0);
    await tester.sendEventToBinding(
      PointerDownEvent(
        pointer: 2,
        device: 7,
        kind: mouse,
        buttons: kPrimaryMouseButton,
        position: elsewhere,
      ),
    );
    await tester.sendEventToBinding(
      PointerUpEvent(pointer: 2, device: 7, kind: mouse, position: elsewhere),
    );
    await tester.pump(kDoubleTapTimeout);

    expect(windowTitle, unsavedTitle);
  });

  group('the session', () {
    final methane = Document(
      molecule: Molecule(atoms: {0: Atom(ChemicalElement.parse('C'))}),
    );

    Session methaneFile({required int historyIndex}) => Session(
      history: [Document(), methane],
      historyIndex: historyIndex,
      savedIndex: 1,
      path: r'C:\drawings\methane.chemkova',
      importedFrom: null,
      baseName: 'methane',
      warningDisplay: WarningDisplay.compact,
    );

    testWidgets('is saved shortly after each change', (tester) async {
      final store = MemorySessionStore();
      await tester.pumpWidget(ChemKovaApp(sessionStore: store));
      final centre = tester.getCenter(find.byType(DrawingCanvas));

      await tester.pump(const Duration(seconds: 1));
      expect(store.saved, isEmpty);
      await click(tester, centre);
      await tester.pump(const Duration(seconds: 1));

      final session = store.saved.single;
      expect(session.history, hasLength(2));
      expect(session.historyIndex, 1);
      expect(session.savedIndex, 0);
      expect(session.history[1].molecule.atoms, hasLength(1));
    });

    testWidgets('says when it can\'t be saved, until it can again', (
      tester,
    ) async {
      final store = MemorySessionStore()..failing = true;
      await tester.pumpWidget(ChemKovaApp(sessionStore: store));
      await click(tester, tester.getCenter(find.byType(DrawingCanvas)));
      await tester.pump(const Duration(seconds: 1));

      expect(
        find.textContaining('can\'t save the current session'),
        findsOneWidget,
      );
      expect(find.textContaining(': Access is denied.'), findsOneWidget);

      store.failing = false;
      await tester.pump(const Duration(seconds: 5));
      expect(
        find.textContaining('can\'t save the current session'),
        findsNothing,
      );
      expect(store.saved.single.history, hasLength(2));
    });

    /// Closes the window as its close button would, and returns whether it
    /// closed, after answering the question it asks with [answer], if any.
    Future<bool> closeWindow(WidgetTester tester, {String? answer}) async {
      final response = tester.binding.handleRequestAppExit();
      await tester.pumpAndSettle();
      if (answer != null) {
        await tester.tap(find.text(answer));
        await tester.pumpAndSettle();
      }
      return await response == AppExitResponse.exit;
    }

    const question = 'Save changes before closing?';

    testWidgets('closes without asking while it keeps unsaved changes', (
      tester,
    ) async {
      final store = MemorySessionStore();
      await tester.pumpWidget(ChemKovaApp(sessionStore: store));
      await click(tester, tester.getCenter(find.byType(DrawingCanvas)));

      expect(await closeWindow(tester), isTrue);
      expect(find.text(question), findsNothing);
      expect(store.saved.last.history, hasLength(2));
      expect(store.markedOutOfDate, isFalse);
    });

    testWidgets('closes without asking when nothing is unsaved', (
      tester,
    ) async {
      final store = MemorySessionStore()..failing = true;
      await tester.pumpWidget(ChemKovaApp(sessionStore: store));

      expect(await closeWindow(tester), isTrue);
      expect(find.text(question), findsNothing);
    });

    testWidgets('asks to save on closing when it can\'t be saved', (
      tester,
    ) async {
      final store = MemorySessionStore()..failing = true;
      await tester.pumpWidget(ChemKovaApp(sessionStore: store));
      await click(tester, tester.getCenter(find.byType(DrawingCanvas)));
      await tester.pump(const Duration(seconds: 1));

      expect(await closeWindow(tester, answer: 'Cancel'), isFalse);
      expect(find.text(question), findsNothing);
      expect(windowTitle, unsavedTitle);

      expect(store.markedOutOfDate, isFalse);

      expect(await closeWindow(tester, answer: 'Don\'t Save'), isTrue);
      expect(store.markedOutOfDate, isTrue);
    });

    testWidgets('asks to save on closing without a session store', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      await click(tester, tester.getCenter(find.byType(DrawingCanvas)));

      final response = tester.binding.handleRequestAppExit();
      await tester.pumpAndSettle();
      expect(find.text(question), findsOneWidget);
      expect(find.textContaining('doesn\'t keep sessions'), findsOneWidget);

      // Closing again while it asks doesn't ask twice.
      final again = tester.binding.handleRequestAppExit();
      await tester.pumpAndSettle();
      expect(find.text(question), findsOneWidget);

      await tester.tap(find.text('Don\'t Save'));
      await tester.pumpAndSettle();
      expect(await response, AppExitResponse.exit);
      expect(await again, AppExitResponse.exit);
    });

    group('with Ask About Unsaved Changes When Closing', () {
      const askOnClosing = Settings(askAboutUnsavedChangesWhenClosing: true);

      testWidgets('the Settings menu turns it on and saves it', (
        tester,
      ) async {
        final settings = MemorySettingsStore();
        await tester.pumpWidget(ChemKovaApp(settingsStore: settings));

        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        // Below the bottom of the test's window, as the menu scrolls.
        final item = find.text('Ask About Unsaved Changes When Closing');
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();

        expect(settings.settings, askOnClosing);
      });

      testWidgets('asks although the session keeps the changes', (
        tester,
      ) async {
        final store = MemorySessionStore();
        await tester.pumpWidget(
          ChemKovaApp(sessionStore: store, settings: askOnClosing),
        );
        await click(tester, tester.getCenter(find.byType(DrawingCanvas)));

        final response = tester.binding.handleRequestAppExit();
        await tester.pumpAndSettle();
        expect(find.text(question), findsOneWidget);
        expect(find.textContaining('can\'t reopen'), findsNothing);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(await response, AppExitResponse.cancel);
        expect(store.markedOutOfDate, isFalse);
      });

      testWidgets('Don\'t Save reopens the drawing as last saved', (
        tester,
      ) async {
        final store = MemorySessionStore();
        await tester.pumpWidget(
          ChemKovaApp(
            session: methaneFile(historyIndex: 1),
            sessionStore: store,
            settings: askOnClosing,
          ),
        );
        await click(tester, tester.getCenter(find.byType(DrawingCanvas)));

        expect(await closeWindow(tester, answer: 'Don\'t Save'), isTrue);
        final session = store.saved.last;
        expect(session.history, hasLength(2));
        expect(session.history.last, same(methane));
        expect(session.historyIndex, 1);
        expect(session.savedIndex, 1);
        expect(session.path, r'C:\drawings\methane.chemkova');
        expect(store.markedOutOfDate, isFalse);
      });

      testWidgets(
        'Don\'t Save reads the file again when the history has lost it',
        (tester) async {
          final folder = Directory.systemTemp.createTempSync('chemkova_test');
          addTearDown(() => folder.deleteSync(recursive: true));
          final file = File('${folder.path}${Platform.pathSeparator}m.chemkova')
            ..writeAsStringSync(writeChemKovaFile(methane));
          Session lost(String path) => Session(
            history: [Document(), Document()],
            historyIndex: 1,
            savedIndex: null,
            path: path,
            importedFrom: null,
            baseName: 'm',
            warningDisplay: WarningDisplay.compact,
          );
          final store = MemorySessionStore();
          await tester.pumpWidget(
            ChemKovaApp(
              session: lost(file.path),
              sessionStore: store,
              settings: askOnClosing,
            ),
          );

          expect(await closeWindow(tester, answer: 'Don\'t Save'), isTrue);
          var session = store.saved.last;
          expect(session.history.single.molecule.atoms, hasLength(1));
          expect(session.savedIndex, 0);
          expect(session.path, file.path);

          // A file that's gone leaves a new drawing rather than an empty
          // one under its name.
          file.deleteSync();
          await tester.pumpWidget(
            ChemKovaApp(
              key: UniqueKey(),
              session: lost(file.path),
              sessionStore: store,
              settings: askOnClosing,
            ),
          );
          expect(await closeWindow(tester, answer: 'Don\'t Save'), isTrue);
          session = store.saved.last;
          expect(session.history.single.isEmpty, isTrue);
          expect(session.path, isNull);
        },
      );

      testWidgets('closes without asking when nothing is unsaved', (
        tester,
      ) async {
        await tester.pumpWidget(
          ChemKovaApp(
            sessionStore: MemorySessionStore(),
            settings: askOnClosing,
          ),
        );

        expect(await closeWindow(tester), isTrue);
        expect(find.text(question), findsNothing);
      });

      testWidgets('counts when another window turned it on', (tester) async {
        final settings = MemorySettingsStore();
        await tester.pumpWidget(
          ChemKovaApp(
            sessionStore: MemorySessionStore(),
            settingsStore: settings,
          ),
        );
        await click(tester, tester.getCenter(find.byType(DrawingCanvas)));

        settings.settings = askOnClosing;

        expect(await closeWindow(tester, answer: 'Cancel'), isFalse);
      });

      testWidgets('the Settings menu shows a change from another window', (
        tester,
      ) async {
        final settings = MemorySettingsStore();
        await tester.pumpWidget(ChemKovaApp(settingsStore: settings));
        settings.settings = askOnClosing;

        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();

        final checkbox = tester.widget<Checkbox>(
          find.descendant(
            of: find.widgetWithText(
              MenuItemButton,
              'Ask About Unsaved Changes When Closing',
            ),
            matching: find.byType(Checkbox),
          ),
        );
        expect(checkbox.value, isTrue);
      });
    });

    testWidgets('reopens with its file, unsaved changes and history', (
      tester,
    ) async {
      await tester.pumpWidget(
        ChemKovaApp(session: methaneFile(historyIndex: 0)),
      );

      expect(windowTitle, '*methane.chemkova - ChemKova');

      await tester.tap(find.byIcon(Icons.redo));
      await tester.pump();
      expect(windowTitle, 'methane.chemkova - ChemKova');
    });

    testWidgets('a session that couldn\'t be read is explained', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ChemKovaApp(restoreError: 'Couldn\'t reopen the last drawing'),
      );
      await tester.pump();

      expect(find.text('Couldn\'t reopen the last drawing'), findsOneWidget);
    });
  });

  group('rings', () {
    Molecule moleculeOf(WidgetTester tester) => tester
        .widget<DrawingCanvas>(find.byType(DrawingCanvas))
        .editor
        .molecule;

    int doubleBonds(Molecule molecule) => molecule.bonds.values
        .where((bond) => bond.order == BondOrder.double)
        .length;

    testWidgets('clicking a ring in the panel places it on the canvas', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.tap(find.byTooltip('Benzene (6)'));
      await tester.pump();

      final molecule = moleculeOf(tester);
      expect(molecule.atoms, hasLength(6));
      expect(doubleBonds(molecule), 3);
      expect(windowTitle, unsavedTitle);
    });

    testWidgets('clicking a conformation places it on the canvas', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.ensureVisible(find.byTooltip('Cyclohexane, chair'));
      await tester.tap(find.byTooltip('Cyclohexane, chair'));
      await tester.pump();
      expect(moleculeOf(tester).atoms, hasLength(6));

      await tester.tap(find.text('Conformations'));
      await tester.pump();
      expect(find.byTooltip('Cyclohexane, boat'), findsNothing);
      expect(find.byType(RingPicture), findsNWidgets(12));
    });

    testWidgets('a ring dragged onto the canvas is placed where it drops', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byTooltip('Cyclopentane')),
      );
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveTo(centre);
      await tester.pump();
      expect(moleculeOf(tester).atoms, isEmpty);

      await gesture.up();
      await tester.pump();
      expect(moleculeOf(tester).atoms, hasLength(5));
    });

    testWidgets('Unsaturate again in the ring popup rotates its bonds', (
      tester,
    ) async {
      Set<int> doubles() => {
        for (final MapEntry(key: id, value: bond) in moleculeOf(
          tester,
        ).bonds.entries)
          if (bond.order == BondOrder.double) id,
      };

      await tester.pumpWidget(const ChemKovaApp());
      await tester.tap(find.byTooltip('Benzene (6)'));
      await tester.pump();
      final before = doubles();

      await click(tester, tester.getCenter(find.byType(DrawingCanvas)));
      expect(moleculeOf(tester).atoms, hasLength(6));
      await tester.tap(find.byTooltip(unsaturate));
      await tester.pump();
      expect(doubles(), hasLength(3));
      expect(doubles(), isNot(before));
      await tester.tap(find.byTooltip(unsaturate));
      await tester.pump();
      expect(doubles(), before);
    });

    testWidgets('the ring popup saturates, unsaturates and deletes', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.tap(find.byTooltip('Benzene (6)'));
      await tester.pump();
      await click(tester, tester.getCenter(find.byType(DrawingCanvas)));

      VoidCallback? onPressed(String tooltip) => tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) => widget is IconButton && widget.tooltip == tooltip,
            ),
          )
          .onPressed;

      // The same buttons whatever the ring is, so they don't jump.
      expect(onPressed(unsaturate), isNotNull);
      await tester.tap(find.byTooltip('Saturate'));
      await tester.pump();
      expect(doubleBonds(moleculeOf(tester)), 0);
      expect(find.byTooltip('Saturate'), findsOneWidget);
      await tester.tap(find.byTooltip(unsaturate));
      await tester.pump();
      expect(doubleBonds(moleculeOf(tester)), 3);

      await tester.tap(find.byTooltip('Delete'));
      await tester.pump();
      expect(moleculeOf(tester).atoms, isEmpty);
      expect(find.byTooltip('Saturate'), findsNothing);
    });

    testWidgets('Delete deletes the ring whose popup is open', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.tap(find.byTooltip('Benzene (6)'));
      await tester.pump();
      await click(tester, tester.getCenter(find.byType(DrawingCanvas)));
      expect(find.byTooltip(unsaturate), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(moleculeOf(tester).atoms, isEmpty);
      expect(find.byTooltip(unsaturate), findsNothing);
    });

    testWidgets('a double click inside a ring leaves its popup open', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.tap(find.byTooltip('Benzene (6)'));
      await tester.pump();
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await tester.tapAt(centre);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(centre);
      await tester.pump(kDoubleTapTimeout);

      expect(find.byTooltip(unsaturate), findsOneWidget);
      expect(moleculeOf(tester).atoms, hasLength(6));
    });

    testWidgets('a ring its key placed stays, and is dragged as selected', (
      tester,
    ) async {
      double centreX() {
        final atoms = moleculeOf(tester).atoms.values;
        return atoms.map((atom) => atom.position.x).reduce((a, b) => a + b) /
            atoms.length;
      }

      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: centre);
      await mouse.moveTo(centre + const Offset(1, 1));
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.digit6);
      await tester.pump();
      final placedAt = centreX();
      await mouse.moveTo(centre + const Offset(100, 1));
      await tester.pump();
      expect(centreX(), placedAt);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.digit6);

      await mouse.moveTo(centre + const Offset(1, 1));
      await mouse.down(centre + const Offset(1, 1));
      await tester.pump();
      await mouse.moveTo(centre + const Offset(50, 1));
      await tester.pump();
      await mouse.moveTo(centre + const Offset(100, 1));
      await tester.pump();
      await mouse.up();
      await tester.pump();
      expect(centreX(), greaterThan(placedAt));
      expect(moleculeOf(tester).atoms, hasLength(6));
    });

    testWidgets('a number key over the canvas places an unsaturated ring', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: centre);
      await mouse.moveTo(centre + const Offset(1, 1));
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.digit6);
      await tester.pump();
      expect(moleculeOf(tester).atoms, hasLength(6));
      expect(doubleBonds(moleculeOf(tester)), 3);
    });
  });

  group('templates panel', () {
    testWidgets('the arrow next to Rings closes and opens them', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.tap(find.text('Rings'));
      await tester.pump();
      expect(find.byTooltip('Benzene (6)'), findsNothing);
      expect(find.byType(RingPicture), findsNWidgets(18));

      await tester.tap(find.text('Rings'));
      await tester.pump();
      expect(find.byType(RingPicture), findsNWidgets(30));
    });

    testWidgets('ring tooltips name the key that places them', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      for (final tooltip in [
        'Cyclopropane',
        'Cyclopropene (3)',
        'Cyclohexane',
        'Benzene (6)',
        'Cyclooctatetraene (8)',
      ]) {
        expect(find.byTooltip(tooltip), findsOneWidget);
      }
      expect(find.byTooltip('Cyclohexane, chair'), findsOneWidget);
    });

    Rect panel(WidgetTester tester) =>
        tester.getRect(find.byType(TemplatePanel));

    testWidgets('starts on the right of the canvas', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      expect(
        panel(tester).left,
        greaterThanOrEqualTo(tester.getRect(find.byType(DrawingCanvas)).right),
      );
      expect(find.text('Templates'), findsOneWidget);
      expect(find.text('Rings'), findsOneWidget);
      expect(find.text('Conformations'), findsOneWidget);
      expect(find.byType(RingPicture), findsNWidgets(30));
      expect(
        find.byTooltip('Cyclohexane, chair, mirrored, bold front'),
        findsOneWidget,
      );
      expect(find.byTooltip('Cyclohexane, boat, mirrored'), findsNothing);
    });

    testWidgets('its handle hides it, giving the canvas the window, and '
        'shows it again from the window\'s edge', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final window = tester.getSize(find.byType(ChemKovaApp)).width;
      expect(tester.getRect(find.byType(DrawingCanvas)).right, lessThan(window));

      await tester.tap(find.byTooltip('Hide the Templates Panel'));
      await tester.pump();
      expect(find.byType(TemplatePanel), findsNothing);
      expect(tester.getRect(find.byType(DrawingCanvas)).right, window);
      final handle = tester.getRect(find.byTooltip('Show the Templates Panel'));
      expect(handle.right, window);

      await tester.tap(find.byTooltip('Show the Templates Panel'));
      await tester.pump();
      expect(find.byType(TemplatePanel), findsOneWidget);
      expect(find.byTooltip('Hide the Templates Panel'), findsOneWidget);
    });

    testWidgets('dragging its heading docks it to another edge', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Templates')),
      );
      await gesture.moveBy(const Offset(-40, 0));
      await tester.pump();
      final canvas = tester.getRect(find.byType(DrawingCanvas));
      await gesture.moveTo(Offset(canvas.left + 10, canvas.center.dy));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(
        panel(tester).right,
        lessThanOrEqualTo(tester.getRect(find.byType(DrawingCanvas)).left),
      );
    });

    testWidgets('dropping its heading in the middle leaves it where it was', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final before = panel(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Templates')),
      );
      await gesture.moveBy(const Offset(-40, 0));
      await tester.pump();
      await gesture.moveTo(tester.getCenter(find.byType(DrawingCanvas)));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(panel(tester), before);
    });

    testWidgets('Settings → Templates Panel moves it without dragging', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bottom'));
      await tester.pumpAndSettle();

      expect(
        panel(tester).top,
        greaterThanOrEqualTo(tester.getRect(find.byType(DrawingCanvas)).bottom),
      );
    });

    testWidgets('Settings → Templates Panel hides it, and a side shows it '
        'there again', (tester) async {
      final settings = MemorySettingsStore();
      await tester.pumpWidget(ChemKovaApp(settingsStore: settings));
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hidden'));
      await tester.pumpAndSettle();
      expect(settings.settings.templatesHidden, isTrue);
      expect(find.byType(TemplatePanel), findsNothing);

      // The panel stays open for the next choice.
      await tester.tap(find.text('Left'));
      await tester.pumpAndSettle();
      expect(settings.settings.templatesHidden, isFalse);
      expect(settings.settings.templatesSide, PanelSide.left);
      expect(
        panel(tester).right,
        lessThanOrEqualTo(tester.getRect(find.byType(DrawingCanvas)).left),
      );
    });
  });

  group('zoom and moving the view', () {
    const zoomIn = 'Zoom In (Ctrl+Plus or Ctrl+Wheel Up)';
    const zoomOut = 'Zoom Out (Ctrl+Minus or Ctrl+Wheel Down)';

    Editor editorOf(WidgetTester tester) =>
        tester.widget<DrawingCanvas>(find.byType(DrawingCanvas)).editor;

    testWidgets('starts at 100%, and − and + step the zoom', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      expect(find.text('100%'), findsOneWidget);

      await tester.tap(find.byTooltip(zoomIn));
      await tester.pump();
      expect(find.text('150%'), findsOneWidget);

      await tester.tap(find.byTooltip(zoomOut));
      await tester.tap(find.byTooltip(zoomOut));
      await tester.pump();
      expect(find.text('75%'), findsOneWidget);
    });

    testWidgets('a zoom typed into the percentage applies on Enter', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.tap(find.text('100%'));
      await tester.pump();

      await tester.enterText(find.byType(TextField), '200');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(editorOf(tester).view.zoom, 4);
      expect(find.text('200%'), findsOneWidget);

      await tester.tap(find.text('200%'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '50');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(editorOf(tester).view.zoom, 4);

      await tester.tap(find.text('200%'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '6,25%');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(editorOf(tester).view.zoom, 0.125);
    });

    testWidgets('drawing still works at another zoom', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.tap(find.byTooltip(zoomIn));
      await tester.pump();
      final centre = tester.getCenter(find.byType(DrawingCanvas));

      await click(tester, centre);
      await tester.pump();

      final editor = editorOf(tester);
      final atom = editor.molecule.atoms.values.single;
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      final screen = editor.view.toScreen(modelToPage(atom.position));
      expect(screen.x, closeTo((centre - origin).dx, 1e-6));
      expect(screen.y, closeTo((centre - origin).dy, 1e-6));
    });

    testWidgets('Ctrl and the wheel zoom around the pointer', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      final pointer = origin + const Offset(120, 90);
      final local = Point2((pointer - origin).dx, (pointer - origin).dy);
      final page = editor.view.toPage(local);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: pointer,
          scrollDelta: const Offset(0, -100),
        ),
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(editor.view.zoom, closeTo(2.4, 1e-9));
      final after = editor.view.toPage(local);
      expect(after.x, closeTo(page.x, 1e-9));
      expect(after.y, closeTo(page.y, 1e-9));
    });

    testWidgets('a pinch zooms around the fingers, on Windows too', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      final pointer = origin + const Offset(120, 90);
      final local = Point2((pointer - origin).dx, (pointer - origin).dy);
      final page = editor.view.toPage(local);
      final before = editor.view.zoom;

      // Windows folds the zoom's shift about the pointer into the pan, as
      // DirectManipulation's content transform has it; the other platforms
      // report no pan while the fingers only pinch.
      final onWindows = defaultTargetPlatform == TargetPlatform.windows;
      await tester.sendEventToBinding(
        PointerPanZoomStartEvent(position: pointer, pointer: 7),
      );
      var pan = Offset.zero;
      for (final scale in [1.2, 1.5]) {
        final next = onWindows ? pointer * (1 - scale) : Offset.zero;
        await tester.sendEventToBinding(
          PointerPanZoomUpdateEvent(
            position: pointer,
            pointer: 7,
            pan: next,
            panDelta: next - pan,
            scale: scale,
          ),
        );
        pan = next;
      }
      await tester.sendEventToBinding(
        const PointerPanZoomEndEvent(pointer: 7),
      );
      await tester.pump();

      expect(editor.view.zoom, closeTo(before * 1.5, 1e-9));
      final after = editor.view.toPage(local);
      expect(after.x, closeTo(page.x, 1e-6));
      expect(after.y, closeTo(page.y, 1e-6));
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('the wheel scrolls the view, and the middle button drags it', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      final centre = tester.getCenter(find.byType(DrawingCanvas));

      await tester.sendEventToBinding(
        PointerScrollEvent(position: centre, scrollDelta: const Offset(0, 80)),
      );
      await tester.pump();
      expect(
        editor.view.origin.y,
        closeTo(80 / editor.view.pixelsPerPoint, 1e-9),
      );
      expect(editor.molecule.atoms, isEmpty);

      final gesture = await tester.startGesture(
        centre,
        kind: PointerDeviceKind.mouse,
        buttons: kMiddleMouseButton,
      );
      await gesture.moveBy(const Offset(40, 80));
      await gesture.up();
      await tester.pump();
      expect(
        editor.view.origin.x,
        closeTo(-40 / editor.view.pixelsPerPoint, 1e-9),
      );
      expect(editor.view.origin.y, closeTo(0, 1e-9));
      expect(editor.molecule.atoms, isEmpty);
    });

    testWidgets('Fit brings a drawing back that was moved away', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await click(tester, centre);
      await tester.pump();
      editor.view = const CanvasView(origin: Point2(5000, 5000));

      await tester.tap(find.text('Fit'));
      await tester.pump();

      final canvas = tester.getRect(find.byType(DrawingCanvas));
      final atom = editor.view.toScreen(
        modelToPage(editor.molecule.atoms.values.single.position),
      );
      // The label, CH₄, is centred across, and the atom sits on its C.
      expect(atom.x, closeTo(canvas.width / 2, 30));
      expect(
        atom.y,
        inInclusiveRange(canvas.height * 0.35, canvas.height * 0.45),
      );
      expect(find.text('100%'), findsOneWidget);
    });

    testWidgets('resizing the window fits the drawing', (tester) async {
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      await click(tester, tester.getCenter(find.byType(DrawingCanvas)));
      await tester.pump();
      editor.view = const CanvasView(origin: Point2(5000, 5000));
      final size = tester.view.physicalSize;

      tester.view.physicalSize = size * 0.9;
      await tester.pump();
      await tester.pump();

      Point2 atomOnScreen() => editor.view.toScreen(
        modelToPage(editor.molecule.atoms.values.single.position),
      );
      var canvas = tester.getRect(find.byType(DrawingCanvas));
      expect(atomOnScreen().x, closeTo(canvas.width / 2, 30));
      expect(find.text('100%'), findsOneWidget);

      editor.view = const CanvasView(origin: Point2(-5000, 5000));
      tester.view.physicalSize = size;
      await tester.pump();
      await tester.pump();
      canvas = tester.getRect(find.byType(DrawingCanvas));
      expect(editor.view.zoom, CanvasView.defaultZoom);
      expect(atomOnScreen().x, closeTo(canvas.width / 2, 30));
    });

    testWidgets('Ctrl and + or − zoom too', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.minus);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(find.text('75%'), findsOneWidget);
    });

    testWidgets('Ctrl and + zooms around the pointer over the drawing', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      final pointer = origin + const Offset(120, 90);
      final local = Point2((pointer - origin).dx, (pointer - origin).dy);
      final page = editor.view.toPage(local);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(pointer);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      // The test keyboard has no physical key for Add; = zooms in too.
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(editor.view.zoom, 3);
      final after = editor.view.toPage(local);
      expect(after.x, closeTo(page.x, 1e-9));
      expect(after.y, closeTo(page.y, 1e-9));
    });

    testWidgets('the arrow keys and the arrows below the zoom move it', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      final step = DrawingCanvasState.panStep / editor.view.pixelsPerPoint;

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.pump();
      expect(editor.view.origin.x, closeTo(2 * step, 1e-9));
      expect(editor.view.origin.y, closeTo(step, 1e-9));

      await tester.tap(find.byTooltip('Move View Up (Up Arrow)'));
      await tester.tap(find.byTooltip('Move View Left (Left Arrow)'));
      await tester.pump();
      expect(editor.view.origin.x, closeTo(step, 1e-9));
      expect(editor.view.origin.y, closeTo(0, 1e-9));
      expect(editor.molecule.atoms, isEmpty);
    });

    testWidgets('the arrow keys leave buttons unfocused', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      await tester.tap(find.byTooltip(zoomOut));
      await tester.pump();
      final before = editor.view.origin;

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();

      expect(editor.view.origin.x, greaterThan(before.x));
      expect(editor.view.origin.y, greaterThan(before.y));
      expect(
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<InkWell>(),
        isNull,
      );
    });

    Future<Offset> atomUnderMouse(WidgetTester tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await click(tester, centre);
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(centre);
      await tester.pump();
      return centre;
    }

    testWidgets('two letters over an atom make the label they spell', (
      tester,
    ) async {
      await atomUnderMouse(tester);
      final editor = editorOf(tester);
      for (final (first, second, label) in [
        (LogicalKeyboardKey.keyN, LogicalKeyboardKey.keyA, 'Na'),
        (LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyL, 'Al'),
        (LogicalKeyboardKey.keyT, LogicalKeyboardKey.keyI, 'Ti'),
      ]) {
        await tester.sendKeyEvent(first);
        await tester.sendKeyEvent(second);
        await tester.pump();
        expect(editor.molecule.atoms.values.single.element.symbol, label);
        await tester.pump(const Duration(seconds: 1));
      }
      expect(editor.document.texts, isEmpty);
      expect(editor.document.arrows, isEmpty);
      expect(editor.view.origin.x, closeTo(0, 1e-9));
    });

    testWidgets('A over empty canvas places a reaction arrow', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(DrawingCanvas)));
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pump();

      expect(editor.document.arrows.values.single.kind, ArrowKind.reaction);
      expect(editor.view.origin.x, closeTo(0, 1e-9));
    });

    testWidgets('S over an atom makes it sulfur instead', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await click(tester, centre);
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(centre);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump();

      expect(editor.molecule.atoms.values.single.element.symbol, 'S');
      expect(editor.view.origin.y, closeTo(0, 1e-9));
    });

    Future<void> undo(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    testWidgets('keys find a pointer that stays still after a click or edit', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: centre);
      addTearDown(mouse.removePointer);
      await mouse.down(centre);
      await mouse.up();
      await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
      expect(editor.molecule.atoms, hasLength(1));

      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.pump(const Duration(seconds: 1));
      expect(editor.molecule.atoms.values.single.element.symbol, 'N');

      await undo(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(editor.molecule.atoms, isEmpty);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pump();
      final arrow = editor.document.arrows.values.single;
      final middle = editor.view.toScreen(
        modelToPage(
          Point2(
            (arrow.tail.x + arrow.head.x) / 2,
            (arrow.tail.y + arrow.head.y) / 2,
          ),
        ),
      );
      expect(middle.x, closeTo((centre - origin).dx, 1e-6));
      expect(middle.y, closeTo((centre - origin).dy, 1e-6));

      await undo(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
      await tester.pump();
      expect(editor.document.texts, hasLength(1));

      await undo(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit6);
      await tester.pump();
      expect(editor.molecule.atoms, hasLength(6));
    });

    testWidgets('A after a drag places the arrow where the drag ended', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      final start = centre - const Offset(150, 100);
      final end = centre + const Offset(150, 100);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: start);
      addTearDown(mouse.removePointer);
      await mouse.down(start);
      await mouse.moveTo(centre);
      await mouse.moveTo(end);
      await mouse.up();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pump();

      final arrow = editor.document.arrows.values.single;
      final middle = editor.view.toScreen(
        modelToPage(
          Point2(
            (arrow.tail.x + arrow.head.x) / 2,
            (arrow.tail.y + arrow.head.y) / 2,
          ),
        ),
      );
      expect(middle.x, closeTo((end - origin).dx, 1e-6));
      expect(middle.y, closeTo((end - origin).dy, 1e-6));
    });
  });

  group('selection', () {
    Editor editorOf(WidgetTester tester) =>
        tester.widget<DrawingCanvas>(find.byType(DrawingCanvas)).editor;

    /// Ethane in the middle of the canvas, and the canvas's middle.
    Future<Offset> drawEthane(WidgetTester tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await click(tester, centre);
      await click(tester, centre);
      await tester.pumpAndSettle();
      return centre;
    }

    testWidgets('a drag from empty space selects, and its trash can deletes', (
      tester,
    ) async {
      final centre = await drawEthane(tester);
      final editor = editorOf(tester);

      final gesture = await tester.startGesture(centre - const Offset(60, 120));
      await gesture.moveBy(const Offset(20, 20));
      await gesture.moveTo(centre + const Offset(120, 60));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(editor.selectedAtomIds, {0, 1});
      expect(editor.molecule.atoms, hasLength(2));
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(editor.molecule.atoms, isEmpty);
      expect(find.byTooltip('Delete'), findsNothing);
    });

    testWidgets('Ctrl+A selects everything, and Esc clears it', (tester) async {
      await drawEthane(tester);
      final editor = editorOf(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(editor.selectedAtomIds, {0, 1});

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(editor.selectedAtomIds, isEmpty);
    });

    testWidgets('Ctrl+G groups the selection, and Ctrl+Shift+G ungroups it', (
      tester,
    ) async {
      final centre = await drawEthane(tester);
      await click(tester, centre + const Offset(0, 150));
      await tester.pumpAndSettle();
      final editor = editorOf(tester);
      expect(editor.molecule.atoms, hasLength(3));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.pump();
      expect(editor.document.groups, isEmpty, reason: 'nothing selected');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.pump();
      expect(editor.document.groups, hasLength(1));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(editor.document.groups, isEmpty);
    });

    /// What the stand-in for the Windows runner's clipboard holds.
    Map<Object?, Object?>? clipboard;

    void mockClipboard() {
      clipboard = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(clipboardChannel, (call) async {
            if (call.method == 'copyImage') {
              clipboard = call.arguments as Map<Object?, Object?>;
            }
            if (call.method == 'readDrawing') return clipboard?['drawing'];
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(clipboardChannel, null),
      );
    }

    /// Drawing the PNG and reading the clipboard take real time, which
    /// pumping doesn't give, and the code around them only runs while
    /// pumping.
    Future<void> waitFor(
      WidgetTester tester,
      bool Function() done, {
      int tries = 100,
    }) async {
      for (var i = 0; i < tries && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('Mirror in the selection\'s popup reflects it', (
      tester,
    ) async {
      await drawEthane(tester);
      final editor = editorOf(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      final before = editor.molecule;

      await tester.tap(find.byTooltip('Mirror'));
      await tester.pump();

      expect(editor.molecule, isNot(same(before)));
      expect(editor.selectedAtomIds, before.atoms.keys.toSet());
    });

    testWidgets('the selection\'s popup greys out what doesn\'t apply '
        'instead of leaving it out', (tester) async {
      await drawEthane(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      bool pictureEnabled(String tooltip) =>
          tester
              .widget<IconButton>(
                find.ancestor(
                  of: find.byTooltip(tooltip),
                  matching: find.byType(IconButton),
                ),
              )
              .onPressed !=
          null;

      // One structure: nothing to group, no group to split, nothing to
      // line up with.
      expect(pictureEnabled(PopupButtons.group.tooltip), isFalse);
      expect(pictureEnabled(PopupButtons.ungroup.tooltip), isFalse);
      expect(pictureEnabled('Align left edges'), isFalse);
      expect(
        pictureEnabled(PopupButtons.arrange(ArrangePicture.across).tooltip),
        isFalse,
      );
      final addFormula = PopupButtons.addFormula.tooltip;
      expect(pictureEnabled(addFormula), isTrue);

      await tester.tap(find.byTooltip(addFormula));
      await tester.pump();
      expect(pictureEnabled(addFormula), isFalse);
      expect(find.byTooltip('Mirror'), findsOneWidget);
    });

    testWidgets('the popup\'s second row aligns, one choice after another', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final editor = editorOf(tester);
      Atom at(double x, double y) =>
          Atom(ChemicalElement.parse('C'), position: pageToModel(Point2(x, y)));
      editor.load(
        Document(
          molecule: Molecule(
            atoms: {
              0: at(60, 60),
              1: at(72, 60),
              2: at(90, 100),
              3: at(102, 100),
            },
            bonds: {0: const Bond(0, 1), 1: const Bond(2, 3)},
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      Point2 page(int id) => modelToPage(editor.molecule.atoms[id]!.position);

      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip(
                  PopupButtons.arrange(ArrangePicture.down).tooltip,
                ),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Align left edges'));
      await tester.pumpAndSettle();
      expect(page(2).x, closeTo(page(0).x, 1e-9));

      await tester.tap(find.byTooltip('Align top edges'));
      await tester.pumpAndSettle();
      expect(page(2).y, closeTo(page(0).y, 1e-9));
      expect(page(3).x, closeTo(page(1).x, 1e-9));
      expect(page(3).y, closeTo(page(1).y, 1e-9));
    });

    testWidgets('Copy, then Paste on empty canvas, adds a selected copy', (
      tester,
    ) async {
      final centre = await drawEthane(tester);
      final editor = editorOf(tester);
      mockClipboard();
      // Through the keys, so the canvas shows the selection's popup.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      await tester.tap(find.byTooltip(PopupButtons.copy.tooltip));
      await waitFor(tester, () => clipboard != null);
      expect(clipboard!['emf'], isNotNull);
      expect(clipboard!['png'], isNotNull);
      // Above it, as the selection's popup below reaches far down in a
      // window this narrow, where its first row wraps.
      final paste = centre - const Offset(0, 150);
      await tester.tapAt(
        paste,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();
      final button = find.ancestor(
        of: find.byTooltip(PopupButtons.paste.tooltip),
        matching: find.byType(IconButton),
      );
      await waitFor(
        tester,
        () => tester.widget<IconButton>(button).onPressed != null,
      );
      await tester.tap(button);
      await waitFor(tester, () => editor.molecule.atoms.length == 4);

      expect(editor.molecule.atoms, hasLength(4));
      expect(editor.molecule.bonds, hasLength(2));
      expect(editor.selectedAtomIds, {2, 3});
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('Ctrl+X cuts the selection, Ctrl+V pastes it back', (
      tester,
    ) async {
      await drawEthane(tester);
      final editor = editorOf(tester);
      mockClipboard();
      // Through the keys, so the canvas shows the selection's popup.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await waitFor(tester, () => editor.molecule.atoms.isEmpty);
      expect(editor.molecule.atoms, isEmpty);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await waitFor(tester, () => editor.molecule.atoms.isNotEmpty);
      expect(editor.molecule.atoms, hasLength(2));
      expect(editor.selectedAtomIds, hasLength(2));
    });

    testWidgets('pasting a drawing from a newer version says so', (
      tester,
    ) async {
      final centre = await drawEthane(tester);
      final editor = editorOf(tester);
      mockClipboard();
      const current = chemKovaFormatVersion;
      clipboard = {
        'drawing': writeChemKovaFile(
          Document(),
        ).replaceFirst('"version": $current', '"version": ${current + 1}'),
      };

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await waitFor(tester, () => find.byType(SnackBar).hasFound);

      expect(
        find.textContaining('copied in a newer version of ChemKova'),
        findsOneWidget,
      );
      expect(editor.molecule.atoms, hasLength(2));

      // The popup's Paste stays offered, so a click explains it too.
      await tester.tapAt(
        centre + const Offset(0, 150),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await waitFor(tester, () => false, tries: 10);
      final button = find.ancestor(
        of: find.byTooltip(PopupButtons.paste.tooltip),
        matching: find.byType(IconButton),
      );
      expect(tester.widget<IconButton>(button).onPressed, isNotNull);
    });

    testWidgets('Paste is greyed out without a copied drawing', (tester) async {
      final centre = await drawEthane(tester);
      mockClipboard();
      await tester.tapAt(
        centre + const Offset(0, 150),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await waitFor(tester, () => false, tries: 10);
      final button = find.ancestor(
        of: find.byTooltip(PopupButtons.paste.tooltip),
        matching: find.byType(IconButton),
      );
      expect(tester.widget<IconButton>(button).onPressed, isNull);
    });

    testWidgets('a click away clears it without drawing', (tester) async {
      final centre = await drawEthane(tester);
      final editor = editorOf(tester);
      editor.selectAll();
      await tester.pump();

      await click(tester, centre + const Offset(150, 80));
      await tester.pumpAndSettle();

      expect(editor.selectedAtomIds, isEmpty);
      expect(editor.molecule.atoms, hasLength(2));
    });
  });

  group('texts', () {
    Editor editorOf(WidgetTester tester) =>
        tester.widget<DrawingCanvas>(find.byType(DrawingCanvas)).editor;

    StyledTextController fieldController(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!
            as StyledTextController;

    Future<void> hoverOver(WidgetTester tester, Offset position) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(position);
      await tester.pump();
    }

    testWidgets('T starts a text at the pointer, and a click away keeps it', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await hoverOver(tester, centre);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'K2CO3');
      await tester.pump();
      await click(tester, centre + const Offset(0, 150));
      await tester.pumpAndSettle();

      final editor = editorOf(tester);
      expect(find.byType(TextField), findsNothing);
      final text = editor.document.texts.values.single;
      expect(text.text, 'K2CO3');
      expect(
        [for (final run in text.runs) run.script],
        [
          TextScript.normal,
          TextScript.subscript,
          TextScript.normal,
          TextScript.subscript,
        ],
      );
      expect(editor.molecule.atoms, isEmpty);
    });

    testWidgets('Text in the popup of empty canvas starts one there', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await tester.tapAt(
        centre,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();

      await tester.tap(find.byTooltip(PopupButtons.text.tooltip));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1');
      // With nothing selected, it's for what's typed next, until the caret
      // moves.
      await tester.tap(find.byTooltip('Bold (Ctrl+B)'));
      await tester.pump();
      expect(fieldController(tester).isBold, isTrue);
      fieldController(tester).selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 1,
      );
      await tester.tap(find.byTooltip('Bold (Ctrl+B)'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      final text = editorOf(tester).document.texts.values.single;
      expect(text.runs.single.bold, isTrue);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('the text popup shows its styles as pictures named by '
        'tooltips', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await hoverOver(tester, centre);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'co2');
      await tester.pump();

      for (final tooltip in [
        'Bold (Ctrl+B)',
        'Italic (Ctrl+I)',
        'Small caps (Ctrl+Shift+Q)',
        'Subscript (Ctrl+#)',
        'Superscript (Ctrl++)',
        'Delete',
      ]) {
        expect(find.byTooltip(tooltip), findsOneWidget);
      }
      expect(find.byType(TextStylePicture), findsNWidgets(6));
      // The field of the popup shows what was typed, the drawing how it
      // reads.
      expect(fieldController(tester).text, 'co2');
      expect(fieldController(tester).formatted.text, 'CO2');
      await tester.tap(
        find.byTooltip('Turn off auto-formatting: {co2} stays co2'),
      );
      await tester.pump();

      expect(fieldController(tester).text, '{co2}');
      expect(fieldController(tester).formatted.text, 'co2');
      await tester.tap(find.byTooltip('Turn on auto-formatting: co2 → CO₂'));
      await tester.pump();
      expect(fieldController(tester).text, 'co2');
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('Shift+Enter starts a new line, and Esc applies the text', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(centre);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'DMF');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(fieldController(tester).text, 'DMF\n');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final editor = editorOf(tester);
      expect(editor.document.texts.values.single.text, 'DMF\n');

      // Off the text and back, so the canvas hears the pointer again.
      await mouse.moveTo(centre + const Offset(0, 200));
      await mouse.moveTo(centre);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'THF');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(editor.document.texts.values.single.text, 'THF');
    });

    test('a style chosen for what\'s typed next carries on, as in a word '
        'processor', () {
      final controller = StyledTextController();
      addTearDown(controller.dispose);
      void type(String text) => controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );

      type('Na');
      controller.toggleBold();
      type('NaH');
      expect(controller.typed.styles.last.bold, isTrue);
      type('NaH ');
      type('NaH CH2');

      expect(controller.typed.styles.last.bold, isTrue);
      expect(controller.typed.styles[1].bold, isFalse);
    });

    testWidgets('Ctrl+# and Ctrl++ make the selection a subscript and a '
        'superscript', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await hoverOver(tester, centre);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ab');
      final controller = fieldController(tester);

      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 1,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.numberSign,
        physicalKey: PhysicalKeyboardKey.backslash,
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(controller.hasScript(TextScript.subscript), isTrue);
      expect(controller.text, '_{a}b');

      controller.selection = const TextSelection(
        baseOffset: 4,
        extentOffset: 5,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(
        // As Windows reports the German + with Ctrl held.
        LogicalKeyboardKey.equal,
        physicalKey: PhysicalKeyboardKey.bracketRight,
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(controller.hasScript(TextScript.superscript), isTrue);
      expect(controller.text, '_{a}^{b}');
    });

    testWidgets('its field is in the popup below it and keeps the text as '
        'typed, while the drawing shows how it reads', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await hoverOver(tester, centre);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'k2co3 {sn2}');
      await tester.pump();

      expect(fieldController(tester).text, 'k2co3 {sn2}');
      expect(fieldController(tester).formatted.text, 'K2CO3 sn2');
      final field = tester.getRect(find.byType(TextField));
      expect(field.top, greaterThan(centre.dy));
      expect(
        field.bottom,
        lessThan(tester.getRect(find.byTooltip('Bold (Ctrl+B)')).top),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final editor = editorOf(tester);
      final text = editor.document.texts.values.single;
      expect(text.text, 'K2CO3 sn2');
      expect(text.typed!.single.text, 'k2co3 {sn2}');

      // Editing it again shows what was typed.
      final at = editor.view.toScreen(editor.pageAnchorOf(
        editor.document.texts.keys.single,
      ));
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      await click(tester, origin + Offset(at.x, at.y));
      await tester.pumpAndSettle();
      expect(fieldController(tester).text, 'k2co3 {sn2}');
    });

    testWidgets('a text that kept nothing typed opens as what would be '
        'typed for it, and stays as drawn when left so', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final editor = editorOf(tester);
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      const pixelsPerPoint = 2 * 96 / 72;
      final page = editor.view.toPage(
        Point2(centre.dx - origin.dx, centre.dy - origin.dy),
      );
      editor.setText(null, page, const [
        TextRun('R'),
        TextRun('1', script: TextScript.superscript),
        TextRun(' = SN2'),
      ]);
      await tester.pump();
      final before = editor.document;

      await click(tester, centre + const Offset(2, 0) * pixelsPerPoint);
      await tester.pumpAndSettle();
      expect(fieldController(tester).text, 'R^1 = {SN2}');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(editor.document, same(before));

      await click(tester, centre + const Offset(2, 0) * pixelsPerPoint);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'R^1 = {SN2}!');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final text = editor.document.texts.values.single;
      expect(text.text, 'R1 = SN2!');
      expect(text.runs[1].script, TextScript.superscript);
      expect(text.typed!.single.text, 'R^1 = {SN2}!');
    });

    testWidgets('dragging the text being typed moves it, popup and all', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final editor = editorOf(tester);
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      const pixelsPerPoint = 2 * 96 / 72;
      final page = editor.view.toPage(
        Point2(centre.dx - origin.dx, centre.dy - origin.dy),
      );
      final id = editor.setText(null, page, const [TextRun('DMF')])!;
      await tester.pump();
      await click(tester, centre + const Offset(2, 0) * pixelsPerPoint);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'DMSO');
      await tester.pump();

      final drag = await tester.startGesture(
        centre + const Offset(2, 0) * pixelsPerPoint,
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 4; i++) {
        await drag.moveBy(const Offset(20, 10) * pixelsPerPoint);
        await tester.pump();
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(fieldController(tester).text, 'DMSO');
      expect(editor.document.texts[id]!.text, 'DMSO');
      expect(editor.pageAnchorOf(id).x, closeTo(page.x + 80, 1e-6));
      expect(editor.pageAnchorOf(id).y, closeTo(page.y + 40, 1e-6));

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(editor.pageAnchorOf(id).x, closeTo(page.x + 80, 1e-6));
    });

    testWidgets('a click on a text edits it, and its trash can deletes it', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final editor = editorOf(tester);
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      const pixelsPerPoint = 2 * 96 / 72;
      final page = editor.view.toPage(
        Point2(centre.dx - origin.dx, centre.dy - origin.dy),
      );
      editor.setText(null, page, const [TextRun('DMF')]);
      await tester.pump();

      await click(tester, centre + const Offset(2, 0) * pixelsPerPoint);
      await tester.pumpAndSettle();
      expect(fieldController(tester).text, 'DMF');

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      expect(editor.document.texts, isEmpty);
      expect(editor.molecule.atoms, isEmpty);
    });

    testWidgets('Add Number in a text\'s popup numbers it', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final editor = editorOf(tester);
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      const pixelsPerPoint = 2 * 96 / 72;
      final page = editor.view.toPage(
        Point2(centre.dx - origin.dx, centre.dy - origin.dy),
      );
      final textId = editor.setText(null, page, const [TextRun('NADH')])!;
      await tester.pump();
      await click(tester, centre + const Offset(2, 0) * pixelsPerPoint);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byTooltip(PopupButtons.addTextNumber.tooltip),
      );
      await tester.pumpAndSettle();

      final number = editor.document.texts.values.singleWhere(
        (text) => text.numberOf == textId,
      );
      expect(number.text, '1');
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('Add Roman Number in a text\'s popup numbers it I', (
      tester,
    ) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      final editor = editorOf(tester);
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      const pixelsPerPoint = 2 * 96 / 72;
      final page = editor.view.toPage(
        Point2(centre.dx - origin.dx, centre.dy - origin.dy),
      );
      final textId = editor.setText(null, page, const [TextRun('NADH')])!;
      await tester.pump();

      await click(tester, centre + const Offset(2, 0) * pixelsPerPoint);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byTooltip(PopupButtons.addTextRomanNumber.tooltip),
      );
      await tester.pumpAndSettle();

      final number = editor.document.texts.values.singleWhere(
        (text) => text.numberOf == textId,
      );
      expect(number.text, 'I');
    });
  });

  group('brackets', () {
    Editor editorOf(WidgetTester tester) =>
        tester.widget<DrawingCanvas>(find.byType(DrawingCanvas)).editor;

    testWidgets('Add Brackets puts them around the selection, and a click '
        'on them offers their shapes', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await click(tester, centre);
      await click(tester, centre);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      await tester.tap(
        find.byTooltip(PopupButtons.addBrackets.tooltip),
      );
      await tester.pumpAndSettle();
      final editor = editorOf(tester);
      final id = editor.document.brackets.keys.single;

      // A click on the selection only clears it, so Esc clears it first.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(editor.hasSelection, isFalse);
      final frame = editor.bracketBoundsOf(id);
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      final left = editor.view.toScreen(
        Point2(frame.topLeft.x, (frame.topLeft.y + frame.bottomRight.y) / 2),
      );
      await click(tester, origin + Offset(left.x, left.y));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Curly brackets'));
      await tester.pumpAndSettle();

      expect(editor.document.brackets[id]!.kind, BracketKind.curly);
      expect(editor.molecule.atoms, hasLength(2));
      expect(find.byTooltip('Curly brackets'), findsNothing);

      await click(tester, origin + Offset(left.x, left.y));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(PopupButtons.transitionState.tooltip));
      await tester.pumpAndSettle();
      expect(editor.isTransitionState(id), isTrue);

      // The charge's pictures leave the popup open, for 2−, and the keys
      // do the same while it is.
      String? charge() => editor.document.texts.values
          .map((text) => text.text)
          .where((text) => text != '‡')
          .firstOrNull;
      await click(tester, origin + Offset(left.x, left.y));
      await tester.pumpAndSettle();
      final minus = find.byTooltip(
        PopupButtons.bracketCharge(positive: false).tooltip,
      );
      await tester.tap(minus);
      await tester.pumpAndSettle();
      expect(charge(), '−');
      await tester.tap(minus);
      await tester.pumpAndSettle();
      expect(charge(), '2−');
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
      await tester.pumpAndSettle();
      expect(charge(), '−');
      expect(minus, findsOneWidget);
      editor.undo();
      expect(charge(), '2−');
    });
  });

  group('arrows', () {
    Editor editorOf(WidgetTester tester) =>
        tester.widget<DrawingCanvas>(find.byType(DrawingCanvas)).editor;

    Future<void> placeArrow(
      WidgetTester tester,
      Offset at,
      String name,
    ) async {
      await tester.tapAt(
        at,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(name));
      await tester.pump();
    }

    testWidgets('one from the popup of empty canvas goes where it opened, '
        'and a click on it offers its kinds', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));

      await placeArrow(tester, centre, 'Reaction arrow (A)');
      final editor = editorOf(tester);
      expect(editor.document.arrows, hasLength(1));

      await click(tester, centre);
      await tester.pumpAndSettle();
      // In the arrow's own popup the kinds say what choosing them again does.
      final equilibrium = find.byTooltip(
        PopupButtons.arrow(ArrowKind.equilibrium).tooltip,
      );
      await tester.tap(equilibrium);
      await tester.pumpAndSettle();

      expect(editor.document.arrows.values.single.kind, ArrowKind.equilibrium);
      expect(editor.molecule.atoms, isEmpty);
      expect(equilibrium, findsNothing);
    });

    testWidgets('a double click on one leaves its popup open', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await placeArrow(tester, centre, 'Reaction arrow (A)');
      await tester.tapAt(centre);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(centre);
      await tester.pumpAndSettle();

      expect(
        find.byTooltip(PopupButtons.arrow(ArrowKind.equilibrium).tooltip),
        findsOneWidget,
      );
    });

    testWidgets('its popup branches a reaction arrow and stays open, while '
        'other kinds have the branches greyed out', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await placeArrow(tester, centre, 'Reaction arrow (A)');
      final editor = editorOf(tester);
      Arrow arrow() => editor.document.arrows.values.single;

      await click(tester, centre);
      await tester.pumpAndSettle();
      final out = PopupButtons.branches(out: true, into: false).tooltip;
      await tester.tap(find.byTooltip(out));
      await tester.pumpAndSettle();
      expect(arrow().branchOut, isNotNull);
      expect(arrow().branchIn, isNull);

      final none = PopupButtons.branches(out: false, into: false).tooltip;
      await tester.tap(find.byTooltip(none));
      await tester.pumpAndSettle();
      expect(arrow().isBranched, isFalse);

      await tester.tap(
        find.byTooltip(PopupButtons.arrow(ArrowKind.equilibrium).tooltip),
      );
      await tester.pumpAndSettle();
      await click(tester, centre);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(out), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(arrow().isBranched, isFalse);
    });

    testWidgets('its popup goes below the structures it joins, which are '
        'highlighted with it', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await placeArrow(tester, centre, 'Reaction arrow (A)');
      final editor = editorOf(tester);
      final MapEntry(key: id, value: arrow) =
          editor.document.arrows.entries.single;
      final head = modelToPage(arrow.head);
      // An upright chain after the head, reaching far below the arrow.
      var molecule = editor.molecule;
      int? previous;
      for (final dy in [-15.0, -1.0, 13.0, 27.0, 41.0]) {
        final int atom;
        (molecule, atom) = molecule.addAtom(
          Atom(
            ChemicalElement.parse('C'),
            position: pageToModel(Point2(head.x + 10, head.y + dy)),
          ),
        );
        if (previous != null) {
          (molecule, _) = molecule.addBond(Bond(previous, atom));
        }
        previous = atom;
      }
      editor.load(
        editor.document
            .withMolecule(molecule)
            .replaceArrow(id, arrow.joiningItems(const [], [ItemRef.atom(0)])),
      );
      await tester.pumpAndSettle();
      final origin = tester.getTopLeft(find.byType(DrawingCanvas));
      Offset onScreen(Point2 page) {
        final screen = editor.view.toScreen(page);
        return origin + Offset(screen.x, screen.y);
      }

      final shown = editor.document.arrows[id]!;
      await click(
        tester,
        onScreen((modelToPage(shown.tail) + modelToPage(shown.head)) * 0.5),
      );
      await tester.pumpAndSettle();

      final lowest = editor.molecule.atoms.values
          .map((atom) => onScreen(modelToPage(atom.position)).dy)
          .reduce((a, b) => a > b ? a : b);
      final kinds = find.byTooltip(
        PopupButtons.arrow(ArrowKind.equilibrium).tooltip,
      );
      expect(tester.getRect(kinds).top, greaterThan(lowest));
    });

    testWidgets('its popup\'s trash can deletes it', (tester) async {
      await tester.pumpWidget(const ChemKovaApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));
      await placeArrow(tester, centre, 'Resonance arrow');

      await tester.tapAt(
        centre,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();

      expect(editorOf(tester).document.isEmpty, isTrue);
    });
  });
}
