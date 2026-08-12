#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(cd "$script_dir/.." && pwd)"
source_dir="$root_dir/Sources/SwiftDiffs"

if rg -n \
  --glob '*.swift' \
  'import[[:space:]]+(WebKit|JavaScriptCore)|WKWebView|WKWebViewRepresentable|<html|javascript:' \
  "$source_dir"; then
  echo "Browser-rendering references found in the library source" >&2
  exit 1
fi

echo "Native-only source boundary passed"
