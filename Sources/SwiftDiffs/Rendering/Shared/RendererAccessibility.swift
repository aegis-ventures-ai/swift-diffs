import Foundation

internal struct RendererAccessibilityOptions: Hashable, Sendable {
  let highContrast: Bool
  let differentiateWithoutColor: Bool
  let reduceMotion: Bool

  static let normal = Self(
    highContrast: false,
    differentiateWithoutColor: false,
    reduceMotion: false
  )
}
