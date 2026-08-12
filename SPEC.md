# Swift Diffs technical specification

Status: Draft for implementation  
Authority: `GOAL.md`  
Release: 1.0

## 1. Purpose

Swift Diffs is a Swift Package for displaying read-only code diffs in iOS and macOS SwiftUI applications. A host application supplies either a unified patch or two versions of one file. The package parses or computes the diff, highlights it, and presents it with native scrolling, selection, copying, and accessibility behavior.

The public API is SwiftUI-first. The rendering implementation may bridge to UIKit and AppKit where their text systems provide behavior that SwiftUI does not expose directly. The complete rendering path must use Apple UI and text frameworks. The package must not link WebKit, embed HTML, or evaluate source text.

This document uses MUST, SHOULD, and MAY as requirement levels.

## 2. Release scope

Version 1.0 MUST provide:

- single-file old/new comparison;
- single-file and multi-file unified patch parsing;
- unified and side-by-side layouts;
- file headers, hunk headers, old and new line numbers, and added, removed, unchanged, and placeholder rows;
- inline highlighting within paired replacement lines;
- syntax highlighting with automatic language detection and a plain-text fallback;
- collapsible unchanged ranges when the input contains those lines;
- built-in light, dark, and system-following appearances;
- native text selection and copying without line-number or diff-marker contamination;
- VoiceOver, keyboard, pointer, Dynamic Type, Increase Contrast, and Reduce Motion support where applicable;
- asynchronous preparation, viewport-based layout, and bounded in-memory caches;
- one example application with iOS and macOS targets; and
- API documentation and fixture-backed tests.

Version 1.0 does not include editing, comments, review state, patch application, conflict resolution, HTML output, or a public plug-in API. Soft line wrapping is also excluded from 1.0. Long lines scroll horizontally; this keeps source lines aligned, makes line numbers unambiguous, and avoids split-view height synchronization problems.

## 3. Fixed technical decisions

### 3.1 Package and dependencies

The repository will contain one Swift Package named `SwiftDiffs` and one library product with the same name. The 1.0 library target MUST have no third-party runtime dependencies. Parsers, diff algorithms, tokenizers, caching, and rendering adapters will be implemented in Swift on top of Foundation, SwiftUI, UIKit, AppKit, and TextKit 2.

Example applications and development tools may depend on Apple test and profiling tools, but those dependencies must not become transitive package dependencies.

The Swift tools version, Swift language mode, and minimum iOS and macOS versions are intentionally not fixed here. The rendering prototype in section 16 must set them from measured compatibility and performance evidence. They must be recorded in `Package.swift`, the README, and the performance baseline before feature implementation proceeds.

### 3.2 Rendering architecture

`DiffView` is a SwiftUI view. Internally, it hosts a non-editable `UITextView` on iOS and `NSTextView` on macOS through representable adapters. Both adapters MUST use TextKit 2 and its viewport layout controller.

Each pane is one logical text document rather than one SwiftUI view per source line. TextKit therefore owns selection across lines and lays out only the visible text fragments. Custom layout fragments and row metadata provide gutters, line backgrounds, inline backgrounds, hunk separators, and fold controls without inserting visual line numbers or diff markers into copied source text.

Unified layout uses one text document. Side-by-side layout uses old and new documents with the same logical row count. A placeholder row is inserted on the side that has no source line. The panes synchronize their vertical position by logical row, not only by raw pixel offset. Each pane scrolls horizontally on its own.

### 3.3 Data flow

The implementation is split into four layers:

1. Input converts public values into normalized source records.
2. Preparation parses a patch or computes a line diff, pairs replacement lines, calculates inline ranges, and detects languages.
3. Presentation derives the currently expanded row sequence and the unified or split render documents.
4. Rendering displays those documents and requests syntax tokens for the visible range.

Layers 1 through 3 produce value types with no UIKit, AppKit, or SwiftUI values. They must be `Sendable` and testable without a view hierarchy. Platform colors, fonts, text storage, and layout fragments belong only to layer 4.

## 4. Public API

The following declarations define the intended 1.0 surface. Naming changes require a spec update before implementation because source compatibility begins with the first tagged release.

