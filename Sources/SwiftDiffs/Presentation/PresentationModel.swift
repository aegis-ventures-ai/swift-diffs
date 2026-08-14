import Foundation

internal struct DiffRenderDocuments: Sendable {
  let unified: RenderDocument
  let old: RenderDocument
  let new: RenderDocument

  static func make(
    from diff: PreparedDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String>,
    expandedFoldLineCounts: [String: Int] = [:]
  ) -> Self {
    let unified = PresentationModel.unifiedDocument(
      for: diff,
      context: context,
      expandedFoldIDs: expandedFoldIDs,
      expandedFoldLineCounts: expandedFoldLineCounts
    )
    let split = PresentationModel.sideBySideDocuments(
      for: diff,
      context: context,
      expandedFoldIDs: expandedFoldIDs,
      expandedFoldLineCounts: expandedFoldLineCounts
    )
    return Self(unified: unified, old: split.old, new: split.new)
  }

  static func makeCancellable(
    from diff: PreparedDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String>,
    expandedFoldLineCounts: [String: Int] = [:]
  ) throws -> Self {
    let unified = try PresentationModel.unifiedDocumentCancellable(
      for: diff,
      context: context,
      expandedFoldIDs: expandedFoldIDs,
      expandedFoldLineCounts: expandedFoldLineCounts
    )
    let split = try PresentationModel.sideBySideDocumentsCancellable(
      for: diff,
      context: context,
      expandedFoldIDs: expandedFoldIDs,
      expandedFoldLineCounts: expandedFoldLineCounts
    )
    try Task.checkCancellation()
    return Self(unified: unified, old: split.old, new: split.new)
  }
}

internal struct PresentationModel {
  static func unifiedDocumentCancellable(
    for diff: PreparedDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String> = [],
    expandedFoldLineCounts: [String: Int] = [:]
  ) throws -> RenderDocument {
    var builder = RenderDocumentBuilder()
    for file in diff.files {
      try Task.checkCancellation()
      append(
        unified: unifiedDocument(
          for: file,
          context: context,
          expandedFoldIDs: expandedFoldIDs,
          expandedFoldLineCounts: expandedFoldLineCounts,
          shouldCancel: { Task.isCancelled }
        ),
        to: &builder,
        shouldCancel: { Task.isCancelled }
      )
      try Task.checkCancellation()
    }
    try Task.checkCancellation()
    return builder.document()
  }

  static func sideBySideDocumentsCancellable(
    for diff: PreparedDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String> = [],
    expandedFoldLineCounts: [String: Int] = [:]
  ) throws -> (old: RenderDocument, new: RenderDocument) {
    var oldBuilder = RenderDocumentBuilder()
    var newBuilder = RenderDocumentBuilder()
    for file in diff.files {
      try Task.checkCancellation()
      let documents = sideBySideDocuments(
        for: file,
        context: context,
        expandedFoldIDs: expandedFoldIDs,
        expandedFoldLineCounts: expandedFoldLineCounts,
        shouldCancel: { Task.isCancelled }
      )
      append(unified: documents.old, to: &oldBuilder, shouldCancel: { Task.isCancelled })
      append(unified: documents.new, to: &newBuilder, shouldCancel: { Task.isCancelled })
      try Task.checkCancellation()
    }
    try Task.checkCancellation()
    return (oldBuilder.document(), newBuilder.document())
  }

  static func unifiedDocument(
    for diff: PreparedDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String> = [],
    expandedFoldLineCounts: [String: Int] = [:]
  ) -> RenderDocument {
    var builder = RenderDocumentBuilder()
    for file in diff.files {
      append(
        unified: unifiedDocument(
          for: file,
          context: context,
          expandedFoldIDs: expandedFoldIDs,
          expandedFoldLineCounts: expandedFoldLineCounts
        ),
        to: &builder
      )
    }
    return builder.document()
  }

  static func sideBySideDocuments(
    for diff: PreparedDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String> = [],
    expandedFoldLineCounts: [String: Int] = [:]
  ) -> (old: RenderDocument, new: RenderDocument) {
    var oldBuilder = RenderDocumentBuilder()
    var newBuilder = RenderDocumentBuilder()
    for file in diff.files {
      let documents = sideBySideDocuments(
        for: file,
        context: context,
        expandedFoldIDs: expandedFoldIDs,
        expandedFoldLineCounts: expandedFoldLineCounts
      )
      append(unified: documents.old, to: &oldBuilder)
      append(unified: documents.new, to: &newBuilder)
    }
    return (oldBuilder.document(), newBuilder.document())
  }

