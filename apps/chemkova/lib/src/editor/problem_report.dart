// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

/// The bug report form of Roadmap & Ideas on chemkova.com, with the version
/// and system filled in, as people rarely know them. The form asks what was
/// done, what was expected and what happened instead.
Uri problemReportUrl({required String version, required String system}) =>
    Uri.https('chemkova.com', '/roadmap/new', {
      'type': 'bug',
      'version': '$version on $system',
    });

/// The form of Roadmap & Ideas for suggesting a feature, which others can
/// vote for.
final ideaUrl = Uri.https('chemkova.com', '/roadmap/new');