```swift
import SwiftUI

public struct DiffView: View {
    public init(
        _ input: DiffInput,
        configuration: DiffConfiguration = .init()
    )

    public init(
        document: DiffDocument,
        configuration: DiffConfiguration = .init()
    )
}

public enum DiffInput: Hashable, Sendable {
    case unifiedPatch(String)
    case files(old: DiffFile?, new: DiffFile?)
}

public struct DiffFile: Hashable, Sendable {
    public var path: String?
    public var contents: String
    public var language: DiffLanguage?

    public init(
        path: String? = nil,
        contents: String,
        language: DiffLanguage? = nil
    )
}

public struct DiffDocument: Sendable {
    public static func prepare(from input: DiffInput) async throws -> DiffDocument
}

public struct DiffConfiguration: Hashable, Sendable {
    public var layout: DiffLayout
    public var appearance: DiffAppearance
    public var context: DiffContext

    public init(
        layout: DiffLayout = .automatic,
        appearance: DiffAppearance = .system,
        context: DiffContext = .collapsible()
    )
}

public enum DiffLayout: Hashable, Sendable {
    case automatic
    case unified
    case sideBySide
}

public enum DiffAppearance: Hashable, Sendable {
    case system
    case light
    case dark
}

public struct DiffContext: Hashable, Sendable {
    public static let expanded: DiffContext

    public static func collapsible(
        leading: UInt = 3,
        trailing: UInt = 3,
        minimumHiddenLines: UInt = 8
    ) -> DiffContext
}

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

public struct DiffError: Error, LocalizedError, Sendable {
    public enum Kind: Sendable {
        case invalidInput
        case malformedPatch
        case unsupportedPatch
        case resourceLimit
    }

    public let kind: Kind
    public let line: Int?
    public let errorDescription: String?
}
```

Passing `nil` for `DiffFile.language` requests automatic detection. At least one side of `.files(old:new:)` MUST be non-`nil`; `prepare(from:)` throws `DiffError(kind: .invalidInput)` when both are absent.

`DiffDocument.prepare(from:)` is the API for applications that need explicit loading, custom error UI, or reuse across multiple views. `DiffView.init(_:)` is the convenience path. It prepares the document asynchronously, shows a neutral progress state, and replaces that state with an accessible error message if preparation fails. Neither initializer performs parsing, diffing, hashing of the complete input, or tokenization synchronously on the main actor.

The document's internal representation is not public. This lets the package improve parsing, alignment, and caching without exposing an abstract syntax tree as API.

## 5. Internal model

The prepared model uses these concepts:

- `PreparedDiff`: ordered files and preparation diagnostics.
- `PreparedFileDiff`: paths, change status, detected language, metadata, hunks, and all available rows.
- `PreparedHunk`: source ranges, optional heading, and ordered rows.
- `DiffRow`: stable identifier, kind, old and new positions, source text, inline spans, and copy behavior.
- `SourcePosition`: one-based line number plus final-newline state.
- `InlineSpan`: a UTF-16 range and insertion or deletion role.
- `Fold`: the stable identifiers of the hidden rows and the counts shown on each side.

`DiffRow.Kind` has `context`, `addition`, `deletion`, `replacement`, `placeholder`, `hunkHeader`, `fileHeader`, `fold`, `metadata`, and `message` cases. A replacement produces one unified deletion row followed by one unified addition row, but one aligned row in side-by-side layout.

Row identifiers MUST be deterministic for equivalent input. They are derived from the file ordinal, hunk ordinal, row role, and source positions. They must not use Swift's process-randomized `Hasher`. Stable identifiers preserve scroll anchors, selection, and cached highlighting across appearance changes and fold operations.

All text-range boundaries crossing the TextKit boundary MUST use explicit UTF-16 offsets. Algorithms operate on Swift `String.Index` or grapheme clusters and convert once when creating a render document. No component may treat a Swift character count as an `NSRange` length.

## 6. Input normalization

Input is untrusted text. Processing MUST be deterministic, must not execute or import it, and must use checked arithmetic for offsets and line counts.

The normalizer will:

- recognize LF, CRLF, and CR terminators;
- compare line content independently of the platform terminator, so a CRLF-to-LF-only change does not mark every line as replaced;
- retain whether each side ends with a line terminator;
- preserve tabs and all other source characters exactly;
- replace no invalid Unicode because public input is already a Swift `String`; and
- produce the conventional `No newline at end of file` message when final-newline state differs or a patch contains that marker.

Copying code emits the source characters plus `\n` between selected logical lines. It does not emit gutters, `+`/`-` markers, placeholders, fold labels, or hunk labels.

## 7. Unified patch parser

The parser MUST support the text portions of common unified and Git-style patches:

