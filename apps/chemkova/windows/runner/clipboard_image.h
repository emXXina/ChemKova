// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#ifndef RUNNER_CLIPBOARD_IMAGE_H_
#define RUNNER_CLIPBOARD_IMAGE_H_

#include <windows.h>

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

// Replaces the clipboard's contents with an image in three formats: |emf|, an
// Enhanced Metafile that Word and PowerPoint paste as vectors, |png| for
// programs that only take pictures, and |dib|, a CF_DIB bitmap, for programs
// such as Discord that only take that. With |drawing|, a .chemkova file in
// UTF-8, it adds that too, in a format only ChemKova reads, so pasting
// into ChemKova gives the structure back instead of a picture. Returns why
// it failed, or nothing if it worked.
std::optional<std::string> CopyImageToClipboard(
    HWND owner, const std::vector<uint8_t>& emf,
    const std::vector<uint8_t>& png, const std::vector<uint8_t>& dib,
    const std::string* drawing);

// The .chemkova file a ChemKova window copied, or nothing if the clipboard
// holds none or can't be read.
std::optional<std::string> ReadDrawingFromClipboard(HWND owner);

#endif  // RUNNER_CLIPBOARD_IMAGE_H_
