// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/main.dart';
import 'package:chemkova/src/ui/help_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('matchingHelp', () {
    test('keeps everything for an empty search', () {
      expect(matchingHelp('  '), helpSections);
    });

    test('keeps entries with every word, in any case', () {
      final sections = matchingHelp('WEDGE turns');
      expect(sections, isNotEmpty);
      for (final section in sections) {
        for (final (how, what) in section.entries) {
          final text = '$how $what'.toLowerCase();
          expect(text, contains('wedge'));
          expect(text, contains('turn'));
        }
      }
    });

    test('keeps a whole section whose title matches', () {
      final arrows = helpSections.firstWhere((s) => s.title == 'Arrows');
      expect(
        matchingHelp('arrows').firstWhere((s) => s.title == 'Arrows').entries,
        arrows.entries,
      );
    });

    test('finds nothing for words that are nowhere', () {
      expect(matchingHelp('xylophone'), isEmpty);
    });
  });

  Finder inHelp(Finder finder) =>
      find.descendant(of: find.byType(HelpDialog), matching: finder);

  testWidgets('Help lists the ways to work, and the search narrows them', (
    tester,
  ) async {
    await tester.pumpWidget(const ChemKovaApp());
    await tester.tap(find.text('Help'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(HelpDialog.title));
    await tester.pumpAndSettle();

    // Sections start closed, so the headings give an overview.
    expect(find.byType(HelpDialog), findsOneWidget);
    expect(inHelp(find.text(HelpDialog.rule)), findsOneWidget);
    for (final section in helpSections) {
      expect(inHelp(find.text(section.title)), findsOneWidget);
    }
    expect(find.text('Click a bond'), findsNothing);

    await tester.tap(find.text('Atoms and bonds'));
    await tester.pump();
    expect(find.text('Click a bond'), findsOneWidget);
    await tester.tap(find.text('Atoms and bonds'));
    await tester.pump();
    expect(find.text('Click a bond'), findsNothing);

    // A search opens every section it finds something in.
    await tester.enterText(inHelp(find.byType(TextField)), 'zoom');
    await tester.pump();
    expect(find.text('Atoms and bonds'), findsNothing);
    expect(find.text('Ctrl+wheel'), findsOneWidget);

    await tester.enterText(inHelp(find.byType(TextField)), 'xylophone');
    await tester.pump();
    expect(find.text('Nothing matches “xylophone”.'), findsOneWidget);

    // Clearing it closes them again.
    await tester.enterText(inHelp(find.byType(TextField)), '');
    await tester.pump();
    expect(find.text('Ctrl+wheel'), findsNothing);

    await tester.tap(inHelp(find.text('Close')));
    await tester.pumpAndSettle();
    expect(find.byType(HelpDialog), findsNothing);
  });

  testWidgets('Help fits a narrow window, with how above what', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HelpDialog())),
    );
    await tester.tap(find.text('Atoms and bonds'));
    await tester.pump();

    final how = tester.getRect(find.text('Click a bond'));
    final what = tester.getRect(find.textContaining('Steps through single'));
    expect(what.top, greaterThanOrEqualTo(how.bottom));
    expect(tester.takeException(), isNull);
  });
}
