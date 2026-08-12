# Swift Diffs implementation validation

Status: Required validation contract  
Product authority: `GOAL.md`  
Implementation authority: `SPEC.md`  
Performance authority after the rendering prototype: `PERFORMANCE.md`

## 1. Purpose

This document tells an implementation agent what to validate, how to validate it, and what evidence is required before claiming that Swift Diffs is correct.

A successful build is necessary but does not prove correctness. The implementation is correct only when its pure logic, public package integration, native renderers, user interactions, accessibility behavior, and recorded performance budgets pass the checks that apply to the current validation scope.

This file does not add product behavior. If it conflicts with `GOAL.md` or `SPEC.md`, those files win and this runbook must be corrected. `PERFORMANCE.md` is authoritative only for the platform versions, fixtures, devices, and numeric budgets assigned to it by the prototype.

## 2. Validation rules

The validating agent MUST follow these rules:

- Run checks against the working tree being reported. Do not describe a commit as validated if uncommitted implementation changes were included.
- Record the exact commands, toolchain, destinations, fixture set, and results. A summary without commands is not evidence.
- Use the lightest check that can actually falsify the behavior. Pure algorithms belong in unit tests; TextKit behavior requires a platform test host; full user journeys require the example applications.
- Keep all tests deterministic and offline. Source text must never be sent to a network service.
- Test behavior through the public API or a stable semantic test projection. Do not make tests depend on private object layouts or method-call order.
- Do not regenerate expected files and accept them because they match the implementation that produced them. Every changed oracle must be reviewed against its source fixture.
- Treat a required skipped test as unverified, not passed.
- Treat a test that fails once and passes on rerun as flaky and therefore failed for release purposes until its cause is fixed.
- Use a simulator for functional coverage, not for final scrolling, memory, or latency claims.
- Inspect visual artifacts. A UI test that reaches a screen does not prove that the screen is legible or correctly aligned.
- Report blockers honestly. Missing hardware, an unset performance budget, or an unavailable platform leaves that claim blocked.

The agent MUST NOT change production code merely to make a validation command pass unless implementation or repair is part of its assigned task. A validation-only request authorizes diagnosis and reporting, not an unrelated fix.

## 3. Validation scopes

Choose and report one scope before running commands.

### 3.1 Change validation

Use this while implementing a bounded unit. Run the checks mapped to the changed areas in section 5, plus any focused regression test for the behavior. This scope can establish that the change is locally sound. It cannot establish release readiness.

### 3.2 Milestone validation

Use this at the end of a delivery step in `SPEC.md` section 20. Run all logic tests completed by that step, both platform builds once renderers exist, and the milestone-specific manual or performance checks. Record features that have not been implemented as out of scope rather than passed.

### 3.3 Release validation

Run every required check in this document. Release validation requires:

- a completed `PERFORMANCE.md` with no unset budgets;
- the oldest supported physical iPhone and Mac identified there;
- both example application targets;
- all shared test schemes;
- release-build performance evidence from the baseline hardware; and
- no failed, skipped, flaky, blocked, or unverified release requirement.

If any item is unavailable, the release verdict is `BLOCKED` or `FAIL`, not `PASS`.

## 4. Required validation infrastructure

The implementation MUST provide the following before release validation:

- `SwiftDiffsTests` for platform-independent logic;
- `SwiftDiffsUIKitTests` hosted by the iOS example application;
- `SwiftDiffsAppKitTests` hosted by the macOS example application;
- iOS and macOS UI test targets that launch the example applications;
- shared Xcode schemes named `SwiftDiffsExample-iOS` and `SwiftDiffsExample-macOS`;
- deterministic correctness fixtures under `Tests/SwiftDiffsTests/Fixtures/`;
- canonical performance fixtures under `Benchmarks/Fixtures/`;
- XCTest performance cases and `os_signpost` intervals named in `SPEC.md` section 16; and
- a way for UI tests to launch the example app with a named fixture, layout, appearance, and context state.