  static func visibleRows(
    for file: PreparedFileDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String> = [],
    expandedFoldLineCounts: [String: Int] = [:]
  ) -> [PreparedRow] {
    visibleRows(
      for: file,
      context: context,
      expandedFoldIDs: expandedFoldIDs,
      expandedFoldLineCounts: expandedFoldLineCounts,
      shouldCancel: { false }
    )
  }

  private static func visibleRows(
    for file: PreparedFileDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String>,
    expandedFoldLineCounts: [String: Int],
    shouldCancel: () -> Bool
  ) -> [PreparedRow] {
    let rows = file.allRows
    if shouldCancel() { return [] }
    guard !rows.isEmpty else { return [] }
    guard context.minimumHiddenLines != .max else { return rows }

    let leading = Int(clamping: context.leading)
    let trailing = Int(clamping: context.trailing)
    let minimumHiddenLines = Int(clamping: context.minimumHiddenLines)

    var changed: [Int] = []
    changed.reserveCapacity(rows.count)
    for index in rows.indices {
      if shouldCancel() { return [] }
      if rows[index].kind != .context {
        changed.append(index)
      }
    }
    guard let firstChanged = changed.first else { return rows }
    var visible = Set<Int>()
    var start = max(0, firstChanged - leading)
    var end = min(rows.count - 1, firstChanged + trailing)
    for changedIndex in changed.dropFirst() {
      if shouldCancel() { return [] }
      let candidateStart = max(0, changedIndex - leading)
      let candidateEnd = min(rows.count - 1, changedIndex + trailing)
      if candidateStart <= end + 1 {
        end = max(end, candidateEnd)
      } else {
        for index in start...end {
          if shouldCancel() { return [] }
          visible.insert(index)
        }
        start = candidateStart
        end = candidateEnd
      }
    }
    for index in start...end {
      if shouldCancel() { return [] }
      visible.insert(index)
    }

    var result: [PreparedRow] = []
    var index = 0
    while index < rows.count {
      if shouldCancel() { return result }
      if visible.contains(index) {
        result.append(rows[index])
        index += 1
        continue
      }
      let hiddenStart = index
      while index < rows.count, !visible.contains(index) {
        if shouldCancel() { return result }
        index += 1
      }
      let hiddenCount = index - hiddenStart
      let foldID = "fold-file-\(file.ordinal)-\(hiddenStart)-\(index)"
      let requestedExpansion = max(0, expandedFoldLineCounts[foldID] ?? 0)
      let fullyExpanded = expandedFoldIDs.contains(foldID) || requestedExpansion >= hiddenCount
      if hiddenCount < minimumHiddenLines {
        result.append(contentsOf: rows[hiddenStart..<index])
      } else if fullyExpanded {
        result.append(
          PreparedRow(
            id: foldID,
            kind: .fold,
            oldLine: rows[hiddenStart].oldLine,
            newLine: rows[hiddenStart].newLine,
            text: "Collapse \(hiddenCount) lines",
            inlineSpans: [],
            pairedRowID: nil,
            copyable: false,
            hasFinalNewline: true,
            foldPresentation: .expanded(hiddenCount: hiddenCount)
          )
        )
        result.append(contentsOf: rows[hiddenStart..<index])
      } else if requestedExpansion > 0 {
        let visibleCount = min(requestedExpansion, hiddenCount - 1)
        let revealedEnd = hiddenStart + visibleCount
        result.append(contentsOf: rows[hiddenStart..<revealedEnd])
        let remainingCount = hiddenCount - visibleCount
        result.append(
          PreparedRow(
            id: foldID,
            kind: .fold,
            oldLine: rows[revealedEnd].oldLine,
            newLine: rows[revealedEnd].newLine,
            text: "\(remainingCount) unchanged lines",
            inlineSpans: [],
            pairedRowID: nil,
            copyable: false,
            hasFinalNewline: true,
            foldPresentation: .partiallyExpanded(
              visibleCount: visibleCount,
              remainingCount: remainingCount
            )
          )
        )
      } else {
        result.append(
          PreparedRow(
            id: foldID,
            kind: .fold,
            oldLine: rows[hiddenStart].oldLine,
            newLine: rows[hiddenStart].newLine,
            text: "\(hiddenCount) unchanged lines",
            inlineSpans: [],
            pairedRowID: nil,
            copyable: false,
            hasFinalNewline: true,
            foldPresentation: .collapsed(hiddenCount: hiddenCount)
          )
        )
      }
    }
    return result
  }

