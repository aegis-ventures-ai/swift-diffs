# Goal

Build a native Swift library for rendering code diffs in SwiftUI applications on iOS and macOS.

Pierre Diffs is a reference for what good diff rendering looks and feels like. The project does not aim for feature parity, API compatibility, or a direct port of Pierre's web implementation.

## Product goals

- Provide a SwiftUI-first API for read-only diff rendering.
- Use native Apple frameworks throughout the rendering path. Do not use a web view.
- Render unified patches and diffs between two versions of a file.
- Support unified and side-by-side layouts.
- Show accurate line numbers, added and removed lines, unchanged context, hunk boundaries, and inline changes.
- Provide syntax highlighting, light and dark themes, and sensible language detection.
- Stay responsive when rendering large files and multi-file diffs by doing expensive work off the main thread and laying out only visible content.
- Behave consistently across iPhone, iPad, and Mac while respecting the interaction patterns of each platform.
- Support text selection, copying, accessibility, and Dynamic Type where they make sense for a code-focused interface.
- Ship as a documented Swift Package with a small, stable public API.

## First release

The first release is a read-only diff viewer. It should include:

- unified-patch and old-file/new-file inputs;
- unified and side-by-side presentation;
- syntax and inline change highlighting;
- collapsible unchanged context;
- file headers and line numbers;
- light and dark themes;
- native scrolling, selection, copying, and accessibility;
- virtualization and caching sufficient for large diffs; and
- example iOS and macOS applications that exercise the public API.

## Not in the first release

- Editing code inside the diff
- Feature parity with Pierre Diffs
- Pixel-identical Shiki themes or support for every Shiki language
- Comments, review threads, or collaboration workflows
- Merge-conflict resolution
- Applying or rejecting patches
- Web, React, server-side rendering, or HTML output

The architecture should leave room for some of these capabilities later without making the first release carry their complexity.

## Success criteria

The project succeeds when an application can add the package, pass it a patch or two file versions, and present a polished native diff without building its own parser, layout engine, or syntax-highlighting pipeline.

The first release must also:

- remain interactive during parsing and highlighting;
- scroll smoothly on the oldest supported iPhone and Mac for agreed large-diff fixtures;
- preserve correct line numbering, hunk structure, and inline change ranges across supported inputs;
- provide equivalent core behavior on iOS and macOS; and
- contain no web view or browser-based rendering dependency.

Concrete performance budgets and the minimum supported OS versions will be set after a focused rendering prototype establishes realistic baselines.
