import Foundation

internal enum PreparationEngine {
  static let preparationVersion = 2
  static let contextRadius = 3

  static func prepare(_ input: DiffInput) throws -> PreparedDiff {
    switch input {
    case let .files(old, new):
      guard old != nil || new != nil else {
        throw DiffError(
          kind: .invalidInput,
          errorDescription: "A comparison needs an old file, a new file, or both."
        )
      }
      return try prepareFiles(old: old, new: new)
    case let .unifiedPatch(patch):
      return try preparePatch(patch)
    }
  }

  private static func prepareFiles(old: DiffFile?, new: DiffFile?) throws -> PreparedDiff {
    try checkCancellation()
    let normalizedOld = try old.map(InputNormalizer.file)
    let normalizedNew = try new.map(InputNormalizer.file)
    let oldText = normalizedOld?.contents ?? NormalizedText(lines: [], hasFinalNewline: false)
    let newText = normalizedNew?.contents ?? NormalizedText(lines: [], hasFinalNewline: false)
    let operations = try LineDiffer.operations(old: oldText.lines, new: newText.lines)
    let language = LanguageDetector.detect(
      explicit: new?.language ?? old?.language,
      newPath: new?.path,
      oldPath: old?.path,
      lines: newText.lines.isEmpty ? oldText.lines : newText.lines
    )
    let status: DiffFileStatus
    if old == nil {
      status = .added
    } else if new == nil {
      status = .deleted
    } else if oldText == newText, old?.path == new?.path {
      status = .unchanged
    } else {
      status = .modified
    }

    let allRows = try pairRows(
      try makeAllRows(
        operations: operations,
        oldLines: oldText.lines,
        newLines: newText.lines,
        fileOrdinal: 0
      ))
    let hunks = try makeHunks(allRows: allRows)
    return PreparedDiff(
      files: [
        PreparedFileDiff(
          ordinal: 0,
          oldPath: old?.path,
          newPath: new?.path,
          oldSource: normalizedOld?.contents.reconstructed,
          newSource: normalizedNew?.contents.reconstructed,
          status: status,
          language: language,
          oldFinalNewline: oldText.hasFinalNewline,
          newFinalNewline: newText.hasFinalNewline,
          hasNoFinalNewlineMarker: false,
          metadata: [],
          hunks: hunks,
          rows: allRows,
          allRows: allRows
        )
      ],
      preparationVersion: preparationVersion
    )
  }

  private static func preparePatch(_ patch: String) throws -> PreparedDiff {
    try checkCancellation()
    let drafts = try UnifiedPatchParser.parse(patch)
    var files: [PreparedFileDiff] = []
    files.reserveCapacity(drafts.count)
    for (ordinal, draft) in drafts.enumerated() {
      try checkCancellation()
      let language = LanguageDetector.detect(
        explicit: nil,
        newPath: draft.newPath,
        oldPath: draft.oldPath,
        lines: draft.hunks.flatMap { $0.rows.map(\.text) }
      )
      let hunks = try draft.hunks.enumerated().map { hunkIndex, hunk in
        try checkCancellation()
        return PreparedHunk(
          oldStart: hunk.oldStart,
          oldCount: hunk.oldCount,
          newStart: hunk.newStart,
          newCount: hunk.newCount,
          heading: hunk.heading,
            rows: try pairRows(
            try hunk.rows.enumerated().map { rowIndex, row in
              if rowIndex.isMultiple(of: 1_024) {
                try checkCancellation()
              }
              return PreparedRow(
                id: rowID(
                  file: ordinal,
                  hunk: hunkIndex,
                  row: rowIndex,
                  kind: row.kind,
                  oldLine: row.oldLine,
                  newLine: row.newLine
                ),
                kind: row.kind,
                oldLine: row.oldLine,
                newLine: row.newLine,
                text: row.text,
                inlineSpans: [],
                pairedRowID: nil,
                copyable: true,
                hasFinalNewline: row.newFinalNewline ?? row.oldFinalNewline ?? true
              )
            }
          )
        )
      }
      let oldFinal =
        draft.hunks
        .flatMap(\.rows)
        .compactMap(\.oldFinalNewline)
        .first ?? true
      let newFinal =
        draft.hunks
        .flatMap(\.rows)
        .compactMap(\.newFinalNewline)
        .first ?? true
      let hasNoFinalNewlineMarker = draft.hunks
        .flatMap(\.rows)
        .contains { $0.oldFinalNewline == false || $0.newFinalNewline == false }
      let status = patchStatus(for: draft, hunks: hunks)
      files.append(
        PreparedFileDiff(
          ordinal: ordinal,
          oldPath: draft.oldPath,
          newPath: draft.newPath,
          oldSource: nil,
          newSource: nil,
          status: status,
          language: language,
          oldFinalNewline: oldFinal,
          newFinalNewline: newFinal,
          hasNoFinalNewlineMarker: hasNoFinalNewlineMarker,
          metadata: draft.metadata,
          hunks: hunks,
          rows: hunks.flatMap(\.rows),
          allRows: hunks.flatMap(\.rows)
        )
      )
    }
    return PreparedDiff(files: files, preparationVersion: preparationVersion)
  }

