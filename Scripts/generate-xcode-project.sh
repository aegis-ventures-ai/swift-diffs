#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(cd "$script_dir/.." && pwd)"
spec_path="$root_dir/Examples/SwiftDiffsExample/project.yml"
project_dir="$root_dir/Examples/SwiftDiffsExample"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "xcodegen is required to regenerate the example project" >&2
  exit 1
fi

xcodegen generate \
  --spec "$spec_path" \
  --project "$project_dir"
