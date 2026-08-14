import AppKit
import Foundation

internal enum PlatformClipboard {
  @MainActor
  static func copy(_ value: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(value, forType: .string)
  }
}