  private struct RawLineRow: Sendable {
    let kind: DiffRowKind
    let oldIndex: Int?
    let newIndex: Int?
  }

  private static func makeAllRows(
    operations: [DiffOperation],
    oldLines: [String],
    newLines: [String],
    fileOrdinal: Int
  ) throws -> [PreparedRow] {
    var rows: [PreparedRow] = []
    rows.reserveCapacity(operations.count)
    for (offset, operation) in operations.enumerated() {
      if offset.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      let raw: RawLineRow
      switch operation {
      case let .equal(old, new):
        raw = RawLineRow(kind: .context, oldIndex: old, newIndex: new)
      case let .delete(old):
        raw = RawLineRow(kind: .deletion, oldIndex: old, newIndex: nil)
      case let .insert(new):
        raw = RawLineRow(kind: .addition, oldIndex: nil, newIndex: new)
      }
      let oldLine = raw.oldIndex.map { $0 + 1 }
      let newLine = raw.newIndex.map { $0 + 1 }
      let text = raw.oldIndex.map { oldLines[$0] } ?? raw.newIndex.map { newLines[$0] } ?? ""
      rows.append(PreparedRow(
        id: rowID(
          file: fileOrdinal,
          hunk: 0,
          row: offset,
          kind: raw.kind,
          oldLine: oldLine,
          newLine: newLine
        ),
        kind: raw.kind,
        oldLine: oldLine,
        newLine: newLine,
        text: text,
        inlineSpans: [],
        pairedRowID: nil,
        copyable: true,
        hasFinalNewline: true
      ))
    }
    return rows
  }

  private static func makeHunks(allRows: [PreparedRow]) throws -> [PreparedHunk] {
    var changed: [Int] = []
    changed.reserveCapacity(allRows.count)
    for index in allRows.indices {
      if index.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      if allRows[index].kind != .context {
        changed.append(index)
      }
    }
    guard let firstChanged = changed.first else { return [] }

    let rowCount = allRows.count

    var windows: [(Int, Int)] = []
    var start = max(0, firstChanged - contextRadius)
    var end = min(rowCount - 1, firstChanged + contextRadius)
    for changedIndex in changed.dropFirst() {
      try checkCancellation()
      let candidateStart = max(0, changedIndex - contextRadius)
      let candidateEnd = min(rowCount - 1, changedIndex + contextRadius)
      if candidateStart <= end + 1 {
        end = max(end, candidateEnd)
      } else {
        windows.append((start, end))
        start = candidateStart
        end = candidateEnd
      }
    }
    windows.append((start, end))

    return try windows.enumerated().map { _, window in
      try checkCancellation()
      let sourceRows = Array(allRows[window.0...window.1])
      let oldLinesInHunk = sourceRows.compactMap(\.oldLine)
      let newLinesInHunk = sourceRows.compactMap(\.newLine)
      let oldStart = oldLinesInHunk.first ?? max(0, (newLinesInHunk.first ?? 1) - 1)
      let newStart = newLinesInHunk.first ?? max(0, (oldLinesInHunk.first ?? 1) - 1)
      return PreparedHunk(
        oldStart: oldStart,
        oldCount: oldLinesInHunk.count,
        newStart: newStart,
        newCount: newLinesInHunk.count,
        heading: nil,
        rows: sourceRows
      )
    }
  }

