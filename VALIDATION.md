# Swift Diffs validation contract

Status: Required for implementation and release validation
Authority: `GOAL.md`, then `SPEC.md`
Scope: macOS 26+ library with required macOS 27 compatibility

## 1. Evidence rules

A successful build is necessary but does not prove renderer correctness, accessibility, performance, or release readiness. Use the lightest check that can falsify each behavior:

- pure algorithms use deterministic package tests;
- TextKit 2 and pasteboard behavior use the AppKit host;
- public integration and user workflows use the macOS example app;
- accessibility combines automated audit with recorded manual review;
- performance uses Release builds on the baseline physical Mac; and
- macOS 27 compatibility uses the latest recorded Xcode 27 beta until the public SDK and runtime are available.

Treat a test that fails once and passes on rerun as flaky and failed for release purposes until its cause is understood. Missing hardware, authentication, a numeric budget, a required SDK, or a runnable destination makes the affected claim `BLOCKED`.

## 2. Supported environment

The package deployment target is macOS 26.0. Validation has two compatibility lanes:

1. **macOS 26 release lane:** build and run with a stable Xcode release that supports the macOS 26 SDK and deployment target. Run functional, accessibility, and baseline performance gates on a physical Mac running macOS 26.
2. **macOS 27 compatibility lane:** while macOS 27 is in beta, build with the latest validated Xcode 27 beta and run all available package, AppKit, example, sanitizer, UI, and manual gates on macOS 27. After general availability, replace beta evidence with the public SDK and runtime before claiming release compatibility.

A result on one Xcode 27 beta does not establish compatibility with a later beta or the final release. Record exact OS, Xcode, Swift, architecture, and build numbers.

## 3. Required repository shape

Before running behavioral checks, verify:

- `Package.swift` declares only macOS 26.0 or newer;
- the package and library product are named `SwiftDiffs`;
- the library target has no third-party runtime dependencies;
- the source tree contains no UIKit imports or iOS conditional compilation;
- the example project contains only the macOS app, AppKit host tests, and macOS UI tests;
- public API and README examples compile through an ordinary `import SwiftDiffs`; and
- `GOAL.md`, `SPEC.md`, `PERFORMANCE.md`, README, and the example agree on scope and platform versions.

Run:

```bash
validation_artifacts="$(mktemp -d /tmp/swift-diffs-validation.XXXXXX)"
swift package dump-package > "$validation_artifacts/package.json"
swift package show-dependencies --format json > "$validation_artifacts/dependencies.json"
rg -n --glob '*.swift' \
  'import[[:space:]]+UIKit|#if[[:space:]]+os\(iOS\)|UIView|UITextView|UIPasteboard' \
  Sources Tests Examples
```

The final search must return no production or test-code matches. Explicit scope statements in documentation and the guard pattern in `Scripts/check-native-only.sh` are allowed.

## 4. Package logic and public API

Run strict package checks with warnings as errors:

```bash
swift test --parallel \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warnings-as-errors

swift build -c release \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warnings-as-errors

bash Scripts/check-readme-sample.sh "$validation_artifacts/readme"
```

The package suite must cover normalization, patch parsing, old/new reconstruction, line numbering, Unicode-safe inline ranges, language detection and fallback, folding, stable identifiers, selection projections, cancellation, bounded work, cache ceilings, and public API compilation. Fixtures and expected projections must remain deterministic and semantic; do not snapshot AppKit objects, colors, or incidental TextKit geometry.

## 5. AppKit integration

Regenerate the project before validation:

```bash
./Scripts/generate-xcode-project.sh
```

Build and test the macOS example and AppKit host:

```bash
xcodebuild build-for-testing \
  -project Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj \
  -scheme SwiftDiffsExample-macOS \
  -destination 'platform=macOS' \
  -derivedDataPath "$validation_artifacts/macos-tests" \
  SWIFT_STRICT_CONCURRENCY=complete \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=-

xcodebuild test-without-building \
  -project Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj \
  -scheme SwiftDiffsExample-macOS \
  -destination 'platform=macOS' \
  -derivedDataPath "$validation_artifacts/macos-tests" \
  -only-testing:SwiftDiffsAppKitTests \
  -resultBundlePath "$validation_artifacts/appkit.xcresult"
```

The AppKit host must verify that:

