// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

#include "video_encoder.h"

#include <codecapi.h>
#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <strmif.h>

#include <algorithm>
#include <cstring>

using Microsoft::WRL::ComPtr;

namespace {

std::wstring Widen(const std::string& text) {
  int length =
      MultiByteToWideChar(CP_UTF8, 0, text.c_str(), -1, nullptr, 0);
  std::wstring wide(length, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.c_str(), -1, wide.data(), length);
  wide.resize(length > 0 ? length - 1 : 0);
  return wide;
}

std::string Describe(const char* step, HRESULT hr) {
  char code[16];
  snprintf(code, sizeof(code), "0x%08lX", static_cast<unsigned long>(hr));
  return std::string(step) + " failed (" + code + ").";
}

// Media Foundation's sample times are in units of 100 ns.
int64_t TimeOf(int64_t frame, int fps) { return frame * 10000000 / fps; }

// The pixel at |p|, laid onto white: Flutter's raw RGBA has its alpha
// premultiplied, so a colour plus what alpha leaves out is that.
inline void OnWhite(const uint8_t* p, int* r, int* g, int* b) {
  int rest = 255 - p[3];
  *r = p[0] + rest;
  *g = p[1] + rest;
  *b = p[2] + rest;
}

// NV12 as video players expect it for HD: BT.709 with limited range, luma
// 16–235 and chroma 16–240, one chroma pair for each 2 × 2 pixels.
void ToNv12(const uint8_t* rgba, int width, int height, uint8_t* out) {
  uint8_t* luma = out;
  uint8_t* chroma = out + static_cast<size_t>(width) * height;
  for (int y = 0; y < height; y += 2) {
    const uint8_t* top = rgba + static_cast<size_t>(y) * width * 4;
    const uint8_t* bottom = top + static_cast<size_t>(width) * 4;
    uint8_t* lumaTop = luma + static_cast<size_t>(y) * width;
    uint8_t* lumaBottom = lumaTop + width;
    uint8_t* pair = chroma + static_cast<size_t>(y / 2) * width;
    for (int x = 0; x < width; x += 2) {
      int sumR = 0, sumG = 0, sumB = 0;
      const uint8_t* pixels[4] = {top + x * 4, top + x * 4 + 4,
                                  bottom + x * 4, bottom + x * 4 + 4};
      uint8_t* lumas[4] = {lumaTop + x, lumaTop + x + 1, lumaBottom + x,
                           lumaBottom + x + 1};
      for (int i = 0; i < 4; i++) {
        int r, g, b;
        OnWhite(pixels[i], &r, &g, &b);
        *lumas[i] =
            static_cast<uint8_t>(((47 * r + 157 * g + 16 * b + 128) >> 8) + 16);
        sumR += r;
        sumG += g;
        sumB += b;
      }
      int r = (sumR + 2) / 4, g = (sumG + 2) / 4, b = (sumB + 2) / 4;
      pair[x] =
          static_cast<uint8_t>(((-26 * r - 86 * g + 112 * b + 128) >> 8) + 128);
      pair[x + 1] =
          static_cast<uint8_t>(((112 * r - 102 * g - 10 * b + 128) >> 8) + 128);
    }
  }
}

HRESULT SetVideoBasics(IMFMediaType* type, int width, int height, int fps) {
  HRESULT hr = type->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
  if (SUCCEEDED(hr)) {
    hr = type->SetUINT32(MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive);
  }
  if (SUCCEEDED(hr)) hr = MFSetAttributeSize(type, MF_MT_FRAME_SIZE, width, height);
  if (SUCCEEDED(hr)) hr = MFSetAttributeRatio(type, MF_MT_FRAME_RATE, fps, 1);
  if (SUCCEEDED(hr)) hr = MFSetAttributeRatio(type, MF_MT_PIXEL_ASPECT_RATIO, 1, 1);
  if (SUCCEEDED(hr)) {
    hr = type->SetUINT32(MF_MT_VIDEO_NOMINAL_RANGE, MFNominalRange_16_235);
  }
  if (SUCCEEDED(hr)) hr = type->SetUINT32(MF_MT_YUV_MATRIX, MFVideoTransferMatrix_BT709);
  if (SUCCEEDED(hr)) hr = type->SetUINT32(MF_MT_VIDEO_PRIMARIES, MFVideoPrimaries_BT709);
  if (SUCCEEDED(hr)) hr = type->SetUINT32(MF_MT_TRANSFER_FUNCTION, MFVideoTransFunc_709);
  return hr;
}

// A sink writer for |path|, ready for NV12 pictures, or why not.
HRESULT OpenWriter(const std::wstring& path, int width, int height, int fps,
                   int bitrate, bool hardware, ComPtr<IMFSinkWriter>* writer,
                   DWORD* stream, const char** step) {
  ComPtr<IMFAttributes> attributes;
  *step = "Setting up the encoder";
  HRESULT hr = MFCreateAttributes(&attributes, 3);
  if (SUCCEEDED(hr)) {
    hr = attributes->SetUINT32(MF_READWRITE_ENABLE_HARDWARE_TRANSFORMS,
                               hardware ? TRUE : FALSE);
  }
  if (SUCCEEDED(hr)) {
    hr = attributes->SetUINT32(MF_SINK_WRITER_DISABLE_THROTTLING, TRUE);
  }
  if (SUCCEEDED(hr)) {
    hr = attributes->SetGUID(MF_TRANSCODE_CONTAINERTYPE,
                             MFTranscodeContainerType_MPEG4);
  }
  if (FAILED(hr)) return hr;

  *step = "Creating the file";
  hr = MFCreateSinkWriterFromURL(path.c_str(), nullptr, attributes.Get(),
                                 writer->ReleaseAndGetAddressOf());
  if (FAILED(hr)) return hr;

  *step = "Choosing H.264";
  ComPtr<IMFMediaType> output;
  hr = MFCreateMediaType(&output);
  if (SUCCEEDED(hr)) hr = SetVideoBasics(output.Get(), width, height, fps);
  if (SUCCEEDED(hr)) hr = output->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_H264);
  if (SUCCEEDED(hr)) hr = output->SetUINT32(MF_MT_AVG_BITRATE, bitrate);
  if (SUCCEEDED(hr)) {
    hr = output->SetUINT32(MF_MT_MPEG2_PROFILE, eAVEncH264VProfile_High);
  }
  if (SUCCEEDED(hr)) hr = (*writer)->AddStream(output.Get(), stream);
  if (FAILED(hr)) return hr;

