#ifndef RUNNER_CLIPBOARD_IMAGE_H_
#define RUNNER_CLIPBOARD_IMAGE_H_

#include <windows.h>

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

// Replaces the clipboard's contents with an image in two formats: |emf|, an
// Enhanced Metafile that Word and PowerPoint paste as vectors, and |png| for
// programs that only take pictures. Returns why it failed, or nothing if it
// worked.
std::optional<std::string> CopyImageToClipboard(
    HWND owner, const std::vector<uint8_t>& emf,
    const std::vector<uint8_t>& png);

#endif  // RUNNER_CLIPBOARD_IMAGE_H_
