#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(cd "$script_dir/.." && pwd)"
project_path="$root_dir/Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj"
artifact_dir="$(mktemp -d /tmp/swift-diffs-setup.XXXXXX)"

cd "$root_dir"

for required_path in GOAL.md SPEC.md VALIDATION.md Package.swift README.md PERFORMANCE.md; do
  test -f "$required_path"
done

command -v swift >/dev/null
command -v xcodebuild >/dev/null
command -v swiftlint >/dev/null
xcrun --find swift-format >/dev/null
test -d "$project_path"

swift package dump-package > "$artifact_dir/package.json"
swift package show-dependencies --format json > "$artifact_dir/dependencies.json"
swift test \
  --parallel \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warnings-as-errors
swift build \
  -c release \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warnings-as-errors

xcrun swift-format lint \
  --configuration .swift-format \
  --recursive \
  Sources Tests Examples/SwiftDiffsExample
swiftlint lint --strict

"$script_dir/check-native-only.sh"

xcodebuild \
  -quiet \
  -project "$project_path" \
  -scheme SwiftDiffsExample-iOS \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$artifact_dir/ios" \
  CODE_SIGNING_ALLOWED=NO \
  build

xcodebuild \
  -quiet \
  -project "$project_path" \
  -scheme SwiftDiffsExample-iOS \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$artifact_dir/ios-tests" \
  CODE_SIGNING_ALLOWED=NO \
  build-for-testing

xcodebuild \
  -quiet \
  -project "$project_path" \
  -scheme SwiftDiffsExample-macOS \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath "$artifact_dir/macos" \
  CODE_SIGNING_ALLOWED=NO \
  build

xcodebuild \
  -quiet \
  -project "$project_path" \
  -scheme SwiftDiffsExample-macOS \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath "$artifact_dir/macos-tests" \
  CODE_SIGNING_ALLOWED=NO \
  build-for-testing

echo "Setup checks passed; artifacts: $artifact_dir"
