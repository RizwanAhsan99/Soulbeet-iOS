#!/bin/bash
# Writes the text of a release: every change since the release before, and a link to compare both.
# A beta counts from the beta before, a finished version from the finished version before.
# usage: scripts/release-notes.sh <tag> <commit>, with the whole history and GitHub's gh
set -euo pipefail
[ $# = 2 ] || { echo "usage: scripts/release-notes.sh <tag> <commit>" >&2; exit 2; }
tag="$1" commit="$(git rev-parse --verify "$2^{commit}")"
repo="${GITHUB_REPOSITORY:-RizwanAhsan99/Soulbeet-iOS}"
site="https://github.com/$repo"

skip=(--exclude "$tag")
[[ "$tag" == *-b* ]] || skip+=(--exclude 'v*-b*')
if ! previous="$(git describe --tags --abbrev=0 --match 'v*' "${skip[@]}" "$commit" 2>/dev/null)"; then
    echo "**Full Changelog**: $site/commits/$tag"
    exit
fi
echo "## What's Changed"
# Merges and version numbers are not changes of their own.
gh api --paginate "repos/$repo/compare/$(git rev-parse "$previous^{commit}")...$commit?per_page=100" --jq '
    .commits[] | select(.parents | length == 1)
    | (.commit.message | split("\n")[0]) as $title | select($title | test("^(chore(\\([^)]*\\))?: )?raise (the )?version to "; "i") | not)
    | "* \($title)\(if .author.login then " by @\(.author.login)" else "" end) in \(.html_url)"'
echo
echo "**Full Changelog**: $site/compare/$previous...$tag"
