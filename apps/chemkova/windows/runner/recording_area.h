// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#ifndef RUNNER_RECORDING_AREA_H_
#define RUNNER_RECORDING_AREA_H_

#include <windows.h>

#include <optional>

// Gives the window the shape of a recording, such as 9:16 for a Short, as
// soon as it's chosen, and puts it back when the window's own is chosen
// again.
class RecordingArea {
 public:
  // Resizes |window| so its client area is |aspect| (width / height), as
  // large as its monitor's work area allows, at the top and centred, after
  // remembering where it was, the first time only.
  void Fit(HWND window, double aspect);

  // Puts |window| back where it was before Fit, if Fit moved it.
  void Restore(HWND window);

 private:
  std::optional<WINDOWPLACEMENT> saved_;
};

#endif  // RUNNER_RECORDING_AREA_H_
