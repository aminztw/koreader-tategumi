#!/usr/bin/env python3
"""Check or upload the assets for a stable release."""

import json
import os
from pathlib import Path
import subprocess
import sys
import time


def gh(*args, **options):
    return subprocess.run(["gh", *args], text=True, **options)


def release_assets(repo, release_id):
    result = gh(
        "api", "--paginate", f"repos/{repo}/releases/{release_id}/assets?per_page=100",
        "--jq", ".[] | @json", capture_output=True, check=True,
    )
    assets = (json.loads(line) for line in result.stdout.splitlines())
    return {asset["name"]: asset for asset in assets}


def is_uploaded(asset, size):
    return asset is not None and asset["state"] == "uploaded" and asset["size"] == size


def stable_asset_names(tag):
    readers = (
        "cervantes", "kindle", "kindle-legacy", "kindlehf", "kindlepw2", "kobo", "kobov5",
        "pocketbook", "pocketbookhf", "remarkable", "remarkable-aarch64",
    )
    names = {"otamanager.lua", "install-kindle.sh", "install-kobo.sh", "install-kobo.ps1"}
    for reader in readers:
        stem = f"koreader-{reader}-"
        names.update(stem + tag + suffix for suffix in (".zip", ".targz", ".tar.xz", ".zsync"))
        names.update(stem + "latest-stable" + suffix for suffix in (".zip", ".targz", ".zsync", ".kotasync"))
    for platform in ("android", "android-arm64"):
        names.update((f"koreader-{platform}-{tag}.apk", f"koreader-{platform}-latest-stable.apk",
                      f"koreader-{platform}-latest-stable"))
    return names


def is_published(tag, commit):
    result = gh(
        "release", "view", tag, "-R", os.environ["GITHUB_REPOSITORY"],
        "--json", "tagName,isDraft,isPrerelease,targetCommitish,assets", capture_output=True,
    )
    if result.returncode:
        print("Could not confirm an existing release. Continuing with the build.", flush=True)
        return False

    release = json.loads(result.stdout)
    if (release["tagName"] != tag or release["isDraft"] or release["isPrerelease"]
            or release["targetCommitish"] != commit):
        return False

    uploaded = {asset["name"] for asset in release["assets"]
                if asset["state"] == "uploaded" and asset["size"] > 0}
    return stable_asset_names(tag) <= uploaded


def main(tag, directory):
    repo = os.environ["GITHUB_REPOSITORY"]
    draft_only = os.environ.get("DRAFT_ONLY") == "true"
    target_options = ("--target", os.environ["GITHUB_SHA"]) if draft_only else ("--verify-tag",)
    files = {}
    for path in sorted(directory.rglob("*")):
        if path.is_file():
            if path.name in files or path.stat().st_size == 0:
                raise SystemExit(f"Duplicate or empty release asset: {path}")
            files[path.name] = path
    if not files:
        raise SystemExit(f"No release assets found in {directory}")

    view_args = ("release", "view", tag, "-R", repo, "--json", "databaseId,isDraft,targetCommitish")
    view = gh(*view_args, capture_output=True)
    if view.returncode:
        gh(
            "release", "create", tag, "-R", repo, "--draft", *target_options,
            "--title", f"koreader-tategumi {tag}", "--notes-file", "-",
            input=os.environ["RELEASE_NOTES"], check=True,
        )
        view = gh(*view_args, capture_output=True, check=True)

    release = json.loads(view.stdout)
    if draft_only and (not release["isDraft"] or release["targetCommitish"] != os.environ["GITHUB_SHA"]):
        raise SystemExit("Expected a draft for the selected source commit.")
    release_id = release["databaseId"]
    assets = release_assets(repo, release_id)
    if release["isDraft"]:
        for name, path in files.items():
            size = path.stat().st_size
            for attempt in range(1, 4):
                if is_uploaded(assets.get(name), size):
                    break
                upload = gh("release", "upload", tag, str(path), "-R", repo, "--clobber")
                if upload.returncode == 0:
                    break
                print(f"{name}: upload attempt {attempt} failed", flush=True)
                time.sleep(2 ** attempt)
                assets = release_assets(repo, release_id)
            else:
                if not is_uploaded(assets.get(name), size):
                    raise SystemExit(f"Could not upload {name}. The release remains a draft.")

    assets = release_assets(repo, release_id)
    missing = [name for name, path in files.items()
               if not is_uploaded(assets.get(name), path.stat().st_size)]
    if missing:
        raise SystemExit("Missing or incomplete release assets: " + ", ".join(missing))
    print(f"Verified {len(files)} release assets", flush=True)
    if release["isDraft"] and not draft_only:
        gh("release", "edit", tag, "-R", repo, "--draft=false", check=True)


if __name__ == "__main__":
    if sys.argv[1] == "--is-published":
        sys.exit(0 if is_published(sys.argv[2], sys.argv[3]) else 1)
    main(sys.argv[1], Path(sys.argv[2]))
