#!/usr/bin/env bash

set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "usage: $0 <macOS-runner.app> [output-file]" >&2
  exit 2
fi

macos_runner="$1"
output_file="${2:-}"

if [[ -n "$output_file" ]]; then
  : > "$output_file"
fi

verify_runner() {
  local runner="$1"
  test -d "$runner"

  if xattr -lr "$runner" 2>/dev/null | rg -q 'com\.apple\.quarantine'; then
    echo "quarantine attribute found on XCTest runner: $runner" >&2
    return 1
  fi

  if [[ -n "$output_file" ]]; then
    {
      echo "## $runner"
      codesign --verify --deep --strict --verbose=2 "$runner"
    } >> "$output_file" 2>&1
  else
    codesign --verify --deep --strict --verbose=2 "$runner"
  fi
}

verify_runner "$macos_runner"

if [[ -n "$output_file" ]]; then
  echo "Test runner code signatures passed; evidence: $output_file"
else
  echo "Test runner code signatures passed"
fi
