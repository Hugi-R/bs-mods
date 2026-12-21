#!/usr/bin/env bash
#
# Build one (or all) mods against a shared reference tree.
#
# Usage: scripts/build.sh <Mod|all> [refs-dir]
#   refs-dir  BeatSaberDir root (default: $ROOT/Refs, collected with
#             scripts/collect-refs.sh from a 1.44.1 install)
#
# Always passes -p:DisableCopyToGame=True: building never copies into a
# game install. Run inside the root Dockerfile container on immutable
# hosts. Apply patches first: scripts/apply-patches.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

mod="${1:-}"
refs="${2:-$ROOT/Refs}"
if [[ -z "$mod" ]]; then
    echo "usage: $0 <Mod|all> [refs-dir]" >&2
    exit 1
fi
if [[ ! -f "$refs/Beat Saber_Data/Managed/Main.dll" ]]; then
    echo "error: $refs does not look like a Beat Saber reference tree" >&2
    echo "       collect one with: scripts/collect-refs.sh \"<1.44.1 install>\" \"$refs\"" >&2
    exit 1
fi

# mod -> solution path relative to ROOT, and expected Release output.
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

build_one() {
    local name="$1"
    echo "== $name =="
    dotnet build "${SOL[$name]}" -c Release \
        -p:BeatSaberDir="$refs" \
        -p:DisableCopyToGame=True
    if [[ -f "${OUT[$name]}" ]]; then
        sha256sum "${OUT[$name]}"
    else
        echo "error: expected output ${OUT[$name]} was not produced" >&2
        return 1
    fi
}

if [[ "$mod" == "all" ]]; then
    for name in "${!SOL[@]}"; do
        build_one "$name"
    done
elif [[ -n "${SOL[$mod]:-}" ]]; then
    build_one "$mod"
else
    echo "error: unknown mod: $mod (expected: all or one of ${!SOL[*]})" >&2
    exit 1
fi
