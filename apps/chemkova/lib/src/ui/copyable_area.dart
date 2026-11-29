// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// Lets the text in [child] be selected and copied, with Ctrl+C or the
/// right-click menu, as users expect of any text they read. Buttons inside
/// stay clickable; drags select.
///
/// While it holds a selection, it has keyboard focus, and the drawing's
/// shortcuts step aside ([holdsFocus]), so Ctrl+C copies the text rather
/// than the drawing. A click anywhere else gives the focus up, which clears
/// the selection.
class CopyableArea extends StatefulWidget {
  const CopyableArea({super.key, required this.child});

  final Widget child;

  static bool get holdsFocus =>
      _focusNodes.contains(FocusManager.instance.primaryFocus);

  static final _focusNodes = <FocusNode>{};

  @override
  State<CopyableArea> createState() => _CopyableAreaState();
}

class _CopyableAreaState extends State<CopyableArea> {
  final _focus = FocusNode(debugLabel: 'Copyable text');

  @override
  void initState() {
    super.initState();
    CopyableArea._focusNodes.add(_focus);
  }

  @override
  void dispose() {
    CopyableArea._focusNodes.remove(_focus);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TapRegion(
    onTapOutside: (_) => _focus.unfocus(),
    child: SelectionArea(focusNode: _focus, child: widget.child),
  );
}
