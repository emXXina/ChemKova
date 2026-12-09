// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import 'copyable_area.dart';
import 'popup_buttons.dart';
import 'shortcut_keys.dart';

/// Help → Popup Buttons: each popup's pictures with what their tooltips
/// say, for touch screens, which can't hover to see a tooltip, and anyone
/// looking for a button.
class PopupButtonsDialog extends StatelessWidget {
  const PopupButtonsDialog({super.key});

  static const title = 'Popup Buttons';

  static const intro =
      'The buttons in the popups on the canvas, with what their tooltips '
      'say. On a touch screen, holding a button shows its tooltip too.';

  static const _maxWidth = 640.0;

  /// Wide enough for the widest picture, an arrow, with the room a popup
  /// gives it.
  static const _pictureWidth = 44.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The dialog's insets of 40 on each side, and some room to spare.
    final available = MediaQuery.sizeOf(context).width - 112;
    final width = available < _maxWidth ? available : _maxWidth;
    final headingStyle = theme.textTheme.titleMedium?.copyWith(
      color: theme.colorScheme.primary,
      fontWeight: FontWeight.w600,
    );
    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.fromLTRB(40, 48, 40, 24),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
              child: CopyableArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    Text(intro, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: CopyableArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final section in popupButtonSections()) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 12, bottom: 4),
                          child: Text(section.title, style: headingStyle),
                        ),
                        for (final button in section.buttons)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: _pictureWidth,
                                  child: Center(child: button.picture),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    keyNames(button.tooltip),
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 16, 12),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
