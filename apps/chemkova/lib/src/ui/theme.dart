// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// Dark forest green, ChemKova's accent colour.
const chemKovaGreen = Color(0xFF1E5631);

/// The light grass green behind the atom or bond under the pointer.
const hoverHighlight = Color(0xFFD5EDB5);

/// The light blue behind what's selected.
const selectionHighlight = Color(0xFFD3E3F8);

/// The edge of the rectangle that selects, and the rotation handle.
const selectionEdge = Color(0xFF3A76C4);

/// The light orange behind atoms with warnings and in the warning bar.
/// Orange rather than red, as warnings are about possible mistakes in the
/// drawing, which are less severe than errors.
const warningBackground = Color(0xFFFADFC2);

/// The orange of warning text on a light background.
const warningText = Color(0xFFF07800);

/// The light red behind errors, such as a session that can't be saved.
const errorBackground = Color(0xFFF6D3D3);

final chemKovaTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: chemKovaGreen,
    primary: chemKovaGreen,
  ),
);
