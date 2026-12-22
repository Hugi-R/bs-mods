#!/usr/bin/env bash
#
# Build one (or all) mods and package each as a release-ready zip + sidecar.
#
# Usage: scripts/package.sh <Mod|all> [refs-dir] [dist-dir]
#   refs-dir  BeatSaberDir root (default: $ROOT/Refs)
#   dist-dir  Output directory (default: $ROOT/dist)
#
# Run inside the root Dockerfile container (needs dotnet, zip, jq,
# sha256sum). Apply patches first: scripts/apply-patches.sh — the
# manifest read here is the patched one.
#
# For each mod this runs scripts/build.sh, then writes:
#   <dist>/<ModName>-<ModVersion>-bs<GameVersion>.zip
#       containing only Plugins/<Mod>.dll
#   <dist>/<ModName>-<ModVersion>-bs<GameVersion>.json
#       sidecar metadata for scripts/release.sh (hashes, size, manifest
#       fields). The release script trusts only these records.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

mod="${1:-}"
refs="${2:-$ROOT/Refs}"
dist="${3:-$ROOT/dist}"
if [[ -z "$mod" ]]; then
    echo "usage: $0 <Mod|all> [refs-dir] [dist-dir]" >&2
    exit 1
fi

# mod -> solution path relative to ROOT, and expected Release output
# (mirrors scripts/build.sh; keep the two in sync).
declare -A SOL=(
    [MappingExtensions]="mods/MappingExtensions/upstream/MappingExtensions.sln"
    [PlaylistManager]="mods/PlaylistManager/upstream/PlaylistManager.sln"
    [BeatSaverVoting]="mods/BeatSaverVoting/upstream/BeatSaverVoting.sln"
)
declare -A OUT=(
    [MappingExtensions]="mods/MappingExtensions/upstream/MappingExtensions/bin/Release/net472/MappingExtensions.dll"
    [PlaylistManager]="mods/PlaylistManager/upstream/PlaylistManager/bin/Release/net48/PlaylistManager.dll"
    [BeatSaverVoting]="mods/BeatSaverVoting/upstream/BeatSaverVoting/bin/Release/BeatSaverVoting.dll"
)
declare -A MANIFEST=(
    [MappingExtensions]="mods/MappingExtensions/upstream/MappingExtensions/manifest.json"
    [PlaylistManager]="mods/PlaylistManager/upstream/PlaylistManager/manifest.json"
    [BeatSaverVoting]="mods/BeatSaverVoting/upstream/BeatSaverVoting/manifest.json"
)

mkdir -p "$dist"

package_one() {
    local name="$1"
    echo "== $name =="
    "$ROOT/scripts/build.sh" "$name" "$refs"

    local manifest="${MANIFEST[$name]}"
    if [[ ! -f "$manifest" ]]; then
        echo "error: manifest not found: $manifest" >&2
        return 1
    fi
    local dll="${OUT[$name]}"
    if [[ ! -f "$dll" ]]; then
        echo "error: expected output $dll was not produced" >&2
        return 1
    fi

    local mod_id mod_name author version game_version depends_on description source_url
    mod_id="$(jq -r '.id // empty' "$manifest")"
    mod_name="$(jq -r '.name // empty' "$manifest")"
    author="$(jq -r '.author // empty' "$manifest")"
    version="$(jq -r '.version // empty' "$manifest")"
    game_version="$(jq -r '.gameVersion // empty' "$manifest")"
    depends_on="$(jq -c '.dependsOn // {}' "$manifest")"
    description="$(jq -c '.description // ""' "$manifest")"
    source_url="$(jq -r '.links["project-source"] // empty' "$manifest")"
    if [[ -z "$mod_id" || -z "$mod_name" || -z "$version" || -z "$game_version" ]]; then
        echo "error: $manifest is missing id/name/version/gameVersion" >&2
        return 1
    fi

    local tag="${mod_name}-${version}-bs${game_version}"
    local zip_name="${tag}.zip"
    local zip_path="$dist/$zip_name"
    local dll_name dll_sha zip_sha zip_size build_sha
    dll_name="$(basename "$dll")"
    dll_sha="$(sha256sum "$dll" | awk '{print $1}')"

    local tmp
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' RETURN
    mkdir -p "$tmp/Plugins"
    cp -p "$dll" "$tmp/Plugins/$dll_name"
    rm -f "$zip_path"
    (cd "$tmp" && zip -q -r "$zip_path" Plugins)
    zip_sha="$(sha256sum "$zip_path" | awk '{print $1}')"
    zip_size="$(stat -c%s "$zip_path")"
    build_sha="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"

    jq -n \
        --arg tag "$tag" \
        --arg modId "$mod_id" \
        --arg name "$mod_name" \
        --arg author "$author" \
        --arg version "$version" \
        --arg gameVersion "$game_version" \
        --argjson dependsOn "$depends_on" \
        --argjson description "$description" \
        --arg sourceUrl "$source_url" \
        --arg zip "$zip_name" \
        --arg zipSha256 "$zip_sha" \
        --argjson zipSizeBytes "$zip_size" \
        --arg dllPath "Plugins/$dll_name" \
        --arg dllSha256 "$dll_sha" \
        --arg buildSha "$build_sha" \
        '{
            tag: $tag, modId: $modId, name: $name, author: $author,
            version: $version, gameVersion: $gameVersion,
            dependsOn: $dependsOn, description: $description,
            sourceUrl: $sourceUrl, zip: $zip, zipSha256: $zipSha256,
            zipSizeBytes: $zipSizeBytes, dllPath: $dllPath,
            dllSha256: $dllSha256, buildSha: $buildSha
        }' > "$dist/${tag}.json"

    echo "packaged: $zip_path"
    echo "  sha256: $zip_sha"
    echo "  sidecar: $dist/${tag}.json"
}

if [[ "$mod" == "all" ]]; then
    for d in mods/*/; do
        [[ -d "$d" ]] && package_one "$(basename "$d")"
    done
elif [[ -n "${SOL[$mod]:-}" ]]; then
    package_one "$mod"
else
    echo "error: unknown mod: $mod (expected: all or one of ${!SOL[*]})" >&2
    exit 1
fi
