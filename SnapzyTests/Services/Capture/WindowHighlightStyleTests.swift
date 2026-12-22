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

    let appearance = WindowHighlightAppearance.current(defaults: defaults)
    XCTAssertEqual(appearance.style, .tint)
    XCTAssertEqual(appearance.borderWidth, 0.5)
    XCTAssertEqual(appearance.tintOpacity, 1)
    XCTAssertEqual(appearance.cornerRadius, 40)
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
