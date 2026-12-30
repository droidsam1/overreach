#!/usr/bin/env bash
# Run the full iOS UI suite or the given XCTest classes/methods. Run from the repository root.
# With UI_TEST_WITHOUT_BUILDING=1 it runs the products of an earlier `xcodebuild build-for-testing` in build/.
set -euo pipefail

selection=()
if (( $# > 0 )); then
    for test in "$@"; do
        if [[ ! $test =~ ^OverreachUITests/[A-Za-z_][A-Za-z0-9_]*(/[A-Za-z_][A-Za-z0-9_]*)?$ ]]; then
            echo 'Expected OverreachUITests/ClassName or OverreachUITests/ClassName/testMethod.' >&2
            exit 2
        fi
        selection+=("-only-testing:$test")
    done
else
    # Visual review is an explicit workflow, not part of the behavioral regression suite on every PR.
    selection+=("-skip-testing:OverreachUITests/VisualBaselineUITests")
    # The required accessibility job runs this audit on its own simulator.
    selection+=("-skip-testing:OverreachUITests/AccessibilityAuditUITests")
fi

# xcodebuild starts testing while a cold simulator is still booting, and the first tap can be lost. Boot the
# requested iPhone on the selected Xcode's SDK runtime and wait until it has finished.
export UI_SIMULATOR_NAME="${UI_SIMULATOR_NAME:-iPhone 16}"
export UI_SIMULATOR_RUNTIME="${UI_SIMULATOR_RUNTIME:-$(xcrun --sdk iphonesimulator --show-sdk-version)}"
result_bundle_path="${UI_TEST_RESULT_BUNDLE:-build/UITests.xcresult}"
simulator=$(xcrun simctl list devices available --json | python3 -c '
import json, os, sys
found = [([int(n) for n in runtime.split(".iOS-")[1].split("-")], device["udid"])
         for runtime, devices in json.load(sys.stdin)["devices"].items() if ".iOS-" in runtime
         and runtime.split(".iOS-")[1].replace("-", ".") == os.environ["UI_SIMULATOR_RUNTIME"]
         for device in devices if device["name"] == os.environ["UI_SIMULATOR_NAME"]]
if not found:
    sys.exit("No available " + os.environ["UI_SIMULATOR_NAME"] + " on iOS " + os.environ["UI_SIMULATOR_RUNTIME"])
print(max(found)[1])')
xcrun simctl bootstatus "$simulator" -b

mkdir -p build
xcrun simctl status_bar "$simulator" override --time '9:41' --dataNetwork wifi --wifiMode active \
    --wifiBars 3 --batteryState charged --batteryLevel 100
{
    git rev-parse HEAD
    xcodebuild -version
    xcrun simctl list devices available --json
    echo "Selected simulator: $simulator ($UI_SIMULATOR_NAME)"
    echo "Selected runtime: iOS $UI_SIMULATOR_RUNTIME"
    echo 'Locale: en_US; language: en; text size and appearance: per attachment metadata'
    date -u '+Capture run: %Y-%m-%dT%H:%M:%SZ'
} > build/ui-environment.txt
action=test
if [[ ${UI_TEST_WITHOUT_BUILDING:-} == 1 ]]; then
    action=test-without-building
fi
exec xcodebuild "$action" \
    -project App/Overreach.xcodeproj \
    -derivedDataPath build \
    -resultBundlePath "$result_bundle_path" \
    -scheme Overreach \
    -destination "platform=iOS Simulator,id=$simulator" \
    ${selection[@]+"${selection[@]}"} \
    CODE_SIGNING_ALLOWED=NO
