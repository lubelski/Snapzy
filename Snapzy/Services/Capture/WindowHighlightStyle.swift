//
//  WindowHighlightStyle.swift
//  Snapzy
//
//  How the capture overlay marks the window under the pointer while choosing a window
//  (Application Capture, or "automatically detect window under cursor"). The style is stored
//  as its raw value under `PreferencesKeys.screenshotWindowHighlightStyle`; the numbers that
//  tune each style are config-file-only keys read alongside it.
//

import CoreGraphics
import Foundation

enum WindowHighlightStyle: String, CaseIterable, Identifiable {
  /// A stroke around the window; the rest of the screen dims when the selection-area overlay
  /// preference is on. This is the look the overlay had before the preference existed.
  case border
  /// The rest of the screen always dims; the window's own edge and shadow mark it.
  case dim
  /// A translucent accent-colour fill over the window and no dimming, like the built-in
  /// macOS window capture.
  case tint

  static let defaultValue: WindowHighlightStyle = .border

  var id: String { rawValue }

  var displayName: String {
    switch self {
    case .border: return L10n.PreferencesCapture.windowHighlightStyleBorder
    case .dim: return L10n.PreferencesCapture.windowHighlightStyleDim
    case .tint: return L10n.PreferencesCapture.windowHighlightStyleTint
    }
  }

  /// Unset or unknown stored values (hand-edited defaults) fall back to the default.
  static func resolve(_ rawValue: String?) -> WindowHighlightStyle {
    rawValue.flatMap(WindowHighlightStyle.init(rawValue:)) ?? defaultValue
  }

  static func current(defaults: UserDefaults = .standard) -> WindowHighlightStyle {
    resolve(defaults.string(forKey: PreferencesKeys.screenshotWindowHighlightStyle))
  }
}

/// The window highlight style plus the numbers that tune it, read once per capture session.
struct WindowHighlightAppearance: Equatable {
  var style: WindowHighlightStyle
  /// Stroke width of the `border` style, in points.
  var borderWidth: CGFloat
  /// Opacity of the `border` style's white stroke.
  var borderOpacity: CGFloat
  /// Corner radius of the highlight shape, in points, before clamping to the window's size.
  var cornerRadius: CGFloat
  /// Opacity of the `tint` style's accent-colour fill.
  var tintOpacity: CGFloat

  static let defaultBorderWidth: CGFloat = 2
  static let defaultBorderOpacity: CGFloat = 1
  /// macOS has no public API for a window's corner radius. 12pt is the radius the Capture
  /// settings preview already uses to mimic a macOS 26 window; tune it with `corner_radius`.
  static let defaultCornerRadius: CGFloat = 12
  static let defaultTintOpacity: CGFloat = 0.25

  /// Accepted ranges, shared by the config importer and by `current(defaults:)` so a
  /// hand-edited default can't produce a negative width or an opacity above 1.
  static let borderWidthRange: ClosedRange<Double> = 0.5...8
  static let opacityRange: ClosedRange<Double> = 0...1
  static let cornerRadiusRange: ClosedRange<Double> = 0...40

  static let `default` = WindowHighlightAppearance(
    style: .defaultValue,
    borderWidth: defaultBorderWidth,
    borderOpacity: defaultBorderOpacity,
    cornerRadius: defaultCornerRadius,
    tintOpacity: defaultTintOpacity
  )

  static func current(defaults: UserDefaults = .standard) -> WindowHighlightAppearance {
    func number(_ key: String, default defaultValue: CGFloat, range: ClosedRange<Double>) -> CGFloat {
      guard let value = defaults.object(forKey: key) as? Double else { return defaultValue }
      return CGFloat(min(max(value, range.lowerBound), range.upperBound))
    }
    return WindowHighlightAppearance(
      style: .current(defaults: defaults),
      borderWidth: number(PreferencesKeys.screenshotWindowHighlightBorderWidth, default: defaultBorderWidth, range: borderWidthRange),
      borderOpacity: number(PreferencesKeys.screenshotWindowHighlightBorderOpacity, default: defaultBorderOpacity, range: opacityRange),
      cornerRadius: number(PreferencesKeys.screenshotWindowHighlightCornerRadius, default: defaultCornerRadius, range: cornerRadiusRange),
      tintOpacity: number(PreferencesKeys.screenshotWindowHighlightTintOpacity, default: defaultTintOpacity, range: opacityRange)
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
  }

  /// `showSelectionAreaOverlay` is the "dim the background" preference. Only `border` follows
  /// it; `dim` always dims and `tint` never does.
  func layers(showSelectionAreaOverlay: Bool) -> Layers {
    switch style {
    case .border:
      return Layers(
        showsBorder: true,
        dimsOutside: showSelectionAreaOverlay,
        showsInsideOverlay: !showSelectionAreaOverlay,
        showsTint: false
      )
    case .dim:
      return Layers(showsBorder: false, dimsOutside: true, showsInsideOverlay: false, showsTint: false)
    case .tint:
      return Layers(showsBorder: false, dimsOutside: false, showsInsideOverlay: false, showsTint: true)
    }
  }

  /// Corner radius for a highlight around `windowRect`. A window that covers its whole display
  /// (full screen) has square corners; otherwise the radius is clamped to half the shorter side.
  func cornerRadius(for windowRect: CGRect, displayBounds: CGRect) -> CGFloat {
    guard !windowRect.isEmpty, !windowRect.contains(displayBounds) else { return 0 }
    return max(0, min(cornerRadius, windowRect.width / 2, windowRect.height / 2))
  }
}
