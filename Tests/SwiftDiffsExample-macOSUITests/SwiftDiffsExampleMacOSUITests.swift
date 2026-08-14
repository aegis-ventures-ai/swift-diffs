import AppKit
import XCTest

@MainActor
final class SwiftDiffsExampleMacOSUITests: XCTestCase {
  func testSetupSurfaceLaunches() {
    let application = makeApplication()
    application.launchArguments = [
      "-validationFixture", "bootstrap",
      "-validationLayout", "sideBySide",
      "-validationAppearance", "light",
      "-validationContext", "collapsed",
    ]
    application.launch()
    XCTAssertTrue(
      application.staticTexts["swift-diffs-example-bootstrap"]
        .waitForExistence(timeout: 5)
    )
    XCTAssertTrue(element("swift-diffs-new-pane", in: application).waitForExistence(timeout: 5))
    XCTAssertTrue(element("swift-diffs-layout-picker", in: application).exists)
    let windowFrame = application.windows.firstMatch.frame
    XCTAssertNoThrow(
      try application.performAccessibilityAudit { issue in
        // The host system may expose its Touch Bar in the app-wide audit. It
        // is not owned or configured by the Swift Diffs example application.
        guard let element = issue.element else {
          return false
        }

        if element.elementType == .touchBar {
          return true
        }

        // SwiftUI inserts an unlabeled full-window accessibility container
        // around the labeled example content. It has no user-facing role or
        // action; the contained controls and diff rows remain audited.
        return element.elementType == .group
          && element.identifier.isEmpty
          && element.label.isEmpty
          && element.frame == windowFrame
      }
    )
  }

  func testBinaryFixtureRemainsVisibleAsADegradedMessage() {
    let application = makeApplication()
    application.launchArguments = [
      "-validationFixture", "binary",
      "-validationLayout", "unified",
      "-validationAppearance", "dark",
      "-validationContext", "collapsed",
    ]
    application.launch()

    XCTAssertTrue(element("swift-diffs-new-pane", in: application).waitForExistence(timeout: 5))
    XCTAssertTrue(row("binary-message-0", in: application).waitForExistence(timeout: 5))
  }

  func testMalformedAndCombinedFixturesShowAccessiblePreparationFailures() {
    for fixture in ["malformed", "combined"] {
      let application = makeApplication()
      application.launchArguments = [
        "-validationFixture", fixture,
        "-validationLayout", "unified",
        "-validationAppearance", "light",
        "-validationContext", "expanded",
      ]
      application.launch()

      let error = element("swift-diffs-view", in: application)
      XCTAssertTrue(
        error.waitForExistence(timeout: 5),
        "Expected an accessible preparation error for \(fixture)."
      )
      XCTAssertTrue(
        (error.value as? String)?.contains("Unable to prepare diff") == true,
        "Expected the error surface to expose its accessible message for \(fixture)."
      )
      application.terminate()
    }
  }

  func testMixedBinaryAndTextFixtureKeepsTextFilesVisible() {
    let application = launch(
      fixture: "binary-text",
      layout: "unified",
      appearance: "dark",
      context: "expanded"
    )

    XCTAssertTrue(row("binary-message-0", in: application).waitForExistence(timeout: 5))
    XCTAssertTrue(row("file-header-1", in: application).waitForExistence(timeout: 5))
    XCTAssertTrue(
      row("file-1-hunk-0-addition-old-none-new-1-row-1", in: application)
        .waitForExistence(timeout: 5)
    )
  }

  func testUnicodeFixtureRendersReplacementRowsWithoutAnError() {
    let application = launch(
      fixture: "unicode",
      layout: "sideBySide",
      appearance: "dark",
      context: "expanded"
    )

    XCTAssertFalse(element("swift-diffs-error", in: application).exists)
    XCTAssertTrue(
      row("file-0-hunk-0-addition-old-none-new-2-row-2", in: application)
        .waitForExistence(timeout: 5)
    )
    XCTAssertTrue(
      row("file-0-hunk-0-addition-old-none-new-3-row-4", in: application)
        .waitForExistence(timeout: 5)
    )
  }

