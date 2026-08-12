import XCTest

@MainActor
final class SwiftDiffsExampleIOSUITests: XCTestCase {
  func testSetupSurfaceLaunches() {
    let application = XCUIApplication()
    application.launchArguments = [
      "-validationFixture", "bootstrap",
      "-validationLayout", "unified",
      "-validationAppearance", "light",
      "-validationContext", "expanded",
    ]
    application.launch()

    XCTAssertTrue(
      application.staticTexts["swift-diffs-example-bootstrap"]
        .waitForExistence(timeout: 5)
    )
  }
}
