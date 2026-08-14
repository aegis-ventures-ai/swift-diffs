# Validation report

Scope: full `VALIDATION.md` plan for the macOS-only implementation, including the Xcode 26.6 stable-toolchain lane and Xcode 27.0 beta compatibility lane
Verdict: **BLOCKED**
Release decision: **PROCEED with v1.0.0 by project-owner override; this report remains the factual record of uncompleted validation work**
Revision: `f192f33d371de5cfdd76be886fd27e05fef71665` plus the uncommitted v1.0.0 release-candidate changes
Date: 2026-08-14T13:41:46Z

## Environment

- Mac hardware: Mac Studio, arm64
- Runtime: macOS 27.0, build `26A5406e`
- Stable toolchain: Xcode 26.6, build `17F113`; Swift 6.3.3; macOS SDK 26.5
- Compatibility toolchain: Xcode 27.0 beta, build `27A5228h`; Swift 6.4; macOS SDK 27.0
- Lanes: Xcode 26.6 source/build and AppKit checks on the available macOS 27 runtime; Xcode 27 beta compatibility checks on macOS 27
- Declared deployment target: macOS 26.0
- macOS 26 runtime: unavailable on this machine

## Inputs

- Correctness fixture revision: `f192f33d371de5cfdd76be886fd27e05fef71665`
- Performance fixture checksums: `large-single-file.patch` = `888886d6711160043722f4b21406b41adf5351c05a3d2cd15e3542a6e3083391`; `large-multi-file.patch` = `0f5e8e6d29302a61f4ebbfef74be5508021a2fa55c6ef89a0388fbb134cdf924`
- `PERFORMANCE.md` revision: same as the correctness fixture revision; hardware and numeric release budgets remain `TBD`

## Automated checks

- PASS — package shape: `swift package dump-package` reports one `SwiftDiffs` product, macOS 26.0, and no package dependencies; the UIKit/iOS source scan returned no matches.
- PASS — strict package suite: 33/33 under Xcode 27 beta and 33/33 under Xcode 26.6.
- PASS — strict Release package build under Xcode 27 beta and Xcode 26.6.
- PASS — README quick-start sample compilation.
- PASS — regenerated the Xcode project with `./Scripts/generate-xcode-project.sh`; no worktree diff was produced.
- PASS — macOS example build-for-testing under Xcode 27 beta and Xcode 26.6. Evidence: `/tmp/swift-diffs-fix.cWn5oS/build-v9.log` and `/tmp/swift-diffs-fix.cWn5oS/build-xcode26-v9.log`.
- PASS — AppKit host suite: 17/17 under Xcode 27 beta after the accessibility fix. Evidence: `/tmp/swift-diffs-fix.cWn5oS/appkit-v9.xcresult`.
- PASS — AppKit host suite: 17/17 under Xcode 26.6 on the available macOS 27 runtime after the accessibility fix. Evidence: `/tmp/swift-diffs-fix.cWn5oS/appkit-xcode26-v9.xcresult`.
- PASS — Thread Sanitizer AppKit suite: 17/17, no failures, skips, runtime warnings, or reported sanitizer findings after the accessibility fix. Evidence: `/tmp/swift-diffs-fix.cWn5oS/tsan-v9.xcresult`.
- PASS — standalone AppKit lifetime probe released the baseline `NSTextView`, `AppKitDiffTextView`, and SwiftUI `NSHostingView`. Evidence: `/tmp/swift-diffs-setup.zeirNV/appkit-lifetime`.
- PASS — SwiftLint strict mode, `git diff --check`, native-only source checks, test-runner signature/quarantine checks, and binary linkage checks. Consolidated evidence: `/tmp/swift-diffs-setup.zeirNV`.
- DIAGNOSTIC — Swift Format lint completed with advisory style warnings; SwiftLint remained clean with 0 violations.
- PASS — consolidated `./Scripts/check-setup.sh` on Xcode 27 beta/macOS 27 for the v1.0.0 release-candidate tree. Evidence: `/tmp/swift-diffs-setup.zeirNV`.
- PASS — macOS UI suite: 12/12 tests passed, including `testCollapsedContextCanExpandAndCollapse()`. Evidence: `/tmp/swift-diffs-fix.cWn5oS/macos-ui-v9.xcresult` and `/tmp/swift-diffs-fix.cWn5oS/macos-ui-v9.log`.
- PASS — isolated rerun of `testCollapsedContextCanExpandAndCollapse()`: 1/1 passed. Evidence: `/tmp/swift-diffs-fix.cWn5oS/collapsed-v9.xcresult` and `/tmp/swift-diffs-fix.cWn5oS/collapsed-v9.log`.

## Visual review

- BLOCKED — partial local Mac inspection covered light automatic/side-by-side, light unified, dark side-by-side, and a large dark side-by-side fixture at the default window size. The inspected states showed visible file/hunk headers, line numbers, replacement highlighting, and no obvious clipping in those captures. The complete matrix was not captured and inspected: larger text, increased contrast, long-line/horizontal-scroll, selection/copy, loading/error, resize, and all required appearance/layout combinations remain unverified.

## Accessibility review

- PASS — the automated accessibility audit in `testSetupSurfaceLaunches()` passed as part of the UI run; the accessibility tree exposed file and hunk headings, semantic row roles, line metadata, and fold controls on the new pane.
- PASS — the public UI fold journey now resolves the actionable new-pane fold at its on-screen frame; XCTest expands and collapses the hidden context through the normal click path.
- BLOCKED — the required manual VoiceOver traversal, keyboard-only navigation and Command-C, Increase Contrast, Differentiate Without Color, Reduce Motion, and supported macOS text-size review was not independently completed.

## Performance

- BLOCKED — both canonical fixture checksums match `PERFORMANCE.md`, and the two deterministic package performance tests pass, but the oldest supported Mac and numeric budgets for first visible diff, main-thread stall, scroll hitch rate, and peak memory remain `TBD`.
- BLOCKED — no Release measurements were collected on a physical Mac running macOS 26, and no raw samples, median/95th percentile, or off-screen virtualization evidence is available. The package signposts and deterministic ceilings are diagnostic only.

## Failures, flakes, and gaps

- The prior fold UI failure was caused by supplying flipped drawing coordinates to the unflipped accessibility parent space; the renderer now converts the row frame before exposing it to XCTest and assistive technology.
- No automated failures remained in the focused rerun, full macOS UI suite, AppKit host suite, or Thread Sanitizer suite after the fix.
- The available runtime is macOS 27; stable Xcode 26.6 checks therefore establish source/toolchain compatibility and host behavior on macOS 27, not runtime validation on macOS 26.
- Full visual/manual accessibility evidence and physical baseline performance evidence remain unavailable.

## Conclusion

The implementation passes the available deterministic package, strict build, macOS UI, AppKit host, lifetime, native-only, and sanitizer checks under the recorded toolchains. Release validation remains blocked by the unavailable macOS 26 runtime, incomplete manual visual/accessibility review, and unset physical performance budgets and measurements.
