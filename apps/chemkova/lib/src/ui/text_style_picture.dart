// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../editor/acs_style.dart';
import '../editor/drawing.dart';
import 'bond_picture.dart';

/// What a text style button makes, in the labels' font, with a subscript or
/// superscript placed as the drawing places them, as the bond popup shows
/// bonds: B in bold, a serif I in italic, Kk in small capitals, X₂, X² or
/// co2.
class TextStylePicture extends StatelessWidget {
  const TextStylePicture(
    this.text, {
    super.key,
    this.script,
    this.superscript = false,
    this.bold = false,
    this.italic = false,
    this.smallCaps = false,
    this.serif = false,
  });

  final String text;
  final String? script;
  final bool superscript;
  final bool bold;
  final bool italic;

  /// Draws [text]'s small letters as small capitals, as texts do.
  final bool smallCaps;

  /// In a serif font rather than the labels', as an italic I without serifs
  /// is only a slanted bar.
  final bool serif;

  /// In logical pixels, so the letters fill a bond picture's height.
  static const _fontSize = 15.0;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      inherit: false,
      color: Colors.black,
      fontFamily: serif ? 'Times New Roman' : AcsStyle.fontFamily,
      fontFamilyFallback: serif
          ? const ['Liberation Serif', 'Tinos', 'serif']
          : AcsStyle.fontFamilyFallback,
      fontSize: _fontSize,
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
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
            children: [
              if (smallCaps)
                for (final (part, small) in smallCapParts(text))
                  TextSpan(
                    text: part,
                    style: small
                        ? style.copyWith(
                            fontSize: _fontSize * LabelLayout.smallCapScale,
                          )
                        : null,
                  )
              else
                TextSpan(text: text),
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
