import Foundation
import SwiftUI

/// The source supplied to a diff view.
public enum DiffInput: Hashable, Sendable {
  /// A unified or Git-style patch.
  case unifiedPatch(String)

  /// Two versions of one file. Either side may be `nil` for an added or deleted file.
  case files(old: DiffFile?, new: DiffFile?)
}

/// One source file supplied to a comparison.
public struct DiffFile: Hashable, Sendable {
  /// The optional path used for the file header and language detection.
  public var path: String?

  /// The complete source contents.
  public var contents: String

  /// An explicit language, or `nil` to request conservative automatic detection.
  public var language: DiffLanguage?

  /// Creates a source file.
  public init(
    path: String? = nil,
    contents: String,
    language: DiffLanguage? = nil
  ) {
    self.path = path
    self.contents = contents
    self.language = language
  }
}

/// The supported lightweight syntax-highlighting languages.
public enum DiffLanguage: String, CaseIterable, Hashable, Sendable {
  case swift
  case objectiveC
  case c
  case cpp
  case javascript
  case typescript
  case json
  case yaml
  case xml
  case markdown
  case python
  case shell
  case plainText
}

/// The visual arrangement of a prepared diff.
public enum DiffLayout: Hashable, Sendable {
  /// Side-by-side rendering, the native default on macOS.
  case automatic

  /// Render old and new rows in one document.
  case unified

  /// Render old and new rows in independently horizontally scrolling panes.
  case sideBySide

  internal var resolved: DiffLayout {
    switch self {
    case .automatic:
      return .sideBySide
    case .unified, .sideBySide:
      return self
    }
  }
}

/// The appearance palette used by a diff view.
public enum DiffAppearance: Hashable, Sendable {
  /// Follow the host system appearance.
  case system

  /// Use the light palette.
  case light

  /// Use the dark palette.
  case dark

}

/// Controls how unchanged context is presented.
public struct DiffContext: Hashable, Sendable {
  /// The number of unchanged rows retained before every changed region.
  public let leading: UInt

  /// The number of unchanged rows retained after every changed region.
  public let trailing: UInt

  /// The minimum hidden run length that is replaced by a fold row.
  public let minimumHiddenLines: UInt

  /// A context policy that leaves every prepared row visible.
  public static let expanded = Self(leading: 0, trailing: 0, minimumHiddenLines: .max)

  /// Creates a collapsible context policy.
  public static func collapsible(
    leading: UInt = 3,
    trailing: UInt = 3,
    minimumHiddenLines: UInt = 8
  ) -> Self {
    Self(
      leading: leading,
      trailing: trailing,
      minimumHiddenLines: minimumHiddenLines
    )
  }

  internal init(leading: UInt, trailing: UInt, minimumHiddenLines: UInt) {
    self.leading = leading
    self.trailing = trailing
    self.minimumHiddenLines = minimumHiddenLines
  }
}

/// Options controlling the presentation of a diff.
public struct DiffConfiguration: Hashable, Sendable {
  /// The selected unified or split layout.
  public var layout: DiffLayout

  /// The selected color appearance.
  public var appearance: DiffAppearance

  /// The unchanged-context folding policy.
  public var context: DiffContext

  /// Creates diff presentation options.
  public init(
    layout: DiffLayout = .automatic,
    appearance: DiffAppearance = .system,
    context: DiffContext = .collapsible()
  ) {
    self.layout = layout
    self.appearance = appearance
    self.context = context
  }
}

/// A structured preparation failure.
public struct DiffError: Error, LocalizedError, Equatable, Sendable {
  /// The category of failure.
  public enum Kind: Hashable, Sendable {
    case invalidInput
    case malformedPatch
    case unsupportedPatch
    case resourceLimit
  }

  /// The structured category.
  public let kind: Kind

  /// The one-based patch line when a failure can be located there.
  public let line: Int?

  /// A concise user-facing explanation without source-content dumps.
  public let errorDescription: String?

  /// Creates a structured preparation failure.
  public init(kind: Kind, line: Int? = nil, errorDescription: String? = nil) {
    self.kind = kind
    self.line = line
    self.errorDescription = errorDescription
  }
}

/// An asynchronously prepared, immutable diff document.
public struct DiffDocument: Sendable {
  internal let prepared: PreparedDiff
  internal let identity: UUID

  internal init(prepared: PreparedDiff) {
    self.prepared = prepared
    identity = UUID()
  }
}

/// A native SwiftUI read-only diff viewer.
public struct DiffView: View {
  private let input: DiffInput?
  private let document: DiffDocument?
  private let configuration: DiffConfiguration

  /// Creates a view that prepares the supplied input asynchronously.
  public init(
    _ input: DiffInput,
    configuration: DiffConfiguration = .init()
  ) {
    self.input = input
    document = nil
    self.configuration = configuration
  }

  /// Creates a view for a document that has already been prepared.
  public init(
    document: DiffDocument,
    configuration: DiffConfiguration = .init()
  ) {
    input = nil
    self.document = document
    self.configuration = configuration
  }

  /// The diff content, loading state, or accessible error state.
  public var body: some View {
    DiffViewContent(
      input: input,
      document: document,
      configuration: configuration
    )
  }
}
