// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

/// A new GitHub issue with the questions the README asks of a report, and
/// the version and system filled in, as people rarely know them.
Uri problemReportUrl({required String version, required String system}) =>
    Uri.https('github.com', '/emXXina/ChemKova/issues/new', {
      'body': '**What I did:**\n\n\n'
          '**What I expected:**\n\n\n'
          '**What happened instead:**\n\n\n'
          'A screenshot or the `.chemkova` file helps a lot: '
          'drag it into this box.\n\n'
          '---\n'
          'ChemKova $version on $system\n',
    });
