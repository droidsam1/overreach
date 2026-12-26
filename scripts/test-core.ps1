# Runs the OverreachCore tests (domain, analytics, import, presentation) in the same Linux image as CI.
# Usage: ./scripts/test-core.ps1 [extra swift test arguments, e.g. --filter Exercises]
# Set OVERREACH_SWIFT_BUILD_VOLUME to isolate build products for a checkout,
# or OVERREACH_SWIFT_BUILD_CLEAN=1 to build in a temporary volume that is removed with the container.
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$volume = if ($env:OVERREACH_SWIFT_BUILD_VOLUME) { $env:OVERREACH_SWIFT_BUILD_VOLUME } else { 'overreach-swift-build' }
$build = if ($env:OVERREACH_SWIFT_BUILD_CLEAN -eq '1') { '/build' } else { "${volume}:/build" }

docker run --rm `
    -v "${repo}:/src" `
    -v $build `
    -w /src `
    swift:6.0 `
    swift test --package-path Packages/OverreachCore --scratch-path /build @args
exit $LASTEXITCODE
