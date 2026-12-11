// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// Shown after every button that opens a website, so it's clear before the
/// click that the browser opens rather than something in ChemKova.
class OutgoingLinkIcon extends StatelessWidget {
  const OutgoingLinkIcon({super.key, this.size = 16, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.open_in_new, size: size, color: color);
}

/// [label] followed by an [OutgoingLinkIcon], for buttons whose child is
/// their label. With [wraps], a long label such as a web address breaks
/// onto more lines rather than running past the edge, which needs a parent
/// of known width, as a popup's column is; menus and toolbars don't have
/// one, so their labels stay on one line.
class OutgoingLinkLabel extends StatelessWidget {
  const OutgoingLinkLabel(
    this.label, {
    super.key,
    this.size = 14,
    this.color,
    this.wraps = false,
  });

  final Widget label;
  final double size;
  final Color? color;
  final bool wraps;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      wraps ? Flexible(child: label) : label,
      const SizedBox(width: 4),
      OutgoingLinkIcon(size: size, color: color),
    ],
  );
}