  *step = "Choosing the pictures' format";
  ComPtr<IMFMediaType> input;
  hr = MFCreateMediaType(&input);
  if (SUCCEEDED(hr)) hr = SetVideoBasics(input.Get(), width, height, fps);
  if (SUCCEEDED(hr)) hr = input->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_NV12);
  if (SUCCEEDED(hr)) hr = input->SetUINT32(MF_MT_DEFAULT_STRIDE, width);
  if (SUCCEEDED(hr)) {
    hr = (*writer)->SetInputMediaType(*stream, input.Get(), nullptr);
  }
  if (FAILED(hr)) return hr;

  // A key frame every two seconds, so players can seek; encoders that
  // don't take it keep their own.
  ComPtr<ICodecAPI> codec;
  if (SUCCEEDED((*writer)->GetServiceForStream(*stream, GUID_NULL,
                                               IID_PPV_ARGS(&codec)))) {
    VARIANT gop;
    gop.vt = VT_UI4;
    gop.ulVal = fps * 2;
    codec->SetValue(&CODECAPI_AVEncMPVGOPSize, &gop);
  }

  *step = "Starting the video";
  return (*writer)->BeginWriting();
}

}  // namespace

VideoEncoder::VideoEncoder(std::wstring path, int width, int height, int fps)
    : path_(std::move(path)), width_(width), height_(height), fps_(fps) {}