- TextKit 2 owns the document;
- unified and split render documents map source rows to valid ranges;
- line numbers match the correct pane and never enter copied source;
- split placeholders align corresponding logical rows;
- vertical synchronization has no feedback loop and horizontal offsets remain independent;
- visible-range changes bound tokenization work;
- fold activation updates the visible rows and preserves a valid scroll anchor;
- selection and filtered copy use the native pasteboard;
- appearance changes reuse semantic tokens and preserve geometry;
- the view remains non-editable and does not show a caret;
- accessibility exposes headings, row roles, line numbers, and fold actions; and
- replacing or releasing a view cancels stale work without retaining AppKit objects.

Run the standalone lifetime probe:

```bash
bash Scripts/check-appkit-lifetime.sh "$validation_artifacts/appkit-lifetime"
```

## 6. Concurrency and runtime diagnostics

Run Thread Sanitizer separately:

```bash
xcodebuild test \
  -project Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj \
  -scheme SwiftDiffsExample-macOS \
  -destination 'platform=macOS' \
  -derivedDataPath "$validation_artifacts/tsan-macos" \
  -enableThreadSanitizer YES \
  -only-testing:SwiftDiffsAppKitTests \
  -resultBundlePath "$validation_artifacts/tsan-macos.xcresult"
```

The shared Debug scheme must enable Main Thread Checker. Any sanitizer finding, main-thread violation, exclusivity failure, stale render, or leaked task fails validation.

Stress checks repeatedly replace a large input, change layout and appearance during tokenization, fold while work arrives, trigger cache eviction, and release the containing SwiftUI view. The latest revision must win and cancellation must not surface as an error.

## 7. Public UI journeys

Run through the macOS example application's public package dependency:

1. Load a unified patch and verify file/hunk headers, line numbers, row roles, inline changes, selection, and exact copied source.
2. Switch to side-by-side, scroll vertically and horizontally, and verify aligned replacements, placeholders, pane-specific gutters, and independent horizontal offsets.
3. Expand and collapse context while preserving the nearest changed-line anchor.
4. Load a multi-file patch and verify file order, language detection, and hunk numbering.
5. Switch system, light, and dark appearances and exercise supported macOS text sizes.
6. Replace a loading large fixture with a small fixture and verify that the small fixture wins.
7. Verify malformed, unsupported-combined, and mixed binary/text outcomes.
8. Use keyboard focus, Return or Space to activate a fold, and Command-C to copy.
9. Resize the window in automatic, unified, and side-by-side layouts.

Use stable accessibility identifiers, not screen coordinates. If UI automation cannot start because macOS Automation Mode or authentication is unavailable, record the UI lane as `BLOCKED`; do not substitute a build result for a journey pass.

## 8. Visual and accessibility review

Capture and inspect this minimum matrix from deterministic fixtures:

| Layout | Appearance and text size | Required content |
| --- | --- | --- |
| Automatic/side-by-side | Light, default | Replacements, placeholders, synchronized gutters, and independent horizontal offsets |
| Unified | Light, default | Multi-file boundaries, selection, and copy menu |
| Side-by-side | Dark, larger text | Unicode, tabs, whitespace-only changes, folds, and focus rings |
| Unified | Dark, largest supported text | Long lines, horizontal scrolling, loading, and error states |
| Automatic/side-by-side | Increased contrast | Non-color addition/removal cues and selection contrast |

Open every capture at full resolution. Check line-number correctness, baseline alignment, clipping, overlap, contrast, non-color cues, selection visibility, no soft wrapping, fold hit targets, focus rings, and post-resize geometry.

Automated accessibility audits must cover selectable source text, reading order, file and hunk headings, row roles and line numbers, fold state/actions, hidden placeholders, unique actions, and keyboard focus order. Any ignored category needs a narrow documented reason.

Before release, record a manual pass for VoiceOver traversal and fold activation, keyboard-only navigation and Command-C, Increase Contrast, Differentiate Without Color, Reduce Motion, and every supported macOS text size. If the required assistive technology cannot be operated, mark the gate `BLOCKED` and request a human pass.

## 9. Performance and virtualization

`PERFORMANCE.md` is authoritative for fixtures, cache ceilings, baseline hardware, and numeric budgets. Until all baseline Mac and budget fields are set, performance is `BLOCKED`.

Use Release builds on the oldest supported physical Mac running macOS 26. Record raw samples plus median and 95th percentile for time to first visible diff, preparation stages, longest main-thread stall, initial viewport layout, sustained scroll hitch rate, fold latency, peak resident memory, cache eviction, and cancellation latency.

