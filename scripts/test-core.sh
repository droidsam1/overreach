#!/usr/bin/env sh
# Runs OverreachCore tests in the official Swift 6.0 Linux container.
# Works on macOS, Linux and Git Bash on Windows. Extra arguments go to `swift test` (e.g. --filter Exercises).
# Set OVERREACH_SWIFT_BUILD_VOLUME to isolate build products for a checkout,
# or OVERREACH_SWIFT_BUILD_CLEAN=1 to build in a temporary volume that is removed with the container.
set -eu

repo="$(cd "$(dirname "$0")/.." && pwd)"
if command -v cygpath >/dev/null 2>&1; then
    # Git Bash: give Docker a Windows path and stop MSYS from rewriting the container paths.
    repo="$(cygpath -m "$repo")"
    export MSYS_NO_PATHCONV=1
fi

build="${OVERREACH_SWIFT_BUILD_VOLUME:-overreach-swift-build}:/build"
if [ "${OVERREACH_SWIFT_BUILD_CLEAN:-}" = "1" ]; then
    build=/build
fi

exec docker run --rm \
    -v "$repo:/src" \
    -v "$build" \
    -w /src \
    swift:6.0 \
    swift test --package-path Packages/OverreachCore --scratch-path /build "$@"
