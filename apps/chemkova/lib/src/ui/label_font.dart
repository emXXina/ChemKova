// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';

/// Why labels may look different on other computers, and which fonts it's
/// about, so a closed warning comes back when the fonts change.
final class LabelFontWarning {
  const LabelFontWarning({required this.message, required this.fingerprint});

  final String message;

  /// The measured widths, which change with the font labels get.
  final String fingerprint;
}

/// Arial's widths of characters labels often have, in thousandths of the
/// font size. Helvetica's are the same, which is why PDF exports can use it.
const _arialWidths = {
  'C': 722, 'H': 722, 'N': 722, 'O': 778, 'S': 667, 'P': 667, 'F': 611, //
  'l': 222, 'B': 667, 'r': 333, 'I': 278, '0': 556, '1': 556, '2': 556, //
  '3': 556, '4': 556, '5': 556, '6': 556, '7': 556, '8': 556, '9': 556, //
  '+': 584, '−': 584,
};

/// Large, so hinting rounds the widths less than at a label's size.
const _measuringSize = 100.0;

/// Within this share of Arial's widths, a font counts as having them, as
/// Liberation Sans and Arimo do.
const _tolerance = 0.015;

/// Measures what labels are drawn in against Arial's widths, because Flutter
/// can't say which font it picked for them. Returns null for Arial and fonts
/// with its widths, such as Liberation Sans and Arimo.
LabelFontWarning? checkLabelFont() {
  var matches = true;
  final widths = <String>[];
  for (final MapEntry(key: character, value: arial) in _arialWidths.entries) {
    final painter = TextPainter(
      text: TextSpan(
        text: character,
        style: const TextStyle(
          fontFamily: AcsStyle.fontFamily,
          fontFamilyFallback: AcsStyle.fontFamilyFallback,
          fontSize: _measuringSize,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter
        .getOffsetForCaret(TextPosition(offset: character.length), Rect.zero)
        .dx;
    painter.dispose();
    final expected = arial * _measuringSize / 1000;
    if ((width - expected).abs() > expected * _tolerance) matches = false;
    widths.add(width.toStringAsFixed(1));
  }
  if (matches) return null;
  return LabelFontWarning(
    message: labelFontMessage(
      Platform.isLinux ? _readOsRelease() : null,
      windows: Platform.isWindows,
    ),
    fingerprint: widths.join(','),
  );
}

String? _readOsRelease() {
  try {
    return File('/etc/os-release').readAsStringSync();
  } on FileSystemException {
    return null;
  }
}

/// The warning, with the commands that install Arial or Liberation Sans on
/// the Linux system [osRelease] (the text of `/etc/os-release`) describes.
String labelFontMessage(String? osRelease, {bool windows = false}) {
  const problem =
      'Arial (or another font with the same widths) isn\'t installed, so '
      'labels are spaced for a different font. Drawing here is unaffected, '
      'but PDF and SVG exports, and drawings opened on other computers, may '
      'show gaps or overlaps around labels.';
  if (windows) return '$problem Install Arial, then restart ChemKova.';
  const fix =
      'Install Arial or Liberation Sans, which has the same widths, then '
      'restart ChemKova';
  return switch (osRelease == null ? null : fontInstallCommands(osRelease)) {
    (arial: final arial?, :final liberation) =>
      '$problem $fix: $arial for Arial, or $liberation for Liberation Sans.',
    (arial: null, :final liberation) =>
      '$problem $fix: $liberation for Liberation Sans. This system doesn\'t '
          'offer Arial itself, because Microsoft\'s license doesn\'t let '
          'others pass it on.',
    null =>
      '$problem $fix. Many Linux systems don\'t offer Arial themselves, '
          'because Microsoft\'s license doesn\'t let others pass it on, so '
          'Liberation Sans is often easier to get.',
  };
}

/// For the distribution [osRelease] describes, or one it's based on, or null
/// for others. Arial comes only with Microsoft's own installer, which only
/// Debian and Ubuntu package (in contrib and multiverse).
({String? arial, String liberation})? fontInstallCommands(String osRelease) {
  final names = <String>[];
  for (final line in osRelease.split('\n')) {
    final match = RegExp(r'^(ID|ID_LIKE)=(.*)$').firstMatch(line.trim());
    if (match == null) continue;
    names.addAll(
      match.group(2)!.replaceAll(RegExp('["\']'), '').split(RegExp(r'\s+')),
    );
  }
  for (final name in names) {
    switch (name) {
      case 'debian' || 'ubuntu':
        return (
          arial: 'sudo apt install ttf-mscorefonts-installer',
          liberation: 'sudo apt install fonts-liberation',
        );
      case 'fedora' || 'rhel' || 'centos':
        return (
          arial: null,
          liberation: 'sudo dnf install liberation-sans-fonts',
        );
      case 'arch':
        return (arial: null, liberation: 'sudo pacman -S ttf-liberation');
    }
  }
  return null;
}
