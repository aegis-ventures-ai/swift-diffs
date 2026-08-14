#!/usr/bin/env bash

set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "usage: $0 <macOS-executable> [output-file]" >&2
  exit 2
fi

macos_executable="$1"
output_file="${2:-}"

if [[ -n "$output_file" ]]; then
  : > "$output_file"
fi

inspect_binary() {
  local executable="$1"
  local debug_dylib="${executable}.debug.dylib"
  test -x "$executable"
  test -f "$debug_dylib"

  if [[ -n "$output_file" ]]; then
    {
      echo "## $executable"
      xcrun otool -L "$executable"
      echo "## $debug_dylib"
      xcrun otool -L "$debug_dylib"
    } >> "$output_file"
  else
    xcrun otool -L "$executable"
    xcrun otool -L "$debug_dylib"
  fi
}

inspect_binary "$macos_executable"

if [[ -n "$output_file" ]]; then
  if rg -n 'WebKit|JavaScriptCore|Network|CFNetwork' "$output_file"; then
    echo "Browser or network framework linkage found" >&2
    exit 1
  fi
  echo "Native-only binary linkage passed; evidence: $output_file"
fi
