import Foundation

internal enum LanguageDetector {
  static func detect(
    explicit: DiffLanguage?,
    newPath: String?,
    oldPath: String?,
    lines: [String]
  ) -> DiffLanguage {
    if let explicit {
      return explicit
    }
    if let language = language(forPath: newPath) ?? language(forPath: oldPath) {
      return language
    }
    if let first = lines.first?.trimmingCharacters(in: .whitespaces), first.hasPrefix("#!") {
      let parts = first.dropFirst(2).split { $0 == " " || $0 == "\t" }
      let firstCommand = parts.first.map(String.init) ?? ""
      let firstInterpreter = URL(fileURLWithPath: firstCommand).lastPathComponent.lowercased()
      let interpreterPath: String
      if firstInterpreter == "env" {
        interpreterPath = parts.dropFirst().first(where: { !$0.hasPrefix("-") }).map(String.init) ?? ""
      } else {
        interpreterPath = firstCommand
      }
      let interpreter = URL(fileURLWithPath: interpreterPath).lastPathComponent.lowercased()
      if interpreter == "python" || interpreter.hasPrefix("python3") {
        return .python
      }
      if ["bash", "zsh", "sh", "dash", "ksh"].contains(interpreter) {
        return .shell
      }
    }
    let content = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    if looksLikeJSON(content) {
      return .json
    }
    if looksLikeXML(content) {
      return .xml
    }
    return .plainText
  }

  private static func looksLikeJSON(_ content: String) -> Bool {
    guard content.first == "{" || content.first == "[",
      let data = content.data(using: .utf8),
      let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    else {
      return false
    }
    return value is [String: Any] || value is [Any]
  }

  private static func looksLikeXML(_ content: String) -> Bool {
    if content.hasPrefix("<?xml") || content.hasPrefix("<!DOCTYPE") {
      return true
    }
    guard content.first == "<", let second = content.dropFirst().first,
      second.isLetter || second == "!" || second == "?"
    else {
      return false
    }
    return content.contains("</") || content.contains("/>") || content.hasPrefix("<plist")
  }

  private static func language(forPath path: String?) -> DiffLanguage? {
    guard let path else { return nil }
    let extensionName = URL(fileURLWithPath: path).pathExtension.lowercased()
    switch extensionName {
    case "swift": return .swift
    case "m", "mm", "h": return .objectiveC
    case "c": return .c
    case "cc", "cpp", "cxx", "hpp": return .cpp
    case "js", "jsx": return .javascript
    case "ts", "tsx": return .typescript
    case "json": return .json
    case "yaml", "yml": return .yaml
    case "xml", "plist", "html": return .xml
    case "md", "markdown": return .markdown
    case "py": return .python
    case "sh", "bash", "zsh": return .shell
    case "": return nil
    default: return nil
    }
  }
}

internal enum SyntaxTokenizer {
  private static let cFamilyKeywords: Set<String> = [
    "actor", "async", "await", "bool", "break", "case", "catch", "class", "const",
    "continue", "default", "defer", "do", "else", "enum", "extension", "false", "for",
    "func", "guard", "if", "import", "in", "init", "internal", "let", "namespace",
    "nil", "private", "protocol", "public", "return", "self", "static", "struct", "switch",
    "throw", "throws", "true", "try", "typealias", "var", "while", "with", "template",
    "typename", "using", "void", "int", "char", "float", "double", "include", "define",
  ]
  private static let scriptingKeywords: Set<String> = [
    "and", "as", "async", "await", "break", "class", "def", "elif", "else", "False", "for",
    "from", "function", "if", "import", "in", "is", "let", "None", "not", "null", "or",
    "pass", "print", "return", "True", "var", "while", "with", "yield", "const", "export",
  ]

