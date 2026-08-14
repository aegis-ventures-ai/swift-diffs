# Changelog

This file records user-visible changes to Swift Diffs.

## 1.0.0 - Unreleased

### Added

- A SwiftUI diff viewer backed by AppKit and TextKit 2 on macOS 26 and newer.
- Unified-patch and old-file/new-file inputs with structured preparation errors.
- Unified and side-by-side layouts with syntax and inline-change highlighting.
- Collapsible context, file and hunk headers, line numbers, selection, and filtered copying.
- Native keyboard, pointer, accessibility, light, dark, and system appearance behavior.
- Bounded diffing, tokenization, and caching for large single-file and multi-file diffs.
- A macOS example app, deterministic fixtures, package tests, AppKit host tests, and UI journeys.

### Compatibility

- Swift tools 6.2 and Swift 6 language mode.
- macOS 26.0 is the minimum deployment target.
- The package has no third-party runtime dependencies and no WebKit or network path.
- Licensed under the Apache License 2.0.

### Scope

Version 1.0 is read-only and macOS-only. It does not include editing, comments,
patch application, conflict resolution, soft wrapping, or an iOS target.
