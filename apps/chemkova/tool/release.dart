// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

// Prepares a release: sets the version in pubspec.yaml and appVersion,
// writes the notice that tells older copies about it into notices.json,
// then commits and tags. Building, publishing and deploying follow by hand,
// in the order docs/releasing.md gives, which this prints at the end.
//
// Started by tool\release.ps1, which sets the console to UTF-8 for it.

import 'dart:convert';
import 'dart:io';

// From the current folder rather than Platform.script, which dart run may
// point at a compiled snapshot.
final _appDir = Directory.current;
final _repoDir = _appDir.parent.parent;
final _pubspec = File('${_appDir.path}/pubspec.yaml');
final _noticesDart = File('${_appDir.path}/lib/src/editor/notices.dart');
final _noticesJson = File('${_repoDir.path}/website/public/notices.json');

Future<void> main(List<String> arguments) async {
  try {
    await _release(arguments);
  } on _Stop catch (stop) {
    stderr.writeln(stop.message);
    exitCode = 1;
  }
}

final class _Stop implements Exception {
  const _Stop(this.message);

  final String message;
}

Future<void> _release(List<String> arguments) async {
  if (arguments.length > 1) {
    throw const _Stop('Usage: .\\tool\\release.ps1 [version]');
  }
  if (!_pubspec.existsSync() ||
      !RegExp(
        r'^name: chemkova\s*$',
        multiLine: true,
      ).hasMatch(_pubspec.readAsStringSync())) {
    throw const _Stop('Run this from apps/chemkova.');
  }
  if (await _git(['status', '--porcelain']) case final changes
      when changes.isNotEmpty) {
    throw _Stop('Commit or stash these changes first:\n$changes');
  }
  final branch = await _git(['rev-parse', '--abbrev-ref', 'HEAD']);
  if (branch != 'main') throw _Stop('Release from main, not $branch.');

  final tags = [
    for (final tag in (await _git(['tag', '--list', 'v*'])).split('\n'))
      if (tag.startsWith('v')) ?_parse(tag.substring(1)),
  ]..sort(_compare);
  final released = tags.isEmpty ? null : tags.last;

  final pubspecText = await _pubspec.readAsString();
  final versionLine = RegExp(
    r'^version:[ \t]*([0-9.]+)\+([0-9]+)',
    multiLine: true,
  ).firstMatch(pubspecText);
  if (versionLine == null) {
    throw const _Stop('pubspec.yaml has no version such as 0.1.0+1.');
  }
  final current = _parse(versionLine.group(1)!)!;
  final build = int.parse(versionLine.group(2)!);

  // The pubspec's version is suggested as it is until it has a tag, so the
  // first release isn't the one after it.
  final suggested = released != null && _compare(current, released) <= 0
      ? [released[0], released[1] + 1, 0]
      : current;
  final String chosenText;
  if (arguments.isNotEmpty) {
    chosenText = arguments.single;
  } else {
    stdout.writeln(
      released == null
          ? 'No release yet.'
          : 'The last release is ${_text(released)}.',
    );
    chosenText = _ask('Version to release', _text(suggested));
  }
  final version = _parse(chosenText);
  if (version == null) throw _Stop('Not a version: $chosenText');
  final name = _text(version);
  if (released != null && _compare(version, released) <= 0) {
    throw _Stop('$name isn\'t newer than ${_text(released)}.');
  }
  if (_compare(version, current) < 0) {
    throw _Stop('$name is older than ${_text(current)} in pubspec.yaml.');
  }

  final notices = jsonDecode(await _noticesJson.readAsString());
  if (notices is! Map<String, Object?> ||
      notices['format'] != 'chemkova-notices' ||
      notices['notices'] is! List<Object?>) {
    throw _Stop('${_noticesJson.path} isn\'t ChemKova notices.');
  }
  final list = notices['notices'] as List<Object?>;
  if (list.any((notice) => notice is Map && notice['id'] == name)) {
    throw _Stop('notices.json already has a notice with the id $name.');
  }

  // Only copies of an earlier release can learn of this one; the first has
  // no one to tell.
  if (released != null) {
    stdout.writeln(
      '\nThe notice that tells copies of earlier versions about $name. '
      'Plain text; edit notices.json afterwards for more than one line.',
    );
    final titleEn = _ask('Title (English)', 'ChemKova $name is out');
    final titleDe = _ask('Title (German)', 'ChemKova $name ist da');
    final textEn = _ask('Text (English), what\'s new', '');
    final textDe = _ask('Text (German)', '');
    list.insert(0, {
      'id': name,
      'date': _today(),
      'before': name,
      'title': {'en': titleEn, 'de': titleDe},
      if (textEn.isNotEmpty || textDe.isNotEmpty)
        'text': {
          if (textEn.isNotEmpty) 'en': textEn,
          if (textDe.isNotEmpty) 'de': textDe,
        },
      // Where the buttons count as updates, apart from new downloads.
      'link': 'https://chemkova.com/update.html',
    });
    // The Windows console may hand over umlauts in another code page.
    stdout.writeln(
      '\nCheck that these read right, umlauts included, and fix them in '
      'notices.json before answering y below:\n'
      '  $titleEn\n  $titleDe\n  $textEn\n  $textDe',
    );
  } else {
    stdout.writeln('\nThe first release has no earlier copies to tell.');
  }
  notices['latestVersion'] = name;

  final dartText = await _noticesDart.readAsString();
  final appVersion = RegExp(
    r"^const appVersion = '[0-9.]+';",
    multiLine: true,
  );
  if (!appVersion.hasMatch(dartText)) {
    throw _Stop('No appVersion line in ${_noticesDart.path}.');
  }

  final newBuild = _compare(version, current) == 0 && released == null
      ? build
      : build + 1;
  await _pubspec.writeAsString(
    pubspecText.replaceRange(
      versionLine.start,
      versionLine.end,
      'version: $name+$newBuild',
    ),
  );
  await _noticesDart.writeAsString(
    dartText.replaceFirst(appVersion, "const appVersion = '$name';"),
  );
  await _noticesJson.writeAsString(
    '${const JsonEncoder.withIndent('  ').convert(notices)}\n',
  );

  // The first release can find every file as it should be already.
  final changed = (await _git(['status', '--porcelain'])).isNotEmpty;
  if (changed) stdout.writeln('\n${await _git(['diff', '--stat'])}');
  final action = changed ? 'Commit and tag' : 'Nothing to change. Tag';
  if (_ask('$action v$name? y or n', 'n').toLowerCase() != 'y') {
    if (changed) {
      stdout.writeln(
        'Left uncommitted. To undo, run git checkout -- . from the '
        'repository root.',
      );
    }
    return;
  }
  if (changed) {
    await _git([
      'commit',
      '-q',
      '-m',
      'releases $name',
      '--',
      _pubspec.path,
      _noticesDart.path,
      _noticesJson.path,
    ]);
  }
  await _git(['tag', '-a', 'v$name', '-m', 'ChemKova $name']);
  stdout.writeln('''

Tagged v$name. Next, as docs/releasing.md says:
  1. Windows clone, apps/chemkova:  .\\tool\\check.ps1 -NoRun
                                     .\\tool\\build-windows-release.ps1
  2. Push the commit and its tag:   git push --follow-tags
     GitHub then builds macOS and attaches it to a draft release.
  3. WSL clone, apps/chemkova:      git pull && tool/build-linux-release.sh
  4. GitHub: add both files from dist/ to the draft release v$name and publish it.
  5. Last, on the server:           git -C ~/ChemKova pull
     Only now do older copies hear of $name, as the download exists.''');
}

Future<String> _git(List<String> arguments) async {
  final result = await Process.run('git', [
    '-C',
    _repoDir.path,
    ...arguments,
  ]);
  if (result.exitCode != 0) {
    throw _Stop('git ${arguments.first} failed:\n${result.stderr}');
  }
  return (result.stdout as String).trim();
}

String _ask(String question, String fallback) {
  stdout.write(
    fallback.isEmpty ? '$question: ' : '$question (Enter for $fallback): ',
  );
  final answer =
      stdin.readLineSync(encoding: const Utf8Codec(allowMalformed: true))
          ?.trim() ??
      '';
  return answer.isEmpty ? fallback : answer;
}

List<int>? _parse(String text) {
  final parts = text.split('.');
  if (parts.length != 3) return null;
  final numbers = [for (final part in parts) int.tryParse(part)];
  if (numbers.any((n) => n == null || n < 0)) return null;
  return [for (final n in numbers) n!];
}

int _compare(List<int> a, List<int> b) {
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return 0;
}

String _text(List<int> version) => version.join('.');

String _today() {
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${now.year}-${two(now.month)}-${two(now.day)}';
}
