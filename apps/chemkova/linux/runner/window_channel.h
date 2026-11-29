// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#ifndef RUNNER_WINDOW_CHANNEL_H_
#define RUNNER_WINDOW_CHANNEL_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

// Answers the `chemkova/window` channel (`lib/src/ui/window_title.dart`) for
// [window], which the channel keeps alive while it has it.
FlMethodChannel* window_channel_new(FlBinaryMessenger* messenger,
                                    GtkWindow* window);

#endif  // RUNNER_WINDOW_CHANNEL_H_
