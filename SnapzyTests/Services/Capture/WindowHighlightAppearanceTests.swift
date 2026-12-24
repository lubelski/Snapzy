//
//  WindowHighlightAppearanceTests.swift
//  SnapzyTests
//
//  Unit tests for the window border and highlight preference model: defaults, stored-value
//  resolution, which overlay layers each combination uses, the brackets shape and corner
//  radius clamping.
//

import XCTest
@testable import Snapzy

final class WindowHighlightAppearanceTests: XCTestCase {
  private typealias Layers = WindowHighlightAppearance.Layers

  private func layers(_ border: WindowHighlightBorder, tint: Bool, dimSetting: Bool) -> Layers {
    var appearance = WindowHighlightAppearance.default
    appearance.border = border
    appearance.tint = tint
    return appearance.layers(showSelectionAreaOverlay: dimSetting)
  }

  func testDefaultIsRectangleWithoutTintAndKeepsPreviousLook() {
    // Upgrading users must see the 2pt white border and dim cutout they had before.
    XCTAssertEqual(WindowHighlightBorder.defaultValue, .rectangle)
    XCTAssertFalse(WindowHighlightAppearance.default.tint)
    XCTAssertEqual(WindowHighlightAppearance.default.borderWidth, 2)
    XCTAssertEqual(WindowHighlightAppearance.default.borderOpacity, 1)
  }

  func testResolve_fallsBackToDefaultForMissingOrUnknownValues() {
    XCTAssertEqual(WindowHighlightBorder.resolve("brackets"), .brackets)
    XCTAssertEqual(WindowHighlightBorder.resolve("none"), WindowHighlightBorder.none)
    XCTAssertEqual(WindowHighlightBorder.resolve(nil), .rectangle)
    XCTAssertEqual(WindowHighlightBorder.resolve("glow"), .rectangle)
  }

  func testCurrent_readsProvidedDefaultsAndClampsNumbers() {
    let defaults = UserDefaultsFactory.make()
    XCTAssertEqual(WindowHighlightAppearance.current(defaults: defaults), .default)

    defaults.set(WindowHighlightBorder.brackets.rawValue, forKey: PreferencesKeys.screenshotWindowBorder)
    defaults.set(true, forKey: PreferencesKeys.screenshotTintSelectedApp)
    defaults.set(-3.0, forKey: PreferencesKeys.screenshotWindowHighlightBorderWidth)
    defaults.set(2.0, forKey: PreferencesKeys.screenshotWindowHighlightTintOpacity)
    defaults.set(500.0, forKey: PreferencesKeys.screenshotWindowHighlightCornerRadius)
    defaults.set(100.0, forKey: PreferencesKeys.screenshotWindowHighlightBracketOffset)
    defaults.set(1.0, forKey: PreferencesKeys.screenshotWindowHighlightBracketLength)

    let appearance = WindowHighlightAppearance.current(defaults: defaults)
    XCTAssertEqual(appearance.border, .brackets)
    XCTAssertTrue(appearance.tint)
    XCTAssertEqual(appearance.borderWidth, 0.5)
    XCTAssertEqual(appearance.tintOpacity, 1)
    XCTAssertEqual(appearance.cornerRadius, 40)
    XCTAssertEqual(appearance.bracketOffset, 24)
    XCTAssertEqual(appearance.bracketLength, 8)
  }

  func testLayers_borderTintAndDimAreIndependent() {
    for border in WindowHighlightBorder.allCases {
      for tint in [true, false] {
        for dimSetting in [true, false] {
          let result = layers(border, tint: tint, dimSetting: dimSetting)
          XCTAssertEqual(result.showsBorder, border == .rectangle)
          XCTAssertEqual(result.showsBrackets, border == .brackets)
          XCTAssertEqual(result.showsTint, tint)
          XCTAssertEqual(result.dimsOutside, dimSetting, "Dimming is the selection area overlay switch alone")
        }
      }
    }
  }

  func testLayers_insideFillOnlyForRectangleWithNothingElseOnTheWindow() {
    XCTAssertEqual(
      layers(.rectangle, tint: false, dimSetting: false),
      Layers(showsBorder: true, dimsOutside: false, showsInsideOverlay: true, showsTint: false)
    )
    // The tint takes the inside fill's place.
    XCTAssertEqual(
      layers(.rectangle, tint: true, dimSetting: false),
      Layers(showsBorder: true, dimsOutside: false, showsInsideOverlay: false, showsTint: true)
    )
    XCTAssertFalse(layers(.rectangle, tint: false, dimSetting: true).showsInsideOverlay)
    XCTAssertFalse(layers(.brackets, tint: false, dimSetting: false).showsInsideOverlay)
    XCTAssertFalse(layers(.none, tint: false, dimSetting: false).showsInsideOverlay)
  }

  func testLayers_dimAndTintTogether() {
    XCTAssertEqual(
      layers(.rectangle, tint: true, dimSetting: true),
      Layers(showsBorder: true, dimsOutside: true, showsInsideOverlay: false, showsTint: true)
    )
  }

