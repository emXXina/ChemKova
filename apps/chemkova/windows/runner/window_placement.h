// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#ifndef RUNNER_WINDOW_PLACEMENT_H_
#define RUNNER_WINDOW_PLACEMENT_H_

#include <windows.h>

// The window's position and size are kept in the registry under
// HKEY_CURRENT_USER\Software\ChemKova, so ChemKova reopens where it was.

// Moves |window|, which must still be hidden, to where it was when it was
// last closed. Returns whether it was maximized then, so it can be shown
// maximized.
bool RestoreWindowPlacement(HWND window);

// Keeps where |window| is, or |instead| where given, such as where it was
// before it took a recording's shape.
void SaveWindowPlacement(HWND window,
                         const WINDOWPLACEMENT* instead = nullptr);

#endif  // RUNNER_WINDOW_PLACEMENT_H_
