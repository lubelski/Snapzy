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

  private func layers(
    _ border: WindowHighlightBorder,
    _ highlight: WindowHighlightFill,
    dimSetting: Bool
  ) -> Layers {
    var appearance = WindowHighlightAppearance.default
    appearance.border = border
    appearance.highlight = highlight
    return appearance.layers(showSelectionAreaOverlay: dimSetting)
  }

  func testDefaultIsRectangleAndDimAndKeepsPreviousLook() {
    // Upgrading users must see the 2pt white border and dim cutout they had before.
    XCTAssertEqual(WindowHighlightBorder.defaultValue, .rectangle)
    XCTAssertEqual(WindowHighlightFill.defaultValue, .dim)
    XCTAssertEqual(WindowHighlightAppearance.default.borderWidth, 2)
    XCTAssertEqual(WindowHighlightAppearance.default.borderOpacity, 1)
  }

  func testResolve_fallsBackToDefaultForMissingOrUnknownValues() {
    XCTAssertEqual(WindowHighlightBorder.resolve("brackets"), .brackets)
    XCTAssertEqual(WindowHighlightBorder.resolve("none"), WindowHighlightBorder.none)
    XCTAssertEqual(WindowHighlightBorder.resolve(nil), .rectangle)
    XCTAssertEqual(WindowHighlightBorder.resolve("glow"), .rectangle)
    XCTAssertEqual(WindowHighlightFill.resolve("tint"), .tint)
    XCTAssertEqual(WindowHighlightFill.resolve(nil), .dim)
    XCTAssertEqual(WindowHighlightFill.resolve("border"), .dim)
  }

  func testCurrent_readsProvidedDefaultsAndClampsNumbers() {
    let defaults = UserDefaultsFactory.make()
    XCTAssertEqual(WindowHighlightAppearance.current(defaults: defaults), .default)

    defaults.set(WindowHighlightBorder.brackets.rawValue, forKey: PreferencesKeys.screenshotWindowBorder)
    defaults.set(WindowHighlightFill.tint.rawValue, forKey: PreferencesKeys.screenshotWindowHighlight)
    defaults.set(-3.0, forKey: PreferencesKeys.screenshotWindowHighlightBorderWidth)
    defaults.set(2.0, forKey: PreferencesKeys.screenshotWindowHighlightTintOpacity)
    defaults.set(500.0, forKey: PreferencesKeys.screenshotWindowHighlightCornerRadius)
    defaults.set(100.0, forKey: PreferencesKeys.screenshotWindowHighlightBracketOffset)
    defaults.set(1.0, forKey: PreferencesKeys.screenshotWindowHighlightBracketLength)

    let appearance = WindowHighlightAppearance.current(defaults: defaults)
    XCTAssertEqual(appearance.border, .brackets)
    XCTAssertEqual(appearance.highlight, .tint)
    XCTAssertEqual(appearance.borderWidth, 0.5)
    XCTAssertEqual(appearance.tintOpacity, 1)
    XCTAssertEqual(appearance.cornerRadius, 40)
    XCTAssertEqual(appearance.bracketOffset, 24)
    XCTAssertEqual(appearance.bracketLength, 8)
  }

  func testLayers_borderChoiceIsIndependentOfHighlight() {
    for highlight in WindowHighlightFill.allCases {
      for dimSetting in [true, false] {
        let rectangle = layers(.rectangle, highlight, dimSetting: dimSetting)
        XCTAssertTrue(rectangle.showsBorder)
        XCTAssertFalse(rectangle.showsBrackets)

        let brackets = layers(.brackets, highlight, dimSetting: dimSetting)
        XCTAssertFalse(brackets.showsBorder)
        XCTAssertTrue(brackets.showsBrackets)
        XCTAssertFalse(brackets.showsInsideOverlay)

        let none = layers(.none, highlight, dimSetting: dimSetting)
        XCTAssertFalse(none.showsBorder)
        XCTAssertFalse(none.showsBrackets)
        XCTAssertFalse(none.showsInsideOverlay)
      }
    }
  }

  func testLayers_dimFollowsDimSettingAndRectangleKeepsInsideFillWhenOff() {
    XCTAssertEqual(
      layers(.rectangle, .dim, dimSetting: true),
      Layers(showsBorder: true, dimsOutside: true, showsInsideOverlay: false, showsTint: false)
    )
    XCTAssertEqual(
      layers(.rectangle, .dim, dimSetting: false),
      Layers(showsBorder: true, dimsOutside: false, showsInsideOverlay: true, showsTint: false)
    )
    XCTAssertTrue(layers(.brackets, .dim, dimSetting: true).dimsOutside)
    XCTAssertFalse(layers(.brackets, .dim, dimSetting: false).dimsOutside)
    XCTAssertTrue(layers(.none, .dim, dimSetting: true).dimsOutside)
  }

  func testLayers_tintIgnoresDimSetting() {
    for border in WindowHighlightBorder.allCases {
      for dimSetting in [true, false] {
        let result = layers(border, .tint, dimSetting: dimSetting)
        XCTAssertTrue(result.showsTint)
        XCTAssertFalse(result.dimsOutside)
        XCTAssertFalse(result.showsInsideOverlay)
      }
    }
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
}
