import 'dart:io';

import 'package:covalence/src/editor/session.dart';
import 'package:covalence/src/editor/warnings.dart';
import 'package:covalence/src/ui/session_store.dart';
import 'package:covalence_core/covalence_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;
  final stores = <FileSessionStore>[];

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('covalence_sessions');
  });

  // Windows can't delete the lock files while the stores hold them.
  tearDown(() async {
    for (final store in stores) {
      await store.close();
    }
    stores.clear();
    await folder.delete(recursive: true);
  });

  Future<FileSessionStore> claim() async {
    final store = await FileSessionStore.claim(folder);
    stores.add(store);
    return store;
  }

  String inFolder(String name) =>
      '${folder.path}${Platform.pathSeparator}$name';

  Session session(List<Molecule> history) => Session(
    history: history,
    historyIndex: history.length - 1,
    savedIndex: 0,
    path: null,
    importedFrom: null,
    baseName: 'Untitled',
    warningDisplay: WarningDisplay.compact,
  );

  final methane = Molecule(atoms: {0: Atom(ChemicalElement.parse('C'))});

  test('saves and reads back a session, and deletes it when blank', () async {
    final store = await claim();
    expect(await store.load(), isNull);

    await store.save(session([Molecule(), methane]));
    expect((await store.load())!.history, hasLength(2));

    await store.save(session([Molecule()]));
    expect(await store.file.exists(), isFalse);
  });

  test('reopens the most recently saved session', () async {
    final older = File(inFolder('older.json'));
    final newer = File(inFolder('newer.json'));
    for (final file in [older, newer]) {
      await file.writeAsString(session([Molecule(), methane]).encode());
    }
    await older.setLastModified(DateTime(2026));
    await newer.setLastModified(DateTime(2026, 2));

    final store = await claim();

    expect(store.file.path, newer.path);
  });

  test('a session another window has open is left to it', () async {
    final first = await claim();
    await first.save(session([Molecule(), methane]));

    final second = await claim();

    expect(second.file.path, isNot(first.file.path));
    // Locks on Linux and macOS belong to the whole process, so two stores in
    // one test process don't keep each other out there.
  }, testOn: 'windows');

  test('a failed save throws', () async {
    final store = await claim();
    await Directory(store.file.path).create();

    await expectLater(
      store.save(session([Molecule(), methane])),
      throwsA(isA<FileSystemException>()),
    );
  });
}
