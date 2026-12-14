// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#ifndef RUNNER_VIDEO_ENCODER_H_
#define RUNNER_VIDEO_ENCODER_H_

#include <windows.h>

#include <mfidl.h>
#include <mfreadwrite.h>
#include <wrl/client.h>

#include <cstdint>
#include <memory>
#include <optional>
#include <string>
#include <vector>

// Writes an H.264 MP4 through Media Foundation's sink writer, one picture
// after the other, at a constant frame rate.
class VideoEncoder {
 public:
  // Starts a video at |path|, in UTF-8. Sets |error| and returns nothing if
  // it can't.
  static std::unique_ptr<VideoEncoder> Create(const std::string& path,
                                              int width, int height, int fps,
                                              int bitrate, std::string* error);
  ~VideoEncoder();

  // Adds |rgba|, width × height pixels of 4 bytes each, row after row from
  // the top, shown for |repeats| frames.
  std::optional<std::string> Add(const std::vector<uint8_t>& rgba,
                                 int repeats);

  // Completes the file.
  std::optional<std::string> Finish();

  // Stops without completing the file, and deletes it.
  void Cancel();

 private:
  VideoEncoder(std::wstring path, int width, int height, int fps);

  std::wstring path_;
  int width_;
  int height_;
  int fps_;
  Microsoft::WRL::ComPtr<IMFSinkWriter> writer_;
  DWORD stream_ = 0;
  int64_t frames_ = 0;
  bool started_ = false;
  bool finished_ = false;
};

#endif  // RUNNER_VIDEO_ENCODER_H_
