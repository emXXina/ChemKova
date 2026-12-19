// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:chemkova/src/editor/session.dart';
import 'package:chemkova/src/editor/view.dart';
import 'package:chemkova/src/editor/warnings.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final methane = Molecule(atoms: {0: Atom(ChemicalElement.parse('C'))});
  final ethane = Molecule(
    atoms: {
      0: Atom(ChemicalElement.parse('C')),
      1: Atom(ChemicalElement.parse('C'), position: const Point2(1.5, 0)),
    },
    bonds: {0: Bond(0, 1)},
  );

  Session session({
    int? savedIndex = 0,
    String? path = r'C:\ethane.chemkova',
  }) => Session(
    history: [
      Document(),
      Document(molecule: methane),
      Document(
        molecule: ethane,
        texts: {
          0: TextItem(const [TextRun('rt')], position: const Point2(1, 2)),
        },
      ),
    ],
    historyIndex: 1,
    savedIndex: savedIndex,
    path: path,
    importedFrom: null,
    baseName: 'ethane',
    warningDisplay: WarningDisplay.full,
  );

  test('round-trips the history, the file and the warnings setting', () {
    final read = Session.decode(session().encode());

    expect(read.history, hasLength(3));
    expect(read.history[1].molecule.atoms[0]!.element.symbol, 'C');
    expect(read.history[2].molecule.bonds, hasLength(1));
    expect(read.history[2].texts[0]!.text, 'rt');
    expect(read.historyIndex, 1);
    expect(read.savedIndex, 0);
    expect(read.path, r'C:\ethane.chemkova');
    expect(read.importedFrom, isNull);
    expect(read.baseName, 'ethane');
    expect(read.warningDisplay, WarningDisplay.full);
  });

  test('writes the same text again for drawings it wrote before', () {
    final first = session();
    final again = Session(
      history: first.history,
      historyIndex: 2,
      savedIndex: null,
      path: null,
      importedFrom: null,
      baseName: 'ethane',
      warningDisplay: WarningDisplay.full,
    );

    expect(first.encode(), first.encode());
    expect(
      (jsonDecode(again.encode()) as Map<String, Object?>)['history'],
      (jsonDecode(first.encode()) as Map<String, Object?>)['history'],
    );
    expect(Session.decode(again.encode()).historyIndex, 2);
  });

  test('leaves out an undo step it can\'t read, keeping the drawing', () {
    final json = jsonDecode(session().encode()) as Map<String, Object?>;
    (json['history']! as List<Object?>)[0] = {'molecule': 'damaged'};

    final read = Session.decode(jsonEncode(json));

    expect(read.history, hasLength(2));
    expect(read.historyIndex, 0);
    expect(read.history[0].molecule.atoms, hasLength(1));
    expect(read.savedIndex, isNull);

    (json['history']! as List<Object?>)[1] = {'molecule': 'damaged'};
    expect(() => Session.decode(jsonEncode(json)), throwsFormatException);
  });

  test('carries the definitions of the custom groups it uses', () {
    final group = Molecule(
      atoms: {
        0: Atom(ChemicalElement.parse('C'), alias: attachmentPointAlias),
        1: Atom(ChemicalElement.parse('C'), position: const Point2(1.5, 0)),
      },
      bonds: {0: Bond(0, 1)},
    );
    useDrawnGroups([drawnGroup('Qme', null, group)]);
    addTearDown(() => useDrawnGroups(const []));
    final labelled = ethane.replaceAtom(
      1,
      Atom(
        ChemicalElement.parse('C'),
        position: const Point2(1.5, 0),
        alias: 'Qme',
      ),
    );
    final encoded = Session(
      history: [Document(molecule: labelled), Document(molecule: labelled)],
      historyIndex: 1,
      savedIndex: null,
      path: null,
      importedFrom: null,
      baseName: 'Untitled',
      warningDisplay: WarningDisplay.compact,
    ).encode();
    useDrawnGroups(const []);

    final definitions = Session.decode(encoded).groupDefinitions;

    expect([for (final it in definitions) it.label], ['Qme']);
    expect(Session.decode(session().encode()).groupDefinitions, isEmpty);
  });

  test('round-trips the view, and falls back to the default without one', () {
    final viewed = Session(
      history: [Document(molecule: methane)],
      historyIndex: 0,
      savedIndex: null,
      path: null,
      importedFrom: null,
      baseName: 'Untitled',
      warningDisplay: WarningDisplay.compact,
      view: const CanvasView(origin: Point2(-40, 12.5), zoom: 0.75),
    );
    final read = Session.decode(viewed.encode()).view;
    expect(read.origin.x, -40);
    expect(read.origin.y, 12.5);
    expect(read.zoom, 0.75);

    final json = jsonDecode(viewed.encode()) as Map<String, Object?>;
    json.remove('view');
    expect(Session.decode(jsonEncode(json)).view.zoom, CanvasView.defaultZoom);
    json['view'] = {'x': 1, 'y': 2, 'zoom': -3};
    expect(Session.decode(jsonEncode(json)).view.zoom, CanvasView.defaultZoom);
  });

  test('reads a version 2 session, whose history holds molecules', () {
    final json = jsonDecode(session().encode()) as Map<String, Object?>;
    json['version'] = 2;
    json['history'] = [
      for (final entry in json['history']! as List<Object?>)
        (entry! as Map<String, Object?>)['molecule'],
    ];

    final read = Session.decode(jsonEncode(json));

    expect(read.history[2].molecule.bonds, hasLength(1));
    expect(read.history[2].texts, isEmpty);
  });

  test('keeps a drawing that matches no saved state', () {
    final read = Session.decode(session(savedIndex: null, path: null).encode());

    expect(read.savedIndex, isNull);
    expect(read.path, isNull);
  });

  test('an unknown warnings setting falls back to the default', () {
    final json = jsonDecode(session().encode()) as Map<String, Object?>;
    json['warnings'] = 'sideways';

    expect(
      Session.decode(jsonEncode(json)).warningDisplay,
      WarningDisplay.compact,
    );
  });

  group('rejects', () {
    void expectRejected(String text, String message) => expect(
      () => Session.decode(text),
      throwsA(
        isA<FormatException>().having((e) => e.message, 'message', message),
      ),
    );

    String edited(void Function(Map<String, Object?> json) edit) {
      final json = jsonDecode(session().encode()) as Map<String, Object?>;
      edit(json);
      return jsonEncode(json);
    }

    test('text that is not a session', () {
      expectRejected('{', 'Not a ChemKova session');
      expectRejected('{"format": "chemkova"}', 'Not a ChemKova session');
    });

    test('a session from a newer version', () {
      expectRejected(
        edited((json) => json['version'] = sessionFormatVersion + 1),
        'It needs a newer version of ChemKova '
        '(session version ${sessionFormatVersion + 1})',
      );
    });

    test('a position outside the history', () {
      expect(
        () => Session.decode(edited((json) => json['historyIndex'] = 3)),
        throwsFormatException,
      );
      expect(
        () => Session.decode(edited((json) => json['savedIndex'] = -1)),
        throwsFormatException,
      );
    });

    test('a missing field', () {
      expectRejected(
        edited((json) => json.remove('baseName')),
        '"baseName" is missing',
      );
    });
  });
}
