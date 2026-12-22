//
//  WindowHighlightStyleTests.swift
//  SnapzyTests
//
//  Unit tests for the window highlight style preference model: defaults, stored-value
//  resolution, which overlay layers each style uses, and corner radius clamping.
//

import XCTest
@testable import Snapzy

final class WindowHighlightStyleTests: XCTestCase {

  func testDefaultIsBorderAndKeepsPreviousLook() {
    // Upgrading users must see the 2pt white border they had before the preference existed.
    XCTAssertEqual(WindowHighlightStyle.defaultValue, .border)
    XCTAssertEqual(WindowHighlightAppearance.default.borderWidth, 2)
    XCTAssertEqual(WindowHighlightAppearance.default.borderOpacity, 1)
  }

  func testResolve_fallsBackToDefaultForMissingOrUnknownValues() {
    XCTAssertEqual(WindowHighlightStyle.resolve("dim"), .dim)
    XCTAssertEqual(WindowHighlightStyle.resolve("tint"), .tint)
    XCTAssertEqual(WindowHighlightStyle.resolve("brackets"), .brackets)
    XCTAssertEqual(WindowHighlightStyle.resolve(nil), .border)
    XCTAssertEqual(WindowHighlightStyle.resolve("glow"), .border)
  }

  func testCurrent_readsProvidedDefaultsAndClampsNumbers() {
    let defaults = UserDefaultsFactory.make()
    XCTAssertEqual(WindowHighlightAppearance.current(defaults: defaults), .default)

    defaults.set(WindowHighlightStyle.tint.rawValue, forKey: PreferencesKeys.screenshotWindowHighlightStyle)
    defaults.set(-3.0, forKey: PreferencesKeys.screenshotWindowHighlightBorderWidth)
    defaults.set(2.0, forKey: PreferencesKeys.screenshotWindowHighlightTintOpacity)
    defaults.set(500.0, forKey: PreferencesKeys.screenshotWindowHighlightCornerRadius)
    defaults.set(100.0, forKey: PreferencesKeys.screenshotWindowHighlightBracketOffset)
    defaults.set(1.0, forKey: PreferencesKeys.screenshotWindowHighlightBracketLength)

    let appearance = WindowHighlightAppearance.current(defaults: defaults)
    XCTAssertEqual(appearance.style, .tint)
    XCTAssertEqual(appearance.borderWidth, 0.5)
    XCTAssertEqual(appearance.tintOpacity, 1)
    XCTAssertEqual(appearance.cornerRadius, 40)
    XCTAssertEqual(appearance.bracketOffset, 24)
    XCTAssertEqual(appearance.bracketLength, 8)
  }

  func testLayers_bracketsFollowDimPreferenceWithoutInsideFill() {
    var appearance = WindowHighlightAppearance.default
    appearance.style = .brackets
    XCTAssertEqual(
      appearance.layers(showSelectionAreaOverlay: true),
      .init(showsBorder: false, dimsOutside: true, showsInsideOverlay: false, showsTint: false, showsBrackets: true)
    )
    XCTAssertEqual(
      appearance.layers(showSelectionAreaOverlay: false),
      .init(showsBorder: false, dimsOutside: false, showsInsideOverlay: false, showsTint: false, showsBrackets: true)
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

  func testLayers_borderFollowsDimPreference() {
    let border = WindowHighlightAppearance.default
    XCTAssertEqual(
      border.layers(showSelectionAreaOverlay: true),
      .init(showsBorder: true, dimsOutside: true, showsInsideOverlay: false, showsTint: false)
    )
    XCTAssertEqual(
      border.layers(showSelectionAreaOverlay: false),
      .init(showsBorder: true, dimsOutside: false, showsInsideOverlay: true, showsTint: false)
    )
  }

  func testLayers_dimAlwaysDimsAndTintNeverDoes() {
    var appearance = WindowHighlightAppearance.default
    appearance.style = .dim
    for overlay in [true, false] {
      XCTAssertEqual(
        appearance.layers(showSelectionAreaOverlay: overlay),
        .init(showsBorder: false, dimsOutside: true, showsInsideOverlay: false, showsTint: false)
      )
    }

    appearance.style = .tint
    for overlay in [true, false] {
      XCTAssertEqual(
        appearance.layers(showSelectionAreaOverlay: overlay),
        .init(showsBorder: false, dimsOutside: false, showsInsideOverlay: false, showsTint: true)
      )
    }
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
