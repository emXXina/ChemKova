// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import Cocoa
import FlutterMacOS

// Every ChemKova window offers the same type, so they can paste each other's
// drawings. It's the macOS counterpart of "ChemKova Drawing" on Windows and
// application/x-chemkova-drawing on Linux.
private let drawingType = NSPasteboard.PasteboardType("com.chemkova.drawing")

// Handles chemkova/clipboard, as the Windows and Linux runners do, because
// Flutter's clipboard only takes text. The Dart side sends every format; of
// those, macOS programs paste the PDF (Pages, Keynote, Word, Preview), the
// PNG, or, rarely, the SVG.
func registerClipboardChannel(messenger: FlutterBinaryMessenger) {
  let channel = FlutterMethodChannel(name: "chemkova/clipboard", binaryMessenger: messenger)
  channel.setMethodCallHandler { call, result in
    switch call.method {
    case "copyImage":
      guard let arguments = call.arguments as? [String: Any],
        let png = bytes(of: arguments["png"]),
        let pdf = bytes(of: arguments["pdf"])
      else {
        result(FlutterError(code: "bad_arguments", message: "The image is missing.", details: nil))
        return
      }
      let pasteboard = NSPasteboard.general
      pasteboard.clearContents()
      if let drawing = arguments["drawing"] as? String {
        pasteboard.setString(drawing, forType: drawingType)
      }
      pasteboard.setData(pdf, forType: .pdf)
      pasteboard.setData(png, forType: .png)
      if let svg = bytes(of: arguments["svg"]) {
        pasteboard.setData(svg, forType: NSPasteboard.PasteboardType("public.svg-image"))
      }
      result(nil)
    case "readDrawing":
      result(NSPasteboard.general.string(forType: drawingType))
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

// A Uint8List arrives as typed data and a String as itself.
private func bytes(of value: Any?) -> Data? {
  if let data = value as? FlutterStandardTypedData {
    return data.data
  }
  if let text = value as? String {
    return text.data(using: .utf8)
  }
  return nil
}
