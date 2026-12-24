//
//  WindowHighlightAppearance.swift
//  Snapzy
//
//  How the capture overlay marks the window under the pointer while choosing a window
//  (Application Capture, or "automatically detect window under cursor"): a border choice stored
//  under `PreferencesKeys.screenshotWindowBorder`, an accent tint switch under
//  `PreferencesKeys.screenshotTintSelectedApp`, and config-file-only numbers that tune them.
//  Dimming outside the window is the existing "Show selection area overlay" preference.
//

import AppKit
import CoreGraphics
import SwiftUI
import Foundation

/// The mark drawn around the hovered window.
enum WindowHighlightBorder: String, CaseIterable, Identifiable {
  /// A white stroke on the window's rounded outline.
  case rectangle
  /// Four L-shaped corner brackets just outside the window, with nothing along the edges
  /// between them.
  case brackets
  case none

  static let defaultValue: WindowHighlightBorder = .rectangle

  var id: String { rawValue }

  var displayName: String {
    switch self {
    case .rectangle: return L10n.PreferencesCapture.windowBorderRectangle
    case .brackets: return L10n.PreferencesCapture.windowBorderBrackets
    case .none: return L10n.PreferencesCapture.windowBorderNone
    }
  }

  /// Unset or unknown stored values (hand-edited defaults) fall back to the default.
  static func resolve(_ rawValue: String?) -> WindowHighlightBorder {
    rawValue.flatMap(WindowHighlightBorder.init(rawValue:)) ?? defaultValue
  }

  static func current(defaults: UserDefaults = .standard) -> WindowHighlightBorder {
    resolve(defaults.string(forKey: PreferencesKeys.screenshotWindowBorder))
  }
}

/// The window border and tint plus the numbers that tune them, read once per capture session.
struct WindowHighlightAppearance: Equatable {
  var border: WindowHighlightBorder
  /// A translucent accent-colour fill over the window, like the built-in macOS window capture.
  var tint: Bool
  /// Stroke width of the `rectangle` and `brackets` borders, in points.
  var borderWidth: CGFloat
  /// Opacity of the `rectangle` and `brackets` borders' white stroke.
  var borderOpacity: CGFloat
  /// Corner radius of the highlight shape, in points, before clamping to the window's size.
  var cornerRadius: CGFloat
  /// Opacity of the tint's accent-colour fill.
  var tintOpacity: CGFloat
  /// How far outside the window the `brackets` border draws, in points.
  var bracketOffset: CGFloat
  /// Length of each straight bracket arm past its elbow, in points, before clamping.
  var bracketLength: CGFloat

  static let defaultTint = false
  static let defaultBorderWidth: CGFloat = 2
  static let defaultBorderOpacity: CGFloat = 1
  /// macOS has no public API for a window's corner radius. 12pt is the radius the Capture
  /// settings preview already uses to mimic a macOS 26 window; tune it with `corner_radius`.
  static let defaultCornerRadius: CGFloat = 12
  static let defaultTintOpacity: CGFloat = 0.25
  static let defaultBracketOffset: CGFloat = 6
  static let defaultBracketLength: CGFloat = 28
  /// Clear space between the window's edge and the inside of the `rectangle` border, so the
  /// stroke sits wholly outside the window instead of straddling its edge.
  static let borderGap: CGFloat = 2
  /// How long the highlight takes to fade from one window to the next.
  static let windowChangeFadeDuration: CFTimeInterval = 0.1
  /// How far the tint moves from the accent color toward white in Dark Mode, where the plain
  /// accent at low opacity reads as a dark, muddy wash over dark windows.
  static let darkModeTintLightening: CGFloat = 0.45

  /// Accepted ranges, shared by the config importer and by `current(defaults:)` so a
  /// hand-edited default can't produce a negative width or an opacity above 1.
  static let borderWidthRange: ClosedRange<Double> = 0.5...8
  static let opacityRange: ClosedRange<Double> = 0...1
  static let cornerRadiusRange: ClosedRange<Double> = 0...40
  static let bracketOffsetRange: ClosedRange<Double> = 0...24
  static let bracketLengthRange: ClosedRange<Double> = 8...80

  static let `default` = WindowHighlightAppearance(
    border: .defaultValue,
    tint: defaultTint,
    borderWidth: defaultBorderWidth,
    borderOpacity: defaultBorderOpacity,
    cornerRadius: defaultCornerRadius,
    tintOpacity: defaultTintOpacity,
    bracketOffset: defaultBracketOffset,
    bracketLength: defaultBracketLength
  )

  static func current(defaults: UserDefaults = .standard) -> WindowHighlightAppearance {
    func number(_ key: String, default defaultValue: CGFloat, range: ClosedRange<Double>) -> CGFloat {
      guard let value = defaults.object(forKey: key) as? Double else { return defaultValue }
      return CGFloat(min(max(value, range.lowerBound), range.upperBound))
    }
    return WindowHighlightAppearance(
      border: .current(defaults: defaults),
      tint: defaults.object(forKey: PreferencesKeys.screenshotTintSelectedApp) as? Bool ?? defaultTint,
      borderWidth: number(PreferencesKeys.screenshotWindowHighlightBorderWidth, default: defaultBorderWidth, range: borderWidthRange),
      borderOpacity: number(PreferencesKeys.screenshotWindowHighlightBorderOpacity, default: defaultBorderOpacity, range: opacityRange),
      cornerRadius: number(PreferencesKeys.screenshotWindowHighlightCornerRadius, default: defaultCornerRadius, range: cornerRadiusRange),
      tintOpacity: number(PreferencesKeys.screenshotWindowHighlightTintOpacity, default: defaultTintOpacity, range: opacityRange),
      bracketOffset: number(PreferencesKeys.screenshotWindowHighlightBracketOffset, default: defaultBracketOffset, range: bracketOffsetRange),
      bracketLength: number(PreferencesKeys.screenshotWindowHighlightBracketLength, default: defaultBracketLength, range: bracketLengthRange)
    )
  }