  private static func pairRows(_ rows: [PreparedRow]) throws -> [PreparedRow] {
    guard !rows.isEmpty else { return rows }
    var result = rows
    var index = 0
    while index < rows.count {
      try checkCancellation()
      guard rows[index].kind == .deletion else {
        index += 1
        continue
      }
      var deletionEnd = index
      while deletionEnd < rows.count, rows[deletionEnd].kind == .deletion {
        if deletionEnd.isMultiple(of: 1_024) {
          try checkCancellation()
        }
        deletionEnd += 1
      }
      var insertionEnd = deletionEnd
      while insertionEnd < rows.count, rows[insertionEnd].kind == .addition {
        if insertionEnd.isMultiple(of: 1_024) {
          try checkCancellation()
        }
        insertionEnd += 1
      }
      let deletionTexts = rows[index..<deletionEnd].map(\.text)
      let insertionTexts = rows[deletionEnd..<insertionEnd].map(\.text)
      let pairs = try ReplacementPairer.matches(old: deletionTexts, new: insertionTexts)
      if !pairs.isEmpty {
        for pair in pairs {
          try checkCancellation()
          let deletionIndex = index + pair.old
          let insertionIndex = deletionEnd + pair.new
          let deletion = rows[deletionIndex]
          let insertion = rows[insertionIndex]
          let spans = try InlineDiffer.spans(old: deletion.text, new: insertion.text)
          result[deletionIndex] = PreparedRow(
            id: deletion.id,
            kind: deletion.kind,
            oldLine: deletion.oldLine,
            newLine: deletion.newLine,
            text: deletion.text,
            inlineSpans: spans.old,
            pairedRowID: insertion.id,
            copyable: true,
            hasFinalNewline: deletion.hasFinalNewline
          )
          result[insertionIndex] = PreparedRow(
            id: insertion.id,
            kind: insertion.kind,
            oldLine: insertion.oldLine,
            newLine: insertion.newLine,
            text: insertion.text,
            inlineSpans: spans.new,
            pairedRowID: deletion.id,
            copyable: true,
            hasFinalNewline: insertion.hasFinalNewline
          )
        }
        index = insertionEnd
      } else {
        index = deletionEnd
      }
    }
    return result
  }

  private static func rowID(
    file: Int,
    hunk: Int,
    row: Int,
    kind: DiffRowKind,
    oldLine: Int?,
    newLine: Int?
  ) -> String {
    let oldPosition = oldLine.map(String.init) ?? "none"
    let newPosition = newLine.map(String.init) ?? "none"
    return "file-\(file)-hunk-\(hunk)-\(kind.rawValue)-old-\(oldPosition)-new-\(newPosition)-row-\(row)"
  }

  private static func checkCancellation() throws {
    if Task.isCancelled {
      throw CancellationError()
    }
  }

  private static func patchStatus(
    for draft: PatchFileDraft,
    hunks: [PreparedHunk]
  ) -> DiffFileStatus {
    if draft.isBinary {
      return .binary
    }
    if draft.oldPath == nil {
      return .added
    }
    if draft.newPath == nil {
      return .deleted
    }

    let hasContentChanges = hunks
      .flatMap(\.rows)
      .contains { row in row.kind == .addition || row.kind == .deletion }
    let hasPathChange = draft.oldPath != draft.newPath
    let hasMetadataChange = draft.metadata.contains(where: metadataIndicatesChange)
    return hasContentChanges || hasPathChange || hasMetadataChange ? .modified : .unchanged
  }

