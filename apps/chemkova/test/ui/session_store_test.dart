// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:chemkova/src/editor/session.dart';
import 'package:chemkova/src/editor/warnings.dart';
import 'package:chemkova/src/ui/session_store.dart';
import 'package:chemkova_core/chemkova_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;
  final stores = <FileSessionStore>[];

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('chemkova_sessions');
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

  Session session(List<Document> history) => Session(
    history: history,
    historyIndex: history.length - 1,
    savedIndex: 0,
    path: null,
    importedFrom: null,
    baseName: 'Untitled',
    warningDisplay: WarningDisplay.compact,
  );

  final methane = Document(
    molecule: Molecule(atoms: {0: Atom(ChemicalElement.parse('C'))}),
  );

  test('saves and reads back a session, and deletes it when blank', () async {
    final store = await claim();
    expect(await store.load(), isNull);

    await store.save(session([Document(), methane]));
    expect((await store.load())!.history, hasLength(2));

    await store.save(session([Document()]));
    expect(await store.file.exists(), isFalse);
  });

  test('keeps a copy of a session it can\'t read', () async {
    final store = await claim();
    await store.save(session([Document(), methane]));
    await store.file.writeAsString('{"format": "chemkova-session"');

    await expectLater(
      store.load(),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('.json.unreadable'),
        ),
      ),
    );
    await store.save(session([Document(), methane]));

    expect(
      await File('${store.file.path}.unreadable').readAsString(),
      '{"format": "chemkova-session"',
    );
  });

  test('reopens the most recently saved session', () async {
    final older = File(inFolder('older.json'));
    final newer = File(inFolder('newer.json'));
    for (final file in [older, newer]) {
      await file.writeAsString(session([Document(), methane]).encode());
    }
    await older.setLastModified(DateTime(2026));
    await newer.setLastModified(DateTime(2026, 2));

    final store = await claim();

    expect(store.file.path, newer.path);
  });

  test('a session another window has open is left to it', () async {
    final first = await claim();
    await first.save(session([Document(), methane]));

    final second = await claim();

    expect(second.file.path, isNot(first.file.path));
    // Locks on Linux and macOS belong to the whole process, so two stores in
    // one test process don't keep each other out there.
  }, testOn: 'windows');

  test('a session that can\'t be written moves to a new file', () async {
    final store = await claim();
    final blocked = store.file.path;
    await Directory(blocked).create();

    await store.save(session([Document(), methane]));

    expect(store.file.path, isNot(blocked));
    expect((await store.load())!.history, hasLength(2));
  });

  test('a read-only session is marked out of date and not reopened', () async {
    final store = await claim();
    await store.save(session([Document(), methane]));
    final readOnly = store.file.path;
    await Process.run('attrib', ['+R', readOnly]);
    addTearDown(() => Process.run('attrib', ['-R', readOnly]));

    await store.save(session([Document(), methane, Document()]));
    await store.close();
    stores.remove(store);
    final next = await claim();

    expect(next.file.path, isNot(readOnly));
    expect((await next.load())!.history, hasLength(3));
  }, testOn: 'windows');

  test(
    'a session that can\'t be saved isn\'t reopened after closing',
    () async {
      final store = await claim();
      await store.save(session([Document(), methane]));
      final outOfDate = store.file;
      final user = Platform.environment['USERNAME']!;
      Future<void> allowWriting() async {
        await Process.run('icacls', [folder.path, '/remove:d', user]);
      }

      // As with a folder whose permissions changed while ChemKova runs.
      final deny = await Process.run('icacls', [
        folder.path,
        '/deny',
        '$user:(OI)(CI)(W,D)',
      ]);
      addTearDown(allowWriting);
      expect(deny.exitCode, 0, reason: '${deny.stdout}${deny.stderr}');

      await expectLater(
        store.save(session([Document(), methane, Document()])),
        throwsA(isA<FileSystemException>()),
      );
      await store.markOutOfDate();

      await allowWriting();
      await store.close();
      stores.remove(store);
      final next = await claim();

      expect(next.file.path, isNot(outOfDate.path));
      expect(await next.load(), isNull);
    },
    testOn: 'windows',
  );

  test('a session marked out of date is deleted instead of reopened', () async {
    final outOfDate = File(inFolder('outdated.json'));
    await outOfDate.writeAsString(session([Document(), methane]).encode());
    await File(inFolder('outdated.lock')).writeAsString('out of date');

    final store = await claim();

    expect(store.file.path, isNot(outOfDate.path));
    expect(await store.load(), isNull);
    expect(await outOfDate.exists(), isFalse);
  });

  test('marking out of date deletes the session', () async {
    final store = await claim();
    await store.save(session([Document(), methane]));

    await store.markOutOfDate();

    expect(await store.file.exists(), isFalse);
  });

  test('a save throws when no session file can be written', () async {
    final notAFolder = File(inFolder('not-a-folder'));
    await notAFolder.writeAsString('');
    final store = await FileSessionStore.claim(Directory(notAFolder.path));
    stores.add(store);

    await expectLater(
      store.save(session([Document(), methane])),
      throwsA(isA<FileSystemException>()),
    );
  });
}
