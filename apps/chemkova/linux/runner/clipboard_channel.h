// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#ifndef RUNNER_CLIPBOARD_CHANNEL_H_
#define RUNNER_CLIPBOARD_CHANNEL_H_

#include <flutter_linux/flutter_linux.h>

// Answers the `chemkova/clipboard` channel (`lib/src/ui/clipboard_image.dart`):
// `copyImage` puts the drawing on the clipboard as a PNG and an SVG, and, with
// a .chemkova file, in a format only ChemKova reads, so pasting into ChemKova
// gives the structure back; `readDrawing` gives that file back.
FlMethodChannel* clipboard_channel_new(FlBinaryMessenger* messenger);

#endif  // RUNNER_CLIPBOARD_CHANNEL_H_
