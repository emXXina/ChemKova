// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#ifndef RUNNER_WINDOW_SIZE_H_
#define RUNNER_WINDOW_SIZE_H_

#include <gtk/gtk.h>

// Gives |window|, which must not be shown yet, the size it had when ChemKova
// was last closed, maximized if it was, and keeps track of it from then on.
// It's kept in window.ini beside the sessions, in $XDG_STATE_HOME/chemkova.
// Wayland doesn't let apps place their windows, so the position is left to the
// desktop.
void window_size_restore_and_keep(GtkWindow* window);

// Keeps the size |window| has now for the next start, while it takes a
// recording's shape, until window_size_release; after that, the size it
// has then and from then on.
void window_size_hold(GtkWindow* window);
void window_size_release(GtkWindow* window);

#endif  // RUNNER_WINDOW_SIZE_H_
