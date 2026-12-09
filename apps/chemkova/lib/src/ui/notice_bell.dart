// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import '../editor/build_info.dart';
import '../editor/notices.dart';
import 'copyable_area.dart';
import 'outgoing_link.dart';
import 'theme.dart';

/// The UI is English until the German translation comes.
const _language = 'en';

/// Right of undo and redo: grey with nothing unread, green with a dot when
/// something is, and crossed out when checking is off or the last check
/// failed, without a message, so anyone who pays attention notices; the
/// tooltip says why. A click lists the notices, newest first, and
/// [onOpened] marks them read.
class NoticeBell extends StatelessWidget {
  const NoticeBell({
    super.key,
    required this.notices,
    required this.unread,
    required this.latestVersion,
    required this.failure,
    required this.checking,
    required this.onOpened,
    required this.onLinkOpened,
    required this.onOpenChanged,
  });

  /// The notices for this version, newest first.
  final List<Notice> notices;
  final int unread;
  final Version? latestVersion;

  /// Why the last check failed, or null if it worked or hasn't run yet.
  final String? failure;

  /// False while Settings → Check for New Versions is off.
  final bool checking;
  final VoidCallback onOpened;
  final ValueChanged<Uri> onLinkOpened;
  final ValueChanged<bool> onOpenChanged;

  static const _grey = Color(0xFF8A8A8A);

  @override
  Widget build(BuildContext context) {
    final failure = this.failure;
    final String tooltip;
    final Widget icon;
    if (!checking) {
      tooltip = _offText;
      icon = const Icon(Icons.notifications_off_outlined, color: _grey);
    } else if (unread > 0) {
      tooltip = unread == 1 ? '1 new notice' : '$unread new notices';
      icon = const Badge(
        smallSize: 8,
        child: Icon(Icons.notifications, color: chemKovaGreen),
      );
    } else if (failure != null) {
      tooltip = 'Couldn\'t check for new versions: $failure.';
      icon = const Icon(Icons.notifications_off_outlined, color: _grey);
    } else {
      tooltip = 'Notices: nothing new';
      icon = const Icon(Icons.notifications_none, color: _grey);
    }
    return MenuAnchor(
      onOpen: () {
        onOpenChanged(true);
        onOpened();
      },
      onClose: () => onOpenChanged(false),
      menuChildren: [
        _NoticeList(
          notices: notices,
          latestVersion: latestVersion,
          failure: checking ? failure : null,
          checking: checking,
          onLinkOpened: onLinkOpened,
        ),
      ],
      builder: (context, controller, _) => IconButton(
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        icon: icon,
      ),
    );
  }
}

const _offText =
    'Checking for new versions is off. Settings → Check for New Versions '
    'turns it on.';

class _NoticeList extends StatelessWidget {
  const _NoticeList({
    required this.notices,
    required this.latestVersion,
    required this.failure,
    required this.checking,
    required this.onLinkOpened,
  });

  final List<Notice> notices;
  final Version? latestVersion;
  final String? failure;
  final bool checking;
  final ValueChanged<Uri> onLinkOpened;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final current = Version.parse(appVersion);
    final note = switch (buildNote(debug: kDebugMode)) {
      final note? => ' ($note)',
      null => '',
    };
    final versionLine = switch (latestVersion) {
      final latest? when current < latest =>
        'This is ChemKova $appVersion$note. ChemKova $latest is out.',
      _? when note.isNotEmpty =>
        'This is ChemKova $appVersion$note. $appVersion is the latest '
            'version.',
      _? => 'This is ChemKova $appVersion, the latest version.',
      null => 'This is ChemKova $appVersion$note.',
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360, maxHeight: 440),
      child: CopyableArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Notices', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              if (notices.isEmpty)
                Text('No notices.', style: theme.textTheme.bodyMedium),
              for (final (i, notice) in notices.indexed) ...[
                if (i > 0) const Divider(height: 20),
                _NoticeText(notice, onLinkOpened: onLinkOpened),
              ],
              const SizedBox(height: 12),
              Text(versionLine, style: quiet),
              if (failure case final failure?)
                Text(
                  'Couldn\'t check for new versions: $failure.',
                  style: quiet,
                ),
              if (!checking) Text(_offText, style: quiet),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoticeText extends StatelessWidget {
  const _NoticeText(this.notice, {required this.onLinkOpened, this.maxLines});

  final Notice notice;
  final ValueChanged<Uri> onLinkOpened;

  /// Shortens the text on the card; the bell's popup shows all of it.
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = notice.textIn(_language);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          notice.titleIn(_language),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          _date(notice.date),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              text,
              maxLines: maxLines,
              overflow: maxLines == null ? null : TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        if (notice.link case final link?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => onLinkOpened(link),
              child: OutgoingLinkLabel(Text(_shown(link))),
            ),
          ),
      ],
    );
  }

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String _date(DateTime date) =>
      '${date.day} ${_months[date.month - 1]} ${date.year}';

  /// The link as people read it, without https:// or a trailing slash.
  static String _shown(Uri link) {
    final text = link.toString().replaceFirst('https://', '');
    return text.endsWith('/') ? text.substring(0, text.length - 1) : text;
  }
}

/// A new notice, shown once at the top right of the canvas until drawing
/// starts or it's closed. Nothing in it takes focus until its text is
/// selected, so keys still reach the drawing.
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.notice,
    required this.onClosed,
    required this.onLinkOpened,
  });

  final Notice notice;
  final VoidCallback onClosed;
  final ValueChanged<Uri> onLinkOpened;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        boxShadow: floatingShadows,
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: 300,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: CopyableArea(
                    child: _NoticeText(
                      notice,
                      onLinkOpened: onLinkOpened,
                      maxLines: 5,
                    ),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: onClosed,
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