  func testMultiFileFixtureAndKeyboardRelevantControlsLaunch() {
    let application = makeApplication()
    application.launchArguments = [
      "-validationFixture", "multi-file",
      "-validationLayout", "sideBySide",
      "-validationAppearance", "dark",
      "-validationContext", "collapsed",
    ]
    application.launch()

    let fixture = element("swift-diffs-fixture", in: application)
    XCTAssertTrue(fixture.waitForExistence(timeout: 5))
    XCTAssertTrue(element("swift-diffs-fixture-picker", in: application).exists)
    XCTAssertTrue(element("swift-diffs-layout-picker", in: application).exists)
    XCTAssertTrue(element("swift-diffs-context-picker", in: application).exists)
    XCTAssertTrue(row("file-header-old-1", in: application).waitForExistence(timeout: 5))
    XCTAssertTrue(row("file-header-new-1", in: application).waitForExistence(timeout: 5))
  }

  func testLargeFixtureCanBeReplacedWithoutShowingCancellationError() {
    let application = makeApplication()
    application.launchArguments = [
      "-validationFixture", "large",
      "-validationLayout", "unified",
      "-validationAppearance", "light",
      "-validationContext", "collapsed",
    ]
    application.launch()

    let picker = element("swift-diffs-fixture-picker", in: application)
    XCTAssertTrue(picker.waitForExistence(timeout: 5))
    let standardFixture = application.menuItems["Standard"]
    var selectedStandardFixture = false
    for _ in 0..<3 {
      picker.click()
      if standardFixture.waitForExistence(timeout: 2) {
        standardFixture.click()
        selectedStandardFixture = true
        break
      }
    }
    XCTAssertTrue(selectedStandardFixture)
    XCTAssertTrue(element("swift-diffs-new-pane", in: application).waitForExistence(timeout: 5))
    XCTAssertFalse(element("swift-diffs-error", in: application).exists)
  }

  func testUnifiedFixtureExposesHeadersAndRows() {
    let application = launch(
      fixture: "standard",
      layout: "unified",
      appearance: "light",
      context: "expanded"
    )

    XCTAssertTrue(row("file-header-0", in: application).waitForExistence(timeout: 5))
    XCTAssertTrue(row("hunk-header-0-1-1", in: application).waitForExistence(timeout: 5))
    XCTAssertTrue(
      row("file-0-hunk-0-addition-old-none-new-4-row-4", in: application)
        .waitForExistence(timeout: 5)
    )

    XCTAssertTrue(element("swift-diffs-new-pane", in: application).exists)
  }

