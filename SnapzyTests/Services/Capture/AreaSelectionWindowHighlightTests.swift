//
//  AreaSelectionWindowHighlightTests.swift
//  SnapzyTests
//
//  Unit tests for how the overlay draws a hovered window for each window border and highlight:
//  which of the border, dim and tint layers show, and that the shape has rounded corners.
//  The host window is never shown; the overlay only needs one for coordinate conversion.
//

import AppKit
@testable import Snapzy
import XCTest

final class AreaSelectionWindowHighlightTests: AreaSelectionOverlayTestCase {
  private var hostWindow: NSWindow!
  private var originalBorder: Any?
  private var originalHighlight: Any?

  /// Screen coordinates. The overlay fills the host window, so the candidate's local rect is
  /// (200, 200, 200, 150).
  private let hostWindowFrame = CGRect(x: 100, y: 100, width: 800, height: 600)
  private let candidateTarget = WindowCaptureTarget(
    windowID: 1,
    frame: CGRect(x: 300, y: 300, width: 200, height: 150),
    displayID: CGMainDisplayID(),
    title: "Test Window",
    bundleIdentifier: "com.example.test",
    ownerPID: 999
  )
  private let candidateLocalRect = CGRect(x: 200, y: 200, width: 200, height: 150)
  private let insideScreenPoint = CGPoint(x: 350, y: 350)

  override func setUp() {
    super.setUp()
    originalBorder = UserDefaults.standard.object(forKey: PreferencesKeys.screenshotWindowBorder)
    originalHighlight = UserDefaults.standard.object(forKey: PreferencesKeys.screenshotWindowHighlight)
    hostWindow = NSWindow(
      contentRect: hostWindowFrame,
      styleMask: .borderless,
      backing: .buffered,
      defer: true
    )
    hostWindow.contentView = overlayView
    overlayView.setAllowsApplicationWindowSelection(true)
    overlayView.setWindowSelectionSnapshot(WindowSelectionSnapshot(
      orderedCandidates: [
        WindowSelectionCandidate(target: candidateTarget, ownerName: "Test", windowLayer: 0),
      ]
    ))
    overlayView.setSelectionEnabled(true)
  }

  override func tearDown() {
    for (key, value) in [
      (PreferencesKeys.screenshotWindowBorder, originalBorder),
      (PreferencesKeys.screenshotWindowHighlight, originalHighlight),
    ] {
      if let value {
        UserDefaults.standard.set(value, forKey: key)
      } else {
        UserDefaults.standard.removeObject(forKey: key)
      }
    }
    overlayView.testMouseLocationOverride = nil
    hostWindow.contentView = nil
    hostWindow = nil
    super.tearDown()
  }

  /// Starts an Application Capture session with the pointer over the candidate window.
  private func hoverWindow(
    border: WindowHighlightBorder,
    highlight: WindowHighlightFill,
    showSelectionAreaOverlay: Bool
  ) {
    UserDefaults.standard.set(border.rawValue, forKey: PreferencesKeys.screenshotWindowBorder)
    UserDefaults.standard.set(highlight.rawValue, forKey: PreferencesKeys.screenshotWindowHighlight)
    UserDefaults.standard.set(showSelectionAreaOverlay, forKey: PreferencesKeys.screenshotShowSelectionAreaOverlay)
    overlayView.testMouseLocationOverride = insideScreenPoint
    // Reads the preferences, then hit-tests the pointer, as a session start does.
    overlayView.setInteractionMode(.applicationWindow)
    XCTAssertEqual(overlayView.testHoveredWindowCandidate?.target, candidateTarget)
  }

  func testRectangleDim_withDimOn_showsRoundedBorderAndDimCutout() {
    hoverWindow(border: .rectangle, highlight: .dim, showSelectionAreaOverlay: true)

    let border = overlayView.testSelectionBorderLayer
    XCTAssertFalse(border.isHidden)
    XCTAssertEqual(border.lineWidth, 2)
    XCTAssertEqual(border.path?.boundingBox, candidateLocalRect)
    XCTAssertFalse(border.path?.contains(CGPoint(x: candidateLocalRect.minX + 1, y: candidateLocalRect.minY + 1)) ?? true,
                   "The corner must be rounded off")
    XCTAssertTrue(overlayView.testWindowHighlightTintLayer.isHidden)
    XCTAssertNotNil(overlayView.dimLayer.backgroundColor)
    XCTAssertNotNil(overlayView.dimLayer.mask)
  }

  func testRectangleDim_withDimOff_showsBorderOverInsideOverlay() {
    hoverWindow(border: .rectangle, highlight: .dim, showSelectionAreaOverlay: false)

    XCTAssertFalse(overlayView.testSelectionBorderLayer.isHidden)
    XCTAssertTrue(overlayView.testWindowHighlightTintLayer.isHidden)
    // Same as before the style existed: the adaptive inside fill keeps the border legible.
    XCTAssertFalse(overlayView.insideSelectionOverlayLayer.isHidden)
    XCTAssertEqual(overlayView.insideSelectionOverlayLayer.path?.boundingBox, candidateLocalRect)
    XCTAssertNil(overlayView.dimLayer.backgroundColor)
    XCTAssertNil(overlayView.dimLayer.mask)
  }