  func testBracketsPath_sitsOutsideTheWindowAndLeavesEdgesOpen() {
    let appearance = WindowHighlightAppearance.default // offset 6, length 28
    let window = CGRect(x: 100, y: 100, width: 400, height: 300)
    let path = appearance.bracketsPath(around: window, windowCornerRadius: 12)

    // Pushed out by the offset on every side.
    XCTAssertEqual(path.boundingBox, window.insetBy(dx: -6, dy: -6))
    // Four separate brackets.
    var moves = 0
    path.applyWithBlock { if $0.pointee.type == .moveToPoint { moves += 1 } }
    XCTAssertEqual(moves, 4)
    // Each top-left arm ends radius (12 + 6) + length (28) from the corner, so the middle
    // of every edge is open.
    let outer = window.insetBy(dx: -6, dy: -6)
    let strokeArea = path.copy(strokingWithWidth: 2, lineCap: .round, lineJoin: .round, miterLimit: 10)
    XCTAssertTrue(strokeArea.contains(CGPoint(x: outer.minX + 18 + 27, y: outer.minY)))
    XCTAssertFalse(strokeArea.contains(CGPoint(x: outer.minX + 18 + 32, y: outer.minY)))
    XCTAssertFalse(strokeArea.contains(CGPoint(x: outer.midX, y: outer.minY)))
    XCTAssertFalse(strokeArea.contains(CGPoint(x: outer.minX, y: outer.midY)))
  }

  func testBracketsPath_armsShortenSoBracketsNeverMeet() {
    var appearance = WindowHighlightAppearance.default
    appearance.bracketLength = 80
    let narrow = CGRect(x: 0, y: 0, width: 60, height: 300)
    let path = appearance.bracketsPath(around: narrow, windowCornerRadius: 12)
    let outer = narrow.insetBy(dx: -6, dy: -6)
    let strokeArea = path.copy(strokingWithWidth: 0.5, lineCap: .butt, lineJoin: .round, miterLimit: 10)

    XCTAssertFalse(strokeArea.contains(CGPoint(x: outer.midX, y: outer.minY)), "Top brackets must leave a gap")
    XCTAssertFalse(strokeArea.contains(CGPoint(x: outer.midX, y: outer.maxY)), "Bottom brackets must leave a gap")
  }

  func testCornerRadius_clampsToHalfTheShorterSide() {
    let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let appearance = WindowHighlightAppearance.default

    XCTAssertEqual(appearance.cornerRadius(for: CGRect(x: 100, y: 100, width: 800, height: 600), displayBounds: display), 12)
    XCTAssertEqual(appearance.cornerRadius(for: CGRect(x: 100, y: 100, width: 200, height: 10), displayBounds: display), 5)
    XCTAssertEqual(appearance.cornerRadius(for: .zero, displayBounds: display), 0)
  }

  func testCornerRadius_isSquareForAWindowCoveringTheDisplay() {
    let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
    XCTAssertEqual(WindowHighlightAppearance.default.cornerRadius(for: display, displayBounds: display), 0)
    // A window that only fills the area below the menu bar is not full screen.
    let belowMenuBar = CGRect(x: 0, y: 0, width: 1440, height: 875)
    XCTAssertEqual(WindowHighlightAppearance.default.cornerRadius(for: belowMenuBar, displayBounds: display), 12)
  }

  func testBorderPath_sitsOutsideTheWindowWithParallelCorners() {
    let window = CGRect(x: 100, y: 100, width: 400, height: 300)
    let appearance = WindowHighlightAppearance.default
    let path = appearance.borderPath(around: window, windowCornerRadius: 18)
    let offset = WindowHighlightAppearance.borderGap + appearance.borderWidth / 2

    XCTAssertEqual(path.boundingBoxOfPath, window.insetBy(dx: -offset, dy: -offset))
    // The stroke's inner edge clears the window everywhere, corners included.
    let stroke = path.copy(strokingWithWidth: appearance.borderWidth, lineCap: .butt, lineJoin: .round, miterLimit: 10)
    let windowShape = WindowHighlightAppearance.windowShape(in: window, cornerRadius: 18)
    for t in stride(from: 0.0, through: 1.0, by: 0.05) {
      // Points just inside the window along its top edge and around its top-left corner.
      let edge = CGPoint(x: window.minX + 30 + (window.width - 60) * t, y: window.minY + 0.5)
      XCTAssertFalse(stroke.contains(edge))
    }
    let cornerProbe = CGPoint(x: window.minX + 6, y: window.minY + 6)
    XCTAssertTrue(windowShape.contains(cornerProbe))
    XCTAssertFalse(stroke.contains(cornerProbe))
  }

  func testBorderPath_staysSquareForSquareWindows() {
    let window = CGRect(x: 0, y: 0, width: 400, height: 300)
    let path = WindowHighlightAppearance.default.borderPath(around: window, windowCornerRadius: 0)
    let offset = WindowHighlightAppearance.borderGap + WindowHighlightAppearance.defaultBorderWidth / 2
    XCTAssertTrue(path.contains(CGPoint(x: -offset + 0.1, y: -offset + 0.1)))
  }

  func testTintColor_isLighterInDarkMode() {
    let accent = NSColor(srgbRed: 0, green: 0.48, blue: 1, alpha: 1)
    func brightness(_ color: NSColor) -> CGFloat { color.usingColorSpace(.sRGB)!.brightnessComponent }
    func saturation(_ color: NSColor) -> CGFloat { color.usingColorSpace(.sRGB)!.saturationComponent }
    let light = WindowHighlightAppearance.tintColor(accent: accent, isDark: false)
    let dark = WindowHighlightAppearance.tintColor(accent: accent, isDark: true)

    XCTAssertEqual(light, accent)
    XCTAssertLessThan(saturation(dark), saturation(accent))
    XCTAssertGreaterThanOrEqual(brightness(dark), brightness(accent))
  }
}
