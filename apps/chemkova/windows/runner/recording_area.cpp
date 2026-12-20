// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#include "recording_area.h"

#include <dwmapi.h>

#include <algorithm>
#include <cmath>

#pragma comment(lib, "dwmapi.lib")

namespace {

// Windows resizes a window at once, so it already has the size here, which
// Flutter only hears of a moment later.
LogicalSize ClientSizeOf(HWND window) {
  RECT client{};
  GetClientRect(window, &client);
  const UINT dpi = GetDpiForWindow(window);
  const double scale = dpi == 0 ? 1.0 : dpi / 96.0;
  return {(client.right - client.left) / scale,
          (client.bottom - client.top) / scale};
}

}  // namespace

LogicalSize RecordingArea::Fit(HWND window, double aspect) {
  if (aspect <= 0) return ClientSizeOf(window);
  if (!saved_) {
    WINDOWPLACEMENT placement{sizeof(WINDOWPLACEMENT)};
    if (!GetWindowPlacement(window, &placement)) return ClientSizeOf(window);
    saved_ = placement;
  }
  if (IsZoomed(window)) ShowWindow(window, SW_RESTORE);

  MONITORINFO monitor{sizeof(MONITORINFO)};
  if (!GetMonitorInfo(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST),
                      &monitor)) {
    return ClientSizeOf(window);
  }
  const RECT work = monitor.rcWork;

  RECT outer;
  RECT client;
  if (!GetWindowRect(window, &outer) || !GetClientRect(window, &client)) {
    return ClientSizeOf(window);
  }
  // Windows 10 and 11 draw no border where the window rectangle has room
  // for resizing, so only the visible frame is fitted into the work area.
  RECT visible = outer;
  DwmGetWindowAttribute(window, DWMWA_EXTENDED_FRAME_BOUNDS, &visible,
                        sizeof(visible));
  const int hiddenLeft = visible.left - outer.left;
  const int hiddenTop = visible.top - outer.top;
  const int hiddenRight = outer.right - visible.right;
  const int hiddenBottom = outer.bottom - visible.bottom;
  const int frameWidth =
      (outer.right - outer.left) - (client.right - client.left);
  const int frameHeight =
      (outer.bottom - outer.top) - (client.bottom - client.top);
  const int visibleFrameWidth = frameWidth - hiddenLeft - hiddenRight;
  const int visibleFrameHeight = frameHeight - hiddenTop - hiddenBottom;

  const int roomWidth = (work.right - work.left) - visibleFrameWidth;
  const int roomHeight = (work.bottom - work.top) - visibleFrameHeight;
  if (roomWidth <= 0 || roomHeight <= 0) return ClientSizeOf(window);
  int width = roomWidth;
  int height = static_cast<int>(std::lround(width / aspect));
  if (height > roomHeight) {
    height = roomHeight;
    width = std::min(roomWidth,
                     static_cast<int>(std::lround(height * aspect)));
  }

  const int visibleWidth = width + visibleFrameWidth;
  const int left =
      work.left + ((work.right - work.left) - visibleWidth) / 2 - hiddenLeft;
  const int top = work.top - hiddenTop;
  SetWindowPos(window, nullptr, left, top, width + frameWidth,
               height + frameHeight, SWP_NOZORDER | SWP_NOACTIVATE);
  return ClientSizeOf(window);
}

LogicalSize RecordingArea::Restore(HWND window) {
  if (saved_) {
    WINDOWPLACEMENT placement = *saved_;
    saved_.reset();
    SetWindowPlacement(window, &placement);
  }
  return ClientSizeOf(window);
}