The example app SHOULD accept these launch arguments:

```text
-validationFixture <fixture-id>
-validationLayout automatic|unified|sideBySide
-validationAppearance system|light|dark
-validationContext collapsed|expanded
```

These arguments belong to the example app, not the `SwiftDiffs` library. They make UI runs repeatable without adding test-only behavior to the package.

If scheme, target, or launch-argument names change during implementation, update this document in the same change. A release runbook with stale commands is a validation failure.

## 5. Checks required by changed area

| Changed area | Minimum change validation |
| --- | --- |
| Documentation only | Check authority links, internal consistency, Markdown structure, and any commands affected by the edit. |
| `Package.swift` or public API | Package manifest checks, strict-concurrency build, public-API compile tests, both example builds, and DocC build. |
| Input normalization or patch parsing | Focused fixture tests, complete logic suite, malformed-input tests, and semantic-oracle review. |
| Line diffing or inline diffing | Reconstruction properties, small reference-oracle comparison, Unicode range tests, deterministic guard tests, and complete logic suite. |
| Language detection or tokenization | Every-language table tests, malformed-source fallback, range-bound checks, visible-range platform test, and affected visual matrix rows. |
| Presentation or folding | Logic tests, both platform integration suites, fold UI journey, selection remapping, and affected visual matrix rows. |
| UIKit or AppKit rendering | The affected platform suite, both example builds, relevant UI journeys, accessibility audit, visual inspection, and a cross-platform regression run. |
| Selection or copy behavior | Semantic copy tests, native text-selection platform tests, keyboard/touch or pointer journey, and exact pasteboard output. |
| Concurrency, cancellation, or caching | Logic suite, stale-revision and cancellation stress tests, Thread Sanitizer, Main Thread Checker, and affected performance cases. |
| Performance-sensitive code | All functional checks for the changed area plus the canonical performance suite on baseline hardware. |
| Release candidate | Every check in sections 6 through 17. |

A change can cross several rows. Run the union of their checks.

## 6. Preflight and environment capture

Run from the repository root. Start in a fresh shell and create isolated build output:

```bash
set -o pipefail
validation_artifacts=$(mktemp -d /tmp/swift-diffs-validation.XXXXXX)

test -f GOAL.md
test -f SPEC.md
test -f VALIDATION.md
test -f Package.swift

pwd
date -u
swift --version
xcodebuild -version
uname -a
swift package dump-package > "$validation_artifacts/package.json"
xcodebuild \
  -project Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj \
  -list
```

If the directory is a Git worktree, also record:

```bash
git rev-parse HEAD
git status --short
```

A dirty worktree does not automatically invalidate results, but the report must say that the working tree, not only the recorded commit, was tested. Do not clean or reset user changes to obtain a clean run.

List available destinations before choosing simulators or devices:

```bash
xcodebuild \
  -project Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj \
  -scheme SwiftDiffsExample-iOS \
  -showdestinations

xcrun simctl list devices available
```

Record one available iPhone destination with a compact width and one iPad destination with a regular width. For release validation, also record the physical device identifiers required by `PERFORMANCE.md`.

Stop the run if the selected Swift or Xcode version conflicts with `Package.swift`, `README.md`, or `PERFORMANCE.md`. Do not silently raise deployment targets or rewrite package settings during validation.

## 7. Fixture and oracle validation

### 7.1 Semantic fixture format

Each correctness fixture has an input and a reviewed semantic expectation. The expected projection records only behavior:

- file order, old and new paths, and file status;
- hunk ranges and headings;
- ordered row role, old line number, new line number, and exact source text;
- final-newline markers;
- paired replacement lines and inline changed substrings or ranges;
- detected language and semantic token kinds where relevant;
- fold boundaries and hidden-line counts; and
- expected `DiffError.Kind` and patch line for rejected input.