  /// Which overlay pieces a hovered window gets under this appearance.
  struct Layers: Equatable {
    var showsBorder: Bool
    var dimsOutside: Bool
    /// The faint adaptive fill the overlay draws inside a selection when it isn't dimming the
    /// outside, so a white border still reads on light content.
    var showsInsideOverlay: Bool
    var showsTint: Bool
    /// The white stroke traces `bracketsPath` instead of the window's outline.
    var showsBrackets: Bool = false
  }

  /// `showSelectionAreaOverlay` is the "dim the background" preference, which dims around the
  /// hovered window as it does around a region drag. With it off, a `rectangle` border gets the
  /// faint inside fill, as a region drag does, unless the tint already covers the window.
  func layers(showSelectionAreaOverlay: Bool) -> Layers {
    Layers(
      showsBorder: border == .rectangle,
      dimsOutside: showSelectionAreaOverlay,
      showsInsideOverlay: border == .rectangle && !showSelectionAreaOverlay && !tint,
      showsTint: tint,
      showsBrackets: border == .brackets
    )
  }

  /// Four L-shaped corner brackets around `windowRect`, pushed `bracketOffset` outside it.
  /// Each elbow is an arc of radius `windowCornerRadius + bracketOffset`, parallel to the
  /// window's own corner, and each arm runs `bracketLength` along the edge, shortened so that
  /// brackets on the same edge never meet. Parts past the display edge are clipped by the view.
  func bracketsPath(around windowRect: CGRect, windowCornerRadius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    guard !windowRect.isEmpty else { return path }
    let outer = windowRect.insetBy(dx: -bracketOffset, dy: -bracketOffset)
    let radius = min(windowCornerRadius + bracketOffset, outer.width / 2, outer.height / 2)
    // Leave at least this much open edge between the two brackets on one side.
    let minimumGap: CGFloat = 2
    let horizontalArm = max(0, min(bracketLength, outer.width / 2 - radius - minimumGap / 2))
    let verticalArm = max(0, min(bracketLength, outer.height / 2 - radius - minimumGap / 2))

    // (corner, unit step along the vertical edge, unit step along the horizontal edge)
    let corners: [(CGPoint, CGFloat, CGFloat)] = [
      (CGPoint(x: outer.minX, y: outer.minY), 1, 1),
      (CGPoint(x: outer.maxX, y: outer.minY), 1, -1),
      (CGPoint(x: outer.maxX, y: outer.maxY), -1, -1),
      (CGPoint(x: outer.minX, y: outer.maxY), -1, 1),
    ]
    for (corner, dy, dx) in corners {
      path.move(to: CGPoint(x: corner.x, y: corner.y + dy * (radius + verticalArm)))
      path.addLine(to: CGPoint(x: corner.x, y: corner.y + dy * radius))
      path.addArc(
        tangent1End: corner,
        tangent2End: CGPoint(x: corner.x + dx * radius, y: corner.y),
        radius: radius
      )
      path.addLine(to: CGPoint(x: corner.x + dx * (radius + horizontalArm), y: corner.y))
    }
    return path
  }

  /// The `rectangle` border's path: the window's outline pushed out by `borderGap` plus half the
  /// stroke, with corners parallel to the window's (radius grown by the same amount). A window
  /// with square corners keeps a square border.
  func borderPath(around windowRect: CGRect, windowCornerRadius: CGFloat) -> CGPath {
    guard !windowRect.isEmpty else { return CGMutablePath() }
    let offset = Self.borderGap + borderWidth / 2
    let outer = windowRect.insetBy(dx: -offset, dy: -offset)
    let radius = windowCornerRadius > 0 ? windowCornerRadius + offset : 0
    return Self.windowShape(in: outer, cornerRadius: radius)
  }

  /// The tint's color before `tintOpacity`: the accent color, lightened in Dark Mode.
  static func tintColor(accent: NSColor, isDark: Bool) -> NSColor {
    guard isDark else { return accent }
    let base = accent.usingColorSpace(.sRGB) ?? accent
    return base.blended(withFraction: darkModeTintLightening, of: .white) ?? base
  }

  /// Corner radius for a highlight around `windowRect`. A window that covers its whole display
  /// (full screen) has square corners; otherwise the radius is clamped to half the shorter side.
  /// The window's outline: a rectangle with continuous ("squircle") corners, the shape
  /// macOS draws windows with. A circular corner of the same radius sits visibly inside it.
  static func windowShape(in rect: CGRect, cornerRadius: CGFloat) -> CGPath {
    guard cornerRadius > 0 else { return CGPath(rect: rect, transform: nil) }
    return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect).cgPath
  }

  /// - Parameter measuredRadius: the window's own radius from `WindowCornerRadiusReader`,
  ///   used in place of the configured `cornerRadius` when known.
  func cornerRadius(
    for windowRect: CGRect, displayBounds: CGRect, measuredRadius: CGFloat? = nil
  ) -> CGFloat {
    guard !windowRect.isEmpty, !windowRect.contains(displayBounds) else { return 0 }
    let radius = measuredRadius ?? cornerRadius
    return max(0, min(radius, windowRect.width / 2, windowRect.height / 2))
  }
}
