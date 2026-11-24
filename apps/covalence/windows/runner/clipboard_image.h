#ifndef RUNNER_CLIPBOARD_IMAGE_H_
#define RUNNER_CLIPBOARD_IMAGE_H_

#include <windows.h>

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

// Replaces the clipboard's contents with an image in two formats: |emf|, an
// Enhanced Metafile that Word and PowerPoint paste as vectors, and |png| for
// programs that only take pictures. With |drawing|, a .covalence file in
// UTF-8, it adds that too, in a format only Covalence reads, so pasting
// into Covalence gives the structure back instead of a picture. Returns why
// it failed, or nothing if it worked.
std::optional<std::string> CopyImageToClipboard(
    HWND owner, const std::vector<uint8_t>& emf,
    const std::vector<uint8_t>& png, const std::string* drawing);

// The .covalence file a Covalence window copied, or nothing if the clipboard
// holds none or can't be read.
std::optional<std::string> ReadDrawingFromClipboard(HWND owner);

#endif  // RUNNER_CLIPBOARD_IMAGE_H_