The projection MUST NOT serialize internal class names, cache entries, platform colors, TextKit objects, or incidental storage offsets. UTF-16 offsets are asserted where the renderer consumes them, but the fixture should also name the expected substring so a reviewer can detect an offset that lands on the wrong text.

Test support may expose a semantic projection under `@testable import SwiftDiffs`. Public-API compile tests and example UI tests must use ordinary `import SwiftDiffs`.

### 7.2 Required patch fixtures

The fixture set MUST include:

- a basic single-file unified patch;
- several hunks in one file;
- multiple files with Git boundaries;
- omitted hunk counts;
- quoted paths, escaped path characters, spaces, and tab-delimited timestamps;
- added and deleted files using `/dev/null`;
- index, mode, rename, copy, and similarity metadata;
- LF and CRLF patch text;
- empty files and empty hunks where valid;
- the no-final-newline marker on each side;
- a binary entry followed by a valid text entry;
- a hunk whose consumed counts do not match its header;
- malformed prefixes inside a hunk;
- an unsupported combined merge hunk; and
- Unicode source, including emoji and combining characters.

For every accepted patch fixture, assert file boundaries, line numbers, row roles, source text, and hunk counts. For every rejected fixture, assert the structured error kind and line, not the full localized sentence.

### 7.3 Required old/new fixtures

The old/new set MUST include identical content, one-sided empty input, added and deleted files, insert-only and delete-only edits, replacements, repeated lines, distant hunks, line-ending-only differences, a final-newline-only difference, long lines, tabs, whitespace-only edits, emoji, and combining characters.

Every generated diff MUST satisfy the reconstruction property: applying its delete and insert operations to the normalized old lines reconstructs the normalized new lines and the recorded final-newline state.

For small randomized inputs, compare the implementation with a simple dynamic-programming reference oracle. The reference checks valid edit cost and reconstruction; it must not require the production diff to choose identical hunks when several minimal paths exist. Use fixed, checked-in seeds and print the seed and generated input on failure.

### 7.4 Updating expected output

When a fixture expectation changes:

1. Generate the candidate output into the temporary validation directory.
2. Diff it against the checked-in expectation.
3. Recount source and destination lines directly from the fixture.
4. Check each changed hunk, row role, number, inline substring, and error location against `SPEC.md`.
5. Replace the checked-in expectation only after that independent review.
6. Run the focused test and then the complete logic suite.

Bulk acceptance or snapshot "record mode" is prohibited for release validation.

## 8. Platform-independent checks

Run the package tests with strict concurrency and warnings as errors:

```bash
swift test \
  --parallel \
  --enable-code-coverage \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warnings-as-errors
```

Then verify an optimized build:

```bash
swift build \
  -c release \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warnings-as-errors
```

Code coverage is a diagnostic, not a percentage target. Inspect uncovered branches in patch errors, deterministic work guards, cancellation, final-newline handling, and Unicode conversion. Add a test when an uncovered branch represents required behavior. Do not add empty assertions to raise a number.

The logic suite MUST prove:

- normalization preserves source characters and final-newline state;
- accepted patches produce the reviewed semantic result;
- malformed and unsupported patches produce the specified structured errors;
- line-diff output reconstructs the new file;
- fallback guards remain deterministic and still reconstruct correctly;
- old and new line numbers are monotonic and correct;
- inline ranges stay within their source string, land on grapheme boundaries, and convert to valid UTF-16 ranges;
- replacement pairing never reorders lines;
- all `DiffLanguage` cases tokenize representative input and return ordered, non-overlapping, in-bounds ranges;
- unknown or malformed syntax falls back to plain text;
- fold thresholds and expansion preserve the prepared diff;
- stable row identifiers are identical across repeated preparation and do not use process-randomized hashes;
- stale revisions cannot replace newer results;
- cancellation finishes without presenting an error; and
- cache cost limits and eviction rules work without changing visible output.

Run a focused test first while diagnosing a failure, but run the complete suite before reporting a change as validated.

