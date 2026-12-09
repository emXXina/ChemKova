// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Whether shortcuts take the Command key, as every program on a Mac does,
/// rather than Ctrl. Tests run as Android, so they get Ctrl.
bool get usesCommandKey => defaultTargetPlatform == TargetPlatform.macOS;

/// [key] with Ctrl, or with Command on a Mac, and with Shift if [shift].
SingleActivator primaryShortcut(LogicalKeyboardKey key, {bool shift = false}) =>
    SingleActivator(
      key,
      control: !usesCommandKey,
      meta: usesCommandKey,
      shift: shift,
    );

/// Whether Ctrl, or Command on a Mac, is held.
bool get isPrimaryModifierPressed => usesCommandKey
    ? HardwareKeyboard.instance.isMetaPressed
    : HardwareKeyboard.instance.isControlPressed;

/// [text], written with Ctrl as tooltips and Help are, with Cmd in its
/// place on a Mac.
String keyNames(String text) =>
    usesCommandKey ? text.replaceAll('Ctrl', 'Cmd') : text;
