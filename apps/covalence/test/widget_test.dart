import 'package:covalence/main.dart';
import 'package:covalence/src/ui/drawing_canvas.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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
    await tester.pump();

    expect(find.text('Untitled.covalence •'), findsOneWidget);
  });
}