## 9. Package and public API checks

Inspect the manifest and dependency graph:

```bash
swift package dump-package > "$validation_artifacts/package.json"
swift package show-dependencies --format json \
  > "$validation_artifacts/dependencies.json"
```

Confirm that:

- the package and library product are named `SwiftDiffs`;
- only the declared Apple platforms are supported;
- the `SwiftDiffs` library target has no third-party runtime dependency;
- test or example tooling does not enter the library product's dependency closure; and
- platform minimums match `README.md` and `PERFORMANCE.md`.

The test suite MUST contain compile-only usage tests that import `SwiftDiffs`, not `@testable import SwiftDiffs`, and compile every declaration shown in `SPEC.md` section 4. The README quick-start sample must be compiled by the same target rather than copied into a test as separately maintained text.

Build API documentation with warnings treated as failures:

```bash
xcodebuild docbuild \
  -scheme SwiftDiffs \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$validation_artifacts/docc" \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES
```

Verify that every public symbol has useful documentation and that the docs state input limits, automatic layout behavior, patch limitations, copy semantics, and the asynchronous preparation path.

After a public release exists, compare the candidate's symbol graph with the latest compatible tag and treat an unexplained source-breaking change as a release failure. Before 1.0, compare the declarations directly with `SPEC.md`.

## 10. UIKit and AppKit integration checks

Set destinations using values returned by `-showdestinations`:

```bash
export VALIDATION_IPHONE_DESTINATION='platform=iOS Simulator,name=<available iPhone>,OS=latest'
export VALIDATION_IPAD_DESTINATION='platform=iOS Simulator,name=<available iPad>,OS=latest'
```

Run the iPhone suite:

```bash
xcodebuild test \
  -project Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj \
  -scheme SwiftDiffsExample-iOS \
  -destination "$VALIDATION_IPHONE_DESTINATION" \
  -derivedDataPath "$validation_artifacts/iphone" \
  -resultBundlePath "$validation_artifacts/iphone.xcresult" \
  SWIFT_STRICT_CONCURRENCY=complete \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES
```

Repeat for iPad:

```bash
xcodebuild test \
  -project Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj \
  -scheme SwiftDiffsExample-iOS \
  -destination "$VALIDATION_IPAD_DESTINATION" \
  -derivedDataPath "$validation_artifacts/ipad" \
  -resultBundlePath "$validation_artifacts/ipad.xcresult" \
  SWIFT_STRICT_CONCURRENCY=complete \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES
```

Run the macOS suite:

```bash
xcodebuild test \
  -project Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj \
  -scheme SwiftDiffsExample-macOS \
  -destination 'platform=macOS' \
  -derivedDataPath "$validation_artifacts/macos" \
  -resultBundlePath "$validation_artifacts/macos.xcresult" \
  SWIFT_STRICT_CONCURRENCY=complete \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES
```

The hosted platform tests MUST assert observable renderer behavior:

- TextKit 2, not the legacy layout stack, owns the document;
- unified and split render documents map source rows to valid text ranges;
- gutter numbers match source positions and never enter copied text;
- split placeholders keep corresponding baselines aligned;
- vertical synchronization has no feedback loop and survives rapid scrolling;
- each pane retains independent horizontal position;
- visible-range changes request only the required tokenization window;
- syntax attributes do not change line geometry;
- fold activation changes the visible row set and restores the nearest surviving scroll anchor;
- selection survives non-destructive theme changes and maps correctly across layout changes;
- copy output excludes headers, markers, gutters, folds, and placeholders;
- changing appearance reuses semantic tokens;
- the view remains non-editable and does not show a caret; and
- invalid input produces the accessible error state rather than a crash.

For selection, platform tests may set a native selected range directly and invoke the normal copy command. They must inspect the actual pasteboard result. A mocked copy coordinator does not prove the integration.

## 11. Concurrency and stress checks

