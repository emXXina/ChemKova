// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart'
    show Abbreviation, Document, GroupDefinition;
import 'package:material_ui/material_ui.dart';

import '../editor/custom_groups.dart';
import '../editor/number_keys.dart' show shownLabel;
import '../editor/warnings.dart';
import 'copyable_area.dart';
import 'template_panel.dart';

/// Choose… in the warning about a drawing's own definition of a group:
/// both versions as pictures, side by side, so they're compared without
/// hovering, as on a tablet, and the choices below, by what they change.
/// Only this drawing: Use My (or ChemKova's) and Draw It Out, or Add to My
/// Groups From File for one the library doesn't know. All your drawings:
/// Replace My, set apart with what it does above it, for the user's own
/// groups only, as built-in ones stay.
class GroupChoiceDialog extends StatelessWidget {
  const GroupChoiceDialog({super.key, required this.theirs, this.mine});

  final GroupDefinition theirs;

  /// What the library reads the label as, or null when it doesn't know it.
  final Abbreviation? mine;

  static const _subtle = Color(0xFF666666);

  /// So a group of a few atoms doesn't fill the frame with huge bonds.
  static const _maxScale = 4.0;

  @override
  Widget build(BuildContext context) {
    final label = shownLabel(theirs.label);
    final mine = this.mine;
    final own = mine?.isDrawn ?? false;
    final whose = own ? 'Your' : 'ChemKova\'s';
    final minePicture = mine == null ? null : groupPicture(theirs.label);
    final theirsPicture = Document(molecule: theirs.drawing);
    Widget choice(String title, GroupFix fix) => TextButton(
      onPressed: () => Navigator.pop(context, fix),
      child: Text(title),
    );
    return AlertDialog(
      title: CopyableArea(
        child: Text(
          mine == null
              ? '$label from Another Library'
              : '$label Means Two Different Things',
        ),
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (minePicture != null) ...[
                    Expanded(
                      child: _version(
                        '$whose $label',
                        minePicture,
                        theirsPicture,
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: _version(
                      '$label in this drawing',
                      theirsPicture,
                      minePicture,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _heading('Only this drawing'),
              Wrap(
                children: [
                  if (mine == null)
                    choice('Add to My Groups From File', GroupFix.addFromFile)
                  else
                    choice(
                      'Use ${own ? 'My' : 'ChemKova\'s'} $label',
                      GroupFix.useMine,
                    ),
                  choice('Draw It Out', GroupFix.drawOut),
                ],
              ),
              if (own) ...[
                const SizedBox(height: 12),
                _heading('All your drawings'),
                CopyableArea(
                  child: Text(
                    'Your $label becomes the one in this drawing, wherever '
                    'you use it, also in drawings saved before.',
                    style: const TextStyle(color: _subtle),
                  ),
                ),
                choice('Replace My $label', GroupFix.replaceMine),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  static Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
  );

  /// A picture of one version, framed, named above it, blown up to fill
  /// its frame, as large as [other] beside it allows, so both are drawn to
  /// the same scale.
  static Widget _version(String name, Document picture, Document? other) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: const TextStyle(color: _subtle)),
          const SizedBox(height: 4),
          Container(
            height: 220,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFFCCCCCC)),
              borderRadius: BorderRadius.circular(4),
            ),
            child: TemplatePicture(
              picture,
              maxScale: _maxScale,
              sameScaleAs: other,
            ),
          ),
        ],
      );
}
