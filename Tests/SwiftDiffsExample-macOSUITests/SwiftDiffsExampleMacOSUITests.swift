import XCTest

@MainActor
final class SwiftDiffsExampleMacOSUITests: XCTestCase {
  func testSetupSurfaceLaunches() {
    let application = XCUIApplication()
    application.launchArguments = [
      "-validationFixture", "bootstrap",
      "-validationLayout", "sideBySide",
      "-validationAppearance", "dark",
      "-validationContext", "collapsed",
    ]
    application.launch()

    XCTAssertTrue(
      application.staticTexts["swift-diffs-example-bootstrap"]
        .waitForExistence(timeout: 5)
    )
  }
}
