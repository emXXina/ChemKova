import 'package:covalence/main.dart';
import 'package:covalence/src/ui/editor_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('opens straight onto the drawing canvas', (tester) async {
    await tester.pumpWidget(const CovalenceApp());

    expect(find.byType(DrawingCanvas), findsOneWidget);
  });
}
