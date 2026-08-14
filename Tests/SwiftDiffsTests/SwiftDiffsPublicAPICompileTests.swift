import SwiftDiffs
import SwiftUI
import XCTest

@MainActor
final class SwiftDiffsPublicAPICompileTests: XCTestCase {
  func testSpecificationSurfaceCompilesThroughPublicImport() async throws {
    let old = DiffFile(path: "Sources/Example.swift", contents: "let value = 1\n")
    let new = DiffFile(
      path: "Sources/Example.swift",
      contents: "let value = 2\n",
      language: .swift
    )
    var mutableFile = old
    mutableFile.path = "Sources/Changed.swift"
    mutableFile.contents = "let value = 3\n"
    mutableFile.language = .typescript
    XCTAssertEqual(mutableFile.path, "Sources/Changed.swift")
    XCTAssertEqual(mutableFile.contents, "let value = 3\n")
    XCTAssertEqual(mutableFile.language, .typescript)
    let input: DiffInput = .files(old: old, new: new)
    let patchInput: DiffInput = .unifiedPatch("--- a/Example.swift\n+++ b/Example.swift\n")
    var configuration = DiffConfiguration(
      layout: .sideBySide,
      appearance: .dark,
      context: .expanded
    )
    configuration.layout = .unified
    configuration.appearance = .light
    configuration.context = .collapsible(
      leading: 2,
      trailing: 2,
      minimumHiddenLines: 4
    )
    XCTAssertEqual(configuration.layout, .unified)
    XCTAssertEqual(configuration.appearance, .light)
    XCTAssertEqual(configuration.context.leading, 2)
    XCTAssertEqual(configuration.context.trailing, 2)
    XCTAssertEqual(configuration.context.minimumHiddenLines, 4)
    let view = DiffView(input, configuration: configuration)
    let prepared = try await DiffDocument.prepare(from: input)
    let preparedView = DiffView(document: prepared, configuration: configuration)
    let error = DiffError(
      kind: .malformedPatch,
      line: 3,
      errorDescription: "The patch is malformed."
    )
    let errors: [DiffError] = [
      DiffError(kind: .invalidInput),
      DiffError(kind: .malformedPatch),
      DiffError(kind: .unsupportedPatch),
      DiffError(kind: .resourceLimit),
    ]
    XCTAssertEqual(error.kind, .malformedPatch)
    XCTAssertEqual(error.line, 3)
    XCTAssertEqual(error.errorDescription, "The patch is malformed.")
    XCTAssertEqual(errors.map(\.kind), [
      .invalidInput, .malformedPatch, .unsupportedPatch, .resourceLimit,
    ])

    _ = AnyView(view)
    _ = AnyView(preparedView)
    _ = patchInput
    _ = error
    _ = DiffLayout.automatic
    _ = DiffAppearance.system
    _ = DiffContext.collapsible(leading: 2, trailing: 2, minimumHiddenLines: 4)
    _ = DiffLanguage.allCases
  }
}