- one or more files;
- `diff --git` boundaries;
- `---` and `+++` path headers, including `/dev/null`;
- hunk headers in the form `@@ -start[,count] +start[,count] @@` with an optional heading;
- context, addition, and deletion lines;
- omitted counts, which mean one line;
- `\\ No newline at end of file` markers;
- Git metadata such as index, mode, similarity, rename, and copy lines; and
- binary-file markers as non-rendered file messages.

Quoted Git paths and escaped characters MUST be decoded according to Git's quoted-path form. Timestamps following tab-delimited `---` and `+++` paths are metadata, not part of the path.

The parser MUST verify that consumed old and new line counts match every hunk header. A structural error inside a text hunk fails preparation with the one-based patch line and a concise reason. Unknown metadata outside a hunk is retained as metadata and does not fail the whole document.

Combined merge hunks and Git binary payloads are not rendered in 1.0. A combined hunk produces an `unsupportedPatch` error. A binary file entry remains in a multi-file document with a `Binary diff is not rendered` message so other text files can still render.

The parser is a single forward pass over patch lines. It MUST NOT use one regular expression to parse the complete patch.

For patch input, the package can only collapse and re-expand context lines present in the patch. It must never imply that omitted source lines can be recovered.

## 8. Old/new diff generation

Old/new input is diffed at line granularity. The algorithm has three stages:

1. Find unique-line patience anchors to split large files into stable regions.
2. Run a linear-space Myers diff inside unmatched regions.
3. Coalesce operations into context, insertion, deletion, and replacement groups, then create hunks.

This combination gives readable code diffs while avoiding the full trace memory cost of a naive Myers implementation. For a region whose deterministic work estimate exceeds a prototype-set ceiling, the algorithm emits the whole region as a deletion followed by an insertion. That fallback is valid but not necessarily minimal. The ceiling is based on line counts and estimated edit cells, never elapsed wall-clock time, so the same input always produces the same result.

Correctness means that deleting the emitted old rows and inserting the emitted new rows reconstructs the new file exactly after line-ending normalization. Minimal edit count is not a correctness requirement.

An unchanged comparison displays the file header and a `No changes` message. A `nil` old file is an added file; a `nil` new file is a deleted file. File paths may differ and both paths are retained.

The prepared comparison keeps every source line. `DiffContext` changes presentation only; it must not require rerunning the line diff.

## 9. Replacement pairing and inline changes

Adjacent deletion and insertion groups form a replacement candidate. Lines within that candidate are paired in source order using a bounded dynamic-programming matcher based on normalized text similarity. The matcher may leave lines unpaired. It must not reorder lines to obtain a higher score.

Each paired line is diffed as a sequence of extended grapheme clusters grouped into words, whitespace runs, and punctuation. Inline spans are calculated on the original strings and then converted to UTF-16 ranges. This prevents ranges from splitting emoji, combining marks, or other user-perceived characters.

Pairing and inline work use deterministic size ceilings established by the prototype. Over the ceiling, all affected text receives whole-line addition or deletion treatment with no inline spans. Highlighting quality may degrade under this guard; correctness and responsiveness may not.

Inline differences MUST be shown on both the removed and added text. Whitespace-only inline changes must remain visible through a theme color or decoration that does not depend on glyph width alone.

## 10. Syntax highlighting and detection

Version 1.0 uses lightweight lexical tokenizers, not compiler parsers. A common scanner handles keywords, identifiers, strings, numbers, comments, and punctuation for C-family and scripting languages. XML, Markdown, JSON, and YAML have specialized scanners where their syntax differs materially.

The required built-in languages are the cases in `DiffLanguage`. Unsupported or malformed content falls back to plain text for the affected line; syntax highlighting must never prevent a diff from rendering.

Detection order is:

1. explicit `DiffFile.language`;
2. new path extension;
3. old path extension;
4. a recognized shebang;
5. conservative content signatures for JSON, XML, and common property lists; and
6. plain text.

Detection must prefer false negatives over confident misclassification. Git paths from patch headers use the same rules.

Tokenizers return semantic token kinds and source ranges. They do not return platform colors or fonts. The highlighter actor caches tokens by language, line-content digest, and tokenizer version. Appearance changes reuse tokens.

Only visible rows plus a small overscan window are prioritized for highlighting. Rows may first appear with diff colors and plain source text, then receive syntax colors without changing geometry. Background tokenization may continue at utility priority while the device is idle, but it must be cancellable.

The tokenizer protocol stays internal in 1.0. A public plug-in API would freeze concurrency, range, and theming contracts before they have production evidence.

## 11. Presentation and folding

