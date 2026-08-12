import XCTest

final class SwiftDiffsUIKitBootstrapTests: XCTestCase {
  func testUIKitHostBundleIsConfigured() {
    XCTAssertEqual(
      Bundle(for: Self.self).bundleURL.pathExtension,
      "xctest"
    )
  }
}
