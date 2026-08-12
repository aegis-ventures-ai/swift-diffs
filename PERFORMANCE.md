# Swift Diffs performance baseline

Status: Not established. The rendering prototype required by `SPEC.md` section
16 must produce these values before product implementation or release claims
begin.

`GOAL.md` intentionally defers performance budgets and minimum OS versions.
This file is the evidence-backed place to record them; the values below are
explicitly unset rather than guessed.

## Compatibility and baseline

| Decision | Value | Evidence |
| --- | --- | --- |
| Minimum iOS version | TBD by rendering prototype | Not measured |
| Minimum macOS version | TBD by rendering prototype | Not measured |
| Swift tools version | 6.0 bootstrap candidate | Package manifest; prototype confirmation pending |
| Swift language mode | Swift 6 bootstrap candidate | Package manifest; prototype confirmation pending |
| Oldest supported iPhone | TBD | Hardware not selected |
| Oldest supported Mac | TBD | Hardware not selected |
| Xcode release | TBD for the supported baseline | Bootstrap validated with the local toolchain only |

## Canonical fixtures

| Fixture | Path | Checksum |
| --- | --- | --- |
| Large single-file diff | `Benchmarks/Fixtures/` | TBD |
| Large multi-file diff | `Benchmarks/Fixtures/` | TBD |

## Budgets

| Metric | Budget | Measurement method |
| --- | --- | --- |
| Time to first visible diff | TBD | Prototype signposts |
| Longest main-thread stall during load | TBD | Prototype signposts |
| Sustained scroll hitch rate | TBD | Release build on baseline hardware |
| Peak resident memory | TBD | Release build on baseline hardware |
| Prepared-document cache ceiling | TBD | UTF-8 bytes plus range storage |
| Syntax-token cache ceiling | TBD | UTF-8 bytes plus range storage |
| Line-diff deterministic work ceiling | TBD | Checked arithmetic estimate |
| Inline matching deterministic work ceiling | TBD | Checked arithmetic estimate |

## Required signposts

The eventual implementation and XCTest performance suite must measure these
named intervals separately:

`input normalization`, `patch parsing`, `line diffing`, `inline diffing`,
`render-document construction`, `text-storage commit`, `initial viewport
layout`, `visible tokenization`, and `fold updates`.

Until this document contains numeric budgets, performance validation is
`BLOCKED` by contract. Simulator or debug measurements may guide the prototype
but cannot satisfy the release evidence requirements in `VALIDATION.md`.
