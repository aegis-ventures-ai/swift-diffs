import Foundation

internal struct PatchRowDraft: Sendable {
  let kind: DiffRowKind
  let text: String
  let oldLine: Int?
  let newLine: Int?
  var oldFinalNewline: Bool?
  var newFinalNewline: Bool?
}

internal struct PatchHunkDraft: Sendable {
  let oldStart: Int
  let oldCount: Int
  let newStart: Int
  let newCount: Int
  let heading: String?
  var rows: [PatchRowDraft]
}

internal struct PatchFileDraft: Sendable {
  var oldPath: String?
  var newPath: String?
  var hasOldHeader = false
  var hasNewHeader = false
  var metadata: [String] = []
  var hunks: [PatchHunkDraft] = []
  var isBinary = false
}

internal enum UnifiedPatchParser {
  static func parse(_ patch: String) throws -> [PatchFileDraft] {
    try DiffSignposts.interval("patch parsing") {
      let patchLines = try InputNormalizer.normalize(patch).lines
      guard !patchLines.isEmpty else {
        throw malformed(line: 1, reason: "The patch is empty.")
      }

    var files: [PatchFileDraft] = []
    var current: PatchFileDraft?
    var index = 0

    func finishCurrent() {
      guard let current else { return }
      if current.oldPath != nil || current.newPath != nil || !current.hunks.isEmpty
        || current.isBinary {
        files.append(current)
      }
    }

    while index < patchLines.count {
      try checkCancellation()
      let line = patchLines[index]

      if line.hasPrefix("diff --git ") {
        finishCurrent()
        let paths = parseGitBoundary(String(line.dropFirst("diff --git ".count)))
        current = PatchFileDraft(oldPath: paths.old, newPath: paths.new)
        index += 1
        continue
      }

      if line.hasPrefix("diff --cc ") || line.hasPrefix("diff --combined ") {
        throw DiffError(
          kind: .unsupportedPatch,
          line: index + 1,
          errorDescription: "Combined merge patches are not supported."
        )
      }

      if line.hasPrefix("@@@") {
        throw DiffError(
          kind: .unsupportedPatch,
          line: index + 1,
          errorDescription: "Combined merge hunks are not supported."
        )
      }

      if line == "---" || line == "+++" {
        throw malformed(line: index + 1, reason: "A file header has no path.")
      }

      if line.hasPrefix("--- ") {
        let headerValue = String(line.dropFirst(4))
        let pathToken = headerValue
          .split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
          .first.map(String.init) ?? ""
        guard !pathToken.isEmpty
        else {
          throw malformed(line: index + 1, reason: "The old-file header has no path.")
        }
        if let existing = current,
          existing.oldPath != nil, existing.newPath != nil,
          (!existing.hunks.isEmpty || existing.isBinary) {
          finishCurrent()
          current = PatchFileDraft()
        } else if current == nil {
          current = PatchFileDraft()
        }
        current?.oldPath = parseHeaderPath(headerValue)
        current?.hasOldHeader = true
        index += 1
        continue
      }

      if line.hasPrefix("+++ ") {
        guard current != nil else {
          throw malformed(line: index + 1, reason: "A new-file header has no old-file header.")
        }
        let headerValue = String(line.dropFirst(4))
        let pathToken = headerValue
          .split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
          .first.map(String.init) ?? ""
        guard !pathToken.isEmpty
        else {
          throw malformed(line: index + 1, reason: "The new-file header has no path.")
        }
        current?.newPath = parseHeaderPath(headerValue)
        current?.hasNewHeader = true
        index += 1
        continue
      }

      if line.hasPrefix("Binary files ") || line == "GIT binary patch" {
        if current == nil {
          current = PatchFileDraft()
        }
        current?.isBinary = true
        current?.metadata.append(line)
        index += 1
        continue
      }

      if current?.isBinary == true {
        if !line.isEmpty {
          current?.metadata.append(line)
        }
        index += 1
        continue
      }

      if line.hasPrefix("@@ ") {
        guard current?.hasOldHeader == true, current?.hasNewHeader == true else {
          throw malformed(line: index + 1, reason: "A hunk is missing file headers.")
        }
        let header = try parseHunkHeader(line, lineNumber: index + 1)
        try validateHunkHeader(header, lineNumber: index + 1)
        index += 1
        var oldRemaining = header.oldCount
        var newRemaining = header.newCount
        var oldLine = header.oldStart
        var newLine = header.newStart
        var rows: [PatchRowDraft] = []

        while oldRemaining > 0 || newRemaining > 0 {
          try checkCancellation()
          guard index < patchLines.count else {
            throw malformed(
              line: patchLines.count,
              reason: "The hunk ends before its declared line counts are consumed."
            )
          }
          let hunkLine = patchLines[index]
          if hunkLine == "\\ No newline at end of file" {
            guard let last = rows.indices.last else {
              throw malformed(line: index + 1, reason: "A newline marker has no source row.")
            }
            if rows[last].kind == .deletion || rows[last].kind == .context {
              rows[last].oldFinalNewline = false
            }
            if rows[last].kind == .addition || rows[last].kind == .context {
              rows[last].newFinalNewline = false
            }
            index += 1
            continue
          }

          guard let prefix = hunkLine.first,
            prefix == " " || prefix == "+" || prefix == "-"
          else {
            throw malformed(
              line: index + 1,
              reason: "The hunk contains a line without a diff prefix."
            )
          }

          let text = String(hunkLine.dropFirst())
          switch prefix {
          case " ":
            guard oldRemaining > 0, newRemaining > 0 else {
              throw malformed(line: index + 1, reason: "A context row exceeds the hunk counts.")
            }
            rows.append(
              PatchRowDraft(
                kind: .context,
                text: text,
                oldLine: oldLine,
                newLine: newLine,
                oldFinalNewline: nil,
                newFinalNewline: nil
              )
            )
            oldRemaining -= 1
            newRemaining -= 1
            oldLine += 1
            newLine += 1
          case "+":
            guard newRemaining > 0 else {
              throw malformed(line: index + 1, reason: "An addition exceeds the hunk counts.")
            }
            rows.append(
              PatchRowDraft(
                kind: .addition,
                text: text,
                oldLine: nil,
                newLine: newLine,
                oldFinalNewline: nil,
                newFinalNewline: nil
              )
            )
            newRemaining -= 1
            newLine += 1
          case "-":
            guard oldRemaining > 0 else {
              throw malformed(line: index + 1, reason: "A deletion exceeds the hunk counts.")
            }
            rows.append(
              PatchRowDraft(
                kind: .deletion,
                text: text,
                oldLine: oldLine,
                newLine: nil,
                oldFinalNewline: nil,
                newFinalNewline: nil
              )
            )
            oldRemaining -= 1
            oldLine += 1
          default:
            throw malformed(line: index + 1, reason: "The hunk row is invalid.")
          }
          index += 1
        }

        while index < patchLines.count, patchLines[index] == "\\ No newline at end of file" {
          try checkCancellation()
          guard let last = rows.indices.last else {
            throw malformed(line: index + 1, reason: "A newline marker has no source row.")
          }
          if rows[last].kind == .deletion || rows[last].kind == .context {
            rows[last].oldFinalNewline = false
          }
          if rows[last].kind == .addition || rows[last].kind == .context {
            rows[last].newFinalNewline = false
          }
          index += 1
        }

        current?.hunks.append(
          PatchHunkDraft(
            oldStart: header.oldStart,
            oldCount: header.oldCount,
            newStart: header.newStart,
            newCount: header.newCount,
            heading: header.heading,
            rows: rows
          )
        )
        continue
      }

      if let prefix = line.first, prefix == " " || prefix == "+" || prefix == "-" {
        throw malformed(line: index + 1, reason: "An unexpected diff row appears outside a hunk.")
      }

      if current != nil {
        if !line.isEmpty {
          current?.metadata.append(line)
        }
      } else if !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        current = PatchFileDraft(metadata: [line])
      }
      index += 1
    }

    finishCurrent()
    guard !files.isEmpty else {
      throw malformed(line: 1, reason: "The patch contains no file entries.")
    }
      return files
    }
  }

  private struct HunkHeader: Sendable {
    let oldStart: Int
    let oldCount: Int
    let newStart: Int
    let newCount: Int
    let heading: String?
  }

  private static func parseHunkHeader(_ line: String, lineNumber: Int) throws -> HunkHeader {
    guard let separator = line.range(of: " @@") else {
      throw malformed(line: lineNumber, reason: "The hunk header is malformed.")
    }
    let ranges = line[line.index(line.startIndex, offsetBy: 3)..<separator.lowerBound]
    let parts = ranges.split(separator: " ")
    guard parts.count == 2,
      let old = parseRange(parts[0], prefix: "-"),
      let new = parseRange(parts[1], prefix: "+")
    else {
      throw malformed(line: lineNumber, reason: "The hunk header is malformed.")
    }
    let headingStart = line.index(separator.upperBound, offsetBy: 0)
    let headingText = String(line[headingStart...]).trimmingCharacters(in: .whitespaces)
    return HunkHeader(
      oldStart: old.start,
      oldCount: old.count,
      newStart: new.start,
      newCount: new.count,
      heading: headingText.isEmpty ? nil : headingText
    )
  }

  private static func validateHunkHeader(_ header: HunkHeader, lineNumber: Int) throws {
    let maximumLine = InputNormalizer.maximumLineCount + 1
    guard header.oldCount <= InputNormalizer.maximumLineCount,
      header.newCount <= InputNormalizer.maximumLineCount,
      header.oldStart <= maximumLine,
      header.newStart <= maximumLine
    else {
      throw DiffError(
        kind: .resourceLimit,
        line: lineNumber,
        errorDescription: "The hunk exceeds the supported line range."
      )
    }

    guard header.oldCount == 0 || header.oldStart > 0,
      header.newCount == 0 || header.newStart > 0
    else {
      throw malformed(line: lineNumber, reason: "A non-empty hunk must start at line one or later.")
    }

    let oldEnd = header.oldStart.addingReportingOverflow(header.oldCount)
    let newEnd = header.newStart.addingReportingOverflow(header.newCount)
    guard !oldEnd.overflow, !newEnd.overflow,
      oldEnd.partialValue <= maximumLine,
      newEnd.partialValue <= maximumLine
    else {
      throw DiffError(
        kind: .resourceLimit,
        line: lineNumber,
        errorDescription: "The hunk exceeds the supported line range."
      )
    }
  }

  private static func parseRange(
    _ value: Substring,
    prefix: Character
  ) -> (start: Int, count: Int)? {
    guard value.first == prefix else { return nil }
    let body = value.dropFirst()
    let parts = body.split(separator: ",", omittingEmptySubsequences: false)
    guard parts.count >= 1, parts.count <= 2,
      let start = Int(parts[0]), start >= 0
    else { return nil }
    let count: Int
    if parts.count == 1 {
      count = 1
    } else if let parsed = Int(parts[1]), parsed >= 0 {
      count = parsed
    } else {
      return nil
    }
    return (start, count)
  }

  private static func parseHeaderPath(_ value: String) -> String? {
    let pathValue =
      value.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
      .first.map(String.init) ?? value
    return normalizePath(decodeGitPath(pathValue))
  }

  private static func parseGitBoundary(_ value: String) -> (old: String?, new: String?) {
    let paths = splitGitPathTokens(value)
    guard paths.count >= 2 else { return (nil, nil) }
    return (normalizePath(paths[0]), normalizePath(paths[1]))
  }

  private static func splitGitPathTokens(_ value: String) -> [String] {
    var result: [String] = []
    var token = ""
    var index = value.startIndex
    var quoted = false
    while index < value.endIndex {
      let character = value[index]
      if quoted {
        token.append(character)
        if character == "\\", value.index(after: index) < value.endIndex {
          index = value.index(after: index)
          token.append(value[index])
        } else if character == "\"" {
          quoted = false
        }
      } else if character == "\"" {
        quoted = true
        token.append(character)
      } else if character.isWhitespace {
        if !token.isEmpty {
          result.append(decodeGitPath(token))
          token.removeAll(keepingCapacity: true)
        }
      } else {
        token.append(character)
      }
      index = value.index(after: index)
    }
    if !token.isEmpty {
      result.append(decodeGitPath(token))
    }
    return result
  }

  private static func decodeGitPath(_ value: String) -> String {
    guard value.first == "\"", value.last == "\"" else { return value }
    let body = value.dropFirst().dropLast()
    let scalars = Array(body.unicodeScalars)
    var bytes: [UInt8] = []
    bytes.reserveCapacity(body.utf8.count)
    var index = 0
    while index < scalars.count {
      let scalar = scalars[index]
      guard scalar.value == 92 else {
        bytes.append(contentsOf: String(scalar).utf8)
        index += 1
        continue
      }

      guard index + 1 < scalars.count else {
        bytes.append(UInt8(ascii: "\\"))
        index += 1
        continue
      }
      let escaped = scalars[index + 1]
      switch escaped.value {
      case 97: bytes.append(7)
      case 98: bytes.append(8)
      case 110: bytes.append(UInt8(ascii: "\n"))
      case 116: bytes.append(UInt8(ascii: "\t"))
      case 118: bytes.append(11)
      case 102: bytes.append(12)
      case 114: bytes.append(UInt8(ascii: "\r"))
      case 92: bytes.append(UInt8(ascii: "\\"))
      case 34: bytes.append(UInt8(ascii: "\""))
      case 48...55:
        var value = UInt8(escaped.value - 48)
        var consumed = 1
        while consumed < 3, index + 1 + consumed < scalars.count {
          let next = scalars[index + 1 + consumed].value
          guard (48...55).contains(next) else { break }
          value = value * 8 + UInt8(next - 48)
          consumed += 1
        }
        bytes.append(value)
        index += consumed + 1
        continue
      default:
        bytes.append(contentsOf: String(escaped).utf8)
      }
      index += 2
    }
    // Git permits byte escapes that are not valid UTF-8; keep an invalid path from
    // aborting an otherwise renderable patch.
    return String(bytes: bytes, encoding: .utf8) ?? ""
  }

  private static func normalizePath(_ path: String) -> String? {
    guard path != "/dev/null" else { return nil }
    if path.hasPrefix("a/") || path.hasPrefix("b/") {
      return String(path.dropFirst(2))
    }
    return path
  }

  private static func malformed(line: Int, reason: String) -> DiffError {
    DiffError(kind: .malformedPatch, line: line, errorDescription: reason)
  }

  private static func checkCancellation() throws {
    if Task.isCancelled {
      throw CancellationError()
    }
  }
}