`.automatic` chooses unified layout in a compact horizontal size class and side-by-side layout in a regular horizontal size class and on macOS. A host can force either layout. A size-class change preserves the nearest visible row and any selection that maps to code on both representations.

The default collapsible policy leaves the configured leading and trailing context visible around each changed region. An unchanged run is folded only when the hidden portion is at least `minimumHiddenLines`. The fold row reports the number of hidden lines and exposes `Expand`, `Expand 20 lines`, and `Collapse` actions when those actions apply.

Folding changes the presentation row sequence, not the prepared diff. The renderer prepares the replacement text and row table off the main actor, applies one bounded text-storage transaction, and restores the nearest surviving top-row anchor. Selection is preserved if all selected code remains visible; otherwise it collapses to the closest visible code position.

In side-by-side layout:

- context and paired replacement rows share one logical row;
- unpaired additions or deletions receive a placeholder on the opposite side;
- corresponding line baselines MUST align;
- old numbers appear only in the old gutter and new numbers only in the new gutter; and
- hunk, fold, and file rows span conceptually across both panes, with duplicated accessible state but one action target.

## 12. Native renderer

Preparation produces a `RenderDocument` for each visible pane. It contains one plain backing string and a sorted row table mapping every logical row to its character range, source numbers, visual role, inline spans, and copy role.

The UIKit and AppKit adapters are thin variants over a shared coordinator. They are responsible for:

- constructing a TextKit 2 text stack;
- applying a monospaced system font scaled with Dynamic Type;
- disabling editing, spell checking, substitutions, and code-altering text services;
- disabling soft wrapping and enabling horizontal scrolling;
- reserving gutter width from the largest visible line number;
- drawing file, hunk, line, and inline backgrounds behind glyphs;
- drawing line numbers outside the backing string;
- reporting the visible row range to the highlighting actor;
- exposing fold hit targets and accessibility elements;
- synchronizing split-pane vertical scrolling without feedback loops; and
- overriding copy only to filter non-source rows and visual metadata.

Visual layer order is file or hunk background, line addition or deletion background, inline background, system selection, then glyphs. The custom renderer must not obscure the native insertion/selection indicators.

The renderer uses semantic palette roles such as `background`, `gutter`, `separator`, `addedLine`, `removedLine`, `addedInline`, `removedInline`, `primaryText`, and syntax token roles. Built-in palettes MUST adapt to Increase Contrast and Differentiate Without Color. Additions and removals therefore need a secondary cue, such as a gutter symbol or inline decoration, rather than color alone.

No renderer code may import WebKit. A release check scans the library target and resolved package graph for browser-rendering dependencies.

## 13. Selection, copying, and interaction

Code text uses native TextKit selection. Selection may cross source lines, hunks, and files. The package's copy command walks the selected row ranges and writes only source content to the general pasteboard. When a selection includes both sides of a side-by-side diff, the active pane determines the copied version.

File headers, hunk headers, metadata, messages, and fold rows are interactive or descriptive content, not source text. Selecting across them preserves a newline boundary but omits their labels from copied source.

Required interactions are:

- touch or pointer text selection and the system copy menu;
- Command-C on iPad hardware keyboards and macOS;
- keyboard and pointer activation of fold controls;
- native vertical and horizontal scrolling, including trackpad momentum;
- scroll-position preservation across appearance, layout, and folding changes; and
- a context action to copy the complete old or new file when that full content is available.

The renderer is read-only. It must not show a caret, accept typing, invoke autocorrection, or modify the host application's source values.

## 14. Accessibility

The backing text view remains the primary accessibility text element. Custom gutter and fold elements add semantics that the text view does not know.

Each source row MUST expose its change role, available old and new line numbers, and source text in reading order. Placeholder rows are hidden from accessibility. File and hunk boundaries are headings. A fold control announces its hidden-line count, expanded or collapsed state, and available action.

The implementation MUST verify:

- VoiceOver traversal and fold activation on iOS and macOS;
- full keyboard operation on macOS and iPad;
- legible layouts at all supported Dynamic Type sizes;
- automatic fallback to unified layout at compact widths unless side-by-side was explicitly requested;
- system focus rings and selection colors;
- Increase Contrast and Differentiate Without Color behavior; and
- no essential animation when Reduce Motion is enabled.

At large accessibility sizes, the code font grows and horizontal scrolling remains available. The renderer must not shrink text to preserve columns.

## 15. Concurrency, cancellation, and caching

The view model is `@MainActor`. Parsing, diff generation, replacement pairing, inline range calculation, language detection, render-document construction, and tokenization run outside the main actor in structured tasks or actors.

