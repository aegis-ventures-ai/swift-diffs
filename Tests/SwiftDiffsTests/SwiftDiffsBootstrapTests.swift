import XCTest

@testable import SwiftDiffs

final class SwiftDiffsBootstrapTests: XCTestCase {
  func testPackageTargetExposesPublicSurface() {
    XCTAssertEqual(DiffLanguage.plainText.rawValue, "plainText")
  }
}
