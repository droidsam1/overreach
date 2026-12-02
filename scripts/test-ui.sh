#!/usr/bin/env bash
# Run the full iOS UI suite or a single XCTest class/method. Run from the repository root.
set -euo pipefail

selection=()
if (( $# > 0 )); then
    if (( $# != 1 )) || [[ ! $1 =~ ^OverreachUITests/[A-Za-z_][A-Za-z0-9_]*(/[A-Za-z_][A-Za-z0-9_]*)?$ ]]; then
        echo 'Expected OverreachUITests/ClassName or OverreachUITests/ClassName/testMethod.' >&2
        exit 2
    fi
    selection+=("-only-testing:$1")
fi

mkdir -p build
exec xcodebuild test \
    -project App/Overreach.xcodeproj \
    -derivedDataPath build \
    -resultBundlePath build/UITests.xcresult \
    -scheme Overreach \
    -destination 'platform=iOS Simulator,name=iPhone 16' \
    ${selection[@]+"${selection[@]}"} \
    CODE_SIGNING_ALLOWED=NO
