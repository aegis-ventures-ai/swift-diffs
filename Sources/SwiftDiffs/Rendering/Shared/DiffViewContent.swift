import Foundation
import SwiftUI

@MainActor
internal struct DiffViewContent: View {
  private let input: DiffInput?
  private let document: DiffDocument?
  private let configuration: DiffConfiguration
  @State private var state: ViewState
  @State private var expandedFoldIDs: Set<String>
  @State private var expandedFoldLineCounts: [String: Int]
  @State private var loadRevision = RevisionLedger()
  @State private var renderRevision = RevisionLedger()
  @State private var renderRequestRevision = RevisionLedger()
  @State private var renderState: RenderState

  init(input: DiffInput?, document: DiffDocument?, configuration: DiffConfiguration) {
    self.input = input
    self.document = document
    self.configuration = configuration
    _state = SwiftUI.State(initialValue: document.map { ViewState.ready($0) } ?? .loading)
    _expandedFoldIDs = SwiftUI.State(initialValue: [])
    _expandedFoldLineCounts = SwiftUI.State(initialValue: [:])
    _renderState = SwiftUI.State(initialValue: .loading)
  }

  var body: some View {
    let renderRequest = RenderRequest(
      documentRevision: renderRevision.current,
      configuration: configuration,
      expandedFoldIDs: expandedFoldIDs,
      expandedFoldLineCounts: expandedFoldLineCounts
    )
    content
    .task(id: LoadRequest(input: input, documentID: document?.identity)) {
      if let document {
        loadRevision.advance()
        state = .ready(document)
        renderState = .loading
        expandedFoldIDs.removeAll()
        expandedFoldLineCounts.removeAll()
        renderRevision.advance()
        return
      }
      guard let input else { return }
      let revision = loadRevision.advance()
      renderState = .loading
      expandedFoldIDs.removeAll()
      expandedFoldLineCounts.removeAll()
      do {
        let prepared = try await DiffDocument.prepare(from: input)
        guard loadRevision.isCurrent(revision) else { return }
        state = .ready(prepared)
        renderRevision.advance()
      } catch is CancellationError {
        // A newer input owns the view; cancellation is not a user-facing failure.
      } catch let error as DiffError {
        guard loadRevision.isCurrent(revision) else { return }
        state = .failed(error)
      } catch {
        guard loadRevision.isCurrent(revision) else { return }
        state = .failed(
          DiffError(
            kind: .resourceLimit,
            errorDescription: "The diff could not be prepared."
          )
        )
      }
    }
    .onChange(of: renderRequest) { _, _ in
      renderRequestRevision.advance()
    }
    .task(id: renderRequest) {
      guard case let .ready(document) = state else { return }
      let documentRevision = renderRevision.current
      let requestRevision = renderRequestRevision.current
      let context = configuration.context
      let foldIDs = expandedFoldIDs
      let foldLineCounts = expandedFoldLineCounts
      renderState = .loading
      let renderTask = Task.detached(priority: .userInitiated) {
        try Task.checkCancellation()
        return try DiffRenderDocuments.makeCancellable(
          from: document.prepared,
          context: context,
          expandedFoldIDs: foldIDs,
          expandedFoldLineCounts: foldLineCounts
        )
      }
      do {
        let renderDocuments = try await withTaskCancellationHandler {
          try await renderTask.value
        } onCancel: {
          renderTask.cancel()
        }
        try Task.checkCancellation()
        guard renderRevision.isCurrent(documentRevision),
          renderRequestRevision.isCurrent(requestRevision)
        else {
          return
        }
        renderState = .ready(renderDocuments)
      } catch is CancellationError {
        // A newer render request owns the view; keep the neutral loading state.
      } catch {
        // The detached task only throws for cancellation. Keep this defensive
        // branch off the main actor if that implementation ever changes.
      }
    }
  }

  @ViewBuilder
  private var content: some View {
    switch state {
      case .loading:
        ProgressView("Preparing diff")
          .accessibilityIdentifier("swift-diffs-loading")
      case let .ready(document):
        switch renderState {
        case .loading:
          ProgressView("Rendering diff")
            .accessibilityIdentifier("swift-diffs-rendering")
        case let .ready(renderDocuments):
          PlatformDiffView(
            document: document,
            renderDocuments: renderDocuments,
            configuration: configuration,
            expandedFoldIDs: expandedFoldIDs,
            onFoldToggle: { foldID, action in
              let foldSignpost = DiffSignposts.begin("fold updates")
              defer { DiffSignposts.end("fold updates", foldSignpost) }
              switch action {
              case .toggle:
                if expandedFoldIDs.contains(foldID) {
                  expandedFoldIDs.remove(foldID)
                } else {
                  expandedFoldIDs.insert(foldID)
                }
                expandedFoldLineCounts.removeValue(forKey: foldID)
              case .expandAll:
                expandedFoldIDs.insert(foldID)
                expandedFoldLineCounts.removeValue(forKey: foldID)
              case let .expandLines(count):
                guard !expandedFoldIDs.contains(foldID) else { return }
                expandedFoldLineCounts[foldID, default: 0] += count
              case .collapse:
                expandedFoldIDs.remove(foldID)
                expandedFoldLineCounts.removeValue(forKey: foldID)
              }
            }
          )
        }
      case let .failed(error):
        VStack(spacing: 8) {
          Text("Unable to prepare diff")
            .font(.headline)
          Text(error.errorDescription ?? "The supplied diff could not be rendered.")
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
        }
        .padding()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("swift-diffs-error")
    }
  }

  private struct RenderRequest: Hashable {
    let documentRevision: Int
    let configuration: DiffConfiguration
    let expandedFoldIDs: Set<String>
    let expandedFoldLineCounts: [String: Int]
  }

  private struct LoadRequest: Hashable {
    let input: DiffInput?
    let documentID: UUID?
  }

  private enum ViewState {
    case loading
    case ready(DiffDocument)
    case failed(DiffError)
  }

  private enum RenderState {
    case loading
    case ready(DiffRenderDocuments)
  }
}
