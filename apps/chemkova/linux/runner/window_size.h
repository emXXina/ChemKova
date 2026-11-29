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

#endif  // RUNNER_WINDOW_SIZE_H_