  static func tokenize(_ line: String, language: DiffLanguage) -> [DiffToken] {
    if language == .plainText { return [] }
    if isMalformed(line, language: language) { return [] }
    switch language {
    case .json: return tokenizeJSON(line)
    case .xml: return tokenizeXML(line)
    case .markdown: return tokenizeMarkdown(line)
    default: break
    }
    let characters = line.map(String.init)
    let keywords = keywordSet(for: language)
    var tokens: [DiffToken] = []
    var index = 0

    while index < characters.count {
      let character = characters[index]
      if character == " " || character == "\t" {
        index += 1
        continue
      }

      if isCommentStart(characters, at: index, language: language) {
        let kind: TokenKind =
          index == 0 && character == "#" && language == .shell
          ? .directive
          : .comment
        tokens.append(
          token(line: line, characters: characters, start: index, end: characters.count, kind: kind)
        )
        break
      }

      if character == "\"" || character == "'" || character == "`" {
        let quote = character
        var end = index + 1
        var escaped = false
        while end < characters.count {
          if escaped {
            escaped = false
          } else if characters[end] == "\\" {
            escaped = true
          } else if characters[end] == quote {
            end += 1
            break
          }
          end += 1
        }
        if end <= characters.count {
          tokens.append(
            token(line: line, characters: characters, start: index, end: end, kind: .string))
          index = end
          continue
        }
      }

      if character.first?.isNumber == true {
        var end = index + 1
        while end < characters.count,
          characters[end].first?.isNumber == true || characters[end] == "." {
          end += 1
        }
        tokens.append(
          token(line: line, characters: characters, start: index, end: end, kind: .number))
        index = end
        continue
      }

      if isIdentifierStart(character) {
        var end = index + 1
        while end < characters.count, isIdentifierContinuation(characters[end]) {
          end += 1
        }
        let word = characters[index..<end].joined()
        let next = nextNonWhitespaceIndex(characters, from: end)
        let kind: TokenKind
        if keywords.contains(word) {
          kind = .keyword
        } else if language == .json, next < characters.count, characters[next] == ":" {
          kind = .property
        } else if word.first?.isUppercase == true {
          kind = .type
        } else {
          kind = .identifier
        }
        tokens.append(token(line: line, characters: characters, start: index, end: end, kind: kind))
        index = end
        continue
      }

      if ",.;:(){}[]<>+-=*/!&|?".contains(character) {
        tokens.append(
          token(
            line: line, characters: characters, start: index, end: index + 1, kind: .punctuation))
      }
      index += 1
    }
    return tokens
  }

  private static func tokenizeJSON(_ line: String) -> [DiffToken] {
    let characters = line.map(String.init)
    var tokens: [DiffToken] = []
    var index = 0
    while index < characters.count {
      let character = characters[index]
      if character.allSatisfy(\.isWhitespace) {
        index += 1
        continue
      }
      if character == "\"" {
        let end = quotedEnd(in: characters, from: index)
        let next = nextNonWhitespaceIndex(characters, from: end)
        tokens.append(
          token(
            line: line,
            characters: characters,
            start: index,
            end: end,
            kind: next < characters.count && characters[next] == ":" ? .property : .string
          )
        )
        index = end
        continue
      }
      if character.first?.isNumber == true || character == "-" {
        var end = index + 1
        while end < characters.count,
          characters[end].first?.isNumber == true || characters[end] == "." {
          end += 1
        }
        tokens.append(token(line: line, characters: characters, start: index, end: end, kind: .number))
        index = end
        continue
      }
      if isIdentifierStart(character) {
        var end = index + 1
        while end < characters.count, isIdentifierContinuation(characters[end]) {
          end += 1
        }
        let word = characters[index..<end].joined()
        let kind: TokenKind = ["true", "false", "null"].contains(word) ? .keyword : .identifier
        tokens.append(token(line: line, characters: characters, start: index, end: end, kind: kind))
        index = end
        continue
      }
      if "{}[],:".contains(character) {
        tokens.append(
          token(line: line, characters: characters, start: index, end: index + 1, kind: .punctuation)
        )
      }
      index += 1
    }
    return tokens
  }