  static func unifiedDocument(
    for file: PreparedFileDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String> = [],
    expandedFoldLineCounts: [String: Int] = [:]
  ) -> RenderDocument {
    unifiedDocument(
      for: file,
      context: context,
      expandedFoldIDs: expandedFoldIDs,
      expandedFoldLineCounts: expandedFoldLineCounts,
      shouldCancel: { false }
    )
  }

  private static func unifiedDocument(
    for file: PreparedFileDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String>,
    expandedFoldLineCounts: [String: Int],
    shouldCancel: () -> Bool
    ) -> RenderDocument {
    var builder = RenderDocumentBuilder(language: file.language)
    builder.append(
      id: "file-header-\(file.ordinal)",
      kind: .fileHeader,
      text: fileHeader(for: file),
      oldLine: nil,
      newLine: nil,
      copyable: false,
      inlineSpans: []
    )
    for metadata in file.metadata {
      if shouldCancel() { return builder.document() }
      builder.append(
        id: "metadata-\(file.ordinal)-\(builder.count)",
        kind: .metadata,
        text: metadata,
        oldLine: nil,
        newLine: nil,
        copyable: false,
        inlineSpans: []
      )
    }
    if file.status == .binary {
      builder.append(
        id: "binary-message-\(file.ordinal)",
        kind: .message,
        text: "Binary diff is not rendered",
        oldLine: nil,
        newLine: nil,
        copyable: false,
        inlineSpans: []
      )
      return builder.document()
    }

    let rows = file.status == .unchanged
      ? []
      : visibleRows(
        for: file,
        context: context,
        expandedFoldIDs: expandedFoldIDs,
        expandedFoldLineCounts: expandedFoldLineCounts,
        shouldCancel: shouldCancel
      )
    var hunkByRowID: [String: PreparedHunk] = [:]
    for hunk in file.hunks {
      if shouldCancel() { return builder.document() }
      for row in hunk.rows {
        if shouldCancel() { return builder.document() }
        hunkByRowID[row.id] = hunk
      }
    }
    var emittedHunks = Set<String>()
    for row in rows {
      if shouldCancel() { return builder.document() }
      if let hunk = hunkByRowID[row.id],
        emittedHunks.insert("\(hunk.oldStart)-\(hunk.newStart)").inserted {
        builder.append(
          id: "hunk-header-\(file.ordinal)-\(hunk.oldStart)-\(hunk.newStart)",
          kind: .hunkHeader,
          text: hunkHeader(hunk),
          oldLine: nil,
          newLine: nil,
          copyable: false,
          inlineSpans: []
        )
      }
      builder.append(row)
    }
    if file.status == .unchanged || (rows.isEmpty && file.metadata.isEmpty) {
      builder.append(
        id: "no-changes-\(file.ordinal)",
        kind: .message,
        text: "No changes",
        oldLine: nil,
        newLine: nil,
        copyable: false,
        inlineSpans: []
      )
    }
    if file.oldFinalNewline != file.newFinalNewline || file.hasNoFinalNewlineMarker {
      builder.append(
        id: "newline-message-\(file.ordinal)",
        kind: .message,
        text: "No newline at end of file",
        oldLine: nil,
        newLine: nil,
        copyable: false,
        inlineSpans: []
      )
    }
    return builder.document()
  }

  static func sideBySideDocuments(
    for file: PreparedFileDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String> = [],
    expandedFoldLineCounts: [String: Int] = [:]
  ) -> (old: RenderDocument, new: RenderDocument) {
    sideBySideDocuments(
      for: file,
      context: context,
      expandedFoldIDs: expandedFoldIDs,
      expandedFoldLineCounts: expandedFoldLineCounts,
      shouldCancel: { false }
    )
  }

