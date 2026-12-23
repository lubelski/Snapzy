//
//  ApplicationWindowCursorTests.swift
//  SnapzyTests
//
//  The Application Capture pointer is built from the menu bar icon the user chose.
//

@testable import Snapzy
import XCTest

@MainActor
final class ApplicationWindowCursorTests: XCTestCase {
  private func templateGlyph(_ symbol: String) throws -> NSImage {
    let image = try XCTUnwrap(NSImage(systemSymbolName: symbol, accessibilityDescription: nil))
    image.isTemplate = true
    return image
  }

  func testMakeCursor_padsGlyphAndCentersHotSpot() throws {
    let glyph = try templateGlyph("scissors")
    let cursor = NSCursor.makeApplicationWindowCursor(glyph: glyph)

    XCTAssertEqual(cursor.image.size.width, glyph.size.width + 10, accuracy: 0.01)
    XCTAssertEqual(cursor.image.size.height, glyph.size.height + 10, accuracy: 0.01)
    XCTAssertEqual(cursor.hotSpot.x, cursor.image.size.width / 2, accuracy: 0.01)
    XCTAssertEqual(cursor.hotSpot.y, cursor.image.size.height / 2, accuracy: 0.01)
  }

  /// A template glyph is black; the pointer must draw it white over a dark halo, so the
  /// center of a filled glyph comes out light.
  func testMakeCursor_drawsGlyphWhite() throws {
    let glyph = try templateGlyph("circle.fill")
    let cursor = NSCursor.makeApplicationWindowCursor(glyph: glyph)
    let cgImage = try XCTUnwrap(cursor.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
    let rep = NSBitmapImageRep(cgImage: cgImage)
    let center = try XCTUnwrap(rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2))
      .usingColorSpace(.deviceRGB)

    XCTAssertGreaterThan(center?.brightnessComponent ?? 0, 0.9)
    XCTAssertGreaterThan(center?.alphaComponent ?? 0, 0.9)
  }

  func testApplicationWindowCursor_isReusedWhileIconUnchanged() {
    XCTAssertTrue(NSCursor.applicationWindowCursor === NSCursor.applicationWindowCursor)
  }
}
