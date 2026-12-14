#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "recording_area.h"
#include "video_encoder.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Lets Dart set the window title, which Flutter can't do on Windows, and
  // give the window a recording's shape.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_channel_;
  RecordingArea recording_area_;

  // Puts images on the clipboard, which Flutter can only give text.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      clipboard_channel_;

  // Writes recordings as MP4, which Flutter can't encode.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      video_channel_;
  std::unique_ptr<VideoEncoder> video_encoder_;

  // Whether the window was maximized when it was last closed.
  bool show_maximized_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
