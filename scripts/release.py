#!/usr/bin/env python3
"""Publish packaged mods as GitHub Releases and merge index.json.

Host-only (needs `gh` and `python3`). Run scripts/package.sh in the
container first; this script consumes dist/<tag>.json sidecars and
dist/<tag>.zip artifacts, never the raw bin/ tree.

Usage:
    scripts/release.sh <Mod|all> [--dry-run] [--sha <git-sha>]
                       [--repo OWNER/REPO] [--index PATH]
                       [--dist DIR] [--refs-manifest PATH]

See plans/releases.md for the strategy. No --clobber: an existing tag
with a different asset hash aborts; bump the mod version instead.
Re-running after a release was created but its index commit failed is
allowed only when the existing asset hash matches exactly.
"""

import argparse
import hashlib
import json
import re
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RETAIN_VERSIONS = 3
REPO_HEADER = {
    "schemaVersion": 1,
    "id": "hugi-r.bs-mods",
    "name": "Hugi's BS Mods",
    "owner": "Hugi-R",
    "contactUrl": "https://github.com/Hugi-R/bs-mods/issues",
    "infoUrl": "https://github.com/Hugi-R/bs-mods",
}
# Dependencies that are not in refs-manifest.json (not needed to build)
# but are BeatMods projects. Every other dependsOn entry takes its
# projectId from refs-manifest.json; SiraUtil is the local-package
# exception and never becomes beatmods:130.
EXTRA_BEATMODS_IDS = {
    "System.IO.Compression": 304,
    "System.IO.Compression.FileSystem": 303,
}
LOCAL_PACKAGE_IDS = {"SiraUtil"}


def fail(message):
    print(f"error: {message}", file=sys.stderr)
    sys.exit(1)


def run(cmd, check=True, capture=False):
    result = subprocess.run(cmd, check=False, text=True, capture_output=capture)
    if check and result.returncode != 0:
        detail = (result.stderr or "").strip() or (result.stdout or "").strip()
        fail(f"command failed ({result.returncode}): {' '.join(cmd)}\n{detail}")
    return result