  private static func metadataIndicatesChange(_ metadata: String) -> Bool {
    let changePrefixes = [
      "new file mode ", "deleted file mode ", "old mode ", "new mode ",
      "similarity index ", "dissimilarity index ", "rename from ", "rename to ",
      "copy from ", "copy to ",
    ]
    if changePrefixes.contains(where: metadata.hasPrefix) {
      return true
    }
    guard metadata.hasPrefix("index ") else { return false }
    let value = metadata.dropFirst("index ".count).split(separator: " ").first ?? ""
    let hashes = value.split(separator: "..", omittingEmptySubsequences: false)
    return hashes.count == 2 && hashes[0] != hashes[1]
  }
}

internal enum ReplacementPairer {
  static let maximumCells = 250_000
  static let minimumSimilarity = 200

  static func matches(old: [String], new: [String]) throws -> [(old: Int, new: Int)] {
    try checkCancellation()
    guard !old.isEmpty, !new.isEmpty else { return [] }
    let oldDimension = old.count.addingReportingOverflow(1)
    let newDimension = new.count.addingReportingOverflow(1)
    guard !oldDimension.overflow, !newDimension.overflow else { return [] }
    let cellResult = oldDimension.partialValue.multipliedReportingOverflow(
      by: newDimension.partialValue
    )
    guard !cellResult.overflow, cellResult.partialValue <= maximumCells else { return [] }

    var oldTokens: [[String]] = []
    oldTokens.reserveCapacity(old.count)
    for (index, line) in old.enumerated() {
      if index.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      oldTokens.append(try normalizedTokens(line))
    }
    var newTokens: [[String]] = []
    newTokens.reserveCapacity(new.count)
    for (index, line) in new.enumerated() {
      if index.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      newTokens.append(try normalizedTokens(line))
    }
    let similarityCellResult = old.count.multipliedReportingOverflow(by: new.count)
    guard !similarityCellResult.overflow else { return [] }
    var similarities = Array(repeating: 0, count: similarityCellResult.partialValue)
    for oldIndex in old.indices {
      if oldIndex.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      for newIndex in new.indices {
        similarities[oldIndex * new.count + newIndex] = similarity(
          oldTokens[oldIndex],
          newTokens[newIndex]
        )
      }
    }

    let stride = new.count + 1
    var scores = Array(repeating: 0, count: (old.count + 1) * stride)
    for oldIndex in 1...old.count {
      if oldIndex.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      for newIndex in 1...new.count {
        let skipOld = scores[(oldIndex - 1) * stride + newIndex]
        let skipNew = scores[oldIndex * stride + newIndex - 1]
        let pairScore = similarities[(oldIndex - 1) * new.count + newIndex - 1]
        let match = pairScore >= minimumSimilarity
          ? scores[(oldIndex - 1) * stride + newIndex - 1] + pairScore
          : 0
        scores[oldIndex * stride + newIndex] = max(skipOld, skipNew, match)
      }
    }

    var pairs: [(old: Int, new: Int)] = []
    var oldIndex = old.count
    var newIndex = new.count
    var backtrackSteps = 0
    while oldIndex > 0, newIndex > 0 {
      backtrackSteps += 1
      if backtrackSteps.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      let pairScore = similarities[(oldIndex - 1) * new.count + newIndex - 1]
      let current = scores[oldIndex * stride + newIndex]
      if pairScore >= minimumSimilarity,
        current == scores[(oldIndex - 1) * stride + newIndex - 1] + pairScore {
        pairs.append((oldIndex - 1, newIndex - 1))
        oldIndex -= 1
        newIndex -= 1
      } else if scores[(oldIndex - 1) * stride + newIndex]
        >= scores[oldIndex * stride + newIndex - 1] {
        oldIndex -= 1
      } else {
        newIndex -= 1
      }
    }
    return pairs.reversed()
  }

