import XCTest

final class SwiftDiffsAppKitBootstrapTests: XCTestCase {
  func testAppKitHostBundleIsConfigured() {
    XCTAssertEqual(
      Bundle(for: Self.self).bundleURL.pathExtension,
      "xctest"
    )
  }
}
