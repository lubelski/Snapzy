//
//  WindowHighlightAppearance.swift
//  Snapzy
//
//  How the capture overlay marks the window under the pointer while choosing a window
//  (Application Capture, or "automatically detect window under cursor"): a border choice and
//  a highlight choice, stored as raw values under `PreferencesKeys.screenshotWindowBorder` and
//  `PreferencesKeys.screenshotWindowHighlight`, plus config-file-only numbers that tune them.
//

import CoreGraphics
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

/// How the hovered window is set apart from the rest of the screen.
enum WindowHighlightFill: String, CaseIterable, Identifiable {
  /// Dim everything outside the window, when "Show selection area overlay" is on.
  case dim
  /// A translucent accent-colour fill over the window and no dimming, like the built-in
  /// macOS window capture.
  case tint

  static let defaultValue: WindowHighlightFill = .dim

  var id: String { rawValue }

  var displayName: String {
    switch self {
    case .dim: return L10n.PreferencesCapture.windowHighlightDim
    case .tint: return L10n.PreferencesCapture.windowHighlightTint
    }
  }

  /// Unset or unknown stored values (hand-edited defaults) fall back to the default.
  static func resolve(_ rawValue: String?) -> WindowHighlightFill {
    rawValue.flatMap(WindowHighlightFill.init(rawValue:)) ?? defaultValue
  }

  static func current(defaults: UserDefaults = .standard) -> WindowHighlightFill {
    resolve(defaults.string(forKey: PreferencesKeys.screenshotWindowHighlight))
  }
}

/// The window border and highlight plus the numbers that tune them, read once per capture session.
struct WindowHighlightAppearance: Equatable {
  var border: WindowHighlightBorder
  var highlight: WindowHighlightFill
  /// Stroke width of the `rectangle` and `brackets` borders, in points.
  var borderWidth: CGFloat
  /// Opacity of the `rectangle` and `brackets` borders' white stroke.
  var borderOpacity: CGFloat
  /// Corner radius of the highlight shape, in points, before clamping to the window's size.
  var cornerRadius: CGFloat
  /// Opacity of the `tint` highlight's accent-colour fill.
  var tintOpacity: CGFloat
  /// How far outside the window the `brackets` border draws, in points.
  var bracketOffset: CGFloat
  /// Length of each straight bracket arm past its elbow, in points, before clamping.
  var bracketLength: CGFloat

  static let defaultBorderWidth: CGFloat = 2
  static let defaultBorderOpacity: CGFloat = 1
  /// macOS has no public API for a window's corner radius. 12pt is the radius the Capture
  /// settings preview already uses to mimic a macOS 26 window; tune it with `corner_radius`.
  static let defaultCornerRadius: CGFloat = 12
  static let defaultTintOpacity: CGFloat = 0.25
  static let defaultBracketOffset: CGFloat = 6
  static let defaultBracketLength: CGFloat = 28

  /// Accepted ranges, shared by the config importer and by `current(defaults:)` so a
  /// hand-edited default can't produce a negative width or an opacity above 1.
  static let borderWidthRange: ClosedRange<Double> = 0.5...8
  static let opacityRange: ClosedRange<Double> = 0...1
  static let cornerRadiusRange: ClosedRange<Double> = 0...40
  static let bracketOffsetRange: ClosedRange<Double> = 0...24
  static let bracketLengthRange: ClosedRange<Double> = 8...80

  static let `default` = WindowHighlightAppearance(
    border: .defaultValue,
    highlight: .defaultValue,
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
      highlight: .current(defaults: defaults),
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

  /// `showSelectionAreaOverlay` is the "dim the background" preference: with it off, the `dim`
  /// highlight draws nothing and a `rectangle` border gets the faint inside fill instead, as a
  /// region drag does. `tint` ignores it.
  func layers(showSelectionAreaOverlay: Bool) -> Layers {
    let dims = highlight == .dim && showSelectionAreaOverlay
    return Layers(
      showsBorder: border == .rectangle,
      dimsOutside: dims,
      showsInsideOverlay: border == .rectangle && highlight == .dim && !showSelectionAreaOverlay,
      showsTint: highlight == .tint,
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

  /// Corner radius for a highlight around `windowRect`. A window that covers its whole display
  /// (full screen) has square corners; otherwise the radius is clamped to half the shorter side.
  func cornerRadius(for windowRect: CGRect, displayBounds: CGRect) -> CGFloat {
    guard !windowRect.isEmpty, !windowRect.contains(displayBounds) else { return 0 }
    return max(0, min(cornerRadius, windowRect.width / 2, windowRect.height / 2))
  }
}
