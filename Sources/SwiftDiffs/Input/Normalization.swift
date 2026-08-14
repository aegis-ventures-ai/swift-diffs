import Foundation

internal enum InputNormalizer {
  static let maximumLineCount = 1_000_000
  static let maximumSourceBytes = 64 * 1024 * 1024

  static func normalize(_ contents: String) throws -> NormalizedText {
    try DiffSignposts.interval("input normalization") {
      guard contents.utf8.count <= maximumSourceBytes else {
        throw DiffError(
          kind: .resourceLimit,
          errorDescription: "The source exceeds the supported input size."
        )
      }

    var lines: [String] = []
    lines.reserveCapacity(min(contents.utf8.count / 32 + 1, 8_192))
    var lineStart = contents.unicodeScalars.startIndex
    var index = lineStart
    var finalNewline = false
    var scannedScalars = 0

    while index < contents.unicodeScalars.endIndex {
      scannedScalars += 1
      if scannedScalars.isMultiple(of: 1_024) {
        try Task.checkCancellation()
      }
      let scalar = contents.unicodeScalars[index]
      guard scalar == "\n" || scalar == "\r" else {
        index = contents.unicodeScalars.index(after: index)
        continue
      }

      lines.append(String(contents.unicodeScalars[lineStart..<index]))
      finalNewline = true
      let afterTerminator = contents.unicodeScalars.index(after: index)
      if scalar == "\r", afterTerminator < contents.unicodeScalars.endIndex,
        contents.unicodeScalars[afterTerminator] == "\n" {
        index = contents.unicodeScalars.index(after: afterTerminator)
      } else {
        index = afterTerminator
      }
      lineStart = index

      guard lines.count <= maximumLineCount else {
        throw DiffError(
          kind: .resourceLimit,
          errorDescription: "The source contains too many logical lines."
        )
      }
    }

    if lineStart < contents.unicodeScalars.endIndex {
      lines.append(String(contents.unicodeScalars[lineStart..<contents.unicodeScalars.endIndex]))
      finalNewline = false
    }

    guard lines.count <= maximumLineCount else {
      throw DiffError(
        kind: .resourceLimit,
        errorDescription: "The source contains too many logical lines."
      )
    }
      return NormalizedText(lines: lines, hasFinalNewline: finalNewline)
    }
  }

  static func file(_ file: DiffFile) throws -> NormalizedFile {
    NormalizedFile(
      path: file.path,
      contents: try normalize(file.contents),
      language: file.language
    )
  }
}

internal extension NormalizedText {
  var reconstructed: String {
    guard !lines.isEmpty else {
      return ""
    }
    let body = lines.joined(separator: "\n")
    return hasFinalNewline ? body + "\n" : body
  }
}

internal extension String {
  var utf16Length: Int {
    utf16.count
  }

  func utf16Range() -> UTF16Range {
    UTF16Range(location: 0, length: utf16Length)
  }
}
