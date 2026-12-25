#!/bin/bash
# Runs every test in a simulator. Run scripts/build-core.sh once before.
# usage: scripts/test.sh [simulator name]
set -euo pipefail
cd "$(dirname "$0")/.."
destination="platform=iOS Simulator,name=${1:-iPhone 17}"
derived="${DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/Soulbeet-tests}"
mkdir -p build

run() { # <log name> <xcodebuild arguments>
    local log="build/test-$1.log"
    shift
    if xcodebuild "$@" -project App/Soulbeet.xcodeproj -scheme Soulbeet \
        -destination "$destination" -derivedDataPath "$derived" > "$log" 2>&1; then
        grep 'Test run with' "$log" || true
    else
        grep -E 'error:|✘|Test run with' "$log" | sort -u | head -40 >&2
        echo "Failed. Details: $log" >&2
        return 1
    fi
}

(cd App && xcodegen -q)
run build build-for-testing
# The pages are drawn one group after the other: together they would slow down tests that watch the clock.
failed=0
pages=(-only-testing:SoulbeetTests/ScreenPictures) sheets=(-only-testing:SoulbeetTests/SheetPictures)
run all test-without-building "${pages[@]/only/skip}" "${sheets[@]/only/skip}" || failed=1
run pages test-without-building "${pages[@]}" || failed=1
run sheets test-without-building "${sheets[@]}" || failed=1
exit $failed