  private static func tokenizeXML(_ line: String) -> [DiffToken] {
    let characters = line.map(String.init)
    var tokens: [DiffToken] = []
    var index = 0
    var inTag = false
    while index < characters.count {
      let character = characters[index]
      if character == "<" || character == ">" {
        tokens.append(
          token(line: line, characters: characters, start: index, end: index + 1, kind: .punctuation)
        )
        inTag = character == "<"
        index += 1
        continue
      }
      if character == "\"" || character == "'" {
        let end = quotedEnd(in: characters, from: index)
        tokens.append(token(line: line, characters: characters, start: index, end: end, kind: .string))
        index = end
        continue
      }
      if inTag, isIdentifierStart(character) {
        var end = index + 1
        while end < characters.count, isIdentifierContinuation(characters[end]) {
          end += 1
        }
        let next = nextNonWhitespaceIndex(characters, from: end)
        let kind: TokenKind = next < characters.count && characters[next] == "=" ? .property : .type
        tokens.append(token(line: line, characters: characters, start: index, end: end, kind: kind))
        index = end
        continue
      }
      index += 1
    }
    return tokens
  }

  private static func tokenizeMarkdown(_ line: String) -> [DiffToken] {
    let characters = line.map(String.init)
    var tokens: [DiffToken] = []
    let firstNonWhitespace = characters.firstIndex { !$0.allSatisfy(\.isWhitespace) }
    if let firstNonWhitespace, characters[firstNonWhitespace] == "#" {
      var end = firstNonWhitespace
      while end < characters.count, characters[end] == "#" { end += 1 }
      tokens.append(
        token(line: line, characters: characters, start: firstNonWhitespace, end: end, kind: .directive)
      )
    }
    var index = 0
    while index < characters.count {
      guard characters[index] == "`" else {
        index += 1
        continue
      }
      let end = quotedEnd(in: characters, from: index)
      tokens.append(token(line: line, characters: characters, start: index, end: end, kind: .string))
      index = end
    }
    return tokens.sorted { $0.range.location < $1.range.location }
  }

  private static func quotedEnd(in characters: [String], from index: Int) -> Int {
    let quote = characters[index]
    var end = index + 1
    var escaped = false
    while end < characters.count {
      if escaped {
        escaped = false
      } else if characters[end] == "\\" {
        escaped = true
      } else if characters[end] == quote {
        return end + 1
      }
      end += 1
    }
    return end
  }

  private static func keywordSet(for language: DiffLanguage) -> Set<String> {
    switch language {
    case .python, .javascript, .typescript, .shell, .yaml:
      return scriptingKeywords
    case .json, .xml, .markdown, .plainText:
      return []
    case .swift, .objectiveC, .c, .cpp:
      return cFamilyKeywords
    }
  }

  private static func isCommentStart(
    _ characters: [String],
    at index: Int,
    language: DiffLanguage
  ) -> Bool {
    if characters[index] == "#" {
      return language == .python || language == .shell || language == .yaml || language == .markdown
    }
    return characters[index] == "/"
      && index + 1 < characters.count
      && (characters[index + 1] == "/" || characters[index + 1] == "*")
  }

