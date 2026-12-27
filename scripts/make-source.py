#!/usr/bin/env python3
"""Writes the source that SideStore, LiveContainer and other signing apps read: every release with its app file.

usage: scripts/make-source.py <app file> <tag> <notes file> [--beta] > apps.json
Betas are only in the source made with --beta. It starts with the first beta and has the finished versions since then,
so testers get those as well.
Run it before publishing <tag>, with the whole history and GitHub's gh. The releases before come from GitHub.
"""
import datetime
import hashlib
import json
import os
import pathlib
import plistlib
import re
import subprocess
import sys
import zipfile

REPO = os.environ.get("GITHUB_REPOSITORY", "RizwanAhsan99/Soulbeet-iOS")
SITE = f"https://github.com/{REPO}"
ICON = f"https://raw.githubusercontent.com/{REPO}/main/App/Sources/Assets.xcassets/AppIcon.appiconset/icon.png"
TINT = "#33FFB0"
SUBTITLE = "Your Soulbeet music on iPhone."


def output(*command):
    return subprocess.run(command, check=True, stdout=subprocess.PIPE, text=True).stdout


def changes(notes):
    """The changes in the text of a release, without names and links."""
    lines = re.findall(r"^\* (.+)$", notes, re.MULTILINE)
    return "\n".join("• " + re.sub(r"( by @\S+)? in https://\S+$", "", line.strip()) for line in lines)


def entry(version, build, minimum, date, url, size, sha256, notes):
    # Signing apps compare version, build, size and checksum with the file and refuse it when one differs.
    result = {
        "version": version, "buildVersion": build, "date": date, "downloadURL": url,
        "size": size, "sha256": sha256, "minOSVersion": minimum,
    }
    if text := changes(notes):
        result["localizedDescription"] = text
    return result


def setting(project, name):
    return re.search(rf'^ *{name}: "?([0-9.]+(?:-b[0-9]+)?)', project, re.MULTILINE).group(1)


def is_beta(tag):
    return "-b" in tag


def earlier(tag, betas):
    """The published releases other than this one, the newest first."""
    lines = output("gh", "api", "--paginate", f"repos/{REPO}/releases?per_page=100", "--jq", ".[]").splitlines()
    releases = [release for release in map(json.loads, lines) if not release["draft"]
                and release["tag_name"] != tag and (betas or not is_beta(release["tag_name"]))]
    releases.sort(key=lambda release: release["published_at"], reverse=True)
    if betas:
        while releases and not is_beta(releases[-1]["tag_name"]):
            releases.pop()
    for release in releases:
        for asset in release["assets"]:
            if asset["name"].endswith(".ipa"):
                project = output("git", "show", f"{release['tag_name']}:App/project.yml")
                yield entry(
                    setting(project, "MARKETING_VERSION"), setting(project, "CURRENT_PROJECT_VERSION"),
                    setting(project, "iOS"), release["published_at"], asset["browser_download_url"], asset["size"],
                    asset["digest"].removeprefix("sha256:"), release["body"] or "")


def main(ipa, tag, notes, betas):
    if is_beta(tag) and not betas:
        sys.exit(f"{tag} is a beta. Add --beta.")
    with zipfile.ZipFile(ipa) as file:
        [plist] = [name for name in file.namelist() if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", name)]
        info = plistlib.loads(file.read(plist))
    if tag != "v" + info["CFBundleShortVersionString"]:
        sys.exit(f"The app file has version {info['CFBundleShortVersionString']}, not {tag}.")
    data = ipa.read_bytes()
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    versions = [entry(
        info["CFBundleShortVersionString"], info["CFBundleVersion"], info["MinimumOSVersion"], now,
        f"{SITE}/releases/download/{tag}/{ipa.name}", len(data), hashlib.sha256(data).hexdigest(), notes.read_text(),
    ), *earlier(tag, betas)]
    newest = versions[0]
    app = {
        "name": info["CFBundleDisplayName"],
        "bundleIdentifier": info["CFBundleIdentifier"],
        "developerName": "Rizwan Ahsan",
        "subtitle": SUBTITLE,
        "localizedDescription": "Plays the music on your own Soulbeet server, also without internet once it is downloaded."
        " You need a Soulbeet server and an account on it.",
        "iconURL": ICON,
        "tintColor": TINT,
        "category": "entertainment",
        "versions": versions,
        "appPermissions": {
            "entitlements": [],
            "privacy": {key: text for key, text in info.items() if re.fullmatch(r"NS\w+UsageDescription", key)},
        },
        # For signing apps that do not know "versions".
        "version": newest["version"],
        "versionDate": newest["date"],
        "versionDescription": newest.get("localizedDescription", ""),
        "downloadURL": newest["downloadURL"],
        "size": newest["size"],
    }
    source = {
        "name": "Soulbeet Beta" if betas else "Soulbeet",
        "identifier": info["CFBundleIdentifier"] + (".source.beta" if betas else ".source"),
        "subtitle": "New versions of Soulbeet, before they are finished." if betas else SUBTITLE,
        "iconURL": ICON,
        "website": SITE,
        "tintColor": TINT,
        "apps": [app],
        "news": [],
    }
    json.dump(source, sys.stdout, indent=2, ensure_ascii=False)
    print()


if __name__ == "__main__":
    files = [argument for argument in sys.argv[1:] if argument != "--beta"]
    if len(files) != 3:
        sys.exit("usage: scripts/make-source.py <app file> <tag> <notes file> [--beta] > apps.json")
    main(pathlib.Path(files[0]), files[1], pathlib.Path(files[2]), "--beta" in sys.argv)
