import XCTest

@testable import SwiftDiffs

final class SwiftDiffsBootstrapTests: XCTestCase {
  func testPackageTargetIsAvailableToTests() {
    XCTAssertTrue(SwiftDiffsBootstrap.isConfigured)
  }
}
