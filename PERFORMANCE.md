# Swift Diffs performance baseline

Status: macOS-only prototype ceilings and canonical fixture checksums are recorded. Hardware-dependent release budgets remain unset, so performance validation is `BLOCKED`.

## Compatibility and baseline

| Decision | Value | Evidence |
| --- | --- | --- |
| Minimum macOS version | macOS 26.0 | `Package.swift`, example deployment target, and generic macOS build |
| Compatibility target | macOS 27 | Current beta validation uses macOS 27.0 and Xcode 27.0; rerun on later beta or public builds before a release claim |
| Swift tools version | 6.2 | Required to declare the macOS 26 deployment target in `Package.swift` |
| Swift language mode | Swift 6 | Strict-concurrency package and example builds |
| Oldest supported Mac | TBD | Baseline hardware not selected |
| Stable Xcode release | Xcode 26.6, build 17F113 | Package, Release, example, and AppKit host checks; macOS 26 runtime evidence pending |
| macOS 27 beta Xcode | Xcode 27.0 beta, build 27A5228h | Local compatibility validation environment on 2026-08-14 |

Compatibility and performance are separate claims. A successful Xcode 27 beta build establishes source and SDK compatibility only for the recorded beta. It does not establish performance, final macOS 27 compatibility, or compatibility with later beta builds.

## Canonical fixtures

| Fixture | Path | SHA-256 |
| --- | --- | --- |
| Large single-file diff | `Benchmarks/Fixtures/large-single-file.patch` | `888886d6711160043722f4b21406b41adf5351c05a3d2cd15e3542a6e3083391` |
| Large multi-file diff | `Benchmarks/Fixtures/large-multi-file.patch` | `0f5e8e6d29302a61f4ebbfef74be5508021a2fa55c6ef89a0388fbb134cdf924` |

## Budgets

| Metric | Budget | Measurement method |
| --- | --- | --- |
| Time to first visible diff | TBD | Release build and prototype signposts on the baseline Mac |
| Longest main-thread stall during load | TBD | Instruments or XCTest signposts on the baseline Mac |
| Sustained scroll hitch rate | TBD | Release build on the baseline Mac |
| Peak resident memory | TBD | Release build on the baseline Mac |
| Prepared-document cache ceiling | 8 MiB | `PreparedDocumentCache` cost accounting |
| Syntax-token cache ceiling | 4 MiB | `SyntaxTokenCache` cost accounting |
| Line-diff deterministic work ceiling | 2,000,000 cells | `LineDiffer.maximumWorkCells` |
| Inline matching deterministic work ceiling | 250,000 grapheme cells | `InlineDiffer.maximumCells` and `ReplacementPairer.maximumCells` |

## Required measurements

Release measurements use the oldest supported physical Mac running macOS 26. The macOS 27 compatibility pass repeats the functional and performance suite on representative macOS 27 hardware when available. Record the Mac model, OS build, Xcode build, power and thermal state, fixture checksum, build configuration, raw samples, median, and 95th percentile.

The implementation and XCTest performance suite must expose separate signposts for `input normalization`, `patch parsing`, `line diffing`, `inline diffing`, `render-document construction`, `text-storage commit`, `initial viewport layout`, `visible tokenization`, and `fold updates`.

Until the baseline Mac and numeric budgets are recorded, measurements are diagnostic only and release performance remains `BLOCKED`.
