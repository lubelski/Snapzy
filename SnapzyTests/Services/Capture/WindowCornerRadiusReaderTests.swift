//
//  WindowCornerRadiusReaderTests.swift
//  SnapzyTests
//
//  Reading a window's corner radius from the transparent corners of its capture.
//

@testable import Snapzy
import XCTest

final class WindowCornerRadiusReaderTests: XCTestCase {
  /// An opaque window shape (continuous corners) on a transparent canvas, like a single-window capture.
  private func windowImage(widthPoints: CGFloat, heightPoints: CGFloat, radiusPoints: CGFloat, scale: CGFloat) -> CGImage {
    let width = Int(widthPoints * scale), height = Int(heightPoints * scale)
    let context = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    let rect = CGRect(x: 0, y: 0, width: width, height: height)
    context.addPath(WindowHighlightAppearance.windowShape(in: rect, cornerRadius: radiusPoints * scale))
    context.fillPath()
    return context.makeImage()!
  }

  func testMeasure_readsTheMacOS27WindowRadius() throws {
    let image = windowImage(widthPoints: 600, heightPoints: 400, radiusPoints: 17.5, scale: 2)
    let radius = try XCTUnwrap(WindowCornerRadiusReader.measureCornerRadius(in: image, scale: 2))
    XCTAssertEqual(radius, 17.5, accuracy: 1)
  }

  func testMeasure_readsASmallPanelRadius() throws {
    let image = windowImage(widthPoints: 300, heightPoints: 200, radiusPoints: 6.5, scale: 2)
    let radius = try XCTUnwrap(WindowCornerRadiusReader.measureCornerRadius(in: image, scale: 2))
    XCTAssertEqual(radius, 6.5, accuracy: 1)
  }

  func testMeasure_squareWindowIsZero() {
    let image = windowImage(widthPoints: 300, heightPoints: 200, radiusPoints: 0, scale: 2)
    XCTAssertEqual(WindowCornerRadiusReader.measureCornerRadius(in: image, scale: 2), 0)
  }

  /// A window whose edge column is transparent all the way down is not a rounded corner.
  func testMeasure_rejectsTransparentEdge() {
    let image = windowImage(widthPoints: 300, heightPoints: 200, radiusPoints: 90, scale: 2)
    XCTAssertNil(WindowCornerRadiusReader.measureCornerRadius(in: image, scale: 2))
  }

  func testCornerRadius_prefersMeasuredRadiusAndStillClamps() {
    let appearance = WindowHighlightAppearance.default
    let display = CGRect(x: 0, y: 0, width: 1920, height: 1200)
    let window = CGRect(x: 100, y: 100, width: 600, height: 400)
    XCTAssertEqual(appearance.cornerRadius(for: window, displayBounds: display, measuredRadius: 17.5), 17.5)
    XCTAssertEqual(appearance.cornerRadius(for: window, displayBounds: display), appearance.cornerRadius)
    let tiny = CGRect(x: 100, y: 100, width: 20, height: 20)
    XCTAssertEqual(appearance.cornerRadius(for: tiny, displayBounds: display, measuredRadius: 17.5), 10)
    XCTAssertEqual(appearance.cornerRadius(for: display, displayBounds: display, measuredRadius: 17.5), 0)
  }
}
