# Goal

Build a native Swift library for rendering code diffs in SwiftUI applications on macOS 26 and newer. The library must remain compatible with macOS 27 while that release is in beta and after it becomes generally available.

Pierre Diffs is a reference for what good diff rendering looks and feels like. The project does not aim for feature parity, API compatibility, or a direct port of Pierre's web implementation.

## Product goals

- Provide a SwiftUI-first API for read-only diff rendering on macOS.
- Use native Foundation, SwiftUI, AppKit, and TextKit 2 throughout the rendering path. Do not use a web view.
- Render unified patches and diffs between two versions of a file.
- Support unified and side-by-side layouts, with side-by-side as the automatic macOS layout.
- Show accurate line numbers, added and removed lines, unchanged context, hunk boundaries, and inline changes.
- Provide syntax highlighting, light and dark themes, and conservative language detection.
- Stay responsive for large files and multi-file diffs by doing expensive work off the main actor and laying out only visible content.
- Support native text selection, copying, keyboard and pointer interaction, accessibility, and macOS text-size settings.
- Ship as a documented Swift Package with a small, stable public API.

## First release

The first release is a macOS-only read-only diff viewer. It includes:

- unified-patch and old-file/new-file inputs;
- unified and side-by-side presentation;
- syntax and inline change highlighting;
- collapsible unchanged context;
- file headers and line numbers;
- light, dark, and system appearances;
- native scrolling, selection, copying, keyboard, pointer, and accessibility behavior;
- virtualization and bounded caching sufficient for large diffs; and
- one macOS example application that exercises the public API.

## Compatibility policy

- The deployment target is macOS 26.0.
- The package uses Swift tools 6.2 and Swift 6 language mode. The package, example app, AppKit host tests, and UI-test build must compile with warnings as errors on the current stable Xcode release that supports macOS 26.
- While macOS 27 is in beta, the same gates must compile and the available functional suites must run with the latest validated Xcode 27 beta. A beta-only failure blocks the macOS 27 compatibility claim but does not silently raise the deployment target.
- After macOS 27 becomes generally available, release validation must rerun on its public SDK and runtime before compatibility is claimed for a release.
- The package contains no iOS target, UIKit renderer, iPhone or iPad example, or iOS validation requirement.

## Not in the first release

- iOS, iPadOS, UIKit, or mobile-specific behavior
- Editing code inside the diff
- Feature parity with Pierre Diffs
- Pixel-identical Shiki themes or support for every Shiki language
- Comments, review threads, or collaboration workflows
- Merge-conflict resolution
- Applying or rejecting patches
- Web, React, server-side rendering, or HTML output

## Success criteria

The project succeeds when a macOS 26-or-newer SwiftUI application can add the package, pass it a patch or two file versions, and present a polished native diff without building its own parser, layout engine, or syntax-highlighting pipeline.

The first release must also remain interactive during preparation and highlighting, preserve semantic correctness across supported inputs, pass the macOS 27 compatibility gate, and contain no browser-based rendering dependency. Release performance claims require the numeric budgets and baseline Mac evidence recorded in `PERFORMANCE.md`.
