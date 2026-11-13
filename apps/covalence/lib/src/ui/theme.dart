import 'package:material_ui/material_ui.dart';

/// Dark forest green, Covalence's accent colour.
const covalenceGreen = Color(0xFF1E5631);

/// The light grass green behind the atom or bond under the pointer.
const hoverHighlight = Color(0xFFD5EDB5);

/// The light red behind atoms with warnings and in the warning bar.
const warningBackground = Color(0xFFF6D3D3);

final covalenceTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: covalenceGreen,
    primary: covalenceGreen,
  ),
);
