import 'package:covalence/main.dart';
import 'package:covalence/src/ui/drawing_canvas.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Clicks and then waits past the double-click time, as a person drawing
/// would, so the next click counts as a separate one.
Future<void> click(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
}

void main() {
  testWidgets('opens straight onto the drawing canvas', (tester) async {
    await tester.pumpWidget(const CovalenceApp());

    expect(find.byType(DrawingCanvas), findsOneWidget);
  });

  testWidgets('the File menu lists its commands with their shortcuts', (
    tester,
  ) async {
    await tester.pumpWidget(const CovalenceApp());

    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();

    for (final command in ['New', 'Open…', 'Save', 'Save As…', 'Export As…']) {
      expect(find.text(command), findsOneWidget);
    }
    expect(find.text('Ctrl+Shift+S'), findsOneWidget);
  });

  testWidgets('Export As in the File menu asks for the file type', (
    tester,
  ) async {
    await tester.pumpWidget(const CovalenceApp());

    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();
    expect(find.text('Ctrl+E'), findsOneWidget);
    await tester.tap(find.text('Export As…'));
    await tester.pumpAndSettle();

    expect(find.text('Molfile (.mol)'), findsOneWidget);
  });

  testWidgets('Ctrl+E asks for the export file type', (tester) async {
    await tester.pumpWidget(const CovalenceApp());
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.text('Molfile (.mol)'), findsOneWidget);
  });

  group('holding an atom', () {
    /// Places a methane carbon at the canvas centre and returns its position.
    Future<Offset> placeAtom(WidgetTester tester) async {
      await tester.pumpWidget(const CovalenceApp());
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
      expect(value.text, 'CH4');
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
      expect(fieldController(tester).text, 'OH2');
    });

    testWidgets('Esc closes the label without changes', (tester) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.enterText(find.byType(TextField), 'O');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      await holdOn(tester, atom);
      expect(fieldController(tester).text, 'CH4');
    });

    testWidgets('free text is kept and explained below the canvas', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.enterText(find.byType(TextField), 'COOH');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('"COOH" isn\'t an element'), findsOneWidget);
    });

    testWidgets('an empty label keeps the field open', (tester) async {
      final atom = await placeAtom(tester);
      await holdOn(tester, atom);

      await tester.enterText(find.byType(TextField), '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Enter a label'), findsOneWidget);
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

      expect(
        find.textContaining('C has 3 bonds, but normally forms 4.'),
        findsOneWidget,
      );
    });

    Future<void> setLabel(WidgetTester tester, Offset atom, String text) async {
      await holdOn(tester, atom);
      await tester.enterText(find.byType(TextField), text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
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

      expect(find.text('Molfile (.mol)'), findsOneWidget);
    });

    testWidgets('shortcuts still work after clicking the canvas', (
      tester,
    ) async {
      final atom = await placeAtom(tester);
      await click(tester, atom + const Offset(200, 100));
      await tester.pump();

      await pressCtrlE(tester);

      expect(find.text('Molfile (.mol)'), findsOneWidget);
    });

    testWidgets('warnings can be compact, listed in full or turned off', (
      tester,
    ) async {
      // Two separate chains whose ends get impossible hydrogen counts.
      const toEnd = Offset(33.26, -19.2);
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

      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      expect(message, findsNothing);
      expect(find.text('Warnings are deactivated.'), findsOneWidget);

      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(message, findsOneWidget);
    });

    testWidgets('double-clicking an atom opens its label', (tester) async {
      final atom = await placeAtom(tester);

      await tester.tapAt(atom);
      await tester.tapAt(atom);
      await tester.pumpAndSettle();

      // CH3 would mean the first click's bond had stayed.
      expect(fieldController(tester).text, 'CH4');
    });

    testWidgets('double-clicking empty space opens the new atom\'s label', (
      tester,
    ) async {
      await tester.pumpWidget(const CovalenceApp());
      final centre = tester.getCenter(find.byType(DrawingCanvas));

      await tester.tapAt(centre);
      await tester.tapAt(centre);
      await tester.pumpAndSettle();

      expect(fieldController(tester).text, 'CH4');
    });

    testWidgets('a short click still extends the atom', (tester) async {
      final atom = await placeAtom(tester);

      await click(tester, atom);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(find.text('Untitled.covalence •'), findsOneWidget);
    });
  });

  testWidgets('View → Show Warnings turns warnings off and on', (tester) async {
    await tester.pumpWidget(const CovalenceApp());
    Future<void> toggle() async {
      await tester.tap(find.text('View'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show Warnings'));
      await tester.pumpAndSettle();
    }

    await toggle();
    expect(find.text('Warnings are deactivated.'), findsOneWidget);

    await toggle();
    expect(find.text('Warnings are deactivated.'), findsNothing);
  });

  testWidgets('clicking the canvas to close a menu draws nothing', (
    tester,
  ) async {
    await tester.pumpWidget(const CovalenceApp());
    final centre = tester.getCenter(find.byType(DrawingCanvas));
    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();

    await click(tester, centre);
    await tester.pumpAndSettle();
    expect(find.text('New'), findsNothing);
    expect(find.text('Untitled.covalence •'), findsNothing);

    await click(tester, centre);
    await tester.pump();
    expect(find.text('Untitled.covalence •'), findsOneWidget);
  });

  testWidgets('the click that activates the window draws nothing', (
    tester,
  ) async {
    await tester.pumpWidget(const CovalenceApp());
    final centre = tester.getCenter(find.byType(DrawingCanvas));
    final binding = tester.binding;

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await click(tester, centre);
    await tester.pump();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await click(tester, centre);
    await tester.pump();

    expect(find.text('Untitled.covalence •'), findsNothing);
  });

  testWidgets('a lost mouse release does not block drawing', (tester) async {
    await tester.pumpWidget(const CovalenceApp());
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

    expect(find.text('Untitled.covalence •'), findsOneWidget);
  });
}
