#ifndef RUNNER_WINDOW_PLACEMENT_H_
#define RUNNER_WINDOW_PLACEMENT_H_

#include <windows.h>

// The window's position and size are kept in the registry under
// HKEY_CURRENT_USER\Software\Covalence, so Covalence reopens where it was.

// Moves |window|, which must still be hidden, to where it was when it was
// last closed. Returns whether it was maximized then, so it can be shown
// maximized.
bool RestoreWindowPlacement(HWND window);

void SaveWindowPlacement(HWND window);

#endif  // RUNNER_WINDOW_PLACEMENT_H_