  private static func sideBySideDocuments(
    for file: PreparedFileDiff,
    context: DiffContext,
    expandedFoldIDs: Set<String>,
    expandedFoldLineCounts: [String: Int],
    shouldCancel: () -> Bool
    ) -> (old: RenderDocument, new: RenderDocument) {
    var oldBuilder = RenderDocumentBuilder(language: file.language)
    var newBuilder = RenderDocumentBuilder(language: file.language)
    let header = fileHeader(for: file)
    oldBuilder.append(
      id: "file-header-old-\(file.ordinal)", kind: .fileHeader, text: header,
      oldLine: nil, newLine: nil, copyable: false, inlineSpans: []
    )
    newBuilder.append(
      id: "file-header-new-\(file.ordinal)", kind: .fileHeader, text: header,
      oldLine: nil, newLine: nil, copyable: false, inlineSpans: []
    )
    for metadata in file.metadata {
      if shouldCancel() {
        return (oldBuilder.document(), newBuilder.document())
      }
      let row = PreparedRow(
        id: "metadata-\(file.ordinal)-\(oldBuilder.count)",
        kind: .metadata,
        oldLine: nil,
        newLine: nil,
        text: metadata,
        inlineSpans: [],
        pairedRowID: nil,
        copyable: false,
        hasFinalNewline: true
      )
      appendSplit(
        old: row,
        new: row,
        oldBuilder: &oldBuilder,
        newBuilder: &newBuilder
      )
    }
    if file.status == .binary {
      let message = PreparedRow(
        id: "binary-message-\(file.ordinal)", kind: .message, oldLine: nil, newLine: nil,
        text: "Binary diff is not rendered", inlineSpans: [], pairedRowID: nil,
        copyable: false, hasFinalNewline: true
      )
      oldBuilder.append(message)
      newBuilder.append(message)
      return (oldBuilder.document(), newBuilder.document())
    }

    let rows = file.status == .unchanged
      ? []
      : visibleRows(
        for: file,
        context: context,
        expandedFoldIDs: expandedFoldIDs,
        expandedFoldLineCounts: expandedFoldLineCounts,
        shouldCancel: shouldCancel
      )
    var hunkByRowID: [String: PreparedHunk] = [:]
    for hunk in file.hunks {
      if shouldCancel() {
        return (oldBuilder.document(), newBuilder.document())
      }
      for row in hunk.rows {
        if shouldCancel() {
          return (oldBuilder.document(), newBuilder.document())
        }
        hunkByRowID[row.id] = hunk
      }
    }
    var index = 0
    var emittedHunks = Set<String>()
    while index < rows.count {
      if shouldCancel() {
        return (oldBuilder.document(), newBuilder.document())
      }
      let row = rows[index]
      if let hunk = hunkByRowID[row.id],
        emittedHunks.insert("\(hunk.oldStart)-\(hunk.newStart)").inserted {
        let header = PreparedRow(
          id: "hunk-header-\(file.ordinal)-\(hunk.oldStart)-\(hunk.newStart)",
          kind: .hunkHeader,
          oldLine: nil,
          newLine: nil,
          text: hunkHeader(hunk),
          inlineSpans: [],
          pairedRowID: nil,
          copyable: false,
          hasFinalNewline: true
        )
        appendSplit(
          old: header,
          new: header,
          oldBuilder: &oldBuilder,
          newBuilder: &newBuilder
        )
      }
      if row.kind == .deletion {
        let deletionEnd = rows[index...].firstIndex(where: { $0.kind != .deletion }) ?? rows.count
        let insertionEnd = rows[deletionEnd...].firstIndex(where: { $0.kind != .addition }) ?? rows.count
        if insertionEnd > deletionEnd {
          appendSplitReplacementGroup(
            deletions: Array(rows[index..<deletionEnd]),
            additions: Array(rows[deletionEnd..<insertionEnd]),
            oldBuilder: &oldBuilder,
            newBuilder: &newBuilder,
            shouldCancel: shouldCancel
          )
          index = insertionEnd
          continue
        }
      }
      if row.kind == .addition, row.pairedRowID == nil {
        appendSplit(
          old: placeholder(for: row),
          new: row,
          oldBuilder: &oldBuilder,
          newBuilder: &newBuilder
        )
      } else if row.kind == .deletion {
        appendSplit(
          old: row,
          new: placeholder(for: row),
          oldBuilder: &oldBuilder,
          newBuilder: &newBuilder
        )
      } else {
        appendSplit(
          old: row,
          new: row,
          oldBuilder: &oldBuilder,
          newBuilder: &newBuilder
        )
      }
      index += 1
    }
    if file.status == .unchanged || (rows.isEmpty && file.metadata.isEmpty) {
      let message = PreparedRow(
        id: "no-changes-\(file.ordinal)", kind: .message, oldLine: nil, newLine: nil,
        text: "No changes", inlineSpans: [], pairedRowID: nil, copyable: false,
        hasFinalNewline: true
      )
      oldBuilder.append(message)
      newBuilder.append(message)
    }
    if file.oldFinalNewline != file.newFinalNewline || file.hasNoFinalNewlineMarker {
      let message = PreparedRow(
        id: "newline-message-\(file.ordinal)", kind: .message, oldLine: nil, newLine: nil,
        text: "No newline at end of file", inlineSpans: [], pairedRowID: nil, copyable: false,
        hasFinalNewline: true
      )
      oldBuilder.append(message)
      newBuilder.append(message)
    }
    return (oldBuilder.document(), newBuilder.document())
  }

