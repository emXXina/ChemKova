// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/problem_report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('opens the bug report form with the version and system filled in', () {
    final url = problemReportUrl(
      version: '0.1.0',
      system: 'windows "Windows 11 Pro" 10.0 (Build 26100)',
    );
    expect(url.host, 'chemkova.com');
    expect(url.path, '/roadmap/new');
    expect(url.queryParameters['type'], 'bug');
    expect(
      url.queryParameters['version'],
      '0.1.0 on windows "Windows 11 Pro" 10.0 (Build 26100)',
    );
  });

  test('suggesting a feature opens the form for ideas', () {
    expect(ideaUrl.toString(), 'https://chemkova.com/roadmap/new');
  });
}
