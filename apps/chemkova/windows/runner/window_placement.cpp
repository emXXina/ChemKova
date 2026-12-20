// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#include "window_placement.h"

namespace {

constexpr wchar_t kKey[] = L"Software\\ChemKova";
constexpr wchar_t kValue[] = L"WindowPlacement";

}  // namespace

bool RestoreWindowPlacement(HWND window) {
  WINDOWPLACEMENT placement{};
  DWORD size = sizeof(placement);
  if (RegGetValueW(HKEY_CURRENT_USER, kKey, kValue, RRF_RT_REG_BINARY,
                   nullptr, &placement, &size) != ERROR_SUCCESS ||
      size != sizeof(placement) || placement.length != sizeof(placement)) {
    return false;
  }
  // A window closed while minimized reopens as it was before minimizing.
  bool maximized = placement.showCmd == SW_SHOWMAXIMIZED ||
                   (placement.showCmd == SW_SHOWMINIMIZED &&
                    (placement.flags & WPF_RESTORETOMAXIMIZED));
  // Stays hidden until Flutter has drawn its first frame. Windows moves a
  // position that is no longer on any screen back onto one.
  placement.showCmd = SW_HIDE;
  placement.flags = 0;
  SetWindowPlacement(window, &placement);
  return maximized;
}

void SaveWindowPlacement(HWND window, const WINDOWPLACEMENT* instead) {
  WINDOWPLACEMENT placement{};
  placement.length = sizeof(placement);
  if (instead != nullptr) {
    placement = *instead;
  } else if (!GetWindowPlacement(window, &placement)) {
    return;
  }
  HKEY key;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, kKey, 0, nullptr, 0, KEY_SET_VALUE,
                      nullptr, &key, nullptr) != ERROR_SUCCESS) {
    return;
  }
  RegSetValueExW(key, kValue, 0, REG_BINARY,
                 reinterpret_cast<const BYTE*>(&placement), sizeof(placement));
  RegCloseKey(key);
}
