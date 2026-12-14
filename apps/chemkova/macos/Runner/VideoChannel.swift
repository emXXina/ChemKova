// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import Cocoa
import FlutterMacOS

// Handles chemkova/video as `windows/runner/video_encoder.cpp` does on
// Windows: start, add, finish and cancel a video, H.264 High in an MP4,
// written with AVFoundation, which uses the Mac's hardware encoder.
func registerVideoChannel(messenger: FlutterBinaryMessenger) {
  let channel = FlutterMethodChannel(name: "chemkova/video", binaryMessenger: messenger)
  var video: VideoWriter?
  channel.setMethodCallHandler { call, result in
    let arguments = call.arguments as? [String: Any] ?? [:]
    if call.method == "start" {
      video?.cancel()
      video = nil
      guard let path = arguments["path"] as? String,
        let width = arguments["width"] as? Int,
        let height = arguments["height"] as? Int,
        let fps = arguments["fps"] as? Int,
        let bitrate = arguments["bitrate"] as? Int
      else {
        result(FlutterError(code: "video", message: "The video's size is missing.", details: nil))
        return
      }
      do {
        video = try VideoWriter(
          path: path, width: width, height: height, fps: fps, bitrate: bitrate)
        result(nil)
      } catch {
        result(FlutterError(code: "video", message: error.localizedDescription, details: nil))
      }
      return
    }
    guard let writer = video else {
      result(FlutterError(code: "video", message: "No video is being written.", details: nil))
      return
    }
    // Answered on the main thread, as Flutter needs, once the writer's own
    // queue is done, so the app stays responsive while frames are encoded.
    func answer(_ error: String?) {
      DispatchQueue.main.async {
        if let error {
          video = nil
          result(FlutterError(code: "video", message: error, details: nil))
        } else {
          result(nil)
        }
      }
    }
    switch call.method {
    case "add":
      guard let rgba = (arguments["rgba"] as? FlutterStandardTypedData)?.data,
        let repeats = arguments["repeats"] as? Int
      else {
        result(FlutterError(code: "video", message: "The frame is missing.", details: nil))
        return
      }
      writer.add(rgba: rgba, repeats: repeats, then: answer)
    case "finish":
      video = nil
      writer.finish(then: answer)
    case "cancel":
      video = nil
      writer.cancel()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

private struct VideoError: LocalizedError {
  let errorDescription: String?
}

private final class VideoWriter {
  private let url: URL
  private let width: Int
  private let height: Int
  private let fps: Int32
  private let writer: AVAssetWriter
  private let input: AVAssetWriterInput
  private let adaptor: AVAssetWriterInputPixelBufferAdaptor
  private let queue = DispatchQueue(label: "com.chemkova.video")
  private var frame: Int64 = 0

  init(path: String, width: Int, height: Int, fps: Int, bitrate: Int) throws {
    url = URL(fileURLWithPath: path)
    self.width = width
    self.height = height
    self.fps = Int32(fps)
    // AVAssetWriter won't replace a file, and ChemKova already asked.
    try? FileManager.default.removeItem(at: url)
    writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    // As on Windows: BT.709, which VideoToolbox writes with limited range
    // for H.264, a key frame every 2 s so players can seek, and the bitrate
    // the Dart side chose, as thin lines on white blur at lower ones.
    input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoColorPropertiesKey: [
          AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
          AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
          AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ],
        AVVideoCompressionPropertiesKey: [
          AVVideoAverageBitRateKey: bitrate,
          AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
          AVVideoMaxKeyFrameIntervalKey: fps * 2,
          AVVideoExpectedSourceFrameRateKey: fps,
        ],
      ])
    input.expectsMediaDataInRealTime = false
    adaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
      ])
    guard writer.canAdd(input) else {
      throw VideoError(errorDescription: "Couldn't set up the video encoder.")
    }
    writer.add(input)
    guard writer.startWriting() else {
      throw VideoError(
        errorDescription: writer.error?.localizedDescription ?? "Couldn't start the video.")
    }
    writer.startSession(atSourceTime: .zero)
  }

  // Writes |rgba|, Flutter's raw picture, for |repeats| frames.
  func add(rgba: Data, repeats: Int, then answer: @escaping (String?) -> Void) {
    queue.async { [self] in
      guard rgba.count >= width * height * 4 else {
        answer("The frame has the wrong size.")
        return
      }
      guard let buffer = pixelBuffer(from: rgba) else {
        answer("Couldn't make a frame for the video.")
        return
      }
      for _ in 0..<max(repeats, 1) {
        while !input.isReadyForMoreMediaData {
          if writer.status != .writing { break }
          Thread.sleep(forTimeInterval: 0.002)
        }
        if writer.status != .writing
          || !adaptor.append(buffer, withPresentationTime: CMTime(value: frame, timescale: fps))
        {
          answer(writer.error?.localizedDescription ?? "Couldn't write a frame.")
          return
        }
        frame += 1
      }
      answer(nil)
    }
  }

  func finish(then answer: @escaping (String?) -> Void) {
    queue.async { [self] in
      input.markAsFinished()
      writer.finishWriting { [self] in
        if writer.status == .completed {
          answer(nil)
        } else {
          try? FileManager.default.removeItem(at: url)
          answer(writer.error?.localizedDescription ?? "Couldn't finish the video.")
        }
      }
    }
  }

  // Stops and deletes the half-written file.
  func cancel() {
    queue.async { [self] in
      if writer.status == .writing { writer.cancelWriting() }
      try? FileManager.default.removeItem(at: url)
    }
  }

  // Flutter's raw RGBA has its alpha premultiplied, so a colour plus what
  // alpha leaves out lays it onto white, as on Windows; VideoToolbox takes
  // BGRA.
  private func pixelBuffer(from rgba: Data) -> CVPixelBuffer? {
    var made: CVPixelBuffer?
    if let pool = adaptor.pixelBufferPool {
      CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
    } else {
      CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &made)
    }
    guard let buffer = made else { return nil }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let stride = CVPixelBufferGetBytesPerRow(buffer)
    rgba.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
      let from = source.bindMemory(to: UInt8.self)
      for y in 0..<height {
        let row = base.advanced(by: y * stride).assumingMemoryBound(to: UInt8.self)
        let start = y * width * 4
        for x in 0..<width {
          let i = start + x * 4
          let rest = 255 - Int(from[i + 3])
          row[x * 4] = UInt8(min(255, Int(from[i + 2]) + rest))
          row[x * 4 + 1] = UInt8(min(255, Int(from[i + 1]) + rest))
          row[x * 4 + 2] = UInt8(min(255, Int(from[i]) + rest))
          row[x * 4 + 3] = 255
        }
      }
    }
    return buffer
  }
}
