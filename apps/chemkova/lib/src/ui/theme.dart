// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// Dark forest green, ChemKova's accent colour.
const chemKovaGreen = Color(0xFF2A6B3F);

/// The light grass green behind the atom or bond under the pointer.
const hoverHighlight = Color(0xFFD5EDB5);

/// The light blue behind what's selected.
const selectionHighlight = Color(0xFFD3E3F8);

/// The edge of the rectangle that selects, and the rotation handle.
const selectionEdge = Color(0xFF3A76C4);

/// A frame's edges: the one exports cut at is drawn solid, the other
/// dashed, both light so they stay behind the drawing.
const frameEdge = Color(0xFFB0B0B0);

/// The light orange behind atoms with warnings and in the warning bar.
/// Orange rather than red, as warnings are about possible mistakes in the
/// drawing, which are less severe than errors.
const warningBackground = Color(0xFFFADFC2);

/// The orange of warning text on a light background.
const warningText = Color(0xFFF07800);

/// The light red behind errors, such as a session that can't be saved.
const errorBackground = Color(0xFFF6D3D3);

/// The shadow around popups on the canvas and the rotation handle: even on
/// every side, as Material's elevation falls below and leaves the top edge
/// lost on white. A faint close one marks the edge, a wider one lifts it.
const floatingEdgeShadow = Color(0x33000000);
const floatingEdgeBlur = 1.5;
const floatingGlowShadow = Color(0x1F000000);
const floatingGlowBlur = 6.0;
const floatingShadows = [
  BoxShadow(color: floatingEdgeShadow, blurRadius: floatingEdgeBlur),
  BoxShadow(color: floatingGlowShadow, blurRadius: floatingGlowBlur),
];

final chemKovaTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: chemKovaGreen,
    primary: chemKovaGreen,
  ),
);