def sha256_file(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def fetch_json(url):
    request = urllib.request.Request(url, headers={"User-Agent": "bs-mods-release"})
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def fetch_bytes(url):
    request = urllib.request.Request(url, headers={"User-Agent": "bs-mods-release"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read()


def load_json(path, what="JSON"):
    try:
        with open(path, encoding="utf-8-sig") as handle:
            return json.load(handle)
    except (OSError, json.JSONDecodeError) as exc:
        fail(f"cannot read {what} {path}: {exc}")


def semver_key(version):
    match = re.match(r"^(\d+)\.(\d+)\.(\d+)", version.strip())
    if match:
        return tuple(int(part) for part in match.groups())
    return (-1, -1, -1, version)


def plain_descriptions(description):
    """Description strings, dropping `#![...]` embedded-file directives."""
    items = description if isinstance(description, list) else [description]
    return [item for item in items if isinstance(item, str) and not item.startswith("#![")]


# ---------------------------------------------------------------- sidecars

def verify_sidecar(sidecar, dist_dir):
    zip_path = dist_dir / sidecar["zip"]
    if not zip_path.is_file():
        fail(f"missing packaged zip: {zip_path}")
    actual = sha256_file(zip_path)
    if actual != sidecar["zipSha256"]:
        fail(f"zip SHA-256 mismatch for {sidecar['tag']}: expected {sidecar['zipSha256']}, got {actual}")
    if zip_path.stat().st_size != sidecar["zipSizeBytes"]:
        fail(f"zip size mismatch for {sidecar['tag']}")
    try:
        with zipfile.ZipFile(zip_path) as archive:
            names = [info.filename for info in archive.infolist() if not info.is_dir()]
            if names != [sidecar["dllPath"]]:
                fail(f"{sidecar['zip']} must contain only {sidecar['dllPath']}, got {names}")
            if hashlib.sha256(archive.read(sidecar["dllPath"])).hexdigest() != sidecar["dllSha256"]:
                fail(f"DLL SHA-256 mismatch inside {sidecar['zip']}")
    except zipfile.BadZipFile:
        fail(f"{zip_path} is not a valid zip")
    return zip_path


def load_sidecars(selection, dist_dir):
    if not dist_dir.is_dir():
        fail(f"dist directory not found: {dist_dir} (run scripts/package.sh first)")
    sidecars = []
    for path in sorted(dist_dir.glob("*.json")):
        if path.name.startswith("index."):
            continue
        try:
            record = load_json(path, "sidecar")
        except SystemExit:
            raise
        if "tag" not in record:
            continue
        sidecars.append(record)
    if selection != "all":
        sidecars = [record for record in sidecars if record["modId"] == selection]
    if not sidecars:
        fail(f"no packaged sidecars found in {dist_dir} for {selection!r} (run scripts/package.sh {selection} first)")
    return sidecars


# ------------------------------------------------------------------- gh

def gh_release_exists(tag, repo):
    return run(["gh", "release", "view", tag, "--repo", repo], check=False).returncode == 0


def gh_download_asset(tag, zip_name, repo, dest_dir):
    run(["gh", "release", "download", tag, "--repo", repo,
         "--pattern", zip_name, "--dir", str(dest_dir)])
    return dest_dir / zip_name


def publish(sidecar, zip_path, repo, build_sha, dry_run):
    tag, zip_name = sidecar["tag"], sidecar["zip"]
    if not gh_release_exists(tag, repo):
        if dry_run:
            print(f"[dry-run] gh release create {tag} --repo {repo} "
                  f"--target {build_sha} --title {tag} {zip_path}")
            return
        notes = (f"{sidecar['name']} {sidecar['version']} for Beat Saber "
                 f"{sidecar['gameVersion']}.\n\n"
                 f"zip SHA-256: {sidecar['zipSha256']}\n"
                 f"DLL SHA-256: {sidecar['dllSha256']}")
        run(["gh", "release", "create", tag, "--repo", repo,
             "--target", build_sha, "--title", tag, "--notes", notes,
             str(zip_path)])
    else:
        # Recovery path only: never overwrite an existing asset.
        with tempfile.TemporaryDirectory() as tmp:
            downloaded = gh_download_asset(tag, zip_name, repo, Path(tmp))
            if sha256_file(downloaded) != sidecar["zipSha256"]:
                fail(f"release {tag} already exists with a different asset hash; "
                     "bump the mod version instead of re-releasing")
        print(f"{tag}: existing release asset hash matches; skipping creation")
    # Verify the published asset is reachable and hash-matches.
    with tempfile.TemporaryDirectory() as tmp:
        downloaded = gh_download_asset(tag, zip_name, repo, Path(tmp))
        if sha256_file(downloaded) != sidecar["zipSha256"]:
            fail(f"published asset for {tag} does not hash-match the sidecar")


# ------------------------------------------------------------------- index

def dependency_ids(depends_on, beatmods_ids):
    """Translate manifest dependsOn names to Encore dependency IDs."""
    translated = []
    for name in depends_on:
        if name in LOCAL_PACKAGE_IDS:
            translated.append(name)
        elif name in EXTRA_BEATMODS_IDS:
            translated.append(f"beatmods:{EXTRA_BEATMODS_IDS[name]}")
        elif name in beatmods_ids:
            translated.append(f"beatmods:{beatmods_ids[name]}")
        else:
            fail(f"no BeatMods ID known for dependency {name!r} "
                 "(add its projectId to refs-manifest.json or EXTRA_BEATMODS_IDS)")
    return translated


def version_entry(sidecar, repo, beatmods_ids):
    return {
        "version": sidecar["version"],
        "gameVersions": [sidecar["gameVersion"]],
        "platforms": ["steampc"],
        "downloadUrl": f"https://github.com/{repo}/releases/download/{sidecar['tag']}/{sidecar['zip']}",
        "fileSizeBytes": sidecar["zipSizeBytes"],
        "hash": {"algorithm": "sha256", "value": sidecar["zipSha256"]},
        "dependencies": dependency_ids(sidecar["dependsOn"], beatmods_ids),
        "files": [{"path": sidecar["dllPath"],
                   "hash": {"algorithm": "sha256", "value": sidecar["dllSha256"]}}],
    }


def merge_package(index, sidecar, repo, beatmods_ids):
    entry = version_entry(sidecar, repo, beatmods_ids)
    for package in index["packages"]:
        if package.get("id") != sidecar["modId"]:
            continue
        versions = [v for v in package.get("versions", []) if v
                    and not (v.get("version") == entry["version"]
                             and v.get("gameVersions") == entry["gameVersions"])]
        package["versions"] = versions + [entry]
        break
    else:
        plain = plain_descriptions(sidecar.get("description", ""))
        package = {
            "id": sidecar["modId"],
            "name": sidecar["name"],
            "summary": plain[0] if plain else "",
            "description": "\n\n".join(plain),
            "author": sidecar.get("author", ""),
        }
        if sidecar.get("sourceUrl"):
            package["sourceUrl"] = sidecar["sourceUrl"]
            package["issuesUrl"] = sidecar["sourceUrl"].rstrip("/") + "/issues"
        package["versions"] = [entry]
        index["packages"].append(package)


def build_sirautil_package(refs_manifest, tmp_dir):
    entry = next((d for d in refs_manifest["dependencies"] if d["id"] == "SiraUtil"), None)
    if not entry or entry["source"].get("kind") != "github-release":
        fail("refs-manifest.json has no github-release SiraUtil entry")
    project = fetch_json(
        f"https://beatmods.com/api/v3/mods/{entry['source'].get('projectId', 130)}?status=verified")
    project = project["project"]
    if not project.get("authors"):
        fail("BeatMods project 130 has no author")
    zip_bytes = fetch_bytes(entry["source"]["url"])
    zip_sha = hashlib.sha256(zip_bytes).hexdigest()
    if zip_sha != entry["source"]["zipSha256"]:
        fail(f"SiraUtil zip SHA-256 mismatch: expected {entry['source']['zipSha256']}, got {zip_sha}")
    zip_path = tmp_dir / "SiraUtil.zip"
    zip_path.write_bytes(zip_bytes)
    with zipfile.ZipFile(zip_path) as archive:
        first = entry["files"][0]
        if hashlib.sha256(archive.read(first["zipPath"])).hexdigest() != first["sha256"]:
            fail("SiraUtil DLL SHA-256 mismatch inside upstream zip")
    return {
        "id": "SiraUtil",
        "name": project["name"],
        "summary": project.get("summary", ""),
        "description": project.get("description", ""),
        "author": project["authors"][0].get("displayName") or project["authors"][0].get("username", ""),
        "sourceUrl": project["gitUrl"],
        "issuesUrl": project["gitUrl"].rstrip("/") + "/issues",
        "versions": [{
            "version": entry["version"],
            "gameVersions": [refs_manifest["gameVersion"]],
            "platforms": ["steampc"],
            "downloadUrl": entry["source"]["url"],
            "fileSizeBytes": len(zip_bytes),
            "hash": {"algorithm": "sha256", "value": zip_sha},
            "dependencies": ["beatmods:1"],
            "files": [{"path": first["zipPath"],
                       "hash": {"algorithm": "sha256", "value": first["sha256"]}}],
        }],
    }


def prune_versions(index):
    for package in index["packages"]:
        by_game = {}
        for version in package.get("versions", []):
            if version:
                by_game.setdefault(tuple(version.get("gameVersions", [])), []).append(version)
        kept = []
        for versions in by_game.values():
            kept.extend(sorted(versions, key=lambda v: semver_key(v["version"]),
                               reverse=True)[:RETAIN_VERSIONS])
        package["versions"] = sorted(kept, key=lambda v: semver_key(v["version"]))


def validate_listing(index):
    """Mirror the Encore zod schema (repo-listing.ts) closely enough to catch errors pre-push."""
    errors = []

    def check(condition, message):
        if not condition:
            errors.append(message)

    check(index.get("schemaVersion") == 1, "schemaVersion must be 1")
    for field in ("id", "name", "owner"):
        check(isinstance(index.get(field), str) and 1 <= len(index[field].strip()) <= 120,
              f"{field} must be a non-empty string <= 120 chars")
    packages = index.get("packages")
    check(isinstance(packages, list) and len(packages) <= 2000, "packages must be a list <= 2000")
    if not isinstance(packages, list):
        return errors
    for package in packages:
        if not package:
            continue
        check(isinstance(package.get("id"), str) and package["id"].strip(), f"package id missing: {package}")
        check(isinstance(package.get("name"), str) and package["name"].strip(), "package name missing")
        versions = package.get("versions")
        check(isinstance(versions, list) and 1 <= len(versions) <= 50, "versions must be 1..50")
        if not isinstance(versions, list):
            continue
        for version in versions:
            if not version:
                continue
            check(isinstance(version.get("version"), str) and version["version"].strip(),
                  "version.version missing")
            check(isinstance(version.get("downloadUrl"), str)
                  and version["downloadUrl"].startswith("https://"),
                  "downloadUrl must be HTTPS")
            check(version.get("hash", {}).get("algorithm") in ("md5", "sha256"),
                  "hash.algorithm must be md5 or sha256")
            check(bool(re.fullmatch(r"[a-fA-F0-9]{32}|[a-fA-F0-9]{64}", version.get("hash", {}).get("value", ""))),
                  "hash.value must be a hex hash")
            files = version.get("files", [])
            check(isinstance(files, list) and len(files) > 0, "PC versions must list files")
            for file in files:
                check(file.get("path", "").startswith(("Plugins/", "Libs/")),
                      f"file path must start with Plugins/ or Libs/: {file}")
                check(file.get("hash", {}).get("algorithm") in ("md5", "sha256"),
                      "file hash.algorithm must be md5 or sha256")
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("selection", nargs="?", default="all", help="<Mod|all> (default: all)")
    parser.add_argument("--dry-run", action="store_true", help="print actions; publish nothing")
    parser.add_argument("--sha", help="build SHA for release targets (default: sidecar buildSha, else HEAD)")
    parser.add_argument("--repo", default="Hugi-R/bs-mods")
    parser.add_argument("--index", default=str(ROOT / "index.json"))
    parser.add_argument("--dist", default=str(ROOT / "dist"))
    parser.add_argument("--refs-manifest", default=str(ROOT / "refs-manifest.json"))
    args = parser.parse_args()

    if args.selection != "all" and args.selection not in {
            "MappingExtensions", "PlaylistManager", "BeatSaverVoting"}:
        fail(f"unknown mod: {args.selection}")
    if not args.dry_run:
        branch = run(["git", "-C", str(ROOT), "rev-parse", "--abbrev-ref", "HEAD"],
                     capture=True).stdout.strip()
        if branch != "main":
            fail(f"refusing to release from branch {branch!r}; check out main first")

    refs_manifest = load_json(args.refs_manifest, "refs-manifest")
    beatmods_ids = {d["id"]: d["source"]["projectId"]
                    for d in refs_manifest["dependencies"]
                    if d.get("source", {}).get("projectId") is not None}

    sidecars = load_sidecars(args.selection, Path(args.dist))
    # Publish (or dry-run) every mod before touching the index, so a
    # failure leaves main untouched.
    prepared = []
    for sidecar in sidecars:
        zip_path = verify_sidecar(sidecar, Path(args.dist))
        build_sha = args.sha or sidecar.get("buildSha") or run(
            ["git", "-C", str(ROOT), "rev-parse", "HEAD"], capture=True).stdout.strip()
        if build_sha == "unknown":
            fail(f"no build SHA for {sidecar['tag']}; pass --sha")
        if not args.dry_run:
            publish(sidecar, zip_path, args.repo, build_sha, dry_run=False)
        else:
            print(f"[dry-run] verify + publish {sidecar['tag']} (target {build_sha})")
        prepared.append((sidecar, build_sha))

    index = {"packages": []}
    if Path(args.index).is_file():
        index = load_json(args.index, "index.json")
        index["packages"] = index.get("packages", [])
    for key, value in REPO_HEADER.items():
        index[key] = value
    for sidecar, _ in prepared:
        merge_package(index, sidecar, args.repo, beatmods_ids)
    with tempfile.TemporaryDirectory() as tmp:
        sirautil = build_sirautil_package(refs_manifest, Path(tmp))
    index["packages"] = [p for p in index["packages"] if p and p.get("id") != "SiraUtil"]
    index["packages"].append(sirautil)
    prune_versions(index)

    problems = validate_listing(index)
    if problems:
        fail("generated index.json failed validation:\n  " + "\n  ".join(problems))

    if args.dry_run:
        dry_path = Path(args.dist) / "index.dry-run.json"
        dry_path.write_text(json.dumps(index, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"[dry-run] would write {args.index} -> {dry_path}")
        print(json.dumps(index, indent=2, ensure_ascii=False))
        return

    Path(args.index).write_text(json.dumps(index, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    run(["git", "-C", str(ROOT), "add", "--", "index.json"])
    tags = ", ".join(sidecar["tag"] for sidecar, _ in prepared)
    run(["git", "-C", str(ROOT), "commit", "-m", f"Release {tags}"])
    run(["git", "-C", str(ROOT), "push", "origin", "main"])
    print("verifying raw index.json...")
    remote = fetch_json(f"https://raw.githubusercontent.com/{args.repo}/main/index.json")
    remote_ids = {p.get("id") for p in remote.get("packages", []) if p}
    missing = {sidecar["modId"] for sidecar, _ in prepared} - remote_ids
    if missing:
        fail(f"raw index.json is missing packages: {sorted(missing)}")
    print(f"released {tags}; index.json is live")


if __name__ == "__main__":
    main()
