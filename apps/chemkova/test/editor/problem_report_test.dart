// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/editor/problem_report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('opens a new issue with the version and system filled in', () {
    final url = problemReportUrl(
      version: '0.1.0',
      system: 'windows "Windows 11 Pro" 10.0 (Build 26100)',
    );
    expect(url.host, 'github.com');
    expect(url.path, '/emXXina/ChemKova/issues/new');
    expect(
      url.queryParameters['body'],
      endsWith(
        'ChemKova 0.1.0 on windows "Windows 11 Pro" 10.0 (Build 26100)\n',
      ),
    );
  });
}
