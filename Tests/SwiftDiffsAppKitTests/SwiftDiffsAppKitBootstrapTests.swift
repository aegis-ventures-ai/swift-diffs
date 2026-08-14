import AppKit
import XCTest

@testable import SwiftDiffs

@MainActor
final class SwiftDiffsAppKitBootstrapTests: XCTestCase {
  func testAppKitHostBundleIsConfigured() {
    XCTAssertEqual(
      Bundle(for: Self.self).bundleURL.pathExtension,
      "xctest"
    )
  }

  func testAppKitRendererUsesTextKit2AndMapsRowsToTextRanges() throws {
    let old = DiffFile(path: "Example.swift", contents: "let value = 1\n")
    let new = DiffFile(path: "Example.swift", contents: "let value = 2\n")
    let prepared = try PreparationEngine.prepare(.files(old: old, new: new))
    let renderDocument = PresentationModel.unifiedDocument(
      for: prepared,
      context: .expanded
    )
    let view = AppKitDiffTextView(pane: .new)
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
    view.apply(renderDocument: renderDocument, language: .swift)
    view.layoutSubtreeIfNeeded()

    XCTAssertNotNil(view.textLayoutManager)
    XCTAssertNotNil(view.textContentStorage)
    XCTAssertTrue(view.textLayoutManager?.textViewportLayoutController.delegate === view)
    XCTAssertEqual(view.textContentStorage?.attributedString?.string, renderDocument.text)
    XCTAssertFalse(view.isContinuousSpellCheckingEnabled)
    XCTAssertFalse(view.isGrammarCheckingEnabled)
    XCTAssertFalse(view.isAutomaticQuoteSubstitutionEnabled)
    XCTAssertFalse(view.isAutomaticDashSubstitutionEnabled)
    XCTAssertFalse(view.isAutomaticTextReplacementEnabled)
    XCTAssertFalse(view.isAutomaticSpellingCorrectionEnabled)
    XCTAssertGreaterThan(view.gutterFrameForTesting.width, 0)
    XCTAssertGreaterThan(view.gutterFrameForTesting.height, 0)
    XCTAssertLessThanOrEqual(view.gutterFrameForTesting.width, 64)
    for row in renderDocument.rows {
      let range = NSRange(location: row.range.location, length: row.range.length)
      XCTAssertLessThanOrEqual(NSMaxRange(range), (renderDocument.text as NSString).length)
      XCTAssertEqual((renderDocument.text as NSString).substring(with: range), row.text)
    }
  }