  func testOldNewFixtureOffersCompleteFileCopyAction() {
    let application = launch(
      fixture: "files",
      layout: "unified",
      appearance: "light",
      context: "expanded"
    )

    let diffView = element("swift-diffs-new-pane", in: application)
    XCTAssertTrue(diffView.waitForExistence(timeout: 5))
    diffView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).rightClick()
    let copyNewFile = application.menuItems["Copy new file"]
    XCTAssertTrue(copyNewFile.waitForExistence(timeout: 2))
    copyNewFile.click()
    XCTAssertEqual(
      NSPasteboard.general.string(forType: .string),
      "import Foundation\n\nstruct Example {\n  let greeting = \"Hello, Swift\"\n\n  func value() -> Int {\n    return 42\n  }\n}"
    )
  }

  func testSideBySideSwitchScrollsAndRetainsSemanticRows() {
    let application = launch(
      fixture: "standard",
      layout: "unified",
      appearance: "dark",
      context: "expanded"
    )

    let layoutPicker = element("swift-diffs-layout-picker", in: application)
    XCTAssertTrue(layoutPicker.waitForExistence(timeout: 5))
    layoutPicker.click()
    application.menuItems["Side by side"].click()

    let newPane = element("swift-diffs-new-pane", in: application)
    XCTAssertTrue(newPane.waitForExistence(timeout: 5))
    newPane.swipeUp()
    newPane.swipeLeft()
    XCTAssertTrue(row("file-header-new-0", in: application).waitForExistence(timeout: 5))
    XCTAssertTrue(
      row("file-0-hunk-0-deletion-old-4-new-none-row-3", in: application)
        .waitForExistence(timeout: 5)
    )
    XCTAssertTrue(
      row("file-0-hunk-0-addition-old-none-new-4-row-4", in: application)
        .waitForExistence(timeout: 5)
    )
  }

  func testCollapsedContextCanExpandAndCollapse() {
    let application = launch(
      fixture: "large",
      layout: "unified",
      appearance: "light",
      context: "collapsed"
    )

    let fold = application.descendants(matching: .any).matching(
      NSPredicate(format: "identifier BEGINSWITH %@", "swift-diffs-row-fold-")
    ).firstMatch
    let hiddenContext = row(
      "file-0-hunk-0-context-old-20-new-20-row-19",
      in: application
    )
    XCTAssertTrue(fold.waitForExistence(timeout: 5))
    XCTAssertFalse(hiddenContext.exists)
    fold.click()
    XCTAssertTrue(
      row("file-0-hunk-0-addition-old-none-new-40-row-40", in: application)
        .waitForExistence(timeout: 5)
    )
    XCTAssertTrue(hiddenContext.waitForExistence(timeout: 5))
    XCTAssertEqual(fold.value as? String, "Collapse 36 lines")
    fold.click()
    let hiddenAgain = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "exists == false"),
      object: hiddenContext
    )
    XCTAssertEqual(XCTWaiter.wait(for: [hiddenAgain], timeout: 5), .completed)
  }

  func testAppearanceSwitchKeepsSemanticRowsAvailable() {
    let application = launch(
      fixture: "standard",
      layout: "unified",
      appearance: "light",
      context: "expanded"
    )

    XCTAssertTrue(row("file-header-0", in: application).waitForExistence(timeout: 5))
    let appearancePicker = element("swift-diffs-appearance-picker", in: application)
    XCTAssertTrue(appearancePicker.waitForExistence(timeout: 5))
    let darkAppearance = application.menuItems["Dark"]
    var selectedDarkAppearance = false
    for _ in 0..<3 {
      appearancePicker.click()
      if darkAppearance.waitForExistence(timeout: 2) {
        darkAppearance.click()
        selectedDarkAppearance = true
        break
      }
    }
    XCTAssertTrue(selectedDarkAppearance)
    XCTAssertTrue(row("file-header-0", in: application).exists)
  }

  private func launch(
    fixture: String,
    layout: String,
    appearance: String,
    context: String
  ) -> XCUIApplication {
    let application = makeApplication()
    application.launchArguments = [
      "-validationFixture", fixture,
      "-validationLayout", layout,
      "-validationAppearance", appearance,
      "-validationContext", context,
    ]
    application.launch()
    XCTAssertTrue(element("swift-diffs-new-pane", in: application).waitForExistence(timeout: 5))
    return application
  }

  private func makeApplication() -> XCUIApplication {
    let application = XCUIApplication()
    addTeardownBlock { @MainActor in
      if application.state != .notRunning {
        application.terminate()
      }
    }
    addUIInterruptionMonitor(withDescription: "Dismiss stale desktop dialogs") { dialog in
      let description = dialog.debugDescription
      let isForceQuitDialog = description.contains("Force Quit Applications")
      let isDamagedRunnerDialog = description.contains("damaged")
      guard isForceQuitDialog || isDamagedRunnerDialog else {
        return false
      }

      let closeButton = dialog.buttons["_XCUI:CloseWindow"]
      if isForceQuitDialog && closeButton.exists {
        closeButton.click()
        return true
      }

      let cancelButton = dialog.buttons["Cancel"]
      if isDamagedRunnerDialog && cancelButton.exists {
        cancelButton.click()
        return true
      }

      return false
    }
    return application
  }

  private func row(_ id: String, in application: XCUIApplication) -> XCUIElement {
    application.descendants(matching: .any).matching(identifier: "swift-diffs-row-\(id)")
      .firstMatch
  }

  private func element(_ identifier: String, in application: XCUIApplication) -> XCUIElement {
    application.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

}
