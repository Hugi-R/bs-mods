#!/usr/bin/env bash
#
# Apply bs-mods patches on top of the pinned submodule commits.
#
# Usage: scripts/apply-patches.sh [Mod ...]   (no args = every mod in mods/)
#
# For each mod: reset the submodule to the recorded gitlink (pinned upstream
# commit), remove untracked files, then apply mods/<Mod>/patches/*.patch in
# lexical order. Each patch is checked with `git apply --check` and applied
# immediately, in order (a later patch may depend on an earlier one). A
# failing patch aborts that mod; earlier patches of that mod stay applied
# and a re-run resets the submodule before retrying, so runs are idempotent.
#
# Prerequisites: `git submodule update --init` has been run.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ $# -gt 0 ]]; then
    MODS=("$@")
else
    MODS=()
    for d in mods/*/; do
        [[ -d "$d" ]] && MODS+=("$(basename "$d")")
    done
fi

if [[ ${#MODS[@]} -eq 0 ]]; then
    echo "error: no submodules found under mods/" >&2
    exit 1
fi

status=0
for mod in "${MODS[@]}"; do
    dir="mods/$mod/upstream"
    patch_dir="mods/$mod/patches"
    if [[ ! -d "$dir" ]]; then
        echo "error: $dir not found (run: git submodule update --init)" >&2
        status=1
        continue
    fi
    if [[ ! -d "$patch_dir" ]]; then
        echo "$mod: no patches, skipping"
        continue
    fi
    mapfile -t patches < <(find "$patch_dir" -maxdepth 1 -name '*.patch' -type f | sort)
    if [[ ${#patches[@]} -eq 0 ]]; then
        echo "$mod: no .patch files, skipping"
        continue
    fi

    echo "== $mod =="
    # Back to the pinned upstream commit, discarding any previous patch
    # application or local edits. Untracked files (e.g. files added by a
    # patch) are removed; ignored build output (bin/, obj/) is kept.
    git submodule update --force --quiet -- "$dir"
    git -C "$dir" clean -fd -q

    for patch in "${patches[@]}"; do
        if ! git -C "$dir" apply --check "$ROOT/$patch"; then
            echo "error: $patch does not apply cleanly to $dir" >&2
            status=1
            break
        fi
        echo "  applying $patch"
        git -C "$dir" apply "$ROOT/$patch"
    done
done

exit "$status"
