//
//  AreaSelectionWindowHighlightStyleTests.swift
//  SnapzyTests
//
//  Unit tests for how the overlay draws a hovered window in each `WindowHighlightStyle`:
//  which of the border, dim and tint layers show, and that the shape has rounded corners.
//  The host window is never shown; the overlay only needs one for coordinate conversion.
//

import AppKit
@testable import Snapzy
import XCTest

final class AreaSelectionWindowHighlightStyleTests: AreaSelectionOverlayTestCase {
  private var hostWindow: NSWindow!
  private var originalStyle: Any?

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
    originalStyle = UserDefaults.standard.object(forKey: PreferencesKeys.screenshotWindowHighlightStyle)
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
    if let originalStyle {
      UserDefaults.standard.set(originalStyle, forKey: PreferencesKeys.screenshotWindowHighlightStyle)
    } else {
      UserDefaults.standard.removeObject(forKey: PreferencesKeys.screenshotWindowHighlightStyle)
    }
    overlayView.testMouseLocationOverride = nil
    hostWindow.contentView = nil
    hostWindow = nil
    super.tearDown()
  }

  /// Starts an Application Capture session with the pointer over the candidate window.
  private func hoverWindow(style: WindowHighlightStyle, showSelectionAreaOverlay: Bool) {
    UserDefaults.standard.set(style.rawValue, forKey: PreferencesKeys.screenshotWindowHighlightStyle)
    UserDefaults.standard.set(showSelectionAreaOverlay, forKey: PreferencesKeys.screenshotShowSelectionAreaOverlay)
    overlayView.testMouseLocationOverride = insideScreenPoint
    // Reads the preferences, then hit-tests the pointer, as a session start does.
    overlayView.setInteractionMode(.applicationWindow)
    XCTAssertEqual(overlayView.testHoveredWindowCandidate?.target, candidateTarget)
  }

  func testBorder_withDimOn_showsRoundedBorderAndDimCutout() {
    hoverWindow(style: .border, showSelectionAreaOverlay: true)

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

  func testBorder_withDimOff_showsBorderOverInsideOverlay() {
    hoverWindow(style: .border, showSelectionAreaOverlay: false)

    XCTAssertFalse(overlayView.testSelectionBorderLayer.isHidden)
    XCTAssertTrue(overlayView.testWindowHighlightTintLayer.isHidden)
    // Same as before the style existed: the adaptive inside fill keeps the border legible.
    XCTAssertFalse(overlayView.insideSelectionOverlayLayer.isHidden)
    XCTAssertEqual(overlayView.insideSelectionOverlayLayer.path?.boundingBox, candidateLocalRect)
    XCTAssertNil(overlayView.dimLayer.backgroundColor)
    XCTAssertNil(overlayView.dimLayer.mask)
  }

  func testDim_dimsOutsideEvenWithDimPreferenceOff() {
    hoverWindow(style: .dim, showSelectionAreaOverlay: false)

    XCTAssertTrue(overlayView.testSelectionBorderLayer.isHidden)
    XCTAssertTrue(overlayView.insideSelectionOverlayLayer.isHidden)
    XCTAssertTrue(overlayView.testWindowHighlightTintLayer.isHidden)
    XCTAssertNotNil(overlayView.dimLayer.backgroundColor)
    XCTAssertNotNil(overlayView.dimLayer.mask)
  }

  func testTint_fillsWindowAndClearsDim() {
    hoverWindow(style: .tint, showSelectionAreaOverlay: true)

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
    hoverWindow(style: .brackets, showSelectionAreaOverlay: true)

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
    hoverWindow(style: .brackets, showSelectionAreaOverlay: false)

    XCTAssertFalse(overlayView.testSelectionBorderLayer.isHidden)
    XCTAssertTrue(overlayView.insideSelectionOverlayLayer.isHidden)
    XCTAssertNil(overlayView.dimLayer.backgroundColor)
    XCTAssertNil(overlayView.dimLayer.mask)
  }

  func testLeavingWindowMode_restoresSharedLayers() {
    hoverWindow(style: .tint, showSelectionAreaOverlay: true)

    overlayView.setInteractionMode(.manualRegion, resetSelection: false)

    XCTAssertTrue(overlayView.testWindowHighlightTintLayer.isHidden)
    XCTAssertEqual(overlayView.testSelectionBorderLayer.lineWidth, 2)
    XCTAssertNotNil(overlayView.dimLayer.backgroundColor, "Manual mode dims again when the preference is on")
  }

  func testLeavingBracketsForManualMode_restoresSquareCaps() {
    hoverWindow(style: .brackets, showSelectionAreaOverlay: true)

    overlayView.setInteractionMode(.manualRegion, resetSelection: false)

    XCTAssertEqual(overlayView.testSelectionBorderLayer.lineCap, .butt)
  }
}
