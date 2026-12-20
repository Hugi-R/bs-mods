#!/usr/bin/env bash
#
# Collect the assemblies needed to build a Beat Saber mod.
#
# Usage: collect-refs.sh <game-dir> [dest-dir]
#
# Copies Beat Saber_Data/Managed, Libs, and Plugins into <dest-dir>
# (default: Refs), mirroring the game layout, then writes SHA256SUMS.
# IPA/Data/Managed is merged into Beat Saber_Data/Managed so IPA.Loader
# resolves from the same HintPath as a patched install.
# Safe to re-run; existing files are overwritten.
#
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: collect-refs.sh <game-dir> [dest-dir]

  game-dir   Beat Saber install root (contains Beat Saber_Data/)
  dest-dir   Output directory (default: Refs)

The output mirrors the game layout so HintPaths like
  $(BeatSaberDir)/Plugins/SiraUtil.dll
resolve the same way against a real install or the reference tree.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || $# -lt 1 ]]; then
    usage
    exit 1
fi

GAME_DIR="${1}"
DEST="${2:-Refs}"

# Trim trailing slash.
GAME_DIR="${GAME_DIR%/}"
DEST="${DEST%/}"

MANAGED="$GAME_DIR/Beat Saber_Data/Managed"
if [[ ! -d "$MANAGED" ]]; then
    echo "error: '$GAME_DIR' does not look like a Beat Saber install (missing 'Beat Saber_Data/Managed')" >&2
    exit 1
fi

echo "source: $GAME_DIR"
echo "dest:   $DEST"

mkdir -p "$DEST"

for rel in "Beat Saber_Data/Managed" "Libs" "Plugins"; do
    src="$GAME_DIR/$rel"
    dst="$DEST/$rel"
    if [[ -d "$src" ]]; then
        echo "copying $rel"
        mkdir -p "$dst"
        cp -a "$src/." "$dst/"
    else
        echo "warning: '$rel' not found; skipping" >&2
    fi
done

# Some installs keep the BSIPA loader under IPA/Data/Managed until the game is
# patched. Projects reference $(BeatSaberDir)/Beat Saber_Data/Managed/IPA.Loader.dll,
# so merge it into the Managed mirror.
IPA_MANAGED="$GAME_DIR/IPA/Data/Managed"
if [[ -d "$IPA_MANAGED" ]]; then
    echo "copying IPA/Data/Managed into Beat Saber_Data/Managed"
    mkdir -p "$DEST/Beat Saber_Data/Managed"
    cp -a "$IPA_MANAGED/." "$DEST/Beat Saber_Data/Managed/"
fi

# Record what this tree contains so builds are reproducible.
{
    echo "source_game_dir=$GAME_DIR"
    echo "collected_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    if [[ -f "$MANAGED/Main.dll" ]]; then
        echo "main_dll_sha256=$(sha256sum "$MANAGED/Main.dll" | awk '{print $1}')"
    fi
} > "$DEST/REFS-INFO.txt"

(
    cd "$DEST"
    find . -type f -name '*.dll' -print0 \
        | sort -z \
        | xargs -0 sha256sum > SHA256SUMS
)

dll_count="$(wc -l < "$DEST/SHA256SUMS" | tr -d ' ')"
DEST_ABS="$(cd "$DEST" && pwd)"
echo "wrote $DEST/SHA256SUMS ($dll_count DLLs)"
echo "build with: -p:BeatSaberDir=\"$DEST_ABS\""