Run focused stress tests that repeatedly:

- replace a large input while it is parsing;
- switch among large fixtures during visible tokenization;
- fold and expand while highlighting results arrive;
- change layout and appearance during load;
- trigger cache eviction and the iOS memory-warning path; and
- release the containing SwiftUI view while work remains in flight.

Assert that the latest revision wins, cancelled loads do not show errors, deallocated views are not retained, and no stale range is applied to a replacement text document.

Run Thread Sanitizer separately on the platform integration tests. Do not combine it with Address Sanitizer in the same run:

```bash
xcodebuild test \
  -project Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj \
  -scheme SwiftDiffsExample-macOS \
  -destination 'platform=macOS' \
  -derivedDataPath "$validation_artifacts/tsan-macos" \
  -enableThreadSanitizer YES \
  -only-testing:SwiftDiffsAppKitTests
```

Run the corresponding iOS simulator integration target with Thread Sanitizer for changes to shared concurrency code. The shared schemes must enable Main Thread Checker in Debug. Any sanitizer finding, main-thread violation, exclusivity failure, or leaked task that retains a dismissed view fails validation.

## 12. UI journeys

Automate these journeys through the example applications' public package dependency:

1. Load a valid unified patch. Verify its file header, hunk header, old and new line numbers, row roles, syntax tokens, and inline changes. Select a known range and assert exact copied source.
2. Open the same fixture side by side. Scroll vertically and horizontally. Verify aligned replacement rows, placeholders, pane-specific line numbers, and independent horizontal offsets.
3. Open a comparison with a long unchanged run. Expand and collapse it. Verify the hidden count, the visible leading and trailing context, and preservation of the nearest changed-line anchor.
4. Open a multi-file patch. Move across file boundaries and verify file order, headers, language detection, and per-file hunk numbering.
5. Switch between light and dark appearances and through the required Dynamic Type sizes. Verify that syntax and diff roles remain distinguishable and text size changes without soft wrapping.
6. Begin loading the canonical large fixture, then immediately choose a small fixture. Verify that the small fixture wins and no cancelled-load error appears.
7. Open malformed, unsupported-combined, and mixed binary/text fixtures. Verify the correct whole-document error or per-file degradation behavior.
8. On macOS and iPad, use the keyboard to focus and activate a fold, then copy with Command-C. On iPhone, perform one manual touch-selection and system-copy pass because selection handles are not reliably exercised by XCUITest.

UI automation MUST identify controls by stable accessibility identifiers, not screen coordinates or localized visible copy. It may assert short labels when those labels are themselves accessibility contracts.

Keep related steps in one workflow test when later assertions depend on the same loaded document. Move parser edge cases into the logic suite rather than multiplying slow UI tests.

## 13. Visual and accessibility review

### 13.1 Screenshot matrix

Capture and inspect at least this matrix from deterministic fixtures:

| Platform | Layout | Appearance and text size | Required content |
| --- | --- | --- | --- |
| Compact iPhone | Automatic/unified | Light, default text | File and hunk headers, additions, deletions, context, and inline changes |
| Compact iPhone | Unified | Dark, accessibility text size | Long lines, horizontal scrolling, fold row, and error state |
| iPad | Automatic/side-by-side | Light, default text | Paired replacements, unpaired rows, placeholders, and synchronized gutters |
| iPad | Forced side-by-side | Dark, large text | Unicode, tabs, whitespace-only inline changes, and narrow panes |
| macOS | Unified | Light, default text | Multi-file boundaries, selection, and copy menu |
| macOS | Side-by-side | Dark, increased contrast | Fold controls, focus ring, selection, and independent horizontal scroll positions |

Open each screenshot at full resolution. Check:

- no clipped or overlapping text, gutters, headers, or controls;
- correct old and new numbers beside the expected source;
- aligned baselines and placeholders in split view;
- visible distinction among addition, deletion, inline change, selection, and syntax colors;
- a non-color cue for added and removed content;
- readable contrast in light, dark, and Increase Contrast modes;
- unchanged geometry before and after deferred syntax colors arrive;
- no soft wrapping;
- usable fold hit targets and focus rings; and
- no unexpected blank space after folding or resizing.

Store screenshots as result-bundle attachments or in a temporary artifact directory. A validating agent with image-inspection capability must actually open each image. Merely listing the PNG files is not visual validation.

### 13.2 Automated accessibility checks

The UI test targets MUST run the platform accessibility audit available to the selected deployment and Xcode versions. Any ignored audit category needs a narrow code comment and a tracked reason. Do not suppress a whole audit class to hide one known issue.

Assert that:

- the backing code text is selectable and readable;
- source rows expose role, available line numbers, and source text in reading order;
- file and hunk boundaries are headings;
- fold controls expose label, hidden count, state, and action;
- placeholders are not accessibility elements;
- duplicate split headers do not produce duplicate actions;
- keyboard focus is visible and ordered; and
- controls meet the platform's hittable-area expectations.

### 13.3 Manual assistive-technology pass

Automated audits do not prove reading order or interaction quality. Before release, perform and record:

- VoiceOver traversal, selection, copy, and fold activation on iPhone;
- VoiceOver traversal and fold activation on macOS;
- keyboard-only navigation and Command-C on iPad and Mac;
- Increase Contrast and Differentiate Without Color;
- Reduce Motion during load, layout changes, and folding; and
- every supported Dynamic Type size, with focused inspection of the largest accessibility size.

If the agent cannot operate the required assistive technology, mark this section `BLOCKED` and request a human pass. Do not infer accessibility from labels in source code.

## 14. Performance and virtualization

Performance validation begins only after `PERFORMANCE.md` exists and contains numeric budgets, fixture checksums, minimum OS versions, and baseline device models. Until then, the prototype can produce measurements, but no agent may claim that performance requirements pass.

### 14.1 Conditions

Use Release builds on the oldest supported physical iPhone and Mac. Record:

- device model and identifier;
- OS version and build;
- Swift and Xcode versions;
- power source and thermal state;
- fixture name and checksum;
- build configuration;
- warm-up and measured iteration counts; and
- every raw sample, not only the aggregate.

Use the sampling procedure in `PERFORMANCE.md`. If it does not specify one, run three warm-ups and ten measured iterations and report median and 95th percentile. Restart the app between measured cold-load samples. Do not discard slow samples without a documented external cause and a full rerun.

### 14.2 Required metrics

Run the canonical single-file and multi-file fixtures and compare these measurements with their budgets:

- time to first visible diff;
- total background preparation time by signposted stage;
- longest main-thread stall during initial load;
- initial viewport layout duration;
- sustained scroll hitch rate;
- fold and expand latency;
- peak resident memory;
- cache size before and after eviction or memory warning; and
- cancellation latency when a large load is replaced.

The signpost names must distinguish normalization, patch parsing, line diffing, inline diffing, render-document construction, text-storage commit, initial viewport layout, visible tokenization, and fold updates. Time spent committing platform text storage is main-thread work and must not be reported as background preparation.

### 14.3 Virtualization proof

For the canonical large document, record the total row count, visible row range, laid-out text-fragment count, requested syntax row range, and cached token cost immediately after first render and after scrolling to the end.

The laid-out fragment and priority-tokenization counts must stay within the bounds in `PERFORMANCE.md` and remain far below total document rows. A flat memory graph alone does not prove viewport layout; counters or Instruments evidence must show that off-screen rows were not eagerly laid out.

### 14.4 Evidence boundary

Simulator performance, a Debug build, a newer device, or subjective scrolling can find regressions but cannot satisfy a release budget. If baseline hardware is unavailable, report the functional results separately and mark performance `BLOCKED`.

## 15. Native-only and security-boundary checks

Search the library source for browser rendering or executable web content:

