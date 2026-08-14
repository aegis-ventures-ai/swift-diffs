import SwiftUI

internal enum GutterPresentation {
  static func lineNumber(
    for row: RenderRow,
    pane: DiffSide,
    sideBySide: Bool = false
  ) -> Int? {
    if sideBySide {
      return pane == .old ? row.oldLine : row.newLine
    }
    switch pane {
    case .old:
      return row.oldLine ?? row.newLine
    case .new:
      return row.newLine ?? row.oldLine
    }
  }
}

internal struct PlatformDiffView: View {
  let document: DiffDocument
  let renderDocuments: DiffRenderDocuments
  let configuration: DiffConfiguration
  let expandedFoldIDs: Set<String>
  let onFoldToggle: (String, FoldAction) -> Void

  var body: some View {
    renderer
      .preferredColorScheme(preferredColorScheme)
      .contextMenu {
        if let oldSource = completeSource(for: .old) {
          Button("Copy old file") {
            PlatformClipboard.copy(oldSource)
          }
          .accessibilityIdentifier("swift-diffs-copy-old")
        }
        if let newSource = completeSource(for: .new) {
          Button("Copy new file") {
            PlatformClipboard.copy(newSource)
          }
          .accessibilityIdentifier("swift-diffs-copy-new")
        }
      }
  }

  @ViewBuilder
  private var renderer: some View {
    AppKitDiffView(
      document: document,
      renderDocuments: renderDocuments,
      configuration: configuration,
      expandedFoldIDs: expandedFoldIDs,
      onFoldToggle: onFoldToggle
    )
  }

  private var preferredColorScheme: ColorScheme? {
    switch configuration.appearance {
    case .system: return nil
    case .light: return .light
    case .dark: return .dark
    }
  }

  private func completeSource(for side: DiffSide) -> String? {
    let values = document.prepared.files.compactMap { file -> String? in
      switch side {
      case .old: return file.oldSource
      case .new: return file.newSource
      }
    }
    guard !values.isEmpty else { return nil }
    return values.joined(separator: "\n")
  }
}
