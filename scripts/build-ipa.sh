#!/bin/bash
# Builds the unsigned app file for sideloading. The sideloading tool signs it.
# usage: scripts/build-ipa.sh <build-number>
set -euo pipefail
build="${1:-}"
[[ "$build" =~ ^[1-9][0-9]*$ ]] || { echo "usage: scripts/build-ipa.sh <build-number>" >&2; exit 2; }
cd "$(dirname "$0")/.."

(cd Probe && xcodegen -q)
mkdir -p build
# Outside this folder: iCloud can remove the local copies of build files in Documents, which breaks builds.
derived="$HOME/Library/Developer/Xcode/DerivedData/SoulbeetProbe-ipa"
echo "Building build $build. Details: build/build-ipa.log"
xcodebuild build -project Probe/SoulbeetProbe.xcodeproj -scheme SoulbeetProbe -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$derived" \
  CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION="$build" > build/build-ipa.log 2>&1 \
  || { grep 'error:' build/build-ipa.log | sort -u >&2; exit 1; }

app="$derived/Build/Products/Release-iphoneos/SoulbeetProbe.app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Info.plist")"
ipa="$PWD/build/SoulbeetProbe-$version-$build.ipa"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/Payload"
ditto --norsrc --noextattr "$app" "$stage/Payload/SoulbeetProbe.app"
rm -f "$ipa"
(cd "$stage" && zip -qry -X "$ipa" Payload)
echo "Done: ${ipa#"$PWD"/}"
