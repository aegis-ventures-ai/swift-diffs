# Validation report

Scope: macOS-only rescope and macOS 27 beta compatibility
Verdict: **PASS for the implemented rescope; BLOCKED for release acceptance**
Revision: `4efb3f5668aa22cb9593a6c94bc6a80e8a160a2d` plus the dirty working tree
Date: 2026-08-14T10:47:22Z

## Environment

- Mac hardware: Mac Studio, arm64
- macOS: 27.0 beta, build `26A5406e`
- Xcode lanes: 26.6 stable, build `17F113`; 27.0 beta, build `27A5228h`
- Swift lanes: 6.3.3 stable and 6.4 beta (`swiftlang-6.4.0.27.1`)
- Lanes: stable macOS 26 SDK/source compatibility and macOS 27 beta compatibility
- Declared deployment target: macOS 26.0
- Package tools version: 6.2; Swift language mode: 6

## Scope verification

- PASS — `Package.swift` declares only macOS 26.0 and one `SwiftDiffs` library product.
- PASS — the generated example project contains only the macOS app, AppKit host tests, and macOS UI tests.
- PASS — UIKit renderer, UIKit host tests, mobile example app, mobile UI tests, and mobile scheme were removed.
- PASS — source, tests, example configuration, and generated project contain no mobile platform implementation references.
- PASS — `DiffLayout.automatic` now resolves to side-by-side, the macOS default.
- PASS — `GOAL.md`, `SPEC.md`, `VALIDATION.md`, `PERFORMANCE.md`, README, package manifest, and example deployment target agree on the macOS-only scope.

## Automated checks

- PASS — strict package suite: 33/33 with both Xcode 26.6 and Xcode 27.0 beta toolchains, no failures or skips.
- PASS — strict Release package build with warnings as errors under both toolchains.
- PASS — README quick-start sample compilation.
- PASS — generated macOS project build-for-testing with Xcode 26.6 and Xcode 27.0 beta.
- PASS — Xcode 26.6 AppKit host suite: 17/17 on the available macOS 27 runtime, no failures or skips. Evidence: `/tmp/swift-diffs-macos26-stable.NnmsZa/appkit.xcresult`.
- PASS — Xcode 27 beta AppKit host suite after the compatibility repair: 17/17, no failures or skips. Evidence: `/tmp/swift-diffs-macos-only.Sj5jOt/post-stable-fix.xcresult`.
- PASS — current AppKit Thread Sanitizer suite: 17/17, no failures, skips, runtime warnings, or reported sanitizer findings. Evidence: `/tmp/swift-diffs-macos-only.Sj5jOt/post-stable-tsan.xcresult`.
- PASS — standalone AppKit lifetime probe released the baseline `NSTextView`, `AppKitDiffTextView`, and SwiftUI `NSHostingView`. Evidence: `/tmp/swift-diffs-macos-only.Sj5jOt/lifetime`.
- PASS — macOS UI-test runner signature and quarantine checks. Evidence: `/tmp/swift-diffs-macos-only.Sj5jOt/runner-signing.txt`.
- PASS — native-only source and executable linkage checks. Evidence: `/tmp/swift-diffs-macos-only.Sj5jOt/linkage.txt`.
- PASS — SwiftLint strict mode and `git diff --check`.
- PASS — consolidated `Scripts/check-setup.sh` against the final rescope tree. Evidence: `/tmp/swift-diffs-setup.t1d7cu`.
- DIAGNOSTIC — Swift Format lint completed with pre-existing style warnings. The setup contract treats these as advisory; SwiftLint remains the enforced style gate.

## Compatibility conclusion

The package manifest, strict package suite, macOS example, AppKit host, lifetime probe, Thread Sanitizer suite, runner signing, and native-only linkage checks pass on the recorded macOS 27/Xcode 27 beta. This establishes compatibility with this specific beta environment for the tested source and workflows. It does not establish compatibility with later betas or the final macOS 27 release; those require a fresh run under `VALIDATION.md`.

The macOS 26 deployment floor is encoded in the package and generated example project. Package and AppKit compilation under Xcode 26.6 exposed a TextKit viewport-delegate assignment that only compiled under the Xcode 27 beta SDK. Removing that redundant assignment restored Xcode 26.6 compatibility, and the 17 AppKit tests pass under both toolchains on the available macOS 27 runtime. A physical or virtual macOS 26 runtime was not available, so runtime compatibility on macOS 26 remains unverified.

## Release blockers

- BLOCKED — stable Xcode 26.6 compilation and host tests pass, but runtime validation on macOS 26 was not available.
- BLOCKED — the complete macOS UI journey was not run in this rescope pass.
- BLOCKED — the required manual VoiceOver, keyboard-only, contrast, motion, text-size, and complete visual matrix were not rerun.
- BLOCKED — `PERFORMANCE.md` still has no selected baseline Mac or numeric time, stall, hitch-rate, and memory budgets.
- BLOCKED — physical baseline performance and virtualization evidence was not collected.
- BLOCKED — the implementation remains in a dirty working tree rather than a committed, tagged package revision.

## Conclusion

The requested macOS-only rescope passes the available automated macOS 27 beta compatibility gates. The library is not release-ready until the macOS 26 lane, complete UI/manual review, physical-Mac performance budgets, and distribution state are completed. No release claim is made from this report.
