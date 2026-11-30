// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/drawing.dart';
import 'bond_picture.dart';

/// What a text style button makes, in the labels' font, with a subscript or
/// superscript placed as the drawing places them, as the bond popup shows
/// bonds: B in bold, X₂, X² or CO₂.
class TextStylePicture extends StatelessWidget {
  const TextStylePicture(
    this.text, {
    super.key,
    this.script,
    this.superscript = false,
    this.bold = false,
  });

  final String text;
  final String? script;
  final bool superscript;
  final bool bold;

  /// In logical pixels, so the letters fill a bond picture's height.
  static const _fontSize = 15.0;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      inherit: false,
      color: Colors.black,
      fontFamily: AcsStyle.fontFamily,
      fontFamilyFallback: AcsStyle.fontFamilyFallback,
      fontSize: _fontSize,
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      height: 1,
    );
    final script = this.script;
    return SizedBox.fromSize(
      size: BondPicture.size,
      // CO₂ is wider than a bond picture, and would otherwise wrap its 2
      // onto a line that's cut off.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          softWrap: false,
          TextSpan(
            text: text,
            children: [
              if (script != null)
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: Transform.translate(
                    offset: Offset(
                      0,
                      _fontSize *
                          (superscript
                              ? -LabelLayout.superscriptRise
                              : LabelLayout.subscriptDrop),
                    ),
                    child: Text(
                      script,
                      style: style.copyWith(
                        fontSize: _fontSize * LabelLayout.subscriptScale,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          style: style,
        ),
      ),
    );
  }
}
