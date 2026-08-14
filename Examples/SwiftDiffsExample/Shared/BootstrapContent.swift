import AppKit
import SwiftDiffs
import SwiftUI

struct BootstrapContent: View {
  let validation: ValidationLaunchConfiguration
  @Environment(\.colorScheme) private var colorScheme
  @State private var fixtureID: String
  @State private var layout: ValidationLayout
  @State private var appearance: ValidationAppearance
  @State private var context: ValidationContext

  init(validation: ValidationLaunchConfiguration) {
    self.validation = validation
    _fixtureID = State(initialValue: validation.fixtureID ?? "standard")
    _layout = State(initialValue: validation.layout)
    _appearance = State(initialValue: validation.appearance)
    _context = State(initialValue: validation.context)
  }

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 8) {
        HStack {
          Text("Swift Diffs example")
            .font(.headline)
            .foregroundStyle(headerTextColor)
            .accessibilityIdentifier("swift-diffs-example-bootstrap")
          Spacer()
          Text(validation.fixtureID ?? "demo")
            .font(.footnote)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("swift-diffs-fixture")
        }
        .padding(.horizontal)

        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 12) {
            fixturePicker()
            layoutPicker()
            appearancePicker()
            contextPicker()
          }
          .padding(.horizontal)
        }
        .padding(.bottom, 8)
      }
      .background(headerBackgroundColor)

      DiffView(
        DemoFixtures.input(for: fixtureID),
        configuration: DiffConfiguration(
          layout: layout.diffLayout,
          appearance: appearance.diffAppearance,
          context: context.diffContext
        )
      )
      .preferredColorScheme(appearance.colorScheme)
      .accessibilityIdentifier("swift-diffs-view")
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Swift Diffs example")
    .preferredColorScheme(appearance.colorScheme)
  }

  private var headerTextColor: Color {
    colorScheme == .dark ? .white : .black
  }

  private var headerBackgroundColor: Color {
    colorScheme == .dark ? .black : .white
  }

  @ViewBuilder
  private func fixturePicker() -> some View {
    ValidationMenuButton(
      label: "Fixture",
      value: fixtureID,
      options: [
        .init(title: "Bootstrap", value: "bootstrap"),
        .init(title: "Standard", value: "standard"),
        .init(title: "Multi-file", value: "multi-file"),
        .init(title: "Large", value: "large"),
        .init(title: "Files", value: "files"),
        .init(title: "Binary", value: "binary"),
        .init(title: "Binary + text", value: "binary-text"),
        .init(title: "Malformed", value: "malformed"),
        .init(title: "Combined", value: "combined"),
        .init(title: "Unicode", value: "unicode"),
      ],
      accessibilityIdentifier: "swift-diffs-fixture-picker",
      onSelect: { fixtureID = $0 }
    )
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder
  private func layoutPicker() -> some View {
    ValidationMenuButton(
      label: "Layout",
      value: layout.rawValue,
      options: [
        .init(title: "Automatic", value: ValidationLayout.automatic.rawValue),
        .init(title: "Unified", value: ValidationLayout.unified.rawValue),
        .init(title: "Side by side", value: ValidationLayout.sideBySide.rawValue),
      ],
      accessibilityIdentifier: "swift-diffs-layout-picker",
      onSelect: { value in
        if let selected = ValidationLayout(rawValue: value) {
          layout = selected
        }
      }
    )
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder
  private func appearancePicker() -> some View {
    ValidationMenuButton(
      label: "Appearance",
      value: appearance.rawValue,
      options: [
        .init(title: "System", value: ValidationAppearance.system.rawValue),
        .init(title: "Light", value: ValidationAppearance.light.rawValue),
        .init(title: "Dark", value: ValidationAppearance.dark.rawValue),
      ],
      accessibilityIdentifier: "swift-diffs-appearance-picker",
      onSelect: { value in
        if let selected = ValidationAppearance(rawValue: value) {
          appearance = selected
        }
      }
    )
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder
  private func contextPicker() -> some View {
    ValidationMenuButton(
      label: "Context",
      value: context.rawValue,
      options: [
        .init(title: "Collapsed", value: ValidationContext.collapsed.rawValue),
        .init(title: "Expanded", value: ValidationContext.expanded.rawValue),
      ],
      accessibilityIdentifier: "swift-diffs-context-picker",
      onSelect: { value in
        if let selected = ValidationContext(rawValue: value) {
          context = selected
        }
      }
    )
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct ValidationMenuOption {
  let title: String
  let value: String
}

private struct ValidationMenuButton: NSViewRepresentable {
  let label: String
  let value: String
  let options: [ValidationMenuOption]
  let accessibilityIdentifier: String
  let onSelect: (String) -> Void

  func makeCoordinator() -> Coordinator {
    Coordinator(onSelect: onSelect)
  }

  func makeNSView(context: Context) -> NSPopUpButton {
    let button = NSPopUpButton(frame: .zero, pullsDown: true)
    configure(button, coordinator: context.coordinator)
    return button
  }

  func updateNSView(_ button: NSPopUpButton, context: Context) {
    context.coordinator.onSelect = onSelect
    configure(button, coordinator: context.coordinator)
  }

  private func configure(_ button: NSPopUpButton, coordinator: Coordinator) {
    button.setAccessibilityLabel(label)
    button.setAccessibilityValue(value)
    button.setAccessibilityIdentifier(accessibilityIdentifier)
    button.target = coordinator
    button.action = #selector(Coordinator.selectionChanged(_:))
    button.autoenablesItems = false
    button.removeAllItems()

    // A pull-down button uses its first menu item as its static title. Keep
    // that item separate from the selectable values so the current value is
    // visible on macOS versions before `usesItemFromMenu` was introduced.
    let titleItem = NSMenuItem(
      title: "\(label): \(displayValue)",
      action: nil,
      keyEquivalent: ""
    )
    titleItem.isEnabled = false
    button.menu?.addItem(titleItem)
    for option in options {
      let item = NSMenuItem(title: option.title, action: nil, keyEquivalent: "")
      item.representedObject = option.value
      button.menu?.addItem(item)
    }
  }

  private var displayValue: String {
    options.first(where: { $0.value == value })?.title ?? value
  }

  @MainActor
  final class Coordinator: NSObject {
    var onSelect: (String) -> Void

    init(onSelect: @escaping (String) -> Void) {
      self.onSelect = onSelect
    }

    @objc func selectionChanged(_ sender: NSPopUpButton) {
      guard let value = sender.selectedItem?.representedObject as? String else { return }
      onSelect(value)
    }
  }
}

private extension ValidationLayout {
  var diffLayout: DiffLayout {
    switch self {
    case .automatic: return .automatic
    case .unified: return .unified
    case .sideBySide: return .sideBySide
    }
  }
}

private extension ValidationAppearance {
  var diffAppearance: DiffAppearance {
    switch self {
    case .system: return .system
    case .light: return .light
    case .dark: return .dark
    }
  }

  var colorScheme: ColorScheme? {
    switch self {
    case .system: return nil
    case .light: return .light
    case .dark: return .dark
    }
  }
}

private extension ValidationContext {
  var diffContext: DiffContext {
    switch self {
    case .collapsed: return .collapsible()
    case .expanded: return .expanded
    }
  }
}

private enum DemoFixtures {
  static func input(for fixtureID: String?) -> DiffInput {
    if fixtureID == "files" {
      return .files(
        old: DiffFile(
          path: "Sources/Example.swift",
          contents: oldFileContents,
          language: .swift
        ),
        new: DiffFile(
          path: "Sources/Example.swift",
          contents: newFileContents,
          language: .swift
        )
      )
    }
    return .unifiedPatch(patch(for: fixtureID))
  }

  static func patch(for fixtureID: String?) -> String {
    switch fixtureID {
    case "malformed":
      return "--- a/Example.swift\n+++ b/Example.swift\n@@ -1,2 +1,1 @@\n let value = 1\n"
    case "combined":
      return "--- a/Example.swift\n+++ b/Example.swift\n@@@ -1,1 -1,1 +1,1 @@@\n"
    case "unicode":
      return unicodePatch
    case "binary":
      return "diff --git a/image.png b/image.png\nBinary files a/image.png and b/image.png differ\n"
    case "binary-text":
      return
        "diff --git a/image.png b/image.png\nBinary files a/image.png and b/image.png differ\ndiff --git a/file.txt b/file.txt\n--- a/file.txt\n+++ b/file.txt\n@@ -1 +1 @@\n-old\n+new\n"
    case "large":
      return largePatch
    case "multi-file":
      return multiFilePatch
    default:
      return standardPatch
    }
  }

  private static let oldFileContents = """
    import Foundation

    struct Example {
      let greeting = "Hello"

      func value() -> Int {
        return 41
      }
    }
    """

  private static let newFileContents = """
    import Foundation

    struct Example {
      let greeting = "Hello, Swift"

      func value() -> Int {
        return 42
      }
    }
    """

  private static let standardPatch =
    [
      "diff --git a/Sources/Example.swift b/Sources/Example.swift",
      "index 1111111..2222222 100644",
      "--- a/Sources/Example.swift",
      "+++ b/Sources/Example.swift",
      "@@ -1,9 +1,9 @@ struct Example",
      " import Foundation",
      " ",
      " struct Example {",
      "-  let greeting = \"Hello\"",
      "+  let greeting = \"Hello, Swift\"",
      " ",
      "   func value() -> Int {",
      "     return 41",
      "-  }",
      "+    return 42",
      " }",
    ].joined(separator: "\n") + "\n"

  private static let largePatch: String = {
    let old = (1...80).map { "  let value\($0) = \($0)" }
    let new = (1...80).map {
      $0 == 40 ? "  let value\($0) = 400" : "  let value\($0) = \($0)"
    }
    var rows = ["--- a/Large.swift", "+++ b/Large.swift", "@@ -1,80 +1,80 @@"]
    for index in old.indices {
      if index == 39 {
        rows.append("-\(old[index])")
        rows.append("+\(new[index])")
      } else {
        rows.append(" \(old[index])")
      }
    }
    return rows.joined(separator: "\n")
  }()

  private static let multiFilePatch =
    [
      "diff --git a/README.md b/README.md",
      "index 1111111..2222222 100644",
      "--- a/README.md",
      "+++ b/README.md",
      "@@ -1,3 +1,3 @@",
      " # Swift Diffs",
      "-A native diff viewer.",
      "+A native SwiftUI diff viewer.",
      " Documentation follows.",
      "diff --git a/Sources/Example.swift b/Sources/Example.swift",
      "index 3333333..4444444 100644",
      "--- a/Sources/Example.swift",
      "+++ b/Sources/Example.swift",
      "@@ -1,4 +1,5 @@",
      " import Foundation",
      " ",
      "-let value = 1",
      "+let value = 2",
      "+let label = \"updated\"",
      " print(value)",
    ].joined(separator: "\n") + "\n"

  private static let unicodePatch =
    [
      "diff --git a/Unicode.swift b/Unicode.swift",
      "index 5555555..6666666 100644",
      "--- a/Unicode.swift",
      "+++ b/Unicode.swift",
      "@@ -1,4 +1,4 @@",
      " struct Example {",
      "-\tlet greeting = \"Cafe\u{301}\"",
      "+\tlet greeting = \"Café ✨\"",
      "-\tlet spaced = \"a  b\"",
      "+\tlet spaced = \"a\tb\"",
      " }",
    ].joined(separator: "\n") + "\n"
}
