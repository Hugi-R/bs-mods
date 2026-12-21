#!/usr/bin/env bash
#
# Capture a dirty submodule's working-tree changes as a patch file.
#
# Usage: scripts/refresh-patches.sh <Mod> <patch-name.patch> [--force]
#
# Example (after fixing a patch conflict on a submodule bump):
#   scripts/refresh-patches.sh PlaylistManager 001-1.44.1.patch --force
#
# The diff is taken against the submodule's HEAD (the pinned commit), so
# patches are always relative to the current pin. Untracked files are
# included via intent-to-add, then the index is restored. Refuses to
# overwrite an existing patch unless --force is given.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

mod="${1:-}"
name="${2:-}"
force="${3:-}"
if [[ -z "$mod" || -z "$name" ]]; then
    echo "usage: $0 <Mod> <patch-name.patch> [--force]" >&2
    exit 1
fi
case "$name" in
    *.patch) ;;
    *) echo "error: patch name must end in .patch" >&2; exit 1 ;;
esac
if [[ "$force" != "" && "$force" != "--force" ]]; then
    echo "error: unknown argument: $force" >&2
    exit 1
fi

dir="mods/$mod/upstream"
out="mods/$mod/patches/$name"
if [[ ! -d "$dir" ]]; then
    echo "error: $dir not found (run: git submodule update --init)" >&2
    exit 1
fi
if [[ -e "$out" && "$force" != "--force" ]]; then
    echo "error: $out already exists (pass --force to overwrite)" >&2
    exit 1
fi
if git -C "$dir" diff --quiet HEAD && [[ -z "$(git -C "$dir" ls-files --others --exclude-standard)" ]]; then
    echo "error: $dir is clean; nothing to capture" >&2
    exit 1
fi

mkdir -p "mods/$mod/patches"
# Intent-to-add so untracked files appear in `git diff HEAD`, then restore
# the index so the submodule is left exactly as it was.
git -C "$dir" add -N --intent-to-add . 2>/dev/null || true
trap 'git -C "$dir" reset -q' EXIT
git -C "$dir" diff HEAD > "$out"
git -C "$dir" reset -q
trap - EXIT

echo "wrote $out ($(wc -l < "$out") lines, $(grep -c '^diff --git' "$out" || true) files)"
echo "next: record the base SHA in mods/$mod/README.md, then verify with scripts/apply-patches.sh"
