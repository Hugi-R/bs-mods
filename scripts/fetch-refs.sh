#!/usr/bin/env bash
#
# Rebuild the downloadable part of a Refs/ tree from refs-manifest.json.
#
# Usage: scripts/fetch-refs.sh [dest-dir]   (default: $ROOT/Refs)
#
# Downloads each pinned zip (GitHub releases / BeatMods), verifies the zip
# and file SHA-256s from the manifest, and installs the listed DLLs into
# <dest-dir>, mirroring the game layout. Game assemblies under
# Beat Saber_Data/Managed are NOT downloadable: if <dest-dir> has no
# Managed/Main.dll, the script still fetches the dependencies but warns and
# exits non-zero, so a build cannot silently run against an empty tree.
# Fill Managed in with scripts/collect-refs.sh from a 1.44.1 install, or
# pull a complete tree from the Steam Frame and re-run this script over it.
#
# Only overwrites files listed in the manifest; other files in <dest-dir>
# are left alone. Needs: curl, unzip, python3, sha256sum.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="$ROOT/refs-manifest.json"
DEST="${1:-$ROOT/Refs}"
DEST="${DEST%/}"

if [[ ! -f "$MANIFEST" ]]; then
    echo "error: $MANIFEST not found" >&2
    exit 1
fi

# Manifest -> TSV: id, version, zip url, zip sha256, zipPath, dest, file sha256
readarray -t ENTRIES < <(python3 - "$MANIFEST" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as fh:
    data = json.load(fh)
for dep in data["dependencies"]:
    src = dep["source"]
    for f in dep["files"]:
        print("\t".join([dep["id"], dep["version"], src["url"], src["zipSha256"],
                         f["zipPath"], f["dest"], f["sha256"]]))
PY
)

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$DEST"

# Download each unique zip once.
declare -A ZIP_FILE
for entry in "${ENTRIES[@]}"; do
    IFS=$'\t' read -r _id _ver url _zipsha _zip_path _dest _filesha <<<"$entry"
    if [[ -n "${ZIP_FILE[$url]:-}" ]]; then
        continue
    fi
    echo "downloading $url"
    curl -sL -f --retry 3 -o "$TMP/zip" "$url"
    actual="$(sha256sum "$TMP/zip" | awk '{print $1}')"
    if [[ "$actual" != "$_zipsha" ]]; then
        echo "error: zip SHA-256 mismatch for $url" >&2
        echo "       expected $_zipsha" >&2
        echo "       actual   $actual" >&2
        exit 1
    fi
    mkdir -p "$TMP/extract"
    unzip -o -q "$TMP/zip" -d "$TMP/extract"
    ZIP_FILE[$url]="$TMP/extract"
done

for entry in "${ENTRIES[@]}"; do
    IFS=$'\t' read -r id ver url _zipsha zip_path dest filesha <<<"$entry"
    src_file="${ZIP_FILE[$url]}/$zip_path"
    if [[ ! -f "$src_file" ]]; then
        echo "error: $zip_path not found in zip from $url" >&2
        exit 1
    fi
    actual="$(sha256sum "$src_file" | awk '{print $1}')"
    if [[ "$actual" != "$filesha" ]]; then
        echo "error: SHA-256 mismatch for $id $ver ($zip_path)" >&2
        echo "       expected $filesha" >&2
        echo "       actual   $actual" >&2
        exit 1
    fi
    mkdir -p "$DEST/$(dirname "$dest")"
    cp -p "$src_file" "$DEST/$dest"
    echo "ok: $id $ver -> $dest"
done

# Regenerate provenance + hashes for whatever is in <dest-dir> now.
{
    echo "source=refs-manifest.json (downloaded dependencies)"
    echo "collected_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    if [[ -f "$DEST/Beat Saber_Data/Managed/Main.dll" ]]; then
        echo "main_dll_sha256=$(sha256sum "$DEST/Beat Saber_Data/Managed/Main.dll" | awk '{print $1}')"
    fi
} > "$DEST/REFS-INFO.txt"
(
    cd "$DEST"
    find . -type f -name '*.dll' -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
)
echo "wrote $DEST/SHA256SUMS ($(wc -l < "$DEST/SHA256SUMS" | tr -d ' ') DLLs)"

if [[ ! -f "$DEST/Beat Saber_Data/Managed/Main.dll" ]]; then
    echo "warning: $DEST has no Beat Saber_Data/Managed/Main.dll" >&2
    echo "         dependencies were fetched, but the game assemblies are" >&2
    echo "         not downloadable. Collect them with:" >&2
    echo "           scripts/collect-refs.sh \"<1.44.1 install>\" \"$DEST\"" >&2
    exit 1
fi
echo "complete: $DEST is buildable with -p:BeatSaberDir=\"$DEST\""