std::unique_ptr<VideoEncoder> VideoEncoder::Create(const std::string& path,
                                                   int width, int height,
                                                   int fps, int bitrate,
                                                   std::string* error) {
  if (width <= 0 || height <= 0 || width % 2 != 0 || height % 2 != 0 ||
      fps <= 0) {
    *error = "The video's size isn't one H.264 can take.";
    return nullptr;
  }
  HRESULT hr = MFStartup(MF_VERSION, MFSTARTUP_LITE);
  if (FAILED(hr)) {
    *error = Describe("Starting Media Foundation", hr);
    return nullptr;
  }
  std::unique_ptr<VideoEncoder> encoder(
      new VideoEncoder(Widen(path), width, height, fps));
  encoder->started_ = true;
  // Some graphics cards' encoders refuse sizes or settings the one built
  // into Windows takes, so that is the fallback.
  const char* step = "";
  for (bool hardware : {true, false}) {
    hr = OpenWriter(encoder->path_, width, height, fps, bitrate, hardware,
                    &encoder->writer_, &encoder->stream_, &step);
    if (SUCCEEDED(hr)) return encoder;
    encoder->writer_.Reset();
    DeleteFileW(encoder->path_.c_str());
  }
  *error = Describe(step, hr);
  return nullptr;
}

VideoEncoder::~VideoEncoder() {
  if (!finished_) Cancel();
  if (started_) MFShutdown();
}

std::optional<std::string> VideoEncoder::Add(const std::vector<uint8_t>& rgba,
                                             int repeats) {
  if (!writer_) return "The video was already closed.";
  const size_t pixels = static_cast<size_t>(width_) * height_;
  if (rgba.size() != pixels * 4) return "A picture has the wrong size.";
  const DWORD size = static_cast<DWORD>(pixels * 3 / 2);
  std::vector<uint8_t> nv12(size);
  ToNv12(rgba.data(), width_, height_, nv12.data());
  for (int i = 0; i < std::max(repeats, 1); i++) {
    ComPtr<IMFMediaBuffer> buffer;
    HRESULT hr = MFCreateMemoryBuffer(size, &buffer);
    BYTE* data = nullptr;
    if (SUCCEEDED(hr)) hr = buffer->Lock(&data, nullptr, nullptr);
    if (SUCCEEDED(hr)) {
      std::memcpy(data, nv12.data(), size);
      buffer->Unlock();
      hr = buffer->SetCurrentLength(size);
    }
    ComPtr<IMFSample> sample;
    if (SUCCEEDED(hr)) hr = MFCreateSample(&sample);
    if (SUCCEEDED(hr)) hr = sample->AddBuffer(buffer.Get());
    if (SUCCEEDED(hr)) hr = sample->SetSampleTime(TimeOf(frames_, fps_));
    if (SUCCEEDED(hr)) {
      hr = sample->SetSampleDuration(TimeOf(frames_ + 1, fps_) -
                                     TimeOf(frames_, fps_));
    }
    if (SUCCEEDED(hr)) hr = writer_->WriteSample(stream_, sample.Get());
    if (FAILED(hr)) return Describe("Encoding a frame", hr);
    frames_++;
  }
  return std::nullopt;
}

std::optional<std::string> VideoEncoder::Finish() {
  if (!writer_) return "The video was already closed.";
  HRESULT hr = writer_->Finalize();
  writer_.Reset();
  if (FAILED(hr)) {
    DeleteFileW(path_.c_str());
    return Describe("Completing the file", hr);
  }
  finished_ = true;
  return std::nullopt;
}

void VideoEncoder::Cancel() {
  if (!writer_) return;
  writer_.Reset();
  DeleteFileW(path_.c_str());
}
