// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// A few choices joined in one bar, the chosen one filled, so every choice
/// shows at once rather than in a menu. It fills the width it's given, each
/// choice as wide as its name asks.
class ChoiceBar<T> extends StatelessWidget {
  const ChoiceBar({
    super.key,
    required this.choices,
    required this.chosen,
    required this.onChosen,
    this.enabled,
  });

  final List<(T, String)> choices;
  final T chosen;
  final ValueChanged<T> onChosen;

  /// Whether a choice can be chosen; one that can't is greyed out, so the
  /// bar keeps its shape. All can without it.
  final bool Function(T)? enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = theme.textTheme.labelLarge;
    const radius = BorderRadius.all(Radius.circular(6));
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(color: colors.outline),
        borderRadius: radius,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: IntrinsicHeight(
          child: Row(
            children: [
              for (final (i, (value, name)) in choices.indexed) ...[
                if (i > 0)
                  VerticalDivider(width: 1, thickness: 1, color: colors.outline),
                // Widths follow the names, so the bar fills its room without
                // asking for more than its longest name needs.
                Expanded(
                  flex: name.length + 4,
                  child: _choice(value, name, colors, label),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _choice(T value, String name, ColorScheme colors, TextStyle? label) {
    final chosen = value == this.chosen;
    final on = enabled?.call(value) ?? true;
    return Semantics(
      button: true,
      enabled: on,
      selected: chosen,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: chosen ? colors.primary : Colors.transparent,
        child: InkWell(
          onTap: on ? () => onChosen(value) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: label?.copyWith(
                color: chosen
                    ? colors.onPrimary
                    : on
                    ? colors.onSurface
                    : colors.onSurface.withValues(alpha: 0.38),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