  private static func normalizedTokens(_ line: String) throws -> [String] {
    try checkCancellation()
    let lowered = line.lowercased()
    try checkCancellation()
    return lowered.split { character in
      character.isWhitespace || character.isPunctuation || character.isSymbol
    }.map(String.init)
  }

  private static func similarity(_ old: [String], _ new: [String]) -> Int {
    guard !old.isEmpty, !new.isEmpty else { return 0 }
    var counts: [String: Int] = [:]
    for token in old {
      counts[token, default: 0] += 1
    }
    var common = 0
    for token in new where counts[token, default: 0] > 0 {
      common += 1
      counts[token, default: 0] -= 1
    }
    return (common * 1_000) / max(old.count, new.count)
  }

  private static func checkCancellation() throws {
    if Task.isCancelled {
      throw CancellationError()
    }
  }
}

internal struct InlineDiffer {
  static let maximumCells = 250_000

  static func spans(old: String, new: String) throws -> (old: [InlineSpan], new: [InlineSpan]) {
    try DiffSignposts.interval("inline diffing") {
      try checkCancellation()
      let oldUnitCount = try boundedUnitCount(old)
      let newUnitCount = try boundedUnitCount(new)
      guard oldUnitCount > 0, newUnitCount > 0 else {
        return (wholeLine(old, role: .deletion), wholeLine(new, role: .insertion))
      }
      let estimatedCells = oldUnitCount.multipliedReportingOverflow(by: newUnitCount)
      guard !estimatedCells.overflow, estimatedCells.partialValue <= maximumCells else {
        return (wholeLine(old, role: .deletion), wholeLine(new, role: .insertion))
      }
      let oldUnits = try inlineUnits(old)
      let newUnits = try inlineUnits(new)
      guard !oldUnits.isEmpty, !newUnits.isEmpty else {
        return (wholeLine(old, role: .deletion), wholeLine(new, role: .insertion))
      }
      let cells = oldUnits.count.multipliedReportingOverflow(by: newUnits.count)
      guard !cells.overflow, cells.partialValue <= maximumCells else {
        return (wholeLine(old, role: .deletion), wholeLine(new, role: .insertion))
      }

    var distances = Array(
      repeating: Array(repeating: 0, count: newUnits.count + 1),
      count: oldUnits.count + 1
    )
    if !oldUnits.isEmpty {
      for row in 0...oldUnits.count {
        if row.isMultiple(of: 1_024) {
          try checkCancellation()
        }
        distances[row][newUnits.count] = oldUnits.count - row
      }
    }
    if !newUnits.isEmpty {
      for column in 0...newUnits.count {
        if column.isMultiple(of: 1_024) {
          try checkCancellation()
        }
        distances[oldUnits.count][column] = newUnits.count - column
      }
    }
    if !oldUnits.isEmpty, !newUnits.isEmpty {
      for row in stride(from: oldUnits.count - 1, through: 0, by: -1) {
        if row.isMultiple(of: 1_024) {
          try checkCancellation()
        }
        for column in stride(from: newUnits.count - 1, through: 0, by: -1) {
          if oldUnits[row] == newUnits[column] {
            distances[row][column] = distances[row + 1][column + 1]
          } else {
            distances[row][column] = min(
              distances[row + 1][column] + 1,
              distances[row][column + 1] + 1
            )
          }
        }
      }
    }

    enum Operation {
      case equal(Int, Int)
      case delete(Int)
      case insert(Int)
    }
    var operations: [Operation] = []
    var row = 0
    var column = 0
    var operationSteps = 0
    while row < oldUnits.count || column < newUnits.count {
      operationSteps += 1
      if operationSteps.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      if row < oldUnits.count, column < newUnits.count,
        oldUnits[row] == newUnits[column],
        distances[row][column] == distances[row + 1][column + 1] {
        operations.append(.equal(row, column))
        row += 1
        column += 1
      } else if row < oldUnits.count,
        column == newUnits.count
          || distances[row + 1][column] <= distances[row][column + 1] {
        operations.append(.delete(row))
        row += 1
      } else {
        operations.append(.insert(column))
        column += 1
      }
    }

    var oldSpans: [InlineSpan] = []
    var newSpans: [InlineSpan] = []
    var operationIndex = 0
    while operationIndex < operations.count {
      if operationIndex.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      switch operations[operationIndex] {
      case .equal:
        operationIndex += 1
      case let .delete(oldIndex):
        var oldEnd = oldIndex + 1
        var newStart: Int?
        var newEnd: Int?
        operationIndex += 1
        while operationIndex < operations.count,
          case let .delete(index) = operations[operationIndex] {
          oldEnd = index + 1
          operationIndex += 1
        }
        while operationIndex < operations.count,
          case let .insert(index) = operations[operationIndex] {
          newStart = newStart ?? index
          newEnd = index + 1
          operationIndex += 1
        }
        oldSpans.append(
          makeSpan(
            units: oldUnits,
            start: oldIndex,
            end: oldEnd,
            role: .deletion
          ))
        if let newStart, let newEnd {
          newSpans.append(
            makeSpan(
              units: newUnits,
              start: newStart,
              end: newEnd,
              role: .insertion
            ))
        } else {
          newSpans.append(
            InlineSpan(
              range: UTF16Range(location: 0, length: 0),
              role: .insertion,
              substring: ""
            ))
        }
      case let .insert(newIndex):
        var newEnd = newIndex + 1
        operationIndex += 1
        while operationIndex < operations.count {
          guard case let .insert(index) = operations[operationIndex] else { break }
          newEnd = index + 1
          operationIndex += 1
        }
        newSpans.append(
          makeSpan(
            units: newUnits,
            start: newIndex,
            end: newEnd,
            role: .insertion
          ))
        let anchor = min(newIndex, oldUnits.count)
        let prefix = oldUnits.prefix(anchor).joined()
        oldSpans.append(
          InlineSpan(
            range: UTF16Range(location: prefix.utf16Length, length: 0),
            role: .deletion,
            substring: ""
          )
        )
      }
    }
      return (oldSpans, newSpans)
    }
  }