Each load has a monotonically increasing revision. Replacing input cancels the previous task. Results are published only if their revision is still current. Cancellation checks occur between files, hunks, unmatched diff regions, replacement groups, and tokenizer lines.

The implementation MUST compile with strict concurrency checks enabled for the selected Swift language mode. Crossing actor boundaries with UIKit, AppKit, mutable Foundation text objects, or unchecked `Sendable` wrappers is prohibited. Workers return immutable Swift values; the main actor creates and mutates platform text storage.

There are two bounded memory caches:

- a prepared-document cache keyed by an internal input digest and preparation version; and
- a syntax-token cache keyed by language, line digest, and tokenizer version.

Cache cost is measured in source UTF-8 bytes plus range storage, not entry count alone. The default ceilings are set by the rendering prototype. iOS memory warnings clear all non-visible entries. macOS clears least-recently-used entries at its ceiling. There is no disk cache, network request, telemetry, or persistence in 1.0.

Text-storage commits and attribute application happen on the main actor because the platform text views require it. They must be batched and measured separately from background preparation. No claim that work is "off main" may include those commits.

## 16. Rendering prototype and performance contract

Implementation starts with a disposable but testable vertical slice using the intended TextKit 2 architecture on both platforms. It must demonstrate:

- a document large enough to expose eager-layout failures;
- custom gutters and added/removed backgrounds;
- native multi-line selection and clean copying;
- synchronized side-by-side panes with placeholders;
- one expandable context range with scroll-anchor preservation;
- visible-range reporting for deferred syntax highlighting;
- Dynamic Type and light/dark switching; and
- cancellation while a new document replaces one still preparing.

The prototype is complete only after it runs on the oldest candidate iPhone and Mac hardware available for support testing. Its report must set:

- minimum iOS and macOS versions;
- Swift tools and language versions;
- canonical large single-file and multi-file fixtures;
- time-to-first-visible-diff budget;
- longest allowed main-thread stall during load and folding;
- sustained scroll hitch budget;
- peak resident-memory budget;
- cache ceilings; and
- deterministic work ceilings for line diffing and inline matching.

These values go in a checked-in `PERFORMANCE.md` and an XCTest performance suite. A release cannot be declared complete while any value remains unset. `GOAL.md` deliberately defers these numbers, so this specification does not guess them.

Use `os_signpost` intervals for input normalization, patch parsing, line diffing, inline diffing, render-document construction, text-storage commit, initial viewport layout, visible tokenization, and fold updates. Automated performance tests detect large regressions; final scrolling claims require Instruments or XCTest measurement on the supported hardware, not simulator results alone.

## 17. Error and degradation behavior

Malformed input must never crash the host application.

- Invalid public input produces `invalidInput`.
- A malformed text patch reports `malformedPatch` and the patch line when known.
- An unsupported combined patch reports `unsupportedPatch`.
- Checked-size or allocation guards report `resourceLimit` before unsafe arithmetic or unbounded work.
- A syntax tokenizer failure degrades that content to plain text and does not fail the document.
- An inline-work guard degrades to whole-line highlighting.
- A binary file remains visible as a message while other files render.
- Cancellation exits without presenting an error if newer input superseded the task.

Error descriptions must say what input was rejected and, when possible, where. They must not include the complete source or patch because error logs may leave the process.

## 18. Test strategy

### 18.1 Unit and property tests

Tests MUST cover:

- patch headers, omitted counts, multiple hunks, multiple files, Git metadata, quoted paths, `/dev/null`, CRLF input, empty files, final-newline markers, binary entries, malformed counts, and unsupported combined hunks;
- old/new comparisons for insertions, deletions, replacements, moves represented as delete/add, repeated lines, empty input, identical input, and line-ending-only differences;
- randomized small old/new inputs checked against a simple dynamic-programming oracle;
- the reconstruction invariant for all generated diff operations;
- monotonic and correct old/new line numbers;
- replacement pairing and Unicode-safe inline ranges, including emoji, combining marks, tabs, and whitespace-only edits;
- every built-in language detector and tokenizer, plus malformed-source fallback;
- fold boundaries, hunk boundaries, stable row identifiers, and selection remapping;
- copy output with mixed headers, folds, placeholders, and both split panes; and
- cancellation and stale-revision suppression.

Golden fixtures may record semantic rows and token kinds. They must not serialize platform colors or private TextKit objects.

### 18.2 Platform integration tests

