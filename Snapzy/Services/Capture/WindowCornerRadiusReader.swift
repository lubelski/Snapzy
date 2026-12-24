//
//  WindowCornerRadiusReader.swift
//  Snapzy
//
//  Reads a window's real corner radius, so the hover highlight follows its outline.
//

import AppKit
import ScreenCaptureKit

/// Measures each window's corner radius from a capture of that window alone.
///
/// macOS draws windows with different corner radii (by macOS version, toolbar style, and for
/// panels), and no public API reports it. A ScreenCaptureKit capture of a single window with
/// its shadow left out comes back with the area outside the rounded corners transparent, so
/// the radius can be read from the alpha. Results are cached per window ID for the life of
/// the app. Until a window is measured, or if measuring fails, callers draw with the
/// configured `corner_radius`.
@MainActor
final class WindowCornerRadiusReader {
  static let shared = WindowCornerRadiusReader()

  private var radii: [CGWindowID: CGFloat] = [:]
  private var inFlight: Set<CGWindowID> = []
  private var failed: Set<CGWindowID> = []

  /// The measured radius in points, or nil if this window has not been measured.
  func radius(for windowID: CGWindowID) -> CGFloat? {
    radii[windowID]
  }

  /// Starts measuring `windowID` unless it is already measured, being measured, or failed
  /// before. Calls `completion` on the main actor once a radius is known.
  func measureIfNeeded(windowID: CGWindowID, completion: @escaping @MainActor (CGFloat) -> Void) {
    guard radii[windowID] == nil, !inFlight.contains(windowID), !failed.contains(windowID) else {
      return
    }
    guard #available(macOS 14.0, *) else { return }
    inFlight.insert(windowID)
    Task { @MainActor in
      let radius = await Self.captureAndMeasure(windowID: windowID)
      inFlight.remove(windowID)
      if let radius {
        radii[windowID] = radius
        completion(radius)
      } else {
        failed.insert(windowID)
      }
    }
  }

  @available(macOS 14.0, *)
  private nonisolated static func captureAndMeasure(windowID: CGWindowID) async -> CGFloat? {
    do {
      let content = try await ShareableContentQuery.onScreen()
      guard let window = content.windows.first(where: { $0.windowID == windowID }),
            window.frame.width >= 16, window.frame.height >= 16 else { return nil }
      let scale: CGFloat = 2
      let config = SCStreamConfiguration()
      config.width = Int(window.frame.width * scale)
      config.height = Int(window.frame.height * scale)
      config.ignoreShadowsSingleWindow = true
      config.showsCursor = false
      let image = try await SCScreenshotManager.captureImage(
        contentFilter: SCContentFilter(desktopIndependentWindow: window),
        configuration: config
      )
      return measureCornerRadius(in: image, scale: scale)
    } catch {
      return nil
    }
  }

  /// Largest radius accepted. Anything larger is taken as a misreading, such as a window
  /// whose own content is transparent near the corner.
  nonisolated static let maximumRadius: CGFloat = 40

  /// Pixels by which a continuous corner's transparent run along the edge falls short of
  /// its radius, fitted for radii of 28 to 48 px.
  nonisolated static let continuousCornerEdgeShortfall: CGFloat = 1.5

  /// The radius, in points, of the transparent top-left corner of a window image, as the
  /// radius of a continuous corner (`WindowHighlightAppearance.windowShape`).
  ///
  /// Counts the rows from the top edge whose first pixel is transparent (alpha < 50%). A
  /// continuous corner leaves the edge about 1.5 px short of its radius, which is added back.
  /// Measured on macOS 27.2 windows: 35 rows at 2x along the edge and 10 px along the
  /// diagonal, which a continuous corner of about 36 px reproduces and a circle does not.
  /// Returns nil when the image is too small or the result is beyond `maximumRadius`.
  nonisolated static func measureCornerRadius(in image: CGImage, scale: CGFloat) -> CGFloat? {
    let width = image.width, height = image.height
    let limit = min(width, height) / 2
    guard limit > 2, scale > 0 else { return nil }
    let bytesPerRow = width * 4
    var data = [UInt8](repeating: 0, count: bytesPerRow * height)
    let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
      guard let context = CGContext(
        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: bytesPerRow, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ) else { return false }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    guard drawn else { return nil }

    // Row 0 of the bitmap memory is the top of the image.
    func isOpaque(_ x: Int, _ y: Int) -> Bool { data[y * bytesPerRow + x * 4 + 3] >= 128 }
    var rows = 0
    while rows < limit, !isOpaque(0, rows) { rows += 1 }
    let radius = rows == 0 ? 0 : (CGFloat(rows) + continuousCornerEdgeShortfall) / scale
    return radius <= maximumRadius ? radius : nil
  }
}