For the large fixtures, record total rows, visible rows, laid-out fragment count, requested syntax range, and cached token cost after first render and after scrolling to the end. Evidence must show off-screen rows are not eagerly laid out.

Repeat the functional performance suite on macOS 27 for the compatibility lane when representative hardware is available. Beta, Debug, virtualized, or subjective measurements may diagnose regressions but cannot satisfy the release budget.

## 10. Native-only and dependency checks

Run:

```bash
bash Scripts/check-native-only.sh
bash Scripts/check-binaries-native-only.sh \
  "$validation_artifacts/macos/Build/Products/Debug/SwiftDiffsExample-macOS.app/Contents/MacOS/SwiftDiffsExample-macOS" \
  "$validation_artifacts/linkage.txt"
```

The source scan, dependency closure, and executable linkage must contain no WebKit, JavaScriptCore, browser renderer, network framework, persistence path, or third-party runtime package. Rendering valid and malformed fixtures must not write source content to disk or diagnostics.

## 11. Formatting and full setup gate

Run:

```bash
xcrun swift-format lint --configuration .swift-format --recursive Sources Tests Examples/SwiftDiffsExample
swiftlint lint --strict
git diff --check
./Scripts/check-setup.sh
```

`check-setup.sh` is the consolidated local gate. It does not replace the manual accessibility, visual, physical-Mac performance, stable macOS 26, or latest macOS 27 compatibility evidence required for release.

## 12. Result states and stop conditions

- `PASS`: the check ran against the reported tree and met its assertions or budget.
- `FAIL`: the check exposed incorrect behavior, a crash, warning, sanitizer issue, flake, or exceeded budget.
- `BLOCKED`: required evidence could not be obtained because a toolchain, runtime, permission, hardware target, or budget was unavailable.
- `NOT RUN`: the check was outside the declared validation scope or has not been attempted.

Stop and report rather than manufacturing a pass when a fixture is missing, the stable macOS 26 or required macOS 27 toolchain cannot build, UI automation cannot start, a sanitizer reports a fault, a budget or baseline Mac is unset, evidence cannot be inspected, or validation would require destructive changes.

## 13. Validation report

Every milestone and release validation records:

```markdown
# Validation report

Scope: change | milestone <number> | release
Verdict: PASS | FAIL | BLOCKED
Revision: <commit and dirty/clean state>
Date: <UTC timestamp>

## Environment
- Mac hardware:
- macOS version and build:
- Xcode version and build:
- Swift version:
- Lane: macOS 26 release | macOS 27 compatibility

## Inputs
- Correctness fixture revision:
- Performance fixture checksums:
- PERFORMANCE.md revision:

## Automated checks
- PASS | FAIL | BLOCKED | NOT RUN - `<exact command>`
  - Evidence: <result bundle or log>

## Visual review
- PASS | FAIL | BLOCKED | NOT RUN - <matrix row and inspected observations>

## Accessibility review
- PASS | FAIL | BLOCKED | NOT RUN - <audit or manual pass>

## Performance
- PASS | FAIL | BLOCKED | NOT RUN - <hardware, fixture, samples, and budget>

## Failures, flakes, and gaps
- <first failure, rerun, missing evidence, or None>

## Conclusion
<What the evidence proves and what it does not prove.>
```

## 14. Final release checklist

- [ ] Authority documents, README, public API, example, and deployment target agree.
- [ ] Only macOS is declared and no UIKit or iOS implementation artifact remains.
- [ ] macOS 26 stable-toolchain Debug and Release builds pass with strict concurrency and warnings as errors.
- [ ] The latest required macOS 27 compatibility lane passes; after general availability, evidence uses the public SDK and runtime.
- [ ] Package logic, public API, AppKit host, sanitizer, and UI suites pass without flakes or skips.
- [ ] README and public documentation examples compile.
- [ ] Every visual matrix entry is captured and inspected.
- [ ] Automated and required manual accessibility passes are recorded.
- [ ] Physical baseline Mac meets every numeric performance and virtualization budget.
- [ ] Cancellation, cache eviction, and view-release stress checks pass.
- [ ] Source, dependency, and binary checks prove the native-only boundary.
- [ ] No required release check is failed, blocked, skipped, or unverified.