  func testAppKitGutterUsesTheSourceFontAndLineMetrics() throws {
    let patch = [
      "diff --git a/Sources/Example.swift b/Sources/Example.swift",
      "index 1111111..2222222 100644",
      "--- a/Sources/Example.swift",
      "+++ b/Sources/Example.swift",
      "@@ -1,3 +1,3 @@",
      " import Foundation",
      " ",
      "-let greeting = \"Hello\"",
      "+let greeting = \"Hello, Swift\"",
    ].joined(separator: "\n") + "\n"
    let prepared = try PreparationEngine.prepare(.unifiedPatch(patch))
    let renderDocument = PresentationModel.unifiedDocument(
      for: prepared,
      context: .expanded
    )
    let view = AppKitDiffTextView(pane: .new)
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
    view.apply(renderDocument: renderDocument, language: .swift)
    view.layoutSubtreeIfNeeded()

    let sourceFont = try XCTUnwrap(
      view.textContentStorage?.attributedString?.attribute(
        .font,
        at: 0,
        effectiveRange: nil
      ) as? NSFont
    )
    let gutterFont = try XCTUnwrap(view.gutterFontForTesting)

    XCTAssertEqual(gutterFont.fontName, sourceFont.fontName)
    XCTAssertEqual(gutterFont.pointSize, sourceFont.pointSize, accuracy: 0.001)
    XCTAssertEqual(gutterFont.ascender, sourceFont.ascender, accuracy: 0.001)
    XCTAssertEqual(gutterFont.descender, sourceFont.descender, accuracy: 0.001)
    XCTAssertEqual(gutterFont.leading, sourceFont.leading, accuracy: 0.001)
    XCTAssertEqual(gutterFont.capHeight, sourceFont.capHeight, accuracy: 0.001)

    let contentStorage = try XCTUnwrap(view.textContentStorage)
    let layoutManager = try XCTUnwrap(view.textLayoutManager)
    let documentStart = contentStorage.documentRange.location
    let gutterLineHeight = try XCTUnwrap(view.gutterLineHeightForTesting)
    let gutterBaselineOffset = try XCTUnwrap(view.gutterBaselineOffsetForTesting)
    let gutterBaselineAdjustment = try XCTUnwrap(view.gutterBaselineAdjustmentForTesting)
    let sourceBaselineAdjustment = ceil(sourceFont.ascender - sourceFont.capHeight)
    XCTAssertEqual(gutterBaselineAdjustment, sourceBaselineAdjustment, accuracy: 0.001)
    var sourceMetrics: [
      (index: Int, frame: CGRect, lineHeight: CGFloat, baselineOffset: CGFloat)
    ] = []
    let baselines = renderDocument.rows.enumerated().compactMap { index, row -> CGFloat? in
      guard let start = contentStorage.location(
        documentStart,
        offsetBy: row.range.location
      ), let end = contentStorage.location(
        documentStart,
        offsetBy: NSMaxRange(NSRange(location: row.range.location, length: row.range.length))
      ), let textRange = NSTextRange(location: start, end: end) else {
        return nil
      }
      layoutManager.ensureLayout(for: textRange)
      var baseline: CGFloat?
      layoutManager.enumerateTextSegments(in: textRange, type: .standard, options: []) { _, frame, value, _ in
        sourceMetrics.append(
          (index: index, frame: frame, lineHeight: frame.height, baselineOffset: value)
        )
        baseline = value
        return false
      }
      return baseline
    }
    XCTAssertEqual(baselines.count, renderDocument.rows.count)
    for metric in sourceMetrics {
      XCTAssertEqual(metric.lineHeight, gutterLineHeight, accuracy: 0.001)
      XCTAssertEqual(metric.baselineOffset, gutterBaselineOffset, accuracy: 0.001)
      let sourceBaseline =
        view.textContainerOrigin.y + metric.frame.minY + metric.baselineOffset - metric.frame.height
        + sourceBaselineAdjustment
      XCTAssertEqual(
        try XCTUnwrap(view.gutterBaselineForTesting(rowIndex: metric.index)),
        sourceBaseline,
        accuracy: 0.001
      )
    }
  }

  func testAppKitCopyUsesTheNativePasteboardWithoutHeadersOrMarkers() throws {
    let old = DiffFile(path: "Example.swift", contents: "let value = 1\n")
    let new = DiffFile(path: "Example.swift", contents: "let value = 2\n")
    let prepared = try PreparationEngine.prepare(.files(old: old, new: new))
    let renderDocument = PresentationModel.unifiedDocument(for: prepared, context: .expanded)
    let view = AppKitDiffTextView(pane: .new)
    view.apply(renderDocument: renderDocument, language: .swift)
    guard let row = renderDocument.rows.first(where: { $0.copyable && $0.kind == .addition }) else {
      return XCTFail("An addition row was expected")
    }
    let selectedRange = NSRange(location: row.range.location, length: row.range.length)
    view.setSelectedRange(selectedRange)
    XCTAssertEqual(view.string, renderDocument.text)
    XCTAssertEqual(view.selectedRange(), selectedRange)
    view.copy(nil)

    XCTAssertEqual(NSPasteboard.general.string(forType: .string), "let value = 2")
  }

  func testAppKitSplitDocumentsKeepCorrespondingRowCountsAndPlaceholders() throws {
    let old = DiffFile(path: "Example.swift", contents: "one\ntwo\n")
    let new = DiffFile(path: "Example.swift", contents: "one\ntwo\nthree\n")
    let prepared = try PreparationEngine.prepare(.files(old: old, new: new))
    let documents = PresentationModel.sideBySideDocuments(for: prepared, context: .expanded)

    XCTAssertEqual(documents.old.rows.count, documents.new.rows.count)
    XCTAssertTrue(documents.old.rows.contains(where: { $0.kind == .placeholder }))
    XCTAssertFalse(documents.new.rows.contains(where: { $0.kind == .placeholder }))
  }

