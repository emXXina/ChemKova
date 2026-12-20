#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>
#include <string>

#include "clipboard_image.h"
#include "flutter/generated_plugin_registrant.h"
#include "video_encoder.h"
#include "window_placement.h"

namespace {

// The size the editor expects the window to get, as [width, height].
flutter::EncodableValue SizeValue(LogicalSize size) {
  return flutter::EncodableValue(flutter::EncodableList{
      flutter::EncodableValue(size.width),
      flutter::EncodableValue(size.height)});
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  // Before the Flutter view is created, so it starts at the restored size.
  show_maximized_ = RestoreWindowPlacement(GetHandle());

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "chemkova/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "fitRecordingArea") {
          const auto* aspect = std::get_if<double>(call.arguments());
          if (aspect == nullptr) {
            result->Error("bad_arguments", "The shape is missing.");
            return;
          }
          result->Success(SizeValue(recording_area_.Fit(GetHandle(), *aspect)));
          return;
        }
        if (call.method_name() == "restoreRecordingArea") {
          result->Success(SizeValue(recording_area_.Restore(GetHandle())));
          return;
        }
        if (call.method_name() == "forgetRecordingArea") {
          recording_area_.Forget();
          result->Success();
          return;
        }
        const auto* title = std::get_if<std::string>(call.arguments());
        if (call.method_name() != "setTitle" || title == nullptr) {
          result->NotImplemented();
          return;
        }
        int length = MultiByteToWideChar(CP_UTF8, 0, title->c_str(), -1,
                                         nullptr, 0);
        std::wstring wide(length, L'\0');
        MultiByteToWideChar(CP_UTF8, 0, title->c_str(), -1, wide.data(),
                            length);
        SetWindowText(GetHandle(), wide.c_str());
        result->Success();
      });

  clipboard_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "chemkova/clipboard",
          &flutter::StandardMethodCodec::GetInstance());
  clipboard_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "readDrawing") {
          auto drawing = ReadDrawingFromClipboard(GetHandle());
          result->Success(drawing ? flutter::EncodableValue(*drawing)
                                  : flutter::EncodableValue());
          return;
        }
        const auto* arguments =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (call.method_name() != "copyImage" || arguments == nullptr) {
          result->NotImplemented();
          return;
        }
        auto bytes = [arguments](const char* key) {
          auto entry = arguments->find(flutter::EncodableValue(key));
          return entry == arguments->end()
                     ? nullptr
                     : std::get_if<std::vector<uint8_t>>(&entry->second);
        };
        const auto* emf = bytes("emf");
        const auto* png = bytes("png");
        const auto* dib = bytes("dib");
        if (emf == nullptr || png == nullptr || dib == nullptr) {
          result->Error("bad_arguments", "The image is missing.");
          return;
        }
        const std::string* drawing = nullptr;
        auto entry = arguments->find(flutter::EncodableValue("drawing"));
        if (entry != arguments->end()) {
          drawing = std::get_if<std::string>(&entry->second);
        }
        if (auto error =
                CopyImageToClipboard(GetHandle(), *emf, *png, *dib, drawing)) {
          result->Error("clipboard", *error);
          return;
        }
        result->Success();
      });
  video_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "chemkova/video",
          &flutter::StandardMethodCodec::GetInstance());
  video_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const auto& method = call.method_name();
        const auto* arguments =
            std::get_if<flutter::EncodableMap>(call.arguments());
        auto argument =
            [arguments](const char* key) -> const flutter::EncodableValue* {
          if (arguments == nullptr) return nullptr;
          auto entry = arguments->find(flutter::EncodableValue(key));
          return entry == arguments->end() ? nullptr : &entry->second;
        };
        auto number = [&argument](const char* key) {
          const auto* value = argument(key);
          const auto* number = value ? std::get_if<int32_t>(value) : nullptr;
          return number ? *number : 0;
        };
        if (method == "start") {
          const auto* path = argument("path");
          const auto* text = path ? std::get_if<std::string>(path) : nullptr;
          if (text == nullptr) {
            result->Error("bad_arguments", "The file is missing.");
            return;
          }
          std::string error;
          video_encoder_ = nullptr;
          video_encoder_ =
              VideoEncoder::Create(*text, number("width"), number("height"),
                                   number("fps"), number("bitrate"), &error);
          if (!video_encoder_) {
            result->Error("video", error);
            return;
          }
          result->Success();
          return;
        }
        if (!video_encoder_) {
          result->Error("video", "No video is being written.");
          return;
        }
        if (method == "add") {
          const auto* value = argument("rgba");
          const auto* rgba =
              value ? std::get_if<std::vector<uint8_t>>(value) : nullptr;
          if (rgba == nullptr) {
            result->Error("bad_arguments", "The picture is missing.");
            return;
          }
          if (auto error = video_encoder_->Add(*rgba, number("repeats"))) {
            video_encoder_ = nullptr;
            result->Error("video", *error);
            return;
          }
          result->Success();
        } else if (method == "finish") {
          auto error = video_encoder_->Finish();
          video_encoder_ = nullptr;
          if (error) {
            result->Error("video", *error);
            return;
          }
          result->Success();
        } else if (method == "cancel") {
          video_encoder_ = nullptr;
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (show_maximized_) {
      ShowWindow(GetHandle(), SW_SHOWMAXIMIZED);
    } else {
      this->Show();
    }
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  window_channel_ = nullptr;
  clipboard_channel_ = nullptr;
  video_channel_ = nullptr;
  video_encoder_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // The window still has its position here, unlike in OnDestroy. In a
  // recording's shape, it reopens where it was before it.
  if (message == WM_DESTROY) {
    SaveWindowPlacement(hwnd, recording_area_.saved());
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
