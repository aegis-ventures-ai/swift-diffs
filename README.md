# Swift Diffs

Swift Diffs is a native macOS Swift package for read-only code diffs in SwiftUI
applications on macOS 26 or newer. It accepts a unified/Git patch or two
versions of one file, prepares the result asynchronously, and renders it
through a TextKit 2-backed AppKit view.

Swift Diffs takes visual inspiration from [Pierre Diffs](https://diffs.com/).
It is an independent native implementation, not a port or API-compatible
wrapper.

The package requires Swift tools 6.2 and uses Swift 6 language mode.

The library is validated for source and SDK compatibility with the recorded
Xcode 27 beta on macOS 27. That is a beta compatibility result, not a final
macOS 27 or release-performance claim. [Performance documentation](docs/PERFORMANCE.md)
remains authoritative for numeric budgets and baseline hardware.

## Installation

Add Swift Diffs to the dependencies in your package manifest:

```swift
dependencies: [
  .package(
    url: "https://github.com/jeanduplessis/swift-diffs.git",
    from: "1.0.0"
  ),
]
```

Then add the library to your target:

```swift
.target(
  name: "YourApp",
  dependencies: [
    .product(name: "SwiftDiffs", package: "swift-diffs"),
  ]
)
```

## Quick start

```swift
import SwiftDiffs
import SwiftUI

struct ContentView: View {
  var body: some View {
    DiffView(
      .files(
        old: DiffFile(path: "Example.swift", contents: "let value = 1\n"),
        new: DiffFile(path: "Example.swift", contents: "let value = 2\n")
      ),
      configuration: DiffConfiguration(
        layout: .automatic,
        appearance: .system,
        context: .collapsible()
      )
    )
  }
}
```

Use `DiffDocument.prepare(from:)` when loading needs explicit progress or error
handling, or when one prepared document is reused by multiple views:

```swift
let document = try await DiffDocument.prepare(
  from: .unifiedPatch(patchText)
)
let view = DiffView(document: document, configuration: .init(layout: .unified))
```

`DiffLayout.automatic` uses side-by-side rendering on macOS. Long source lines
scroll horizontally; soft wrapping is intentionally outside the first-release scope.
The default context policy folds sufficiently long unchanged runs. Fold rows
can be activated with pointer or keyboard input and expose an accessibility
custom action.

Copying uses the native text selection but filters file headers, hunk labels,
gutters, diff markers, placeholders, and fold labels from the source written to
the platform pasteboard. When complete old/new source is available, the native
context menu also offers complete-file copy actions. Fold rows expose native
accessibility actions on macOS. The package is read-only
and does not make network requests, persist input, execute source text, or
depend on third-party runtime packages.

Supported built-in language cases are Swift, Objective-C, C, C++, JavaScript,
TypeScript, JSON, YAML, XML, Markdown, Python, shell, and plain text.
Detection prefers an explicit language, then file extension, shebang, and
conservative content signatures. Unknown or malformed syntax falls back to
plain text without rejecting the diff.

The package target has no third-party dependencies. Preparation, diffing,
folding, render-document construction, and tokenization use `Sendable`
Foundation value types away from the view body; AppKit, SwiftUI, colors,
fonts, and text storage stay at the renderer boundary.
Source rows expose their change role, available line numbers, and text to
assistive technologies; placeholders are omitted and file/hunk rows are
headings. The renderer records the required preparation, layout, tokenization,
text-storage, and fold intervals with native signposts for the prototype
performance suite. The package contains no iOS target or UIKit code.

## Checks

From the repository root:

```bash
swift test --parallel \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warnings-as-errors
swift build -c release \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warnings-as-errors
./Scripts/check-setup.sh
```

The example project is generated from
[`Examples/SwiftDiffsExample/project.yml`](Examples/SwiftDiffsExample/project.yml).
The host-unit tests cover native text storage, semantic row ranges, split
placeholders, and actual pasteboard output. The checked-in logic fixtures cover
patch metadata, quoted paths, `/dev/null`, binary degradation, malformed
patches, Unicode, final-newline markers, and deterministic old/new oracles.

The complete release runbook also requires macOS UI journeys, visual and
assistive-technology review, sanitizer runs, executable dependency inspection,
macOS 26 validation, the current macOS 27 compatibility pass, and a checked-in
physical-Mac performance baseline. Those claims are reported separately and are
not inferred from a passing build.

## License

Swift Diffs is available under the [Apache License 2.0](LICENSE).
