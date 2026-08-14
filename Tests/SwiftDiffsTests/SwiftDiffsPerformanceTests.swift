import Foundation
import XCTest

@testable import SwiftDiffs

final class SwiftDiffsPerformanceTests: XCTestCase {
  func testCanonicalLargePatchHasViewportSizedPresentationProjection() throws {
    let prepared = try PreparationEngine.prepare(
      .unifiedPatch(try benchmarkFixture("large-single-file.patch"))
    )
    let document = PresentationModel.unifiedDocument(
      for: prepared,
      context: .collapsible(leading: 3, trailing: 3, minimumHiddenLines: 8)
    )

    XCTAssertGreaterThan(prepared.files.first?.allRows.count ?? 0, 1_000)
    XCTAssertLessThan(document.rows.count, prepared.files.first?.allRows.count ?? .max)
    XCTAssertTrue(document.rows.contains(where: { $0.kind == .fold }))

    let multiFile = try PreparationEngine.prepare(
      .unifiedPatch(try benchmarkFixture("large-multi-file.patch"))
    )
    XCTAssertEqual(multiFile.files.count, 4)
    XCTAssertGreaterThan(multiFile.files.flatMap(\.allRows).count, 1_000)
  }

  func testCanonicalLargePatchPreparationAndPresentationIsMeasurable() throws {
    let singlePatch = try benchmarkFixture("large-single-file.patch")
    let multiPatch = try benchmarkFixture("large-multi-file.patch")
    measure {
      guard let prepared = try? PreparationEngine.prepare(.unifiedPatch(singlePatch)) else {
        return XCTFail("The canonical performance patch should prepare")
      }
      _ = PresentationModel.unifiedDocument(
        for: prepared,
        context: .collapsible(leading: 3, trailing: 3, minimumHiddenLines: 8)
      )
      guard let preparedMulti = try? PreparationEngine.prepare(.unifiedPatch(multiPatch)) else {
        return XCTFail("The canonical multi-file performance patch should prepare")
      }
      _ = PresentationModel.unifiedDocument(
        for: preparedMulti,
        context: .collapsible(leading: 3, trailing: 3, minimumHiddenLines: 8)
      )
    }
  }
}

private func benchmarkFixture(_ name: String, filePath: String = #filePath) throws -> String {
  let root = URL(fileURLWithPath: filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
  return try String(
    contentsOf: root.appendingPathComponent("Benchmarks/Fixtures").appendingPathComponent(name),
    encoding: .utf8
  )
}
