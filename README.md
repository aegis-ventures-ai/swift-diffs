# Swift Diffs

Swift Diffs is a planned native Swift package for rendering read-only code
diffs in SwiftUI applications on iOS and macOS. The repository is currently at
the setup stage: the package, example hosts, validation targets, and developer
tools are wired up, but the diff product itself is intentionally not
implemented.

## Authority

- [`GOAL.md`](GOAL.md) defines the product outcome and release boundary.
- [`SPEC.md`](SPEC.md) defines the planned API, architecture, and delivery sequence.
- [`VALIDATION.md`](VALIDATION.md) defines the evidence required for each validation scope.
- [`PERFORMANCE.md`](PERFORMANCE.md) will become authoritative after the rendering prototype establishes measured budgets.

## Bootstrap baseline

The initial toolchain is Swift tools 6.0 with Swift language mode 6. The
package and example hosts currently use iOS 17 and macOS 14 as provisional
deployment floors so the TextKit 2 prototype can be built. These are setup
defaults, not release claims; the rendering prototype must confirm or change
them and record the evidence in `PERFORMANCE.md` before feature implementation
proceeds.

The `SwiftDiffs` library has no package dependencies. The example project is
generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen), and SwiftLint
plus the toolchain's `swift-format` provide local source checks.

The non-Swift helper tools are listed in [`Brewfile`](Brewfile). The checked-in
XcodeGen spec requires XcodeGen 2.46 or newer.

## Repository layout

```text
Package.swift
Sources/SwiftDiffs/             Package target and future implementation boundaries
Tests/SwiftDiffsTests/          Package tests and semantic fixture location
Tests/SwiftDiffsUIKitTests/     iOS host-test location
Tests/SwiftDiffsAppKitTests/    macOS host-test location
Examples/SwiftDiffsExample/     XcodeGen spec and blank iOS/macOS hosts
Benchmarks/Fixtures/             Canonical performance fixture location
Scripts/                         Regeneration and setup validation helpers
```

## Local checks

From the repository root:

```bash
./Scripts/generate-xcode-project.sh
./Scripts/check-setup.sh
```

The checks are deliberately setup-only. They verify manifest resolution,
strict-concurrency package compilation, source formatting/lint configuration,
the generated example project, and the native-only source boundary. They do
not pretend to validate parser, renderer, accessibility, or performance
behavior that does not exist yet.

XcodeGen and SwiftLint are developer tools rather than Swift package
dependencies. Install them through the team's normal macOS toolchain process;
for example, `brew bundle --file Brewfile`. The package itself remains offline
and dependency-free.

## Implementation boundary

The first implementation step is the disposable, testable TextKit 2 rendering
prototype required by `SPEC.md` section 16. Do not add public diff API,
parsers, tokenizers, renderers, or product UI to this setup change. Once that
prototype has measured the compatibility and performance envelope, update the
package floors, README, `PERFORMANCE.md`, fixtures, and validation commands as
one reviewed change.