  private enum UnitKind: Equatable {
    case word
    case whitespace
    case punctuation
    case other
  }

  private static func boundedUnitCount(_ text: String) throws -> Int {
    var count = 0
    var currentKind: UnitKind?
    for (index, character) in text.enumerated() {
      if index.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      let kind = unitKind(for: character)
      if kind != currentKind {
        count += 1
        if count > maximumCells {
          return count
        }
        currentKind = kind
      }
    }
    return count
  }

  private static func inlineUnits(_ text: String) throws -> [String] {
    var units: [String] = []
    var current = ""
    var currentKind: UnitKind?

    for (index, character) in text.enumerated() {
      if index.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      let kind = unitKind(for: character)

      if kind == currentKind {
        current.append(character)
      } else {
        if !current.isEmpty {
          units.append(current)
        }
        current = String(character)
        currentKind = kind
      }
    }
    if !current.isEmpty {
      units.append(current)
    }
    return units
  }

  private static func unitKind(for character: Character) -> UnitKind {
    if character.isWhitespace {
      return .whitespace
    }
    if character.isLetter || character.isNumber || character == "_" {
      return .word
    }
    if character.isPunctuation {
      return .punctuation
    }
    return .other
  }

  private static func checkCancellation() throws {
    if Task.isCancelled {
      throw CancellationError()
    }
  }

  private static func wholeLine(_ text: String, role: InlineSpanRole) -> [InlineSpan] {
    guard !text.isEmpty else { return [] }
    return [InlineSpan(range: text.utf16Range(), role: role, substring: text)]
  }

  private static func makeSpan(
    units: [String],
    start: Int,
    end: Int,
    role: InlineSpanRole
  ) -> InlineSpan {
    let prefix = units.prefix(start).joined()
    let substring = units[start..<end].joined()
    return InlineSpan(
      range: UTF16Range(location: prefix.utf16Length, length: substring.utf16Length),
      role: role,
      substring: substring
    )
  }
}