UIKit and AppKit test hosts MUST verify text-storage ranges, gutter number placement, split-pane row synchronization, native selection, filtered copy output, fold hit testing, theme changes without retokenization, and viewport-driven highlighting requests.

### 18.3 Example application UI tests

The example application includes a fixture picker and controls for layout, appearance, and context state. UI tests exercise the same public API a package consumer uses. Required journeys are:

1. Open a unified patch, select changed text, and copy it.
2. Switch to side-by-side, scroll, and verify aligned line numbers.
3. Expand and collapse context while preserving the visible changed line.
4. Load a multi-file patch and navigate across file boundaries.
5. Change light/dark appearance and Dynamic Type.
6. Cancel a large load by selecting another fixture.
7. Traverse file, hunk, source, and fold elements with accessibility enabled.

The iOS journey runs at an iPhone compact width and an iPad regular width. The macOS journey covers keyboard selection, Command-C, pointer folding, and window resizing.

### 18.4 Release checks

A release candidate must pass:

- `swift test` for platform-independent logic;
- iOS and macOS host-unit tests;
- iOS and macOS example UI tests;
- strict-concurrency compilation;
- documentation build with no public-symbol warnings;
- the recorded performance suite on supported baseline hardware; and
- a source and dependency scan confirming that the library does not import WebKit or include browser rendering.

## 19. Repository layout

```text
Package.swift
Sources/
  SwiftDiffs/
    Public/
    Input/
    Parsing/
    Diffing/
    Highlighting/
    Presentation/
    Rendering/
      Shared/
      UIKit/
      AppKit/
Tests/
  SwiftDiffsTests/
    Fixtures/
  SwiftDiffsUIKitTests/
  SwiftDiffsAppKitTests/
Examples/
  SwiftDiffsExample/
    SwiftDiffsExample.xcodeproj
    Shared/
    iOS/
    macOS/
Benchmarks/
  Fixtures/
GOAL.md
SPEC.md
PERFORMANCE.md
README.md
```

Files may be grouped differently when Swift Package target rules require it, but the public, preparation, presentation, and platform-rendering boundaries must remain visible in the source tree.

## 20. Delivery sequence

1. Build and measure the rendering prototype from section 16. Record platform and performance decisions.
2. Create the package skeleton, public value types, normalized input model, and strict-concurrency test setup.
3. Implement and fixture-test the unified patch parser.
4. Implement line diffing, reconstruction tests, replacement pairing, and inline ranges.
5. Implement language detection, semantic tokenizers, and the token cache.
6. Implement folding and unified `RenderDocument` generation.
7. Complete the UIKit renderer, then the AppKit renderer against the same render contract.
8. Add side-by-side synchronization, selection filtering, copying, and accessibility.
9. Build the iOS and macOS example targets and their UI journeys.
10. Run performance, accessibility, documentation, and no-WebKit release gates.

Each step must leave its lower layer independently testable. Platform renderer work must not be used to hide parser or model defects.

## 21. Release acceptance

Version 1.0 is acceptable when an example host can import `SwiftDiffs`, pass either supported form of `DiffInput`, and display a correct diff without supplying its own parser, diff algorithm, layout engine, or highlighter.

Acceptance additionally requires:

- correct hunk structure, line numbering, row roles, inline ranges, and copy output for all checked-in fixtures;
- equivalent source content and fold behavior in unified and side-by-side layouts;
- successful selection, copying, accessibility, theme, and Dynamic Type journeys on iOS and macOS;
- no editing or source mutation path;
- no WebKit, HTML, JavaScript, or browser-rendering dependency;
- cancellation of obsolete work and no expensive preparation on the main actor; and
- all numeric performance budgets and minimum platform versions set by the prototype and passing on the recorded baseline hardware.

## 22. Apple framework references

- [SwiftUI `textSelection(_:)`](https://developer.apple.com/documentation/swiftui/view/textselection(_:)) documents platform-appropriate selection behavior.
- [SwiftUI `LazyVStack`](https://developer.apple.com/documentation/swiftui/lazyvstack) is available for ordinary lazy SwiftUI content, but the renderer uses TextKit so selection and viewport layout share one text document.
- [TextKit 2 interaction](https://developer.apple.com/documentation/uikit/using-textkit-2-to-interact-with-text) describes the text-layout stack used by the platform adapters.
- [`NSTextViewportLayoutController`](https://developer.apple.com/documentation/appkit/nstextviewportlayoutcontroller) provides the viewport layout boundary used to avoid eager document layout.
