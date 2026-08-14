import Foundation
import XCTest

@testable import SwiftDiffs

final class SwiftDiffsLogicTests: XCTestCase {
  func testNormalizationPreservesLinesAndFinalNewlineAcrossTerminators() throws {
    XCTAssertEqual(
      try InputNormalizer.normalize("one\r\ntwo\rthree\n").lines,
      ["one", "two", "three"]
    )
    XCTAssertTrue(try InputNormalizer.normalize("one\r\ntwo\rthree\n").hasFinalNewline)
    XCTAssertFalse(try InputNormalizer.normalize("one\r\ntwo\rthree").hasFinalNewline)
    XCTAssertEqual(
      try InputNormalizer.normalize("emoji 👩‍💻 and e\u{301}").lines, ["emoji 👩‍💻 and e\u{301}"])
  }

  func testOldNewPreparationReconstructsNewContentAndKeepsStableRows() throws {
    let old = DiffFile(path: "Example.swift", contents: "keep\nold value\nremove\n")
    let new = DiffFile(path: "Example.swift", contents: "keep\nnew value\nadd\n")
    let first = try PreparationEngine.prepare(.files(old: old, new: new))
    let second = try PreparationEngine.prepare(.files(old: old, new: new))
    XCTAssertEqual(first, second)

    guard let file = first.files.first else {
      return XCTFail("A prepared file was expected")
    }
    let reconstructed =
      file.allRows.compactMap { row -> String? in
        switch row.kind {
        case .context, .addition:
          return row.text
        default:
          return nil
        }
      }.joined(separator: "\n") + "\n"
    XCTAssertEqual(reconstructed, new.contents)
    XCTAssertEqual(file.allRows.map(\.id), second.files[0].allRows.map(\.id))
    XCTAssertEqual(file.allRows.compactMap(\.oldLine), [1, 2, 3])
    XCTAssertEqual(file.allRows.compactMap(\.newLine), [1, 2, 3])
  }

