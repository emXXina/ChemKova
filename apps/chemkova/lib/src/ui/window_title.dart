// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Handled by the Windows runner (`windows/runner/flutter_window.cpp`), the
/// Linux runner (`linux/runner/window_channel.cc`) and the macOS runner
/// (`macos/Runner/MainFlutterWindow.swift`), because Flutter can't change the
/// title of a desktop window.
const windowChannel = MethodChannel('chemkova/window');

/// Shows [title] in the window's title bar while this widget is built.
class WindowTitle extends StatefulWidget {
  const WindowTitle({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  State<WindowTitle> createState() => _WindowTitleState();
}

class _WindowTitleState extends State<WindowTitle> {
  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(WindowTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.title != oldWidget.title) _show();
  }

  Future<void> _show() async {
    try {
      await windowChannel.invokeMethod<void>('setTitle', widget.title);
    } on MissingPluginException {
      // Other platforms don't have the channel yet.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
