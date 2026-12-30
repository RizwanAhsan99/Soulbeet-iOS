#!/bin/bash
# Reads the version in App/project.yml for GitHub: its tag, its build and whether it is a beta or not published yet.
# usage: scripts/read-version.sh
set -euo pipefail
cd "$(dirname "$0")/.."
repo="${GITHUB_REPOSITORY:-RizwanAhsan99/Soulbeet-iOS}"
version="$(sed -nE 's/^ *MARKETING_VERSION: "?([^" #]+).*/\1/p' App/project.yml)"
build="$(sed -nE 's/^ *CURRENT_PROJECT_VERSION: "?([0-9]+).*/\1/p' App/project.yml)"
# SideStore compares versions as text, so it takes b10 for older than b9.
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-b[1-9])?$ ]] ||
    { echo "Not a version: $version. It is 0.6.12, or 0.6.12-b1 to 0.6.12-b9 for a beta." >&2; exit 1; }
[ -n "$build" ] || { echo "The build number is missing." >&2; exit 1; }
released="$(git ls-remote --tags "https://github.com/$repo" "refs/tags/v$version")"
echo "tag=v$version"
echo "build=$build"
echo "is-beta=$([[ "$version" == *-b* ]] && echo true || echo false)"
echo "is-new=$([ -z "$released" ] && echo true || echo false)"