  func testNoBorderDim_showsDimCutoutOnly() {
    hoverWindow(border: .none, highlight: .dim, showSelectionAreaOverlay: true)

    XCTAssertTrue(overlayView.testSelectionBorderLayer.isHidden)
    XCTAssertTrue(overlayView.testWindowHighlightTintLayer.isHidden)
    XCTAssertTrue(overlayView.insideSelectionOverlayLayer.isHidden)
    XCTAssertNotNil(overlayView.dimLayer.backgroundColor)
    XCTAssertNotNil(overlayView.dimLayer.mask)
  }

  func testNoBorderDim_withDimOff_drawsNothing() {
    hoverWindow(border: .none, highlight: .dim, showSelectionAreaOverlay: false)

    XCTAssertTrue(overlayView.testSelectionBorderLayer.isHidden)
    XCTAssertTrue(overlayView.testWindowHighlightTintLayer.isHidden)
    XCTAssertTrue(overlayView.insideSelectionOverlayLayer.isHidden)
    XCTAssertNil(overlayView.dimLayer.backgroundColor)
    XCTAssertNil(overlayView.dimLayer.mask)
  }

  func testRectangleTint_drawsBorderOverTintWithoutDimEvenWithDimOff() {
    hoverWindow(border: .rectangle, highlight: .tint, showSelectionAreaOverlay: false)

    XCTAssertFalse(overlayView.testSelectionBorderLayer.isHidden)
    XCTAssertFalse(overlayView.testWindowHighlightTintLayer.isHidden)
    XCTAssertTrue(overlayView.insideSelectionOverlayLayer.isHidden)
    XCTAssertNil(overlayView.dimLayer.backgroundColor)
    XCTAssertNil(overlayView.dimLayer.mask)
  }

  func testNoBorderTint_fillsWindowAndClearsDim() {
    hoverWindow(border: .none, highlight: .tint, showSelectionAreaOverlay: true)

    let tint = overlayView.testWindowHighlightTintLayer
    XCTAssertFalse(tint.isHidden)
    XCTAssertNil(tint.strokeColor)
    XCTAssertEqual(tint.path?.boundingBox, candidateLocalRect)
    XCTAssertEqual(tint.fillColor?.alpha ?? 0, 0.25, accuracy: 0.001)
    XCTAssertTrue(overlayView.testSelectionBorderLayer.isHidden)
    XCTAssertNil(overlayView.dimLayer.backgroundColor)
    XCTAssertNil(overlayView.dimLayer.mask)
  }

  func testBrackets_drawRoundCappedBracketsOutsideTheWindowAndDimTheWindowHole() {
    hoverWindow(border: .brackets, highlight: .dim, showSelectionAreaOverlay: true)

    let border = overlayView.testSelectionBorderLayer
    XCTAssertFalse(border.isHidden)
    XCTAssertEqual(border.lineCap, .round)
    XCTAssertEqual(border.lineWidth, 2)
    XCTAssertEqual(border.path?.boundingBox, candidateLocalRect.insetBy(dx: -6, dy: -6))
    XCTAssertTrue(overlayView.testWindowHighlightTintLayer.isHidden)
    XCTAssertTrue(overlayView.insideSelectionOverlayLayer.isHidden)
    XCTAssertNotNil(overlayView.dimLayer.backgroundColor)
    let mask = overlayView.dimLayer.mask as? CAShapeLayer
    // The dim hole is the window itself, not the pushed-out bracket rect.
    let maskPath = try! XCTUnwrap(mask?.path)
    XCTAssertFalse(maskPath.contains(CGPoint(x: candidateLocalRect.midX, y: candidateLocalRect.midY), using: .evenOdd))
    XCTAssertTrue(maskPath.contains(CGPoint(x: candidateLocalRect.midX, y: candidateLocalRect.minY - 3), using: .evenOdd),
                  "The gap between the window and its brackets stays dimmed")
  }

  func testBrackets_withDimOff_doNotDim() {
    hoverWindow(border: .brackets, highlight: .dim, showSelectionAreaOverlay: false)

    XCTAssertFalse(overlayView.testSelectionBorderLayer.isHidden)
    XCTAssertTrue(overlayView.insideSelectionOverlayLayer.isHidden)
    XCTAssertNil(overlayView.dimLayer.backgroundColor)
    XCTAssertNil(overlayView.dimLayer.mask)
  }

  func testLeavingWindowMode_restoresSharedLayers() {
    hoverWindow(border: .none, highlight: .tint, showSelectionAreaOverlay: true)

    overlayView.setInteractionMode(.manualRegion, resetSelection: false)

    XCTAssertTrue(overlayView.testWindowHighlightTintLayer.isHidden)
    XCTAssertEqual(overlayView.testSelectionBorderLayer.lineWidth, 2)
    XCTAssertNotNil(overlayView.dimLayer.backgroundColor, "Manual mode dims again when the preference is on")
  }

  func testLeavingBracketsForManualMode_restoresSquareCaps() {
    hoverWindow(border: .brackets, highlight: .dim, showSelectionAreaOverlay: true)

    overlayView.setInteractionMode(.manualRegion, resetSelection: false)

    XCTAssertEqual(overlayView.testSelectionBorderLayer.lineCap, .butt)
  }
}
