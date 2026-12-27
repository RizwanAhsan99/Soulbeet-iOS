#!/bin/bash
# Publishes the files in release/ and adds the version to the sources for signing apps.
# usage: scripts/publish.sh <tag> <commit>, on GitHub, with the whole history
set -euo pipefail
[ $# = 2 ] || { echo "usage: scripts/publish.sh <tag> <commit>" >&2; exit 2; }
tag="$1" commit="$2"
cd "$(dirname "$0")/.."
(cd release && sha256sum --check SHA256SUMS.txt)
scripts/release-notes.sh "$tag" "$commit" | tee notes.md
sources=(beta.json) options=(--prerelease)
scripts/make-source.py "release/soulbeet-$tag.ipa" "$tag" notes.md --beta > beta.json
if [[ "$tag" != *-b* ]]; then
    sources+=(apps.json) options=(--latest)
    scripts/make-source.py "release/soulbeet-$tag.ipa" "$tag" notes.md > apps.json
fi
# GitHub adds the source code as zip and tar.gz.
gh release create "$tag" --target "$commit" --title "$tag" --notes-file notes.md "${options[@]}" release/*

# Signing apps read these from the branch "source", which holds nothing else. Some of them take an address
# of a GitHub release for a list of files and show every version as an app of its own.
for source in "${sources[@]}"; do
    file="repos/$GITHUB_REPOSITORY/contents/$source"
    sha="$(gh api "repos/$GITHUB_REPOSITORY/contents?ref=source" --jq ".[] | select(.name == \"$source\") | .sha")"
    gh api -X PUT "$file" -f branch=source -f message="Add $tag" -f content="$(base64 -w0 "$source")" \
        ${sha:+-f sha="$sha"} --jq .commit.html_url
done
