// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova/src/ui/library_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the Groups tab turns Add Custom Groups from Opened Drawings '
      'off and on', (tester) async {
    final view = (
      library: Directory('library'),
      usesDefault: true,
      readable: true,
      sections: const <Never>[],
      groups: const <Never>[],
      frames: const <Never>[],
    );
    final changes = <bool>[];
    Future<LibraryView> same() async => view;
    final read = ChangeNotifier();
    addTearDown(read.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryDialog(
            view: view,
            canChangeFolder: false,
            keyFor: (_) => null,
            groupKeyFor: (_) => null,
            onChangeFolder: same,
            onUseDefaultFolder: same,
            onTemplateMoved: (_, _) => same(),
            onGroupChanged: (_, _) => same(),
            onFrameChanged: same,
            onOpenFolder: (_) {},
            addGroupsFromDrawings: true,
            onAddGroupsFromDrawingsChanged: changes.add,
            libraryRead: read,
            shownLibrary: same,
          ),
        ),
      ),
    );
    const label = 'Add Custom Groups from Opened Drawings';
    expect(find.text(label), findsNothing);

    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    CheckboxListTile box() =>
        tester.widget(find.widgetWithText(CheckboxListTile, label));
    expect(box().value, isTrue);

    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(box().value, isFalse);
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(changes, [false, true]);
  });
}