```bash
rg -n \
  --glob '*.swift' \
  'import[[:space:]]+(WebKit|JavaScriptCore)|WKWebView|WKWebViewRepresentable|<html|javascript:' \
  Sources/SwiftDiffs
```

No production-code match is allowed. Review comments and test fixture matches manually rather than assuming every text match is executable.

Search separately for network and persistence APIs:

```bash
rg -n \
  --glob '*.swift' \
  'URLSession|URLRequest|NWConnection|import[[:space:]]+Network|CFNetwork' \
  Sources/SwiftDiffs

rg -n \
  --glob '*.swift' \
  'FileManager|UserDefaults|write\(to:|createFile|SQLite' \
  Sources/SwiftDiffs
```

Review every match. Production rendering and preparation must not open a network connection or persist source, patches, caches, or telemetry. A harmless symbol name in a comment is not a failure, but it must be adjudicated rather than ignored.

Inspect `dependencies.json` from section 9 and confirm that the `SwiftDiffs` product's transitive closure contains no browser renderer or third-party runtime package. Then inspect the built iOS and macOS example executables with `otool -L`. A no-WebKit claim passes only when all three checks succeed:

1. no browser-rendering production source;
2. no browser-rendering transitive dependency; and
3. no WebKit linkage in either example executable.

Locate the example executables in the isolated Derived Data directories, set the two variables to the returned paths, and inspect them:

```bash
find \
  "$validation_artifacts/iphone" \
  "$validation_artifacts/macos" \
  -type f \
  -name 'SwiftDiffsExample*' \
  -perm -111 \
  -print

export VALIDATION_IOS_EXECUTABLE='/absolute/path/from-find'
export VALIDATION_MACOS_EXECUTABLE='/absolute/path/from-find'

test -x "$VALIDATION_IOS_EXECUTABLE"
test -x "$VALIDATION_MACOS_EXECUTABLE"
otool -L "$VALIDATION_IOS_EXECUTABLE"
otool -L "$VALIDATION_MACOS_EXECUTABLE"
```

Fail the native-only check if either dependency list contains WebKit or a browser-rendering framework. Keep both `otool` outputs with the validation artifacts.

Also verify that rendering valid and malformed fixtures performs no network request, writes no source or patch to disk, and emits no source content through diagnostics. Network isolation during UI tests should not change behavior.

## 16. Cross-platform equivalence

Run the same semantic fixture set through the UIKit and AppKit hosts. Compare:

- ordered source rows and line numbers;
- fold boundaries and hidden counts;
- copied old and new source;
- automatic language choice and semantic token ranges;
- error and binary-file outcomes; and
- preservation of the nearest visible row across layout changes.

Pixel output and platform controls may differ. Core content and actions may not. Any intentional platform difference must follow `SPEC.md`, be covered by a platform-specific test, and be named in the validation report.

## 17. Documentation consistency

Before milestone or release completion, compare `README.md`, public symbol documentation, `SPEC.md`, `PERFORMANCE.md`, and the example code. Verify that they agree on:

- package and module names;
- supported OS versions;
- public declarations and defaults;
- supported patch forms and languages;
- automatic layout behavior;
- asynchronous preparation and error handling;
- copy and folding semantics;
- performance fixtures and budgets; and
- first-release exclusions.

Compile documentation examples. Search release-facing documents for unresolved placeholders and review every match. The deliberate statement in `GOAL.md` that the prototype sets performance budgets is not itself an unresolved placeholder; missing values in `PERFORMANCE.md` are.

## 18. Failure and stop conditions

Use these result states:

- `PASS`: the required check ran against the reported tree and met its assertions or budget.
- `FAIL`: the check ran and exposed incorrect behavior, a crash, a warning treated as an error, a flaky result, or an exceeded budget.
- `BLOCKED`: required evidence could not be obtained because an input, toolchain, destination, budget, or physical device was unavailable.
- `NOT RUN`: the check was outside the declared scope or has not been attempted.