  func testIdenticalInputProducesNoChangesAndLineEndingOnlyInputStaysUnchanged() throws {
    let same = DiffFile(path: "Example.txt", contents: "one\ntwo\n")
    let identical = try PreparationEngine.prepare(.files(old: same, new: same))
    XCTAssertEqual(identical.files.first?.status, .unchanged)
    XCTAssertTrue(identical.files.first?.hunks.isEmpty == true)

    let crlf = DiffFile(path: "Example.txt", contents: "one\r\ntwo\r\n")
    let lf = DiffFile(path: "Example.txt", contents: "one\ntwo\n")
    let lineEndingOnly = try PreparationEngine.prepare(.files(old: crlf, new: lf))
    XCTAssertEqual(lineEndingOnly.files.first?.status, .unchanged)
    XCTAssertTrue(lineEndingOnly.files.first?.hunks.isEmpty == true)

    let missingFinalNewline = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Example.txt", contents: "one\n"),
        new: DiffFile(path: "Example.txt", contents: "one")
      )
    )
    XCTAssertEqual(missingFinalNewline.files.first?.status, .modified)
    XCTAssertTrue(missingFinalNewline.files.first?.hunks.isEmpty == true)
    XCTAssertTrue(
      PresentationModel.unifiedDocument(for: missingFinalNewline, context: .expanded)
        .rows.contains { $0.text == "No newline at end of file" }
    )

    let renamed = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "README.md", contents: "same\n"),
        new: DiffFile(path: "GUIDE.md", contents: "same\n")
      )
    )
    XCTAssertEqual(renamed.files.first?.status, .modified)
  }

  func testUnchangedPresentationShowsTheNoChangesStateWithoutSourceRows() throws {
    let contents = (1...2_000).map { "line \($0)" }.joined(separator: "\n") + "\n"
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Example.txt", contents: contents),
        new: DiffFile(path: "Example.txt", contents: contents)
      )
    )
    let unified = PresentationModel.unifiedDocument(for: prepared, context: .expanded)
    let split = PresentationModel.sideBySideDocuments(for: prepared, context: .expanded)

    XCTAssertEqual(unified.rows.map(\.kind), [.fileHeader, .message])
    XCTAssertEqual(unified.rows.last?.text, "No changes")
    XCTAssertEqual(split.old.rows.map(\.kind), [.fileHeader, .message])
    XCTAssertEqual(split.new.rows.map(\.kind), [.fileHeader, .message])
    XCTAssertTrue(split.old.rows.allSatisfy { !$0.copyable })
    XCTAssertTrue(split.new.rows.allSatisfy { !$0.copyable })
  }

  func testInvalidEmptyComparisonAndOneSidedFiles() throws {
    XCTAssertThrowsError(try PreparationEngine.prepare(.files(old: nil, new: nil))) { error in
      XCTAssertEqual((error as? DiffError)?.kind, .invalidInput)
    }
    let added = try PreparationEngine.prepare(
      .files(old: nil, new: DiffFile(path: "new.txt", contents: "new\n"))
    )
    XCTAssertEqual(added.files.first?.status, .added)
    XCTAssertEqual(added.files.first?.allRows.map(\.kind), [.addition])

    let deleted = try PreparationEngine.prepare(
      .files(old: DiffFile(path: "old.txt", contents: "old\n"), new: nil)
    )
    XCTAssertEqual(deleted.files.first?.status, .deleted)
    XCTAssertEqual(deleted.files.first?.allRows.map(\.kind), [.deletion])
  }

  func testPatchParserHandlesHunksCountsPathsMetadataAndBinaryEntries() throws {
    let patch = """
      diff --git a/Sources/Example File.swift b/Sources/Example File.swift
      index 123..456 100644
      --- a/Sources/Example File.swift\t2026-08-12 10:00:00
      +++ b/Sources/Example File.swift\t2026-08-12 10:00:01
      @@ -1,2 +1,2 @@ func value()
       let value = "👋"
      -return old
      +return new
      \\ No newline at end of file
      diff --git a/image.png b/image.png
      Binary files a/image.png and b/image.png differ
      """
    let prepared = try PreparationEngine.prepare(.unifiedPatch(patch))
    XCTAssertEqual(prepared.files.count, 2)
    XCTAssertEqual(prepared.files[0].newPath, "Sources/Example File.swift")
    XCTAssertEqual(prepared.files[0].hunks.first?.heading, "func value()")
    XCTAssertEqual(prepared.files[0].allRows.map(\.kind), [.context, .deletion, .addition])
    XCTAssertEqual(prepared.files[0].allRows.map(\.oldLine), [1, 2, nil])
    XCTAssertEqual(prepared.files[0].allRows.map(\.newLine), [1, nil, 2])
    XCTAssertEqual(prepared.files[1].status, .binary)
    XCTAssertEqual(
      prepared.files[1].metadata.last, "Binary files a/image.png and b/image.png differ")

    let binaryPayload = try PreparationEngine.prepare(
      .unifiedPatch(try fixture("git-binary-payload.patch"))
    )
    XCTAssertEqual(binaryPayload.files.first?.status, .binary)
    XCTAssertTrue(binaryPayload.files.first?.metadata.contains("+ABCD") == true)
  }

  func testCheckedInFixturesProduceSemanticRowsAndFileStatuses() throws {
    let basic = try fixture("basic.patch")
    let prepared = try PreparationEngine.prepare(.unifiedPatch(basic))
    XCTAssertEqual(prepared.files.count, 1)
    XCTAssertEqual(prepared.files[0].oldPath, "Sources/Example.swift")
    XCTAssertEqual(prepared.files[0].newPath, "Sources/Example.swift")
    XCTAssertEqual(prepared.files[0].hunks.count, 1)
    XCTAssertEqual(prepared.files[0].allRows.map(\.kind), [.context, .deletion, .addition])
    XCTAssertEqual(prepared.files[0].allRows.map(\.oldLine), [1, 2, nil])
    XCTAssertEqual(prepared.files[0].allRows.map(\.newLine), [1, nil, 2])
    XCTAssertEqual(
      prepared.files[0].allRows.map(\.text),
      [
        "import Foundation", "let value = 1", "let value = 2",
      ])

    let quoted = try PreparationEngine.prepare(.unifiedPatch(try fixture("quoted-path.patch")))
    XCTAssertEqual(quoted.files.first?.oldPath, "folder/old file.swift")
    XCTAssertEqual(quoted.files.first?.newPath, "folder/new file.swift")

    let addedAndDeleted = try PreparationEngine.prepare(
      .unifiedPatch(try fixture("added-deleted.patch"))
    )
    XCTAssertEqual(addedAndDeleted.files.map(\.status), [.added, .deleted])

    let binaryAndText = try PreparationEngine.prepare(
      .unifiedPatch(try fixture("binary-text.patch"))
    )
    XCTAssertEqual(binaryAndText.files.map(\.status), [.binary, .modified])
    let binaryDocument = PresentationModel.unifiedDocument(
      for: binaryAndText,
      context: .expanded
    )
    XCTAssertTrue(binaryDocument.rows.contains { $0.text == "Binary diff is not rendered" })
    XCTAssertTrue(binaryDocument.rows.contains { $0.text == "new" })

    let addedDeleted = try PreparationEngine.prepare(
      .unifiedPatch(try fixture("multi-file.patch"))
    )
    XCTAssertEqual(addedDeleted.files.count, 2)
    XCTAssertEqual(addedDeleted.files[0].newPath, "GUIDE.md")
    XCTAssertEqual(
      addedDeleted.files[0].metadata,
      ["similarity index 90%", "rename from README.md", "rename to GUIDE.md"])

    let multiHunkCopy = try PreparationEngine.prepare(
      .unifiedPatch(try fixture("multi-hunk-copy.patch"))
    )
    XCTAssertEqual(multiHunkCopy.files.count, 1)
    XCTAssertEqual(multiHunkCopy.files[0].status, .modified)
    XCTAssertEqual(
      multiHunkCopy.files[0].metadata,
      [
        "old mode 100644", "new mode 100755", "similarity index 80%",
        "copy from Original.swift", "copy to Copy.swift",
      ])
    XCTAssertEqual(multiHunkCopy.files[0].hunks.count, 2)
    XCTAssertEqual(
      multiHunkCopy.files[0].allRows.map(\.kind),
      [.deletion, .addition, .context, .deletion, .addition]
    )
    XCTAssertEqual(
      multiHunkCopy.files[0].allRows.compactMap(\.oldLine),
      [1, 10, 11]
    )
    XCTAssertEqual(
      multiHunkCopy.files[0].allRows.compactMap(\.newLine),
      [1, 10, 11]
    )

    let renameOnly = try PreparationEngine.prepare(
      .unifiedPatch(try fixture("rename-only.patch"))
    )
    XCTAssertEqual(renameOnly.files[0].status, .modified)
    XCTAssertTrue(renameOnly.files[0].hunks.isEmpty)
    XCTAssertEqual(renameOnly.files[0].oldPath, "README.md")
    XCTAssertEqual(renameOnly.files[0].newPath, "GUIDE.md")
    let renameDocument = PresentationModel.unifiedDocument(for: renameOnly, context: .expanded)
    XCTAssertTrue(renameDocument.rows.contains { $0.text == "rename from README.md" })
    XCTAssertFalse(renameDocument.rows.contains { $0.text == "No changes" })
    let renameSplit = PresentationModel.sideBySideDocuments(for: renameOnly, context: .expanded)
    XCTAssertTrue(renameSplit.old.rows.contains { $0.text == "rename from README.md" })
    XCTAssertTrue(renameSplit.new.rows.contains { $0.text == "rename to GUIDE.md" })

    let emptyHunk = try PreparationEngine.prepare(
      .unifiedPatch(try fixture("empty-hunk.patch"))
    )
    XCTAssertEqual(emptyHunk.files.first?.status, .unchanged)

    let combining = try PreparationEngine.prepare(
      .unifiedPatch(try fixture("combining.patch"))
    )
    XCTAssertEqual(
      combining.files[0].allRows.map(\.text),
      [
        "let accent = \"é\"", "family 👩‍💻", "family 🧑‍💻",
      ])
    XCTAssertEqual(combining.files[0].allRows[1].inlineSpans.first?.substring, "👩‍💻")
    XCTAssertEqual(combining.files[0].allRows[2].inlineSpans.first?.substring, "🧑‍💻")

    let contextOnlyHunk = try PreparationEngine.prepare(
      .unifiedPatch(
        "--- a/context.txt\n+++ b/context.txt\n@@ -1 +1 @@\n same\n"
      )
    )
    XCTAssertEqual(contextOnlyHunk.files.first?.status, .unchanged)

    let noFinalNewline = try PreparationEngine.prepare(
      .unifiedPatch(try fixture("no-final-newline.patch"))
    )
    XCTAssertFalse(noFinalNewline.files[0].oldFinalNewline)
    XCTAssertFalse(noFinalNewline.files[0].newFinalNewline)
    XCTAssertTrue(noFinalNewline.files[0].hasNoFinalNewlineMarker)
    let noFinalUnified = PresentationModel.unifiedDocument(
      for: noFinalNewline,
      context: .expanded
    )
    XCTAssertTrue(noFinalUnified.rows.contains { $0.text == "No newline at end of file" })
    let noFinalSplit = PresentationModel.sideBySideDocuments(
      for: noFinalNewline,
      context: .expanded
    )
    XCTAssertTrue(noFinalSplit.old.rows.contains { $0.text == "No newline at end of file" })
    XCTAssertTrue(noFinalSplit.new.rows.contains { $0.text == "No newline at end of file" })

    let crlf = try PreparationEngine.prepare(.unifiedPatch(try fixture("crlf.patch")))
    XCTAssertEqual(crlf.files[0].allRows.map(\.kind), [.context, .deletion, .addition])
    let crlfPatch = "--- a/file.txt\r\n+++ b/file.txt\r\n@@ -1 +1 @@\r\n-old\r\n+new\r\n"
    let parsedCRLF = try PreparationEngine.prepare(.unifiedPatch(crlfPatch))
    XCTAssertEqual(parsedCRLF.files[0].allRows.map(\.text), ["old", "new"])
    let byteCRLFData = try fixtureData("crlf-byte.patch")
    XCTAssertTrue(
      zip(byteCRLFData, byteCRLFData.dropFirst()).contains { $0 == 13 && $1 == 10 }
    )
    let parsedByteCRLF = try PreparationEngine.prepare(
      .unifiedPatch(
        try XCTUnwrap(String(data: byteCRLFData, encoding: .utf8))
      )
    )
    XCTAssertEqual(parsedByteCRLF.files[0].allRows.map(\.text), ["old", "new"])

    let unicode = try PreparationEngine.prepare(.unifiedPatch(try fixture("unicode.patch")))
    XCTAssertEqual(
      unicode.files[0].allRows.map(\.text),
      [
        "let family = \"👩‍💻\"", "let family = \"🧑‍💻\"",
      ])
    XCTAssertEqual(unicode.files[0].allRows[0].inlineSpans.first?.substring, "👩‍💻")
    XCTAssertEqual(unicode.files[0].allRows[1].inlineSpans.first?.substring, "🧑‍💻")

    let oldFixture = try fixture("old-new-old.txt")
    let newFixture = try fixture("old-new-new.txt")
    let oldNew = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Example.swift", contents: oldFixture),
        new: DiffFile(path: "Example.swift", contents: newFixture)
      )
    )
    XCTAssertEqual(oldNew.files.first?.status, .modified)
    XCTAssertEqual(oldNew.files.first?.allRows.compactMap(\.oldLine), [1, 2, 3])
    XCTAssertEqual(oldNew.files.first?.allRows.compactMap(\.newLine), [1, 2, 3])
  }

  func testReviewedBasicSemanticOracleMatchesTheCheckedInExpectation() throws {
    let expected = try JSONDecoder().decode(
      ExpectedSemanticOracle.self,
      from: Data(fixture("basic.expected.json").utf8)
    )
    let prepared = try PreparationEngine.prepare(.unifiedPatch(fixture("basic.patch")))
    guard let file = prepared.files.first else { return XCTFail("A file was expected") }
    XCTAssertEqual(prepared.files.count, expected.files)
    XCTAssertEqual(file.oldPath, expected.oldPath)
    XCTAssertEqual(file.newPath, expected.newPath)
    XCTAssertEqual(file.hunks.count, expected.hunks)
    let actualRows = file.allRows.map {
      ExpectedSemanticOracle.Row(
        kind: $0.kind.rawValue,
        oldLine: $0.oldLine,
        newLine: $0.newLine,
        text: $0.text
      )
    }
    XCTAssertEqual(actualRows, expected.rows)
  }

  func testOldNewCoverageIncludesRequiredEmptyRepeatedDistantAndUnicodeCases() throws {
    let cases: [(String, String)] = [
      ("", "added\n"),
      ("deleted\n", ""),
      ("a\nb\n", "a\nx\nb\n"),
      ("a\nx\nb\n", "a\nb\n"),
      ("same\nsame\n", "same\nchanged\nsame\n"),
      (
        (1...40).map { "line \($0)" }.joined(separator: "\n") + "\n",
        (1...40).map { $0 == 5 || $0 == 35 ? "changed \($0)" : "line \($0)" }
          .joined(separator: "\n") + "\n"
      ),
      ("one\r\ntwo\r\n", "one\ntwo\n"),
      ("one\ntwo\n", "one\ntwo"),
      ("\tvalue\n", "  value\n"),
      (
        "long value \(String(repeating: "x", count: 300))\n",
        "long value \(String(repeating: "y", count: 300))\n"
      ),
      ("family 👩‍💻 and e\u{301}\n", "family 🧑‍💻 and e\u{301}\n"),
    ]

    for (oldContents, newContents) in cases {
      let prepared = try PreparationEngine.prepare(
        .files(
          old: DiffFile(path: "Example.txt", contents: oldContents),
          new: DiffFile(path: "Example.txt", contents: newContents)
        )
      )
      guard let file = prepared.files.first else { return XCTFail("A file was expected") }
      XCTAssertEqual(
        reconstruct(file, side: .old),
        try InputNormalizer.normalize(oldContents).reconstructed
      )
      XCTAssertEqual(
        reconstruct(file, side: .new),
        try InputNormalizer.normalize(newContents).reconstructed
      )
      XCTAssertEqual(file.oldSource, try InputNormalizer.normalize(oldContents).reconstructed)
      XCTAssertEqual(file.newSource, try InputNormalizer.normalize(newContents).reconstructed)
      XCTAssertTrue(monotonic(file.allRows.compactMap(\.oldLine)))
      XCTAssertTrue(monotonic(file.allRows.compactMap(\.newLine)))
    }
  }

  func testReplacementPairingUsesSimilarityAndLeavesUnrelatedLinesUnpaired() throws {
    let old = DiffFile(
      path: "Example.swift",
      contents: "prefix\nreturn old\nremove one\nsuffix\n"
    )
    let new = DiffFile(
      path: "Example.swift",
      contents: "prefix\nreturn new\nadd two\nsuffix\n"
    )
    let prepared = try PreparationEngine.prepare(.files(old: old, new: new))
    guard let rows = prepared.files.first?.allRows else { return XCTFail("Rows expected") }
    let deletions = rows.filter { $0.kind == .deletion }
    let additions = rows.filter { $0.kind == .addition }
    XCTAssertEqual(deletions.count, 2)
    XCTAssertEqual(additions.count, 2)
    XCTAssertEqual(deletions[0].pairedRowID, additions[0].id)
    XCTAssertNil(deletions[1].pairedRowID)
    XCTAssertNil(additions[1].pairedRowID)
    XCTAssertEqual(try ReplacementPairer.matches(old: ["one"], new: ["two"]).count, 0)

    let split = PresentationModel.sideBySideDocuments(
      for: prepared,
      context: .expanded
    )
    let alignedRows = zip(split.old.rows, split.new.rows).map { ($0.text, $1.text) }
    XCTAssertTrue(alignedRows.contains { $0 == ("return old", "return new") })
    XCTAssertTrue(alignedRows.contains { $0 == ("remove one", "") })
    XCTAssertTrue(alignedRows.contains { $0 == ("", "add two") })
  }

  func testCheckedInRejectedFixturesPreserveStructuredErrorLocations() throws {
    for name in ["malformed-count.patch", "malformed-prefix.patch"] {
      XCTAssertThrowsError(try PreparationEngine.prepare(.unifiedPatch(try fixture(name)))) { error in
        XCTAssertEqual((error as? DiffError)?.kind, .malformedPatch)
        XCTAssertNotNil((error as? DiffError)?.line)
      }
    }
    XCTAssertThrowsError(
      try PreparationEngine.prepare(.unifiedPatch(try fixture("combined.patch")))
    ) { error in
      XCTAssertEqual((error as? DiffError)?.kind, .unsupportedPatch)
      XCTAssertEqual((error as? DiffError)?.line, 1)
    }
  }

  func testPatchParserRejectsMalformedCountsAndCombinedHunksWithStructuredErrors() {
    let malformed = """
      --- a/file.txt
      +++ b/file.txt
      @@ -1,2 +1,1 @@
       only one
      """
    XCTAssertThrowsError(try PreparationEngine.prepare(.unifiedPatch(malformed))) { error in
      let diffError = error as? DiffError
      XCTAssertEqual(diffError?.kind, .malformedPatch)
      XCTAssertNotNil(diffError?.line)
    }

    let combined = """
      --- a/file.txt
      +++ b/file.txt
      @@@ -1,1 -1,1 +1,1 @@@
      """
    XCTAssertThrowsError(try PreparationEngine.prepare(.unifiedPatch(combined))) { error in
      XCTAssertEqual((error as? DiffError)?.kind, .unsupportedPatch)
      XCTAssertEqual((error as? DiffError)?.line, 3)
    }

    let emptyRange = """
      --- a/file.txt
      +++ b/file.txt
      @@ - +1 @@
      """
    XCTAssertThrowsError(try PreparationEngine.prepare(.unifiedPatch(emptyRange))) { error in
      XCTAssertEqual((error as? DiffError)?.kind, .malformedPatch)
      XCTAssertEqual((error as? DiffError)?.line, 3)
    }

    let emptyHeader = """
      ---
      +++ b/file.txt
      """
    XCTAssertThrowsError(try PreparationEngine.prepare(.unifiedPatch(emptyHeader))) { error in
      XCTAssertEqual((error as? DiffError)?.kind, .malformedPatch)
      XCTAssertEqual((error as? DiffError)?.line, 1)
    }
  }

  func testPatchParserHandlesGitOctalPathsOmittedCountsAndEmptyHunks() throws {
    let patch = #"""
      diff --git "a/na\303\244me.swift" "b/na\303\244me.swift"
      --- "a/na\303\244me.swift"	2026-08-12 10:00:00
      +++ "b/na\303\244me.swift"	2026-08-12 10:00:01
      @@ -1 +1 @@
      -old
      +new
      @@ -3 +3 @@ heading
      -old third
      +new third
      diff --git a/empty.txt b/empty.txt
      --- /dev/null
      +++ b/empty.txt
      @@ -0,0 +0,0 @@
      """#
    let prepared = try PreparationEngine.prepare(.unifiedPatch(patch))
    XCTAssertEqual(prepared.files.count, 2)
    XCTAssertEqual(prepared.files[0].oldPath, "naäme.swift")
    XCTAssertEqual(prepared.files[0].newPath, "naäme.swift")
    XCTAssertEqual(prepared.files[0].hunks.count, 2)
    XCTAssertEqual(prepared.files[0].hunks[0].oldCount, 1)
    XCTAssertEqual(prepared.files[1].status, .added)
    XCTAssertTrue(prepared.files[1].hunks.first?.rows.isEmpty == true)

    let unified = PresentationModel.unifiedDocument(
      for: prepared,
      context: .expanded
    )
    XCTAssertTrue(unified.rows.contains { $0.text == "No changes" })
  }

  func testPatchParserRejectsHunksOutsideCheckedLineLimits() {
    let patch = """
      --- a/file.txt
      +++ b/file.txt
      @@ -1,1000001 +1,0 @@
      """
    XCTAssertThrowsError(try PreparationEngine.prepare(.unifiedPatch(patch))) { error in
      let diffError = error as? DiffError
      XCTAssertEqual(diffError?.kind, .resourceLimit)
      XCTAssertEqual(diffError?.line, 3)
    }
  }

  func testInlineRangesAreUnicodeSafeAndVisibleOnBothSides() throws {
    let spans = try InlineDiffer.spans(old: "hello 👩‍💻 e\u{301}", new: "hello 🧑‍💻 e\u{301}")
    XCTAssertEqual(spans.old.count, 1)
    XCTAssertEqual(spans.new.count, 1)
    XCTAssertEqual(spans.old[0].substring, "👩‍💻")
    XCTAssertEqual(spans.new[0].substring, "🧑‍💻")
    XCTAssertEqual(spans.old[0].range.length, spans.old[0].substring.utf16.count)
    XCTAssertEqual(spans.new[0].range.length, spans.new[0].substring.utf16.count)

    let whitespace = try InlineDiffer.spans(old: "let value = 1", new: "let  value = 1")
    XCTAssertFalse(whitespace.old.isEmpty)
    XCTAssertFalse(whitespace.new.isEmpty)

    let groupedWord = try InlineDiffer.spans(old: "let value = 1", new: "let values = 1")
    XCTAssertEqual(groupedWord.old.map(\.substring), ["value"])
    XCTAssertEqual(groupedWord.new.map(\.substring), ["values"])

    let insertionOnly = try InlineDiffer.spans(old: "let value", new: "let new value")
    XCTAssertFalse(insertionOnly.old.isEmpty)
    XCTAssertFalse(insertionOnly.new.isEmpty)
    let deletionOnly = try InlineDiffer.spans(old: "let old value", new: "let value")
    XCTAssertFalse(deletionOnly.old.isEmpty)
    XCTAssertFalse(deletionOnly.new.isEmpty)

    let emptyOld = try InlineDiffer.spans(old: "", new: String(repeating: "x", count: 10_000))
    XCTAssertTrue(emptyOld.old.isEmpty)
    XCTAssertEqual(emptyOld.new.map(\.substring), [String(repeating: "x", count: 10_000)])

    let oversized = String(repeating: "x ", count: 130_000)
    let oversizedNew = oversized.replacingOccurrences(of: "x", with: "y")
    let guarded = try InlineDiffer.spans(old: oversized, new: oversizedNew)
    XCTAssertEqual(guarded.old.map(\.substring), [oversized])
    XCTAssertEqual(guarded.new.map(\.substring), [oversizedNew])
  }

  func testLanguageDetectionAndTokenRangesCoverEveryPublicLanguage() {
    for language in DiffLanguage.allCases {
      let line: String
      switch language {
      case .swift, .objectiveC, .c, .cpp: line = "let value = 42 // comment"
      case .javascript, .typescript: line = "const value = 42 // comment"
      case .json: line = "\"value\": 42"
      case .yaml: line = "value: 42"
      case .xml: line = "<value>42</value>"
      case .markdown: line = "# heading"
      case .python: line = "value = 42 # comment"
      case .shell: line = "value=42 # comment"
      case .plainText: line = "plain text"
      }
      let tokens = SyntaxTokenizer.tokenize(line, language: language)
      var previousEnd = 0
      for token in tokens {
        XCTAssertGreaterThanOrEqual(token.range.location, previousEnd)
        XCTAssertLessThanOrEqual(token.range.end, line.utf16.count)
        previousEnd = token.range.end
      }
    }
    XCTAssertEqual(
      LanguageDetector.detect(explicit: .swift, newPath: "x.json", oldPath: nil, lines: []), .swift)
    XCTAssertEqual(
      LanguageDetector.detect(explicit: nil, newPath: "x.ts", oldPath: nil, lines: []), .typescript)
    XCTAssertEqual(
      LanguageDetector.detect(explicit: nil, newPath: nil, oldPath: "Headers/Value.h", lines: []),
      .objectiveC
    )
    XCTAssertEqual(
      LanguageDetector.detect(explicit: nil, newPath: "Sources/Value.mm", oldPath: nil, lines: []),
      .objectiveC
    )
    XCTAssertEqual(
      LanguageDetector.detect(explicit: nil, newPath: "Info.plist", oldPath: nil, lines: []),
      .xml
    )
    XCTAssertEqual(
      LanguageDetector.detect(
        explicit: nil, newPath: nil, oldPath: nil, lines: ["#!/usr/bin/env python3"]), .python)
    XCTAssertEqual(
      LanguageDetector.detect(
        explicit: nil, newPath: nil, oldPath: nil, lines: ["#!/usr/bin/fish"]), .plainText)
    XCTAssertEqual(
      LanguageDetector.detect(
        explicit: nil, newPath: nil, oldPath: nil, lines: ["#!/usr/bin/env bash -e"]), .shell)
    XCTAssertEqual(
      LanguageDetector.detect(explicit: nil, newPath: nil, oldPath: nil, lines: ["{\"value\": 1}"]),
      .json)
    XCTAssertEqual(
      LanguageDetector.detect(explicit: nil, newPath: nil, oldPath: nil, lines: ["{ value: 1 }"]),
      .plainText)
    XCTAssertEqual(
      LanguageDetector.detect(
        explicit: nil, newPath: nil, oldPath: nil, lines: ["let value = <other > 1"]
      ),
      .plainText
    )

    XCTAssertTrue(
      SyntaxTokenizer.tokenize("{\"value\": 42}", language: .json)
        .contains(where: { $0.kind == .property })
    )
    XCTAssertTrue(
      SyntaxTokenizer.tokenize("<value id=\"1\">42</value>", language: .xml)
        .contains(where: { $0.kind == .type })
    )
    XCTAssertTrue(
      SyntaxTokenizer.tokenize("# Heading `code`", language: .markdown)
        .contains(where: { $0.kind == .directive })
    )
    XCTAssertFalse(SyntaxTokenizer.tokenize("{\"value\":", language: .json).isEmpty)
    XCTAssertFalse(SyntaxTokenizer.tokenize("{\"value\": \"]\"", language: .json).isEmpty)
    XCTAssertTrue(SyntaxTokenizer.tokenize("{\"value\": 42]", language: .json).isEmpty)
    XCTAssertTrue(SyntaxTokenizer.tokenize("\"unterminated", language: .json).isEmpty)
    XCTAssertTrue(SyntaxTokenizer.tokenize("<value", language: .xml).isEmpty)
  }

  func testRenderDocumentMappingPreservesSelectionAcrossFoldPresentationChanges() throws {
    let old = DiffFile(
      path: "Example.swift",
      contents: (1...30).map { "line \($0)" }.joined(separator: "\n") + "\n"
    )
    let new = DiffFile(
      path: "Example.swift",
      contents: (1...30).map { $0 == 15 ? "changed 15" : "line \($0)" }
        .joined(separator: "\n") + "\n"
    )
    let prepared = try PreparationEngine.prepare(.files(old: old, new: new))
    let expanded = PresentationModel.unifiedDocument(for: prepared, context: .expanded)
    let collapsed = PresentationModel.unifiedDocument(
      for: prepared,
      context: .collapsible(leading: 2, trailing: 2, minimumHiddenLines: 4)
    )
    guard let selected = expanded.rows.first(where: { $0.text == "changed 15" }) else {
      return XCTFail("The changed row should be present")
    }
    let mapped = RenderDocumentMapping.mapRange(
      selected.range,
      from: expanded.rows,
      to: collapsed.rows
    )
    XCTAssertEqual(mapped?.length, selected.range.length)
    XCTAssertEqual(
      mapped.map {
        (collapsed.text as NSString).substring(
          with: NSRange(location: $0.location, length: $0.length))
      },
      "changed 15"
    )
  }

  func testAutomaticLayoutUsesTheMacSideBySideDefault() {
    XCTAssertEqual(DiffLayout.automatic.resolved, .sideBySide)
    XCTAssertEqual(DiffLayout.unified.resolved, .unified)
    XCTAssertEqual(DiffLayout.sideBySide.resolved, .sideBySide)
  }

  func testFoldingPreservesPreparedRowsAndUsesTheConfiguredThreshold() throws {
    let old = DiffFile(
      path: "Example.swift",
      contents: (1...20).map { "line \($0)" }.joined(separator: "\n") + "\n"
    )
    let new = DiffFile(
      path: "Example.swift",
      contents: (1...20).map { $0 == 10 ? "changed \($0)" : "line \($0)" }.joined(separator: "\n")
        + "\n"
    )
    let prepared = try PreparationEngine.prepare(.files(old: old, new: new))
    guard let file = prepared.files.first else { return XCTFail("A file was expected") }
    let folded = PresentationModel.visibleRows(
      for: file,
      context: .collapsible(leading: 2, trailing: 2, minimumHiddenLines: 4)
    )
    XCTAssertTrue(folded.contains(where: { $0.kind == .fold }))
    XCTAssertEqual(
      folded.filter { $0.kind != .fold }.filter(\.copyable).count,
      6
    )
    XCTAssertEqual(
      PresentationModel.visibleRows(for: file, context: .expanded).count,
      file.allRows.count
    )
    guard let fold = folded.first(where: { $0.kind == .fold }) else {
      return XCTFail("A fold row was expected")
    }
    guard case let .collapsed(hiddenCount) = fold.foldPresentation else {
      return XCTFail("The initial fold should expose collapsed presentation metadata")
    }
    let partiallyExpanded = PresentationModel.visibleRows(
      for: file,
      context: .collapsible(leading: 2, trailing: 2, minimumHiddenLines: 4),
      expandedFoldLineCounts: [fold.id: 2]
    )
    guard let partialFold = partiallyExpanded.first(where: { $0.id == fold.id }) else {
      return XCTFail("The partially expanded fold should remain addressable")
    }
    guard case let .partiallyExpanded(visibleCount, remainingCount) = partialFold.foldPresentation
    else {
      return XCTFail("The fold should expose partial expansion metadata")
    }
    XCTAssertEqual(visibleCount, 2)
    XCTAssertEqual(remainingCount, hiddenCount - 2)
    XCTAssertEqual(partialFold.text, "\(hiddenCount - 2) unchanged lines")

    let expanded = PresentationModel.visibleRows(
      for: file,
      context: .collapsible(leading: 2, trailing: 2, minimumHiddenLines: 4),
      expandedFoldIDs: [fold.id]
    )
    XCTAssertTrue(expanded.contains(where: { $0.id == fold.id && $0.text.hasPrefix("Collapse") }))
    XCTAssertTrue(
      expanded.contains {
        guard case .expanded = $0.foldPresentation else { return false }
        return $0.id == fold.id
      }
    )
    XCTAssertLessThan(
      expanded.filter { $0.kind != .fold }.count,
      file.allRows.count
    )
    let fullyExpanded = PresentationModel.visibleRows(
      for: file,
      context: .collapsible(leading: 2, trailing: 2, minimumHiddenLines: 4),
      expandedFoldIDs: Set(folded.filter { $0.kind == .fold }.map(\.id))
    )
    XCTAssertEqual(
      fullyExpanded.filter { $0.kind != .fold }.count,
      file.allRows.count
    )
    XCTAssertTrue(fullyExpanded.contains(where: { $0.text.hasPrefix("Collapse") }))
  }

  func testCopyProjectionExcludesNonSourceRowsAndKeepsSideContent() throws {
    let old = DiffFile(path: "file.txt", contents: "old\ncontext\n")
    let new = DiffFile(path: "file.txt", contents: "new\ncontext\n")
    let prepared = try PreparationEngine.prepare(.files(old: old, new: new))
    guard let rows = prepared.files.first?.allRows else { return XCTFail("Rows expected") }
    XCTAssertEqual(CopyProjection.source(from: rows, side: .old), "old\ncontext")
    XCTAssertEqual(CopyProjection.source(from: rows, side: .new), "new\ncontext")
  }

  func testRenderCopyProjectionPreservesSelectedBlankSourceRows() throws {
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "file.txt", contents: "one\n\nthree\n"),
        new: DiffFile(path: "file.txt", contents: "one\n\nfour\n")
      )
    )
    let document = PresentationModel.unifiedDocument(for: prepared, context: .expanded)
    guard let first = document.rows.first(where: { $0.text == "one" }),
      let last = document.rows.first(where: { $0.text == "four" })
    else {
      return XCTFail("The source rows were expected")
    }

    XCTAssertEqual(
      RenderCopyProjection.source(
        from: document,
        selection: UTF16Range(
          location: first.range.location,
          length: last.range.end - first.range.location
        )
      ),
      "one\n\nthree\nfour"
    )

    let trailingBlankPrepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "file.txt", contents: "one\n\n"),
        new: DiffFile(path: "file.txt", contents: "two\n\n")
      )
    )
    let trailingBlankDocument = PresentationModel.unifiedDocument(
      for: trailingBlankPrepared,
      context: .expanded
    )
    guard let changed = trailingBlankDocument.rows.first(where: { $0.text == "two" }) else {
      return XCTFail("The changed source row was expected")
    }
    XCTAssertEqual(
      RenderCopyProjection.source(
        from: trailingBlankDocument,
        selection: UTF16Range(
          location: changed.range.location,
          length: trailingBlankDocument.text.utf16Length - changed.range.location
        )
      ),
      "two\n"
    )
  }

  func testSplitRenderDocumentsCopyOnlyTheirSourceSide() throws {
    let oldContents = (1...30).map { "old \($0)" }.joined(separator: "\n") + "\n"
    let newContents =
      (1...30).map { $0 == 15 ? "new 15" : "old \($0)" }
      .joined(separator: "\n") + "\n"
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "file.txt", contents: oldContents),
        new: DiffFile(path: "file.txt", contents: newContents)
      )
    )
    let documents = PresentationModel.sideBySideDocuments(for: prepared, context: .expanded)
    XCTAssertEqual(
      documents.old.rows.filter(\.copyable).map(\.text).joined(separator: "\n") + "\n",
      oldContents
    )
    XCTAssertEqual(
      documents.new.rows.filter(\.copyable).map(\.text).joined(separator: "\n") + "\n",
      newContents
    )
    let foldedDocuments = PresentationModel.sideBySideDocuments(
      for: prepared,
      context: .collapsible()
    )
    XCTAssertTrue(foldedDocuments.old.rows.contains { $0.kind == .fold })
    XCTAssertFalse(foldedDocuments.old.rows.contains { $0.kind == .fold && $0.copyable })
  }

  func testSplitLeadingPlaceholdersReserveDistinctLogicalRows() throws {
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "file.txt", contents: "old\n"),
        new: DiffFile(path: "file.txt", contents: "new\nold\n")
      )
    )
    let documents = PresentationModel.sideBySideDocuments(for: prepared, context: .expanded)
    XCTAssertEqual(documents.old.rows.count, documents.new.rows.count)
    guard let placeholderIndex = documents.old.rows.firstIndex(where: { $0.kind == .placeholder })
    else {
      return XCTFail("A leading old-side placeholder was expected")
    }
    let placeholder = documents.old.rows[placeholderIndex]
    let following = documents.old.rows[placeholderIndex + 1]
    XCTAssertEqual(placeholder.range.length, 0)
    XCTAssertGreaterThan(following.range.location, placeholder.range.location)
    XCTAssertEqual(
      (documents.old.text as NSString).substring(
        with: NSRange(
          location: following.range.location,
          length: following.range.length
        )),
      following.text
    )
  }

  func testLineDiffMatchesReferenceCostAndReconstructsForDeterministicSeeds() throws {
    var seed: UInt64 = 0x5EED_1234
    for _ in 0..<500 {
      let old = randomLines(seed: &seed)
      let new = randomLines(seed: &seed)
      let operations = try LineDiffer.operations(old: old, new: new)
      XCTAssertEqual(editCost(operations), referenceEditCost(old: old, new: new))
      XCTAssertEqual(reconstruct(operations, old: old, new: new), new)
    }

    let old = (0..<1_500).map { "old-\($0)" }
    let new = (0..<1_500).map { "new-\($0)" }
    let fallback = try LineDiffer.operations(old: old, new: new)
    XCTAssertEqual(fallback.count, old.count + new.count)
    XCTAssertEqual(reconstruct(fallback, old: old, new: new), new)
  }

  func testPreparationCancellationAndTokenCacheRemainBounded() async throws {
    let input = DiffInput.files(
      old: DiffFile(contents: "old\n"),
      new: DiffFile(contents: "new\n")
    )
    let task = Task { try await DiffDocument.prepare(from: input) }
    task.cancel()
    do {
      _ = try await task.value
      XCTFail("Cancelled preparation should not return a document")
    } catch is CancellationError {
      // Expected cancellation path.
    }

    let cache = SyntaxTokenCache(ceiling: 64)
    _ = await cache.tokens(for: "let value = 1", language: .swift)
    _ = await cache.tokens(for: "let value = 2", language: .swift)
    let cacheCost = await cache.cost
    XCTAssertLessThanOrEqual(cacheCost, 64)

    let preparedCache = PreparedDocumentCache()
    let first = try PreparationEngine.prepare(
      .files(old: nil, new: DiffFile(contents: String(repeating: "a", count: 5 * 1024 * 1024)))
    )
    let second = try PreparationEngine.prepare(
      .files(old: nil, new: DiffFile(contents: String(repeating: "b", count: 5 * 1024 * 1024)))
    )
    await preparedCache.insert(first, for: "first")
    await preparedCache.insert(second, for: "second")
    let preparedCacheCost = await preparedCache.currentCost
    let preparedCacheEntryCount = await preparedCache.entryCount
    let cachedSecond = await preparedCache.value(for: "second")
    XCTAssertLessThanOrEqual(preparedCacheCost, 8 * 1024 * 1024)
    XCTAssertLessThanOrEqual(preparedCacheEntryCount, 1)
    XCTAssertEqual(cachedSecond, second)

    await preparedCache.clearNonVisible()
    let clearedPreparedCost = await preparedCache.currentCost
    let clearedPreparedEntryCount = await preparedCache.entryCount
    XCTAssertEqual(clearedPreparedCost, 0)
    XCTAssertEqual(clearedPreparedEntryCount, 0)
  }

  func testSyntaxTokenCacheEvictsLeastRecentlyUsedEntries() async {
    let cache = SyntaxTokenCache(ceiling: 34)

    _ = await cache.tokens(for: "a", language: .swift)
    _ = await cache.tokens(for: "b", language: .swift)
    _ = await cache.tokens(for: "a", language: .swift)
    _ = await cache.tokens(for: "c", language: .swift)

    let containsA = await cache.contains("a", language: .swift)
    let containsB = await cache.contains("b", language: .swift)
    let containsC = await cache.contains("c", language: .swift)
    let cacheCost = await cache.cost
    XCTAssertTrue(containsA)
    XCTAssertFalse(containsB)
    XCTAssertTrue(containsC)
    XCTAssertLessThanOrEqual(cacheCost, 34)

    await cache.clearNonVisible()
    let containsAfterClear = await cache.contains("a", language: .swift)
    let clearedCost = await cache.cost
    XCTAssertFalse(containsAfterClear)
    XCTAssertEqual(clearedCost, 0)
  }

  func testReplacementAndInlineMatchingObserveCancellation() async {
    let replacementTask = Task.detached(priority: .utility) { () throws -> Int in
      while !Task.isCancelled {
        await Task.yield()
      }
      return try ReplacementPairer.matches(
        old: ["return old"],
        new: ["return new"]
      ).count
    }
    replacementTask.cancel()
    do {
      _ = try await replacementTask.value
      XCTFail("Cancelled replacement matching should stop before producing pairs")
    } catch is CancellationError {
      // Expected cancellation path.
    } catch {
      XCTFail("Unexpected replacement cancellation error: \(error)")
    }

    let inlineTask = Task.detached(priority: .utility) { () throws -> Int in
      while !Task.isCancelled {
        await Task.yield()
      }
      return try InlineDiffer.spans(old: "return old", new: "return new").old.count
    }
    inlineTask.cancel()
    do {
      _ = try await inlineTask.value
      XCTFail("Cancelled inline matching should stop before producing spans")
    } catch is CancellationError {
      // Expected cancellation path.
    } catch {
      XCTFail("Unexpected inline cancellation error: \(error)")
    }
  }

  func testRenderDocumentConstructionObservesCancellation() async throws {
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "old.swift", contents: "let old = 1\n"),
        new: DiffFile(path: "new.swift", contents: "let new = 2\n")
      )
    )
    let renderTask = Task.detached { () throws -> DiffRenderDocuments in
      try DiffRenderDocuments.makeCancellable(
        from: prepared,
        context: .expanded,
        expandedFoldIDs: []
      )
    }
    renderTask.cancel()

    do {
      _ = try await renderTask.value
      XCTFail("Cancelled render construction should not produce documents")
    } catch is CancellationError {
      // Expected cancellation path.
    }
  }

  func testRevisionLedgerRejectsStaleResults() {
    var ledger = RevisionLedger()
    let firstRevision = ledger.advance()
    let latestRevision = ledger.advance()

    XCTAssertFalse(ledger.isCurrent(firstRevision))
    XCTAssertTrue(ledger.isCurrent(latestRevision))
  }
}

private struct ExpectedSemanticOracle: Decodable {
  struct Row: Decodable, Equatable {
    let kind: String
    let oldLine: Int?
    let newLine: Int?
    let text: String
  }

  let files: Int
  let oldPath: String
  let newPath: String
  let hunks: Int
  let rows: [Row]
}

private func fixture(_ name: String) throws -> String {
  try XCTUnwrap(String(data: try fixtureData(name), encoding: .utf8))
}

private func fixtureData(_ name: String) throws -> Data {
  guard let url = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures")
  else {
    throw XCTSkip("Missing checked-in fixture \(name)")
  }
  return try Data(contentsOf: url)
}

private func randomLines(seed: inout UInt64) -> [String] {
  seed = seed &* 2_862_933_555_777_941_757 &+ 1
  let count = Int(seed % 31)
  return (0..<count).map { _ in
    seed = seed &* 2_862_933_555_777_941_757 &+ 1
    return ["a", "b", "c", "d"][Int(seed % 4)]
  }
}

private func editCost(_ operations: [DiffOperation]) -> Int {
  operations.reduce(into: 0) { cost, operation in
    if case .equal = operation { return }
    cost += 1
  }
}

private func referenceEditCost(old: [String], new: [String]) -> Int {
  var distances = Array(repeating: Array(repeating: 0, count: new.count + 1), count: old.count + 1)
  if !old.isEmpty {
    for row in stride(from: old.count - 1, through: 0, by: -1) {
      distances[row][new.count] = old.count - row
    }
  }
  if !new.isEmpty {
    for column in stride(from: new.count - 1, through: 0, by: -1) {
      distances[old.count][column] = new.count - column
    }
  }
  if !old.isEmpty, !new.isEmpty {
    for row in stride(from: old.count - 1, through: 0, by: -1) {
      for column in stride(from: new.count - 1, through: 0, by: -1) {
        distances[row][column] =
          old[row] == new[column]
          ? distances[row + 1][column + 1]
          : min(distances[row + 1][column] + 1, distances[row][column + 1] + 1)
      }
    }
  }
  return distances[0][0]
}

private func reconstruct(
  _ operations: [DiffOperation],
  old: [String],
  new: [String]
) -> [String] {
  operations.compactMap { operation in
    switch operation {
    case let .equal(_, newIndex), let .insert(newIndex): return new[newIndex]
    case .delete: return nil
    }
  }
}

private func reconstruct(_ file: PreparedFileDiff, side: DiffSide) -> String {
  let rows = file.allRows.compactMap { row -> String? in
    switch (side, row.kind) {
    case (.old, .context), (.old, .deletion): return row.text
    case (.new, .context), (.new, .addition): return row.text
    default: return nil
    }
  }
  let body = rows.joined(separator: "\n")
  let hasFinalNewline = side == .old ? file.oldFinalNewline : file.newFinalNewline
  return rows.isEmpty ? "" : (hasFinalNewline ? body + "\n" : body)
}

private func monotonic(_ values: [Int]) -> Bool {
  zip(values, values.dropFirst()).allSatisfy { $0 <= $1 }
}
