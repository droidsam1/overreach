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

# xcodebuild starts testing while a cold simulator is still booting, and the first tap can be lost. Boot the
# newest iPhone 16 and wait until it has finished.
simulator=$(xcrun simctl list devices available --json | python3 -c '
import json, sys
found = [([int(n) for n in runtime.split(".iOS-")[1].split("-")], device["udid"])
         for runtime, devices in json.load(sys.stdin)["devices"].items() if ".iOS-" in runtime
         for device in devices if device["name"] == "iPhone 16"]
print(max(found)[1])')
xcrun simctl bootstatus "$simulator" -b

mkdir -p build
exec xcodebuild test \
    -project App/Overreach.xcodeproj \
    -derivedDataPath build \
    -resultBundlePath build/UITests.xcresult \
    -scheme Overreach \
    -destination "platform=iOS Simulator,id=$simulator" \
    ${selection[@]+"${selection[@]}"} \
    CODE_SIGNING_ALLOWED=NO
