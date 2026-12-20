// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#ifndef RUNNER_RECORDING_AREA_H_
#define RUNNER_RECORDING_AREA_H_

#include <windows.h>

#include <optional>

// The size inside a window, its client area, in logical pixels, as Flutter
// counts them.
struct LogicalSize {
  double width;
  double height;
};

// Gives the window the shape of a recording, such as 9:16 for a Short,
// while the editor's recording setup applies, and puts it back afterwards.
class RecordingArea {
 public:
  // Resizes |window| so its client area is |aspect| (width / height), as
  // large as its monitor's work area allows, at the top and centred, after
  // remembering where it was, the first time only. Returns the client
  // area's size it now has.
  LogicalSize Fit(HWND window, double aspect);

  // Puts |window| back where it was before Fit, if Fit moved it, and
  // returns its client area's size.
  LogicalSize Restore(HWND window);

  // Forgets where |window| was before Fit, as the user resized it since,
  // so it stays as it is.
  void Forget() { saved_.reset(); }

  // Where the window was before Fit, while it has a recording's shape, to
  // be kept for the next start instead of the shape; null otherwise.
  const WINDOWPLACEMENT* saved() const {
    return saved_ ? &*saved_ : nullptr;
  }

 private:
  std::optional<WINDOWPLACEMENT> saved_;
};

#endif  // RUNNER_RECORDING_AREA_H_
