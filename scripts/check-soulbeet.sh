#!/bin/bash
# Opens an issue when Soulbeet has a newer release than the one in scripts/build-core.sh.
# usage: scripts/check-soulbeet.sh [--dry-run], with GitHub's gh
set -euo pipefail
cd "$(dirname "$0")/.."
repo="${GITHUB_REPOSITORY:-RizwanAhsan99/Soulbeet-iOS}"
used="$(sed -nE 's/^COMMIT=.*# (v[0-9.]+)$/\1/p' scripts/build-core.sh)"
# The newest finished release, never an alpha or beta.
latest="$(gh api repos/terry90/soulbeet/releases/latest --jq .tag_name)"
for tag in "$used" "$latest"; do
    [[ "$tag" =~ ^v[0-9]+(\.[0-9]+)+$ ]] || { echo "Not a version: $tag" >&2; exit 1; }
done
if [ "$(printf '%s\n' "$used" "$latest" | sort -V | tail -1)" = "$used" ]; then
    echo "Soulbeet $used is the newest release."
    exit
fi

title="Soulbeet $latest is available"
# Closed ones count, too: whoever closed it has decided.
known="$(gh issue list --repo "$repo" --state all --limit 200 --json title --jq '.[].title')"
if grep -qxF "$title" <<<"$known"; then
    echo "There is an issue already: $title"
    exit
fi
body="The app is built on Soulbeet $used.

- Release: https://github.com/terry90/soulbeet/releases/tag/$latest
- Changes: https://github.com/terry90/soulbeet/compare/$used...$latest"
if [ "${1:-}" = "--dry-run" ]; then
    printf '%s\n\n%s\n' "$title" "$body"
else
    gh issue create --repo "$repo" --title "$title" --body "$body"
fi
