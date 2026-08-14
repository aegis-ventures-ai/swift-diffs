import Foundation

internal struct NormalizedText: Hashable, Sendable {
  let lines: [String]
  let hasFinalNewline: Bool
}

internal struct NormalizedFile: Hashable, Sendable {
  let path: String?
  let contents: NormalizedText
  let language: DiffLanguage?
}

internal enum DiffFileStatus: String, Hashable, Sendable {
  case added
  case deleted
  case modified
  case unchanged
  case binary
}

internal struct SourcePosition: Hashable, Sendable {
  let line: Int
  let hasFinalNewline: Bool
}

internal enum InlineSpanRole: String, Hashable, Sendable {
  case insertion
  case deletion
}

internal struct UTF16Range: Hashable, Sendable {
  let location: Int
  let length: Int

  var end: Int {
    location + length
  }
}

internal struct InlineSpan: Hashable, Sendable {
  let range: UTF16Range
  let role: InlineSpanRole
  let substring: String
}

internal enum DiffRowKind: String, Hashable, Sendable {
  case context
  case addition
  case deletion
  case replacement
  case placeholder
  case hunkHeader
  case fileHeader
  case fold
  case metadata
  case message
}

internal enum FoldAction: Hashable, Sendable {
  case toggle
  case expandAll
  case expandLines(Int)
  case collapse
}

internal enum FoldPresentation: Hashable, Sendable {
  case collapsed(hiddenCount: Int)
  case partiallyExpanded(visibleCount: Int, remainingCount: Int)
  case expanded(hiddenCount: Int)
}

internal struct PreparedRow: Hashable, Sendable {
  let id: String
  let kind: DiffRowKind
  let oldLine: Int?
  let newLine: Int?
  let text: String
  let inlineSpans: [InlineSpan]
  let pairedRowID: String?
  let copyable: Bool
  let hasFinalNewline: Bool
  let foldPresentation: FoldPresentation?

  init(
    id: String,
    kind: DiffRowKind,
    oldLine: Int?,
    newLine: Int?,
    text: String,
    inlineSpans: [InlineSpan],
    pairedRowID: String?,
    copyable: Bool,
    hasFinalNewline: Bool,
    foldPresentation: FoldPresentation? = nil
  ) {
    self.id = id
    self.kind = kind
    self.oldLine = oldLine
    self.newLine = newLine
    self.text = text
    self.inlineSpans = inlineSpans
    self.pairedRowID = pairedRowID
    self.copyable = copyable
    self.hasFinalNewline = hasFinalNewline
    self.foldPresentation = foldPresentation
  }
}

internal struct PreparedHunk: Hashable, Sendable {
  let oldStart: Int
  let oldCount: Int
  let newStart: Int
  let newCount: Int
  let heading: String?
  let rows: [PreparedRow]
}

internal struct PreparedFileDiff: Hashable, Sendable {
  let ordinal: Int
  let oldPath: String?
  let newPath: String?
  let oldSource: String?
  let newSource: String?
  let status: DiffFileStatus
  let language: DiffLanguage
  let oldFinalNewline: Bool
  let newFinalNewline: Bool
  let hasNoFinalNewlineMarker: Bool
  let metadata: [String]
  let hunks: [PreparedHunk]
  let rows: [PreparedRow]
  let allRows: [PreparedRow]
}

internal struct PreparedDiff: Hashable, Sendable {
  let files: [PreparedFileDiff]
  let preparationVersion: Int

  var estimatedCost: Int {
    var total = 0
    for file in files {
      let sourceValues = [file.oldSource, file.newSource].compactMap { $0 }
      if sourceValues.isEmpty {
        for row in file.rows {
          let updated = total.addingReportingOverflow(row.text.utf8.count)
          guard !updated.overflow else { return .max }
          total = updated.partialValue
        }
      } else {
        for source in sourceValues {
          let updated = total.addingReportingOverflow(source.utf8.count)
          guard !updated.overflow else { return .max }
          total = updated.partialValue
        }
      }
      for row in file.rows {
        let rowCost = 48.addingReportingOverflow(
          row.inlineSpans.reduce(into: 0) { cost, span in
            let spanCost = span.substring.utf8.count.addingReportingOverflow(24)
            guard !spanCost.overflow else {
              cost = Int.max
              return
            }
            let updated = cost.addingReportingOverflow(spanCost.partialValue)
            cost = updated.overflow ? Int.max : updated.partialValue
          }
        )
        guard !rowCost.overflow else { return .max }
        let updated = total.addingReportingOverflow(rowCost.partialValue)
        guard !updated.overflow else { return .max }
        total = updated.partialValue
      }
      for metadata in file.metadata {
        let updated = total.addingReportingOverflow(metadata.utf8.count)
        guard !updated.overflow else { return .max }
        total = updated.partialValue
      }
    }
    return total
  }
}

