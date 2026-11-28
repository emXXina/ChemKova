// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#include "clipboard_image.h"

#include <cstring>

namespace {

// Another program can hold the clipboard open for a moment, such as a
// clipboard manager reading what was just copied.
bool OpenClipboardWithRetries(HWND owner) {
  for (int attempt = 0; attempt < 10; ++attempt) {
    if (OpenClipboard(owner)) {
      return true;
    }
    Sleep(20);
  }
  return false;
}

// Every ChemKova window registers the same name, so they get the same
// format number and can paste each other's drawings.
UINT DrawingFormat() { return RegisterClipboardFormat(L"ChemKova Drawing"); }

// The clipboard owns the memory once SetClipboardData succeeds.
bool SetBytes(UINT format, const void* data, size_t size) {
  HGLOBAL memory = GlobalAlloc(GMEM_MOVEABLE, size);
  if (format == 0 || memory == nullptr) {
    if (memory != nullptr) {
      GlobalFree(memory);
    }
    return false;
  }
  void* bytes = GlobalLock(memory);
  if (bytes == nullptr) {
    GlobalFree(memory);
    return false;
  }
  std::memcpy(bytes, data, size);
  GlobalUnlock(memory);
  if (SetClipboardData(format, memory) == nullptr) {
    GlobalFree(memory);
    return false;
  }
  return true;
}

}  // namespace

std::optional<std::string> CopyImageToClipboard(
    HWND owner, const std::vector<uint8_t>& emf,
    const std::vector<uint8_t>& png, const std::vector<uint8_t>& dib,
    const std::string* drawing) {
  HENHMETAFILE metafile =
      SetEnhMetaFileBits(static_cast<UINT>(emf.size()), emf.data());
  if (metafile == nullptr) {
    return "Windows couldn't read the image.";
  }
  if (!OpenClipboardWithRetries(owner)) {
    DeleteEnhMetaFile(metafile);
    return "Another program is using the clipboard. Try again in a moment.";
  }
  std::optional<std::string> error;
  if (!EmptyClipboard()) {
    DeleteEnhMetaFile(metafile);
    error = "The clipboard couldn't be cleared.";
  } else if (SetClipboardData(CF_ENHMETAFILE, metafile) == nullptr) {
    DeleteEnhMetaFile(metafile);
    error = "The clipboard didn't take the image.";
  } else {
    // A failure here leaves the vector image, which most programs paste, so
    // it isn't reported. Windows makes CF_BITMAP and CF_DIBV5 from CF_DIB
    // when a program asks for them.
    SetBytes(RegisterClipboardFormat(L"PNG"), png.data(), png.size());
    SetBytes(CF_DIB, dib.data(), dib.size());
    // The terminating zero marks the end, as Windows may round the memory's
    // size up.
    if (drawing != nullptr &&
        (DrawingFormat() == 0 ||
         !SetBytes(DrawingFormat(), drawing->c_str(), drawing->size() + 1))) {
      error = "The clipboard didn't take the drawing.";
    }
  }
  CloseClipboard();
  return error;
}

std::optional<std::string> ReadDrawingFromClipboard(HWND owner) {
  UINT format = DrawingFormat();
  if (format == 0 || !IsClipboardFormatAvailable(format) ||
      !OpenClipboardWithRetries(owner)) {
    return std::nullopt;
  }
  std::optional<std::string> drawing;
  HANDLE memory = GetClipboardData(format);
  if (memory != nullptr) {
    const char* bytes = static_cast<const char*>(GlobalLock(memory));
    if (bytes != nullptr) {
      drawing = std::string(bytes, strnlen(bytes, GlobalSize(memory)));
      GlobalUnlock(memory);
    }
  }
  CloseClipboard();
  return drawing;
}
