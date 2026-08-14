#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(cd "$script_dir/.." && pwd)"
artifact_dir="${1:-$(mktemp -d /tmp/swift-diffs-readme.XXXXXX)}"
sample_path="$artifact_dir/quick-start.swift"

mkdir -p "$artifact_dir"
cd "$root_dir"

awk '
  /^## Quick start$/ { in_quick_start=1; next }
  in_quick_start && /^## / { exit }
  in_quick_start && /^```swift$/ && !started { started=1; next }
  started && /^```$/ { exit }
  started { print }
' README.md > "$sample_path"
test -s "$sample_path"

bin_path="$(swift build --show-bin-path)"
swiftc \
  -typecheck \
  -module-name SwiftDiffsREADMEQuickStart \
  -I "$bin_path" \
  "$sample_path"

echo "README quick-start sample compiled: $sample_path"