internal enum DiffOperation: Hashable, Sendable {
  case equal(old: Int, new: Int)
  case delete(old: Int)
  case insert(new: Int)
}

internal struct LineGroup: Sendable {
  enum Kind: Sendable {
    case context
    case deletion
    case insertion
  }

  let kind: Kind
  var oldIndices: [Int]
  var newIndices: [Int]
}

internal enum TokenKind: String, Hashable, Sendable {
  case keyword
  case identifier
  case string
  case number
  case comment
  case punctuation
  case directive
  case type
  case property
  case plain
}

internal struct DiffToken: Hashable, Sendable {
  let range: UTF16Range
  let kind: TokenKind
}

internal struct RenderRow: Hashable, Sendable {
  let id: String
  let kind: DiffRowKind
  let language: DiffLanguage
  let text: String
  let oldLine: Int?
  let newLine: Int?
  let range: UTF16Range
  let copyRange: UTF16Range?
  let inlineSpans: [InlineSpan]
  let copyable: Bool
  let foldPresentation: FoldPresentation?
}

internal struct RenderDocument: Hashable, Sendable {
  let text: String
  let rows: [RenderRow]

  var sourceRows: [RenderRow] {
    rows.filter(\.copyable)
  }
}

internal enum RenderDocumentMapping {
  static func mapRange(
    _ range: UTF16Range,
    from oldRows: [RenderRow],
    to newRows: [RenderRow]
  ) -> UTF16Range? {
    guard !newRows.isEmpty else { return nil }
    guard let start = mapOffset(range.location, from: oldRows, to: newRows, preferEnd: false),
      let end = mapOffset(range.end, from: oldRows, to: newRows, preferEnd: true)
    else {
      return nil
    }
    return UTF16Range(location: min(start, end), length: abs(end - start))
  }

  static func mapOffset(
    _ offset: Int,
    from oldRows: [RenderRow],
    to newRows: [RenderRow],
    preferEnd: Bool
  ) -> Int? {
    guard !oldRows.isEmpty, !newRows.isEmpty else { return nil }
    let clampedOffset = max(0, offset)
    let oldIndex = rowIndex(containing: clampedOffset, rows: oldRows, preferEnd: preferEnd)
    guard oldRows.indices.contains(oldIndex) else { return nil }
    let oldRow = oldRows[oldIndex]
    let targetIndex = nearestVisibleRowIndex(
      from: oldIndex,
      oldRows: oldRows,
      newRows: newRows
    )
    guard newRows.indices.contains(targetIndex) else { return nil }
    let target = newRows[targetIndex]
    let relative = min(
      max(0, clampedOffset - oldRow.range.location),
      target.range.length
    )
    return target.range.location + relative
  }

  private static func rowIndex(
    containing offset: Int,
    rows: [RenderRow],
    preferEnd: Bool
  ) -> Int {
    if preferEnd {
      return rows.lastIndex { $0.range.location <= offset } ?? 0
    }
    return rows.firstIndex { offset <= $0.range.end } ?? (rows.count - 1)
  }

  private static func nearestVisibleRowIndex(
    from oldIndex: Int,
    oldRows: [RenderRow],
    newRows: [RenderRow]
  ) -> Int {
    let newIDs = Set(newRows.map(\.id))
    if newIDs.contains(oldRows[oldIndex].id),
      let exact = newRows.firstIndex(where: { $0.id == oldRows[oldIndex].id }) {
      return exact
    }

    let maximumDistance = max(oldIndex, oldRows.count - oldIndex - 1)
    if maximumDistance > 0 {
      for distance in 1...maximumDistance {
        let previous = oldIndex - distance
        if oldRows.indices.contains(previous), newIDs.contains(oldRows[previous].id),
          let index = newRows.firstIndex(where: { $0.id == oldRows[previous].id }) {
          return index
        }
        let next = oldIndex + distance
        if oldRows.indices.contains(next), newIDs.contains(oldRows[next].id),
          let index = newRows.firstIndex(where: { $0.id == oldRows[next].id }) {
          return index
        }
      }
    }
    return min(oldIndex, newRows.count - 1)
  }
}

internal struct SplitRenderRow: Hashable, Sendable {
  let id: String
  let old: PreparedRow?
  let new: PreparedRow?
  let isHeader: Bool
}