  private static func appendSplitReplacementGroup(
    deletions: [PreparedRow],
    additions: [PreparedRow],
    oldBuilder: inout RenderDocumentBuilder,
    newBuilder: inout RenderDocumentBuilder,
    shouldCancel: () -> Bool = { false }
  ) {
    let additionIndices = Dictionary(
      uniqueKeysWithValues: additions.enumerated().map { ($0.element.id, $0.offset) }
    )
    var pairs: [(old: Int, new: Int)] = []
    for (oldIndex, deletion) in deletions.enumerated() {
      if shouldCancel() { return }
      guard let pairedID = deletion.pairedRowID,
        let newIndex = additionIndices[pairedID]
      else {
        continue
      }
      pairs.append((old: oldIndex, new: newIndex))
    }

    var oldIndex = 0
    var newIndex = 0
    for pair in pairs {
      if shouldCancel() { return }
      guard pair.old >= oldIndex, pair.new >= newIndex else { continue }
      for deletion in deletions[oldIndex..<pair.old] {
        if shouldCancel() { return }
        appendSplit(
          old: deletion,
          new: placeholder(for: deletion),
          oldBuilder: &oldBuilder,
          newBuilder: &newBuilder
        )
      }
      for addition in additions[newIndex..<pair.new] {
        if shouldCancel() { return }
        appendSplit(
          old: placeholder(for: addition),
          new: addition,
          oldBuilder: &oldBuilder,
          newBuilder: &newBuilder
        )
      }
      appendSplit(
        old: deletions[pair.old],
        new: additions[pair.new],
        oldBuilder: &oldBuilder,
        newBuilder: &newBuilder
      )
      oldIndex = pair.old + 1
      newIndex = pair.new + 1
    }

    for deletion in deletions[oldIndex...] {
      if shouldCancel() { return }
      appendSplit(
        old: deletion,
        new: placeholder(for: deletion),
        oldBuilder: &oldBuilder,
        newBuilder: &newBuilder
      )
    }
    for addition in additions[newIndex...] {
      if shouldCancel() { return }
      appendSplit(
        old: placeholder(for: addition),
        new: addition,
        oldBuilder: &oldBuilder,
        newBuilder: &newBuilder
      )
    }
  }

  private static func appendSplit(
    old: PreparedRow,
    new: PreparedRow,
    oldBuilder: inout RenderDocumentBuilder,
    newBuilder: inout RenderDocumentBuilder
  ) {
    oldBuilder.append(old)
    newBuilder.append(new)
  }

  private static func append(
    unified document: RenderDocument,
    to builder: inout RenderDocumentBuilder,
    shouldCancel: () -> Bool = { false }
  ) {
    for row in document.rows {
      if shouldCancel() { return }
      builder.append(row)
    }
  }

  private static func placeholder(for row: PreparedRow) -> PreparedRow {
    PreparedRow(
      id: "placeholder-\(row.id)", kind: .placeholder, oldLine: nil, newLine: nil,
      text: "", inlineSpans: [], pairedRowID: nil, copyable: false, hasFinalNewline: true
    )
  }

  private static func fileHeader(for file: PreparedFileDiff) -> String {
    let old = file.oldPath ?? "/dev/null"
    let new = file.newPath ?? "/dev/null"
    return "\(old) → \(new)"
  }

  private static func hunkHeader(_ hunk: PreparedHunk) -> String {
    let oldRange =
      hunk.oldCount == 1
      ? "\(hunk.oldStart)"
      : "\(hunk.oldStart),\(hunk.oldCount)"
    let newRange =
      hunk.newCount == 1
      ? "\(hunk.newStart)"
      : "\(hunk.newStart),\(hunk.newCount)"
    let heading = hunk.heading.map { " \($0)" } ?? ""
    return "@@ -\(oldRange) +\(newRange) @@\(heading)"
  }
}