Stop and report rather than manufacturing a pass when:

- an expected fixture or reviewed oracle is missing;
- a shared scheme or test host required for the scope does not exist;
- the selected toolchain cannot build the declared platforms;
- a sanitizer or accessibility audit reports a fault;
- a performance budget or baseline device is unset;
- result bundles or screenshots cannot be inspected;
- the same supposedly deterministic test produces different semantic output; or
- validation would require deleting user data, resetting the worktree, changing a deployment target, or fetching an undeclared dependency.

Independent checks may continue after one failure when they provide useful diagnosis, but the overall verdict remains failed. Preserve the first failure and any rerun result in the report.

## 19. Validation report

Every milestone and release validation ends with a report using this structure:

```markdown
# Validation report

Scope: change | milestone <number> | release
Verdict: PASS | FAIL | BLOCKED
Revision: <commit and dirty/clean state, or "not a Git worktree">
Date: <UTC timestamp>

## Environment

- macOS:
- Xcode:
- Swift:
- iPhone simulator/device:
- iPad simulator/device:
- Mac baseline hardware:

## Inputs

- Correctness fixture revision or checksums:
- Performance fixture checksums:
- PERFORMANCE.md budget revision:

## Automated checks

- PASS | FAIL | BLOCKED | NOT RUN - `<exact command>`
  - Evidence: <result bundle, log, or concise result>

## Visual review

- PASS | FAIL | BLOCKED | NOT RUN - <matrix row>
  - Evidence: <screenshot path and inspected observations>

## Accessibility review

- PASS | FAIL | BLOCKED | NOT RUN - <audit or manual pass>
  - Evidence: <result bundle or observations>

## Performance

- PASS | FAIL | BLOCKED | NOT RUN - <device and fixture>
  - Evidence: <raw samples, aggregate, budget, and trace path>

## Failures, flakes, and gaps

- <first failure, rerun result, missing evidence, or "None">

## Conclusion

<What the evidence proves. State any claim it does not prove.>
```

The conclusion must stay inside the evidence boundary. Examples:

- A passing logic suite proves the tested parser and algorithm contracts, not native rendering.
- Passing simulator UI tests prove those journeys on the recorded simulator, not smooth scrolling on baseline hardware.
- A screenshot review proves the captured states, not keyboard, selection, or accessibility behavior.
- Source scanning alone does not prove the built application lacks WebKit; dependency and binary checks are also required.
- A release verdict is valid only for the recorded tree, toolchain, platforms, devices, fixtures, and budgets.

## 20. Final release checklist

The validating agent may report Swift Diffs 1.0 as correct only when all boxes are supported by recorded evidence:

- [ ] `GOAL.md`, `SPEC.md`, `VALIDATION.md`, `PERFORMANCE.md`, README, and public API agree.
- [ ] Debug and Release builds pass with strict concurrency and warnings as errors.
- [ ] All logic, randomized-reference, malformed-input, and reconstruction tests pass.
- [ ] Public API and README examples compile through ordinary package imports.
- [ ] UIKit tests pass on compact iPhone and regular iPad destinations.
- [ ] AppKit tests pass on macOS.
- [ ] Thread Sanitizer and Main Thread Checker report no issue.
- [ ] Every required UI journey passes through the example applications.
- [ ] Every screenshot matrix entry was captured and inspected.
- [ ] Automated accessibility audits pass.
- [ ] Required VoiceOver, keyboard, contrast, motion, and Dynamic Type passes are recorded.
- [ ] Cross-platform semantic output and copy behavior are equivalent.
- [ ] Physical baseline hardware meets every recorded performance and virtualization budget.
- [ ] Cancellation, cache eviction, and memory-warning behavior pass under stress.
- [ ] Source, dependency, and binary checks prove there is no browser-rendering path.
- [ ] No required check is skipped, flaky, blocked, or unverified.