  private static func isMalformed(_ line: String, language: DiffLanguage) -> Bool {
    guard language != .plainText else { return false }
    if language == .json {
      return isMalformedJSONLine(line)
    }
    var quote: String?
    var escaped = false
    for character in line.map(String.init) {
      if escaped {
        escaped = false
      } else if character == "\\" {
        escaped = true
      } else if let currentQuote = quote {
        if character == currentQuote {
          quote = nil
        }
      } else if character == "\"" || character == "'" {
        quote = character
      }
    }
    if quote != nil && !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
      return true
    }
    if language == .xml {
      return line.contains("<") && !line.contains(">")
    }
    return false
  }

  private static func isMalformedJSONLine(_ line: String) -> Bool {
    var stack: [Character] = []
    var quoted = false
    var escaped = false
    for character in line {
      if quoted {
        if escaped {
          escaped = false
        } else if character == "\\" {
          escaped = true
        } else if character == "\"" {
          quoted = false
        }
        continue
      }

      switch character {
      case "\"": quoted = true
      case "{", "[": stack.append(character)
      case "}":
        guard stack.popLast() == "{" else { return true }
      case "]":
        guard stack.popLast() == "[" else { return true }
      default: break
      }
    }
    // A container may continue on another line, but an unterminated string
    // cannot be highlighted safely as a JSON token on this line.
    return quoted
  }

  private static func isIdentifierStart(_ value: String) -> Bool {
    guard let scalar = value.unicodeScalars.first else { return false }
    return scalar.properties.isAlphabetic || value == "_"
  }

  private static func isIdentifierContinuation(_ value: String) -> Bool {
    isIdentifierStart(value) || value.first?.isNumber == true
  }

  private static func nextNonWhitespaceIndex(_ characters: [String], from index: Int) -> Int {
    var result = index
    while result < characters.count, characters[result].allSatisfy(\.isWhitespace) {
      result += 1
    }
    return result
  }

  private static func token(
    line: String,
    characters: [String],
    start: Int,
    end: Int,
    kind: TokenKind
  ) -> DiffToken {
    let prefix = characters.prefix(start).joined()
    let value = characters[start..<end].joined()
    return DiffToken(
      range: UTF16Range(location: prefix.utf16Length, length: value.utf16Length),
      kind: kind
    )
  }
}

internal actor SyntaxTokenCache {
  private struct Entry: Sendable {
    let tokens: [DiffToken]
    let cost: Int
    let stamp: UInt64
  }

  private var entries: [String: Entry] = [:]
  private var stamp: UInt64 = 0
  private(set) var cost = 0
  let ceiling: Int

  init(ceiling: Int = 4 * 1024 * 1024) {
    self.ceiling = ceiling
  }

  func tokens(for line: String, language: DiffLanguage, version: Int = 2) -> [DiffToken] {
    let key = key(for: line, language: language, version: version)
    if let entry = entries[key] {
      stamp &+= 1
      entries[key] = Entry(tokens: entry.tokens, cost: entry.cost, stamp: stamp)
      return entry.tokens
    }
    let value = SyntaxTokenizer.tokenize(line, language: language)
    let tokenCost = value.count.multipliedReportingOverflow(by: 16)
    let lineCost = line.utf8.count.addingReportingOverflow(tokenCost.partialValue)
    let entryCost = tokenCost.overflow || lineCost.overflow ? Int.max : lineCost.partialValue
    guard entryCost <= ceiling else { return value }
    stamp &+= 1
    entries[key] = Entry(tokens: value, cost: entryCost, stamp: stamp)
    let updatedCost = cost.addingReportingOverflow(entryCost)
    cost = updatedCost.overflow ? Int.max : updatedCost.partialValue
    evictIfNeeded()
    return value
  }

  func contains(_ line: String, language: DiffLanguage, version: Int = 2) -> Bool {
    entries[key(for: line, language: language, version: version)] != nil
  }

  func clearNonVisible() {
    entries.removeAll(keepingCapacity: true)
    cost = 0
  }

  private func key(for line: String, language: DiffLanguage, version: Int) -> String {
    "\(version)|\(language.rawValue)|\(line.utf8.count)|\(stableDigest(line))"
  }

  private func evictIfNeeded() {
    while cost > ceiling, let oldest = entries.min(by: { $0.value.stamp < $1.value.stamp }) {
      entries.removeValue(forKey: oldest.key)
      cost -= oldest.value.cost
    }
  }
}

internal func stableDigest(_ value: String) -> String {
  var hash: UInt64 = 14_695_981_039_346_656_037
  for byte in value.utf8 {
    hash ^= UInt64(byte)
    hash = hash &* 1_099_511_628_211
  }
  return String(hash, radix: 16)
}
