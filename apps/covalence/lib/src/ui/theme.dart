import 'package:flutter/material.dart';

/// Dark forest green, Covalence's accent colour.
const covalenceGreen = Color(0xFF1E5631);

/// The light yellow behind the atom or bond under the pointer.
const hoverHighlight = Color(0xFFFFF3B8);

/// The light red behind atoms with warnings and in the warning bar.
const warningBackground = Color(0xFFFBE9E9);

final covalenceTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: covalenceGreen,
    primary: covalenceGreen,
  ),
);