internal struct RenderDocumentBuilder: Sendable {
  private let defaultLanguage: DiffLanguage
  private var entries: [
    (row: PreparedRow, language: DiffLanguage, start: Int, copyRange: UTF16Range?)
  ] = []
  private var content = ""
  private var hasAppendedRow = false

  init(language: DiffLanguage = .plainText) {
    defaultLanguage = language
  }

  var count: Int { entries.count }

  mutating func append(_ row: PreparedRow) {
    append(
      id: row.id,
      kind: row.kind,
      text: row.text,
      oldLine: row.oldLine,
      newLine: row.newLine,
      copyable: row.copyable,
      inlineSpans: row.inlineSpans,
      foldPresentation: row.foldPresentation,
      language: defaultLanguage
    )
  }

  mutating func append(_ row: RenderRow) {
    append(
      id: row.id,
      kind: row.kind,
      text: row.text,
      oldLine: row.oldLine,
      newLine: row.newLine,
      copyable: row.copyable,
      inlineSpans: row.inlineSpans,
      foldPresentation: row.foldPresentation,
      language: row.language
    )
  }

  mutating func append(
    id: String,
    kind: DiffRowKind,
    text: String,
    oldLine: Int?,
    newLine: Int?,
    copyable: Bool,
    inlineSpans: [InlineSpan],
    foldPresentation: FoldPresentation? = nil,
    language: DiffLanguage? = nil
  ) {
    if hasAppendedRow {
      content.append("\n")
    }
    let start = content.utf16Length
    content.append(text)
    hasAppendedRow = true
    let copyRange = copyable ? UTF16Range(location: start, length: text.utf16Length) : nil
    entries.append(
      (
        PreparedRow(
          id: id,
          kind: kind,
          oldLine: oldLine,
          newLine: newLine,
          text: text,
          inlineSpans: inlineSpans,
          pairedRowID: nil,
          copyable: copyable,
          hasFinalNewline: true,
          foldPresentation: foldPresentation
        ),
        language ?? defaultLanguage,
        start,
        copyRange
      )
    )
  }

  func document() -> RenderDocument {
    DiffSignposts.interval("render-document construction") {
      RenderDocument(
        text: content,
        rows: entries.map { entry in
          RenderRow(
            id: entry.row.id,
            kind: entry.row.kind,
            language: entry.language,
            text: entry.row.text,
            oldLine: entry.row.oldLine,
            newLine: entry.row.newLine,
            range: UTF16Range(location: entry.start, length: entry.row.text.utf16Length),
            copyRange: entry.copyRange,
            inlineSpans: entry.row.inlineSpans,
            copyable: entry.row.copyable,
            foldPresentation: entry.row.foldPresentation
          )
        }
      )
    }
  }
}

internal enum CopyProjection {
  static func source(
    from rows: [PreparedRow],
    side: DiffSide
  ) -> String {
    let selected = rows.compactMap { row -> String? in
      switch (side, row.kind) {
      case (.old, .deletion), (.old, .context), (.old, .replacement):
        return row.text
      case (.new, .addition), (.new, .context), (.new, .replacement):
        return row.text
      default:
        return nil
      }
    }
    return selected.joined(separator: "\n")
  }
}

internal enum RenderCopyProjection {
  static func source(from document: RenderDocument, selection: UTF16Range) -> String? {
    guard selection.length > 0 else { return nil }
    let selectionEnd = selection.end
    let string = document.text as NSString
    var pieces: [String] = []

    for (index, row) in document.rows.enumerated() where row.copyable {
      let rowStart = row.range.location
      let rowEnd = row.range.end
      let logicalLineStart = row.range.length == 0 && index > 0 ? rowStart - 1 : rowStart
      let logicalLineEnd = rowEnd + (index + 1 < document.rows.count ? 1 : 0)
      guard selection.location < logicalLineEnd, selectionEnd > logicalLineStart else {
        continue
      }
      let start = max(selection.location, rowStart)
      let end = min(selectionEnd, rowEnd)
      pieces.append(
        end > start
          ? string.substring(with: NSRange(location: start, length: end - start))
          : ""
      )
    }

    return pieces.isEmpty ? nil : pieces.joined(separator: "\n")
  }
}

internal enum DiffSide: Sendable {
  case old
  case new
}
