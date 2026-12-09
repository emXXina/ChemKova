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
/// their label.
class OutgoingLinkLabel extends StatelessWidget {
  const OutgoingLinkLabel(this.label, {super.key, this.size = 14, this.color});

  final Widget label;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      label,
      const SizedBox(width: 4),
      OutgoingLinkIcon(size: size, color: color),
    ],
  );
}
