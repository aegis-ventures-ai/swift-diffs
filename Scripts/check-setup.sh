#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(cd "$script_dir/.." && pwd)"
project_path="$root_dir/Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj"
artifact_dir="$(mktemp -d /tmp/swift-diffs-setup.XXXXXX)"

cd "$root_dir"

for required_path in \
  docs/GOAL.md \
  docs/SPEC.md \
  docs/VALIDATION.md \
  docs/PERFORMANCE.md \
  Package.swift \
  README.md; do
  test -f "$required_path"
done

command -v swift >/dev/null
command -v xcodebuild >/dev/null
command -v swiftlint >/dev/null
xcrun --find swift-format >/dev/null
test -d "$project_path"

rg -q 'ENABLE_MAIN_THREAD_CHECKER = YES;' \
  "$root_dir/Examples/SwiftDiffsExample/SwiftDiffsExample.xcodeproj/project.pbxproj"

swift package dump-package > "$artifact_dir/package.json"
swift package show-dependencies --format json > "$artifact_dir/dependencies.json"
LLVM_PROFILE_FILE="$artifact_dir/swift-diffs-%p.profraw" \
swift test \
  --parallel \
  --enable-code-coverage \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warnings-as-errors
swift build \
  -c release \
  -Xswiftc -strict-concurrency=complete \
  -Xswiftc -warnings-as-errors
"$script_dir/check-readme-sample.sh" "$artifact_dir/readme"

xcrun swift-format lint \
  --configuration .swift-format \
  --recursive \
  Sources Tests Examples/SwiftDiffsExample
swiftlint lint --strict

"$script_dir/check-native-only.sh"
bash "$script_dir/check-appkit-lifetime.sh" "$artifact_dir/appkit-lifetime"

xcodebuild \
  -quiet \
  -project "$project_path" \
  -scheme SwiftDiffsExample-macOS \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath "$artifact_dir/macos" \
  SWIFT_STRICT_CONCURRENCY=complete \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=- \
  build

xcodebuild \
  -quiet \
  -project "$project_path" \
  -scheme SwiftDiffsExample-macOS \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath "$artifact_dir/macos-tests" \
  SWIFT_STRICT_CONCURRENCY=complete \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=- \
  AD_HOC_CODE_SIGNING_ALLOWED=YES \
  build-for-testing

bash "$script_dir/check-test-runners.sh" \
  "$artifact_dir/macos-tests/Build/Products/Debug/SwiftDiffsExample-macOSUITests-Runner.app" \
  "$artifact_dir/test-runners-signing.txt"

bash "$script_dir/check-binaries-native-only.sh" \
  "$artifact_dir/macos/Build/Products/Debug/SwiftDiffsExample-macOS.app/Contents/MacOS/SwiftDiffsExample-macOS" \
  "$artifact_dir/linkage.txt"

echo "Setup checks passed; artifacts: $artifact_dir"