  func testAppKitGuttersPreferThePaneLineNumberForSharedContextRows() throws {
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Example.txt", contents: "one\ntwo\n"),
        new: DiffFile(path: "Example.txt", contents: "inserted\none\ntwo\n")
      )
    )
    let documents = PresentationModel.sideBySideDocuments(for: prepared, context: .expanded)
    guard let oldContext = documents.old.rows.first(where: { $0.text == "one" }),
      let newContext = documents.new.rows.first(where: { $0.text == "one" })
    else {
      return XCTFail("The shared context row was expected in both panes")
    }

    XCTAssertEqual(
      GutterPresentation.lineNumber(for: oldContext, pane: .old, sideBySide: true),
      1
    )
    XCTAssertEqual(
      GutterPresentation.lineNumber(for: newContext, pane: .new, sideBySide: true),
      2
    )
    guard let newAddition = documents.new.rows.first(where: { $0.kind == .addition }),
      let oldPlaceholder = documents.old.rows.first(where: { $0.kind == .placeholder })
    else {
      return XCTFail("An unpaired addition and placeholder were expected")
    }
    XCTAssertNil(
      GutterPresentation.lineNumber(for: newAddition, pane: .old, sideBySide: true)
    )
    XCTAssertEqual(
      GutterPresentation.lineNumber(for: newAddition, pane: .new, sideBySide: true),
      newAddition.newLine
    )
    XCTAssertNil(
      GutterPresentation.lineNumber(for: oldPlaceholder, pane: .old, sideBySide: true)
    )
  }

  func testAppKitAccessibilityLabelsExposeAvailableSourceLineNumbers() throws {
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Example.txt", contents: "one\ntwo\n"),
        new: DiffFile(path: "Example.txt", contents: "one\ninserted\ntwo\n")
      )
    )
    let renderDocument = PresentationModel.unifiedDocument(for: prepared, context: .expanded)
    let view = AppKitDiffTextView(pane: .new)
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
    view.apply(renderDocument: renderDocument, language: .plainText)

    let elements = try XCTUnwrap(view.accessibilityChildren())
      .compactMap { $0 as? NSAccessibilityElement }
    for row in renderDocument.rows where row.copyable {
      let identifier = "swift-diffs-row-\(row.id)"
      let element = try XCTUnwrap(
        elements.first(where: { $0.accessibilityIdentifier() == identifier })
      )
      let label = try XCTUnwrap(element.accessibilityLabel())
      if let oldLine = row.oldLine {
        XCTAssertTrue(label.contains("old line \(oldLine)"))
      }
      if let newLine = row.newLine {
        XCTAssertTrue(label.contains("new line \(newLine)"))
      }
    }
  }

  func testAppKitAdaptiveLayoutMapsSelectionAcrossRepresentations() throws {
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Example.swift", contents: "let value = 1\n"),
        new: DiffFile(path: "Example.swift", contents: "let value = 2\n")
      )
    )
    let renderDocuments = DiffRenderDocuments.make(
      from: prepared,
      context: .expanded,
      expandedFoldIDs: []
    )
    let container = AppKitAdaptiveDiffContainerView(onFoldToggle: { _, _ in })
    container.frame = NSRect(x: 0, y: 0, width: 600, height: 300)
    container.apply(
      unifiedDocument: renderDocuments.unified,
      sideBySideDocuments: (old: renderDocuments.old, new: renderDocuments.new),
      language: .swift,
      sideBySide: false
    )
    guard let unifiedRow = renderDocuments.unified.rows.first(where: { $0.text == "let value = 2" })
    else {
      return XCTFail("The changed new row was expected")
    }
    container.activeTextView.setSelectedRange(
      NSRange(location: unifiedRow.range.location, length: unifiedRow.range.length)
    )

    container.apply(
      unifiedDocument: renderDocuments.unified,
      sideBySideDocuments: (old: renderDocuments.old, new: renderDocuments.new),
      language: .swift,
      sideBySide: true
    )
    XCTAssertTrue(container.activeTextView.string.contains("let value = 2"))
    let splitSelection = container.activeTextView.selectedRange()
    XCTAssertEqual(
      (container.activeTextView.string as NSString).substring(with: splitSelection),
      "let value = 2"
    )

    container.apply(
      unifiedDocument: renderDocuments.unified,
      sideBySideDocuments: (old: renderDocuments.old, new: renderDocuments.new),
      language: .swift,
      sideBySide: false
    )
    let unifiedSelection = container.activeTextView.selectedRange()
    XCTAssertEqual(
      (container.activeTextView.string as NSString).substring(with: unifiedSelection),
      "let value = 2"
    )
  }

  func testAppKitViewportTokenizationIsBoundedToTheVisibleWindow() throws {
    let lineCount = 240
    let old = DiffFile(
      path: "Large.swift",
      contents: (1...lineCount).map { "let value\($0) = \($0)" }.joined(separator: "\n") + "\n"
    )
    let new = DiffFile(
      path: "Large.swift",
      contents: (1...lineCount).map {
        $0 == 120 ? "let value\($0) = 1200" : "let value\($0) = \($0)"
      }
      .joined(separator: "\n") + "\n"
    )
    let prepared = try PreparationEngine.prepare(.files(old: old, new: new))
    let renderDocument = PresentationModel.unifiedDocument(for: prepared, context: .expanded)
    let view = AppKitDiffTextView(pane: .new)
    let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 500, height: 300))
    scrollView.documentView = view
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
    view.apply(renderDocument: renderDocument, language: .swift)

    XCTAssertGreaterThan(view.tokenizationRequestCount, 0)
    XCTAssertLessThan(view.lastTokenizationRowIDs.count, renderDocument.rows.count)
    XCTAssertFalse(view.isEditable)
    XCTAssertTrue(view.isSelectable)
  }

  func testAppKitGutterExpandsForLargeLineNumbersWithoutRetokenizingOnReapply() throws {
    let contents = (1...1_000).map { "let value\($0) = \($0)" }.joined(separator: "\n") + "\n"
    let prepared = try PreparationEngine.prepare(
      .files(old: nil, new: DiffFile(path: "Large.swift", contents: contents))
    )
    let renderDocument = PresentationModel.unifiedDocument(for: prepared, context: .expanded)
    let view = AppKitDiffTextView(pane: .new)
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
    view.apply(renderDocument: renderDocument, language: .swift)
    let tokenizationRequests = view.tokenizationRequestCount

    XCTAssertGreaterThan(view.textContainerInset.width, 56)

    guard let selectedRow = renderDocument.rows.first(where: { $0.copyable }) else {
      return XCTFail("A source row was expected")
    }
    let selectedRange = NSRange(
      location: selectedRow.range.location,
      length: selectedRow.range.length
    )
    view.setSelectedRange(selectedRange)

    view.apply(renderDocument: renderDocument, language: .swift)
    XCTAssertEqual(view.tokenizationRequestCount, tokenizationRequests)
    XCTAssertEqual(view.selectedRange(), selectedRange)
  }

  func testAppKitSplitPanesLockVerticalScrollButKeepHorizontalOffsetsIndependent() throws {
    let suffix = String(repeating: "x", count: 300)
    let oldContents =
      (1...240).map { "let value\($0) = \($0) \(suffix)" }
      .joined(separator: "\n") + "\n"
    let newContents =
      (1...240).map {
        $0 == 120 ? "let value\($0) = 1200 \(suffix)" : "let value\($0) = \($0) \(suffix)"
      }.joined(separator: "\n") + "\n"
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Large.swift", contents: oldContents),
        new: DiffFile(path: "Large.swift", contents: newContents)
      )
    )
    let documents = PresentationModel.sideBySideDocuments(for: prepared, context: .expanded)
    let split = AppKitSplitContainerView(onFoldToggle: { _, _ in })
    split.frame = NSRect(x: 0, y: 0, width: 800, height: 300)
    split.apply(documents: documents, language: .swift)
    split.layout()

    let oldScrollView = try XCTUnwrap(split.oldTextView.enclosingScrollView)
    let newScrollView = try XCTUnwrap(split.newTextView.enclosingScrollView)
    XCTAssertEqual(oldScrollView.verticalScrollElasticity, .none)
    XCTAssertEqual(oldScrollView.horizontalScrollElasticity, .none)
    XCTAssertEqual(newScrollView.verticalScrollElasticity, .none)
    XCTAssertEqual(newScrollView.horizontalScrollElasticity, .none)

    guard let oldClipView = split.oldTextView.enclosingScrollView?.contentView,
      let newClipView = split.newTextView.enclosingScrollView?.contentView
    else {
      return XCTFail("Split scroll views were not configured")
    }
    oldClipView.scroll(to: NSPoint(x: 0, y: 120))

    XCTAssertEqual(newClipView.bounds.origin.y, oldClipView.bounds.origin.y)

    newClipView.scroll(to: NSPoint(x: 80, y: 220))
    XCTAssertEqual(oldClipView.bounds.origin.y, newClipView.bounds.origin.y)
    XCTAssertEqual(oldClipView.bounds.origin.x, 0)
    XCTAssertEqual(newClipView.bounds.origin.x, 80)

    for step in 0..<12 {
      let y = CGFloat(120 + step * 17)
      if step.isMultiple(of: 2) {
        oldClipView.scroll(to: NSPoint(x: oldClipView.bounds.origin.x, y: y))
        XCTAssertEqual(newClipView.bounds.origin.y, oldClipView.bounds.origin.y)
      } else {
        newClipView.scroll(to: NSPoint(x: newClipView.bounds.origin.x, y: y))
        XCTAssertEqual(oldClipView.bounds.origin.y, newClipView.bounds.origin.y)
      }
    }
    XCTAssertEqual(oldClipView.bounds.origin.x, 0)
    XCTAssertEqual(newClipView.bounds.origin.x, 80)
  }

  func testAppKitAccessibilityExposesFoldActionsAndHidesPlaceholders() throws {
    let oldContents = (1...80).map { "line-\($0)" }.joined(separator: "\n") + "\n"
    let newContents =
      (1...80).map { $0 == 40 ? "line-40-updated" : "line-\($0)" }
      .joined(separator: "\n") + "\n"
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Example.txt", contents: oldContents),
        new: DiffFile(path: "Example.txt", contents: newContents)
      )
    )
    let renderDocument = PresentationModel.unifiedDocument(
      for: prepared,
      context: .collapsible(leading: 1, trailing: 1, minimumHiddenLines: 2)
    )
    var pressedFold: (id: String, action: FoldAction)?
    let foldCallback: (String, FoldAction) -> Void = { id, action in
      pressedFold = (id: id, action: action)
    }
    let view = AppKitDiffTextView(pane: .new, onFoldToggle: foldCallback)
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
    view.apply(renderDocument: renderDocument, language: .plainText)

    let children = view.accessibilityChildren() ?? []
    XCTAssertEqual(
      children.count,
      renderDocument.rows.filter { $0.kind != .placeholder }.count
    )
    XCTAssertFalse(view.accessibilityValue()?.contains("placeholder") == true)
    if #available(macOS 26.0, *) {
      XCTAssertEqual(
        children.compactMap { $0 as? NSAccessibilityElement }
          .filter { $0.accessibilityRole() == .headingRole }
          .count,
        renderDocument.rows.filter { $0.kind == .fileHeader || $0.kind == .hunkHeader }.count
      )
    }
    guard
      let fold = children.compactMap({ $0 as? NSAccessibilityElement })
        .first(where: { $0.accessibilityRole() == .button })
    else {
      return XCTFail("A fold accessibility element was expected")
    }
    XCTAssertTrue(fold.accessibilityIdentifier()?.hasPrefix("swift-diffs-row-fold-") == true)
    XCTAssertTrue(fold.isAccessibilityEnabled())
    XCTAssertEqual(
      fold.accessibilityCustomActions()?.map(\.name),
      ["Expand", "Expand 20 lines"]
    )
    XCTAssertTrue(fold.accessibilityPerformPress())
    XCTAssertEqual(
      pressedFold?.id,
      renderDocument.rows.first(where: { $0.kind == .fold })?.id
    )
    XCTAssertEqual(pressedFold?.action, .toggle)
  }

  func testAppKitKeyboardActivatesTheSelectedFoldRow() throws {
    let oldContents = (1...80).map { "line-\($0)" }.joined(separator: "\n") + "\n"
    let newContents =
      (1...80).map { $0 == 40 ? "line-40-updated" : "line-\($0)" }
      .joined(separator: "\n") + "\n"
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Example.txt", contents: oldContents),
        new: DiffFile(path: "Example.txt", contents: newContents)
      )
    )
    let renderDocument = PresentationModel.unifiedDocument(
      for: prepared,
      context: .collapsible(leading: 1, trailing: 1, minimumHiddenLines: 2)
    )
    var pressedFold: (id: String, action: FoldAction)?
    let view = AppKitDiffTextView(
      pane: .new,
      onFoldToggle: { id, action in
        pressedFold = (id: id, action: action)
      }
    )
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
    view.apply(renderDocument: renderDocument, language: .plainText)

    guard let foldRow = renderDocument.rows.first(where: { $0.kind == .fold }),
      let event = NSEvent.keyEvent(
        with: .keyDown,
        location: .zero,
        modifierFlags: [],
        timestamp: 0,
        windowNumber: 0,
        context: nil,
        characters: " ",
        charactersIgnoringModifiers: " ",
        isARepeat: false,
        keyCode: 49
      )
    else {
      return XCTFail("A fold row and Space key event were expected")
    }

    view.setSelectedRange(NSRange(location: foldRow.range.location, length: foldRow.range.length))
    view.keyDown(with: event)

    XCTAssertEqual(pressedFold?.id, foldRow.id)
    XCTAssertEqual(pressedFold?.action, .toggle)
  }

  func testAppKitAccessibilityPaletteAddsNonColorInlineCuesWithoutRetokenizing() throws {
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Example.swift", contents: "let value = 1\n"),
        new: DiffFile(path: "Example.swift", contents: "let value = 2\n")
      )
    )
    let renderDocument = PresentationModel.unifiedDocument(for: prepared, context: .expanded)
    let view = AppKitDiffTextView(pane: .new)
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
    view.apply(renderDocument: renderDocument, language: .swift)
    let tokenizationRequests = view.tokenizationRequestCount

    view.applyAccessibilityOptionsForTesting(
      RendererAccessibilityOptions(
        highContrast: true,
        differentiateWithoutColor: true,
        reduceMotion: true
      )
    )

    XCTAssertEqual(view.tokenizationRequestCount, tokenizationRequests)
    guard
      let deletion = renderDocument.rows.first(where: {
        $0.kind == .deletion && $0.inlineSpans.contains { $0.range.length > 0 }
      }),
      let addition = renderDocument.rows.first(where: {
        $0.kind == .addition && $0.inlineSpans.contains { $0.range.length > 0 }
      })
    else {
      return XCTFail("A paired inline replacement was expected")
    }
    let deletionSpan = deletion.inlineSpans.first { $0.range.length > 0 }!
    let additionSpan = addition.inlineSpans.first { $0.range.length > 0 }!
    let deletionStyle =
      view.textStorage?.attribute(
        .strikethroughStyle,
        at: deletion.range.location + deletionSpan.range.location,
        effectiveRange: nil
      ) as? NSNumber
    let additionStyle =
      view.textStorage?.attribute(
        .underlineStyle,
        at: addition.range.location + additionSpan.range.location,
        effectiveRange: nil
      ) as? NSNumber
    XCTAssertEqual(deletionStyle?.intValue, NSUnderlineStyle.single.rawValue)
    XCTAssertEqual(additionStyle?.intValue, NSUnderlineStyle.single.rawValue)
  }

  func testAppKitReplacingDocumentsCancelsStaleVisibleTokenization() async throws {
    let firstContents =
      (1...240).map { "let firstValue\($0) = \($0)" }
      .joined(separator: "\n") + "\n"
    let secondContents =
      (1...8).map { "let secondValue\($0) = \($0 * 2)" }
      .joined(separator: "\n") + "\n"
    let firstPrepared = try PreparationEngine.prepare(
      .files(old: nil, new: DiffFile(path: "First.swift", contents: firstContents))
    )
    let secondPrepared = try PreparationEngine.prepare(
      .files(old: nil, new: DiffFile(path: "Second.swift", contents: secondContents))
    )
    let firstDocument = PresentationModel.unifiedDocument(
      for: firstPrepared,
      context: .expanded
    )
    let secondDocument = PresentationModel.unifiedDocument(
      for: secondPrepared,
      context: .expanded
    )
    let view = AppKitDiffTextView(pane: .new)
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)
    let secondIDs = Set(secondDocument.rows.map(\.id))

    view.apply(renderDocument: firstDocument, language: .swift)
    await Task.yield()
    view.apply(renderDocument: secondDocument, language: .swift)
    for _ in 0..<100 {
      await Task.yield()
      if !view.lastTokenizationRowIDs.isEmpty,
        view.lastTokenizationRowIDs.allSatisfy(secondIDs.contains) {
        break
      }
    }

    XCTAssertEqual(view.renderDocument, secondDocument)
    XCTAssertTrue(view.lastTokenizationRowIDs.allSatisfy(secondIDs.contains))
    XCTAssertEqual(view.string, secondDocument.text)
  }

  func testAppKitRepeatedLargeReplacementLeavesOnlyTheLatestDocumentVisible() async throws {
    let documents = try (0..<6).map { index -> RenderDocument in
      let lineCount = index == 5 ? 12 : 240 + index * 24
      let contents =
        (1...lineCount)
        .map { "let replacement\(index)_value\($0) = \($0)" }
        .joined(separator: "\n") + "\n"
      let prepared = try PreparationEngine.prepare(
        .files(old: nil, new: DiffFile(path: "Replacement\(index).swift", contents: contents))
      )
      return PresentationModel.unifiedDocument(for: prepared, context: .expanded)
    }
    let view = AppKitDiffTextView(pane: .new)
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 300)

    for document in documents {
      view.apply(renderDocument: document, language: .swift)
      await Task.yield()
    }

    let finalDocument = try XCTUnwrap(documents.last)
    let finalIDs = Set(finalDocument.rows.map(\.id))
    for _ in 0..<100 {
      await Task.yield()
      if view.lastTokenizationRowIDs.allSatisfy(finalIDs.contains) {
        break
      }
    }

    XCTAssertEqual(view.renderDocument, finalDocument)
    XCTAssertEqual(view.string, finalDocument.text)
    XCTAssertTrue(view.lastTokenizationRowIDs.allSatisfy(finalIDs.contains))
  }

  func testAppKitFoldLayoutAndAppearanceChangesDuringTokenizationKeepLatestDocumentVisible()
    async throws {
    let oldContents = (1...120).map { "line-\($0)" }.joined(separator: "\n") + "\n"
    let newContents =
      (1...120).map {
        $0 == 60 ? "line-60-updated" : "line-\($0)"
      }.joined(separator: "\n") + "\n"
    let prepared = try PreparationEngine.prepare(
      .files(
        old: DiffFile(path: "Fold.swift", contents: oldContents),
        new: DiffFile(path: "Fold.swift", contents: newContents)
      )
    )
    let collapsedDocument = PresentationModel.unifiedDocument(
      for: prepared,
      context: .collapsible(leading: 1, trailing: 1, minimumHiddenLines: 2)
    )
    let expandedDocument = PresentationModel.unifiedDocument(
      for: prepared,
      context: .expanded
    )
    XCTAssertLessThan(collapsedDocument.rows.count, expandedDocument.rows.count)

    let view = AppKitDiffTextView(pane: .new)
    view.frame = NSRect(x: 0, y: 0, width: 500, height: 240)
    view.apply(renderDocument: collapsedDocument, language: .plainText)
    await Task.yield()

    view.applyAccessibilityOptionsForTesting(
      RendererAccessibilityOptions(
        highContrast: true,
        differentiateWithoutColor: true,
        reduceMotion: true
      )
    )
    view.frame = NSRect(x: 0, y: 0, width: 720, height: 160)
    view.layoutSubtreeIfNeeded()
    view.apply(renderDocument: expandedDocument, language: .plainText)
    await Task.yield()
    view.applyAccessibilityOptionsForTesting(.normal)

    let finalIDs = Set(expandedDocument.rows.map(\.id))
    for _ in 0..<100 {
      await Task.yield()
      if !view.lastTokenizationRowIDs.isEmpty,
        view.lastTokenizationRowIDs.allSatisfy(finalIDs.contains) {
        break
      }
    }

    XCTAssertEqual(view.renderDocument, expandedDocument)
    XCTAssertEqual(view.string, expandedDocument.text)
    XCTAssertFalse(view.lastTokenizationRowIDs.isEmpty)
    XCTAssertTrue(view.lastTokenizationRowIDs.allSatisfy(finalIDs.contains))
  }

}
