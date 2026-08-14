#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(cd "$script_dir/.." && pwd)"
artifact_dir="${1:-$(mktemp -d /tmp/swift-diffs-appkit-lifetime.XXXXXX)}"

mkdir -p "$artifact_dir"
cd "$root_dir"

source_files=()
while IFS= read -r source_file; do
  source_files+=("$source_file")
done < <(find "$root_dir/Sources/SwiftDiffs" -name '*.swift' -print | sort)

swiftc \
  -parse-as-library \
  -swift-version 6 \
  -strict-concurrency=complete \
  -module-name SwiftDiffsLifetimeProbe \
  "${source_files[@]}" \
  "$script_dir/AppKitLifetimeProbe.swift" \
  -o "$artifact_dir/probe" \
  > "$artifact_dir/build.log" 2>&1

"$artifact_dir/probe" | tee "$artifact_dir/result.txt"
echo "AppKit lifetime check passed; artifacts: $artifact_dir"
