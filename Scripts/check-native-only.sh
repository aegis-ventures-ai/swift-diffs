#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(cd "$script_dir/.." && pwd)"
source_dir="$root_dir/Sources/SwiftDiffs"
model_dirs=(
  "$source_dir/Input"
  "$source_dir/Parsing"
  "$source_dir/Diffing"
  "$source_dir/Highlighting"
  "$source_dir/Presentation"
)

if rg -n \
  --glob '*.swift' \
  '^import[[:space:]]+(AppKit|SwiftUI)' \
  "${model_dirs[@]}"; then
  echo "Platform UI imports crossed the value-model boundary" >&2
  exit 1
fi

if rg -n \
  --glob '*.swift' \
  'import[[:space:]]+UIKit|#if[[:space:]]+os\(iOS\)|UIView|UITextView|UIPasteboard' \
  "$source_dir"; then
  echo "iOS or UIKit code found in the macOS-only library" >&2
  exit 1
fi

if rg -n --glob '*.swift' 'Hasher' "$source_dir"; then
  echo "Process-randomized Hasher usage found in the library source" >&2
  exit 1
fi

if rg -n \
  --glob '*.swift' \
  'import[[:space:]]+(WebKit|JavaScriptCore)|WKWebView|WKWebViewRepresentable|<html|javascript:' \
  "$source_dir"; then
  echo "Browser-rendering references found in the library source" >&2
  exit 1
fi

if rg -n \
  --glob '*.swift' \
  'URLSession|URLRequest|NWConnection|import[[:space:]]+Network|CFNetwork' \
  "$source_dir"; then
  echo "Network APIs found in the library source" >&2
  exit 1
fi

if rg -n \
  --glob '*.swift' \
  'FileManager|UserDefaults|write\(to:|createFile|SQLite' \
  "$source_dir"; then
  echo "Persistence APIs found in the library source" >&2
  exit 1
fi

echo "Native-only source, network, and persistence boundaries passed"
