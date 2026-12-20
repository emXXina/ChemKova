// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#ifndef RUNNER_RECORDING_AREA_H_
#define RUNNER_RECORDING_AREA_H_

#include <gtk/gtk.h>

// Gives the window the shape of a recording, such as 9:16 for a Short,
// while the editor's recording setup applies, and puts it back afterwards,
// as `windows/runner/recording_area.cpp` does.
class RecordingArea {
 public:
  // Resizes |window| so |content|, the Flutter view, is |aspect| (width /
  // height), as large as its monitor's work area allows, at the top and
  // centred, after remembering where it was, the first time only. Returns
  // whether it knows the size |content| gets, in |width| and |height|, as
  // GTK resizes the window a moment later.
  bool Fit(GtkWindow* window, GtkWidget* content, double aspect, int* width,
           int* height);

  // Puts |window| back where it was before Fit, if Fit moved it. Returns
  // whether it knows the size |content| gets, as for Fit; not for a window
  // that was maximized, whose size the desktop decides.
  bool Restore(GtkWindow* window, GtkWidget* content, int* width,
               int* height);

  // Forgets where |window| was before Fit, as the user resized it since,
  // so it stays as it is, also on closing.
  void Forget(GtkWindow* window);

 private:
  bool saved_ = false;
  int x_ = 0;
  int y_ = 0;
  int width_ = 0;
  int height_ = 0;
  bool maximized_ = false;
};

#endif  // RUNNER_RECORDING_AREA_H_
