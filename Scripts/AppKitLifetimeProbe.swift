import AppKit
import Darwin
import Foundation
import SwiftUI

@main
struct AppKitLifetimeProbe {
  @MainActor
  static func main() {
    let application = NSApplication.shared
    application.setActivationPolicy(.prohibited)

    let baselineReleased = probeBaselineTextView()
    let rendererReleased = probeRendererTextView()
    let hostingViewReleased = probeSwiftUIHostingView()

    print("baseline NSTextView released: \(baselineReleased)")
    print("SwiftDiffs AppKitDiffTextView released: \(rendererReleased)")
    print("SwiftUI NSHostingView released: \(hostingViewReleased)")
    exit(baselineReleased && rendererReleased && hostingViewReleased ? EXIT_SUCCESS : EXIT_FAILURE)
  }

  @MainActor
  private static func probeBaselineTextView() -> Bool {
    weak var releasedView: NSTextView?
    autoreleasepool {
      let view = makeBaselineTextView()
      releasedView = view
      withExtendedLifetime(view) {}
    }
    return waitUntilReleased { releasedView == nil }
  }

  @MainActor
  private static func makeBaselineTextView() -> NSTextView {
    NSTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 300))
  }

  @MainActor
  private static func probeRendererTextView() -> Bool {
    let contents =
      (1...320).map { "let releasedValue\($0) = \($0)" }.joined(separator: "\n") + "\n"
    guard let prepared = try? PreparationEngine.prepare(
      .files(old: nil, new: DiffFile(path: "Released.swift", contents: contents))
    ) else {
      return false
    }
    let document = PresentationModel.unifiedDocument(for: prepared, context: .expanded)

    weak var releasedView: AppKitDiffTextView?
    autoreleasepool {
      let view = AppKitDiffTextView(pane: .new)
      view.frame = NSRect(x: 0, y: 0, width: 500, height: 240)
      releasedView = view
      view.apply(renderDocument: document, language: .swift)
    }
    return waitUntilReleased { releasedView == nil }
  }

  @MainActor
  private static func probeSwiftUIHostingView() -> Bool {
    let contents =
      (1...2_000).map { "let hostedValue\($0) = \($0)" }.joined(separator: "\n") + "\n"
    guard let prepared = try? PreparationEngine.prepare(
      .files(old: nil, new: DiffFile(path: "Hosted.swift", contents: contents))
    ) else {
      return false
    }
    let document = DiffDocument(prepared: prepared)
    let rootView = DiffView(
      document: document,
      configuration: DiffConfiguration(
        layout: .unified,
        appearance: .light,
        context: .expanded
      )
    )

    weak var releasedView: NSHostingView<DiffView>?
    autoreleasepool {
      let view = NSHostingView(rootView: rootView)
      view.frame = NSRect(x: 0, y: 0, width: 600, height: 320)
      releasedView = view
      view.layoutSubtreeIfNeeded()
      _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
    }
    return waitUntilReleased { releasedView == nil }
  }

  @MainActor
  private static func waitUntilReleased(_ predicate: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(2)
    while !predicate(), Date() < deadline {
      _ = autoreleasepool {
        RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
      }
    }
    return predicate()
  }
}
