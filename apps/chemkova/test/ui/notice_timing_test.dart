// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:ui' show AppLifecycleState;

import 'package:chemkova/main.dart';
import 'package:chemkova/src/editor/notices.dart';
import 'package:chemkova/src/ui/notice_check.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Checker extends NoticeChecker {
  _Checker() : super(Directory('unused'));

  var checks = 0;
  String? failure;

  @override
  Future<NoticeCheck> check({DateTime? now}) async {
    checks++;
    return (notices: const Notices(), failure: failure);
  }
}

void main() {
  testWidgets('checks on start and whenever the window gets the focus', (
    tester,
  ) async {
    final checker = _Checker();
    await tester.pumpWidget(ChemKovaApp(noticeChecker: checker));
    await tester.pump();
    expect(checker.checks, 1);

    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(checker.checks, 1);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(checker.checks, 2);
  });

  testWidgets('checks hourly, and every five minutes after a failure', (
    tester,
  ) async {
    final checker = _Checker();
    await tester.pumpWidget(ChemKovaApp(noticeChecker: checker));
    await tester.pump();
    expect(checker.checks, 1);

    await tester.pump(const Duration(minutes: 59));
    expect(checker.checks, 1);
    checker.failure = 'chemkova.com couldn\'t be reached';
    await tester.pump(const Duration(minutes: 1));
    expect(checker.checks, 2);

    await tester.pump(const Duration(minutes: 5));
    expect(checker.checks, 3);
    checker.failure = null;
    await tester.pump(const Duration(minutes: 5));
    expect(checker.checks, 4);

    await tester.pump(const Duration(minutes: 59));
    expect(checker.checks, 4);
    await tester.pump(const Duration(minutes: 1));
    expect(checker.checks, 5);
  });

  testWidgets('a check on focus starts the wait over', (tester) async {
    final checker = _Checker();
    await tester.pumpWidget(ChemKovaApp(noticeChecker: checker));
    await tester.pump(const Duration(minutes: 50));

    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(checker.checks, 2);

    await tester.pump(const Duration(minutes: 59));
    expect(checker.checks, 2);
    await tester.pump(const Duration(minutes: 1));
    expect(checker.checks, 3);
  });
}
