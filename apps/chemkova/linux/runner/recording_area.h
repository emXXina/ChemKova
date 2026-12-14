// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#ifndef RUNNER_RECORDING_AREA_H_
#define RUNNER_RECORDING_AREA_H_

#include <gtk/gtk.h>

// Gives the window the shape of a recording, such as 9:16 for a Short, as
// soon as it's chosen, and puts it back when the window's own is chosen
// again, as `windows/runner/recording_area.cpp` does.
class RecordingArea {
 public:
  // Resizes |window| so |content|, the Flutter view, is |aspect| (width /
  // height), as large as its monitor's work area allows, at the top and
  // centred, after remembering where it was, the first time only.
  void Fit(GtkWindow* window, GtkWidget* content, double aspect);

  // Puts |window| back where it was before Fit, if Fit moved it.
  void Restore(GtkWindow* window);

 private:
  bool saved_ = false;
  int x_ = 0;
  int y_ = 0;
  int width_ = 0;
  int height_ = 0;
  bool maximized_ = false;
};

#endif  // RUNNER_RECORDING_AREA_H_
