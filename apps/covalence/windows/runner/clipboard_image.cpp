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

// The clipboard owns the memory once SetClipboardData succeeds.
bool SetPng(const std::vector<uint8_t>& png) {
  UINT format = RegisterClipboardFormat(L"PNG");
  HGLOBAL memory = GlobalAlloc(GMEM_MOVEABLE, png.size());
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
  std::memcpy(bytes, png.data(), png.size());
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
    const std::vector<uint8_t>& png) {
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
    // it isn't reported.
    SetPng(png);
  }
  CloseClipboard();
  return error;
}
