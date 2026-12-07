// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

/// ACS Document 1996 settings. Lengths are in points.
abstract final class AcsStyle {
  static const bondLength = 14.4;
  static const lineWidth = 0.6;
  static const boldWidth = 2.0;
  static const bondSpacing = 0.18 * bondLength;
  static const hashSpacing = 2.5;
  static const marginWidth = 1.6;
  static const fontFamily = 'Arial';

  /// Fonts with Arial's widths, for systems without it, such as Linux, then
  /// fonts for characters Arial lacks, such as ⇌, on Windows, Linux and
  /// macOS. Named here rather than left to the system's own fallback, so
  /// exports know which fonts the screen drew them in and use the same
  /// (`loadExportFonts`).
  static const fontFamilyFallback = [
    'Liberation Sans',
    'Arimo',
    'Segoe UI Symbol',
    'Segoe UI',
    'DejaVu Sans',
    'Apple Symbols',
  ];
  static const fontSize = 10.0;
}
