#!/usr/bin/env bash
#
# Tier 1 menu-load smoke test for one mod.
#
# Copies the read-only pristine 1.44.1 install to a disposable scratch
# instance, stages only the mod under test plus its dependency closure
# from Refs/, launches it via Proton 11.0 with a fresh
# STEAM_COMPAT_DATA_PATH, and polls the *new* log file created by this run
# for: Plugins loaded, enough plugins found, Game version 1.44.1, and
# MainSystemInit initialization completed -- with no fatal signatures and
# the process still alive.
#
# The scratch copy uses `cp --reflink=auto` (Btrfs CoW) when the scratch
# directory is on the same filesystem as the pristine install, so the
# 1.7 GB tree is copied in well under a second and only files the game
# writes allocate new blocks. On a different filesystem (e.g. /tmp tmpfs,
# or the overlayfs in the dev container) it falls back to a plain copy.
# Pristine is never written: its SHA-256s are checked before and after.
#
# Usage: scripts/smoke-test.sh <Mod> [options]
#   Mod        MappingExtensions | PlaylistManager | BeatSaverVoting
#   --pristine DIR    Clean patched 1.44.1 install with empty Plugins/
#                     (default: $SMOKE_PRISTINE or ../instances/pristine/
#                     Beat-Saber-1.44.1, the author's local layout only;
#                     set this on any other clone)
#   --refs DIR        Reference tree (default: $SMOKE_REFS or $ROOT/Refs)
#   --proton PATH     Proton `proton` script (default: $SMOKE_PROTON or
#                     ~/.local/share/Steam/steamapps/common/Proton 11.0/proton)
#   --steam-client PATH  Steam client root (default: $SMOKE_STEAM_CLIENT or
#                     ~/.local/share/Steam)
#   --timeout SEC     Max wait for menu-load markers (default: 120)
#   --poll SEC        Log poll interval (default: 2)
#   --scratch-dir DIR Parent for the scratch instance (default: a
#                     .smoke-test/ folder next to the pristine install, so
#                     reflink stays on the same filesystem)
#   --keep            Keep the scratch instance and report its paths
#                     (default: delete it after the test)
#   --dry-run         Preflight, copy and stage only; do not launch
#   --build           Run scripts/build.sh <Mod> first (needs dotnet;
#                     on this host that means inside the dev container)
#   --screenshot      After a pass, take an `import -window root` screenshot
#                     as corroboration only (never affects pass/fail)
#
# Exit status: 0 = PASS, 1 = FAIL, 2 = usage/preflight error.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

usage() {
    cat <<'EOF'
Usage: scripts/smoke-test.sh <Mod> [options]

  Mod: MappingExtensions | PlaylistManager | BeatSaverVoting
  Options: --pristine DIR --refs DIR --proton PATH --steam-client PATH
           --timeout SEC --poll SEC --scratch-dir DIR
           --keep --dry-run --build --screenshot
EOF
}

MOD="${1:-}"
if [[ -z "$MOD" || "$MOD" == "-h" || "$MOD" == "--help" ]]; then
    usage >&2
    exit 2
fi
shift

PRISTINE="${SMOKE_PRISTINE:-$ROOT/../instances/pristine/Beat-Saber-1.44.1}"
REFS="${SMOKE_REFS:-$ROOT/Refs}"
PROTON="${SMOKE_PROTON:-$HOME/.local/share/Steam/steamapps/common/Proton 11.0/proton}"
STEAM_CLIENT="${SMOKE_STEAM_CLIENT:-$HOME/.local/share/Steam}"
TIMEOUT="${SMOKE_TIMEOUT:-120}"
POLL="${SMOKE_POLL:-2}"
SCRATCH_PARENT=""
KEEP=0
DRY_RUN=0
BUILD=0
SCREENSHOT=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --pristine) [[ $# -ge 2 ]] || { echo "error: --pristine needs a directory" >&2; exit 2; }; PRISTINE="$2"; shift 2 ;;
        --refs) [[ $# -ge 2 ]] || { echo "error: --refs needs a directory" >&2; exit 2; }; REFS="$2"; shift 2 ;;
        --proton) [[ $# -ge 2 ]] || { echo "error: --proton needs a path" >&2; exit 2; }; PROTON="$2"; shift 2 ;;
        --steam-client) [[ $# -ge 2 ]] || { echo "error: --steam-client needs a directory" >&2; exit 2; }; STEAM_CLIENT="$2"; shift 2 ;;
        --timeout) [[ $# -ge 2 ]] || { echo "error: --timeout needs seconds" >&2; exit 2; }; TIMEOUT="$2"; shift 2 ;;
        --poll) [[ $# -ge 2 ]] || { echo "error: --poll needs seconds" >&2; exit 2; }; POLL="$2"; shift 2 ;;
        --scratch-dir) [[ $# -ge 2 ]] || { echo "error: --scratch-dir needs a directory" >&2; exit 2; }; SCRATCH_PARENT="$2"; shift 2 ;;
        --keep) KEEP=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        --build) BUILD=1; shift ;;
        --screenshot) SCREENSHOT=1; shift ;;
        *) echo "error: unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

# mod -> expected Release output and manifest (mirrors scripts/build.sh).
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
if [[ -z "${OUT[$MOD]:-}" ]]; then
    echo "error: unknown mod: $MOD (expected: MappingExtensions, PlaylistManager, BeatSaverVoting)" >&2
    exit 2
fi

# mod -> dependency closure: dest path in the game install : path in Refs/.
# This is the *transitive* closure, from the dependsOn embedded in each
# dependency DLL's manifest (extracted from Refs/ 2026-12-23), not just
# the mod's own manifest: SongCore needs BSML + SiraUtil, BS Utils needs
# Ini Parser, BeatSaberPlaylistsLib needs SongCore + System.IO.Compression,
# and PlaylistManager itself needs System.IO.Compression(.FileSystem).
# BSIPA itself is
# already in the pristine install's Libs/, so it is not staged.
# Libs/ deps get their .manifest sidecar copied from Refs/Plugins/ when
# present (IPA reads those for Libs/ files).
deps_for() {
    case "$1" in
        MappingExtensions)
            printf '%s\n' \
                "Plugins/BSML.dll:Plugins/BSML.dll" \
                "Plugins/SiraUtil.dll:Plugins/SiraUtil.dll" \
                "Plugins/SongCore.dll:Plugins/SongCore.dll" \
                "Plugins/BS_Utils.dll:Plugins/BS_Utils.dll" \
                "Libs/INIParser.dll:Libs/INIParser.dll"
            ;;
        BeatSaverVoting)
            printf '%s\n' \
                "Plugins/BSML.dll:Plugins/BSML.dll" \
                "Plugins/SiraUtil.dll:Plugins/SiraUtil.dll" \
                "Plugins/SongCore.dll:Plugins/SongCore.dll" \
                "Plugins/BS_Utils.dll:Plugins/BS_Utils.dll" \
                "Libs/INIParser.dll:Libs/INIParser.dll"
            ;;
        PlaylistManager)
            printf '%s\n' \
                "Plugins/BSML.dll:Plugins/BSML.dll" \
                "Plugins/SiraUtil.dll:Plugins/SiraUtil.dll" \
                "Plugins/SongCore.dll:Plugins/SongCore.dll" \
                "Plugins/BS_Utils.dll:Plugins/BS_Utils.dll" \
                "Libs/BeatSaberPlaylistsLib.dll:Libs/BeatSaberPlaylistsLib.dll" \
                "Libs/BeatSaverSharp.dll:Libs/BeatSaverSharp.dll" \
                "Libs/INIParser.dll:Libs/INIParser.dll" \
                "Libs/System.IO.Compression.dll:Libs/System.IO.Compression.dll" \
                "Libs/System.IO.Compression.FileSystem.dll:Libs/System.IO.Compression.FileSystem.dll"
            ;;
    esac
}

log() { printf '[smoke-test] %s\n' "$*"; }
fail_preflight() { echo "error: $*" >&2; exit 2; }

# Resolve a possibly-relative path to an absolute one without requiring it
# to exist yet (realpath -m is available on GNU coreutils).
abs_path() { realpath -m -- "$1"; }

PRISTINE="$(abs_path "$PRISTINE")"
REFS="$(abs_path "$REFS")"
PROTON="$(abs_path "$PROTON")"
STEAM_CLIENT="$(abs_path "$STEAM_CLIENT")"
MOD_DLL="$ROOT/${OUT[$MOD]}"
MOD_MANIFEST="$ROOT/${MANIFEST[$MOD]}"

[[ -d "$PRISTINE" && -f "$PRISTINE/Beat Saber.exe" && -f "$PRISTINE/Beat Saber_Data/Managed/Main.dll" ]] \
    || fail_preflight "pristine install not found at $PRISTINE"
[[ -d "$REFS" && -f "$REFS/Beat Saber_Data/Managed/Main.dll" && -f "$REFS/SHA256SUMS" ]] \
    || fail_preflight "reference tree not found/incomplete at $REFS (run scripts/collect-refs.sh or scripts/fetch-refs.sh)"
[[ -f "$ROOT/refs-manifest.json" ]] || fail_preflight "refs-manifest.json not found at repo root"
[[ -f "$MOD_DLL" ]] || fail_preflight "built DLL not found: $MOD_DLL (build with scripts/build.sh $MOD, or pass --build)"
[[ -f "$MOD_MANIFEST" ]] || fail_preflight "manifest not found: $MOD_MANIFEST"

# Warn if the pristine exe looks writable: the script never writes there,
# and the hash check below will catch any change, but a read-only
# pristine is the assumption the whole gate rests on.
[[ ! -w "$PRISTINE/Beat Saber.exe" ]] || log "warning: pristine Beat Saber.exe is writable; hash check after the run is the safeguard"

# Preflight the patched manifest: gameVersion must be 1.44.1 and every
# dependsOn minimum must be satisfied by the version pinned in
# refs-manifest.json (the source Refs/ was collected from). Framework
# System.IO.Compression* deps ship with the game and are skipped.
python3 - "$MOD_MANIFEST" "$ROOT/refs-manifest.json" <<'PY' || exit 2
import json, sys

def load(path):
    with open(path, encoding="utf-8-sig") as fh:
        return json.load(fh)

def parse(v):
    return tuple(int(p) for p in v.split(".")[:3])

def caret_ok(req, have):
    if not req.startswith("^"):
        raise SystemExit(f"error: unsupported range {req!r} (only ^ ranges are checked)")
    lo, hi = parse(req[1:]), parse(have)
    if hi < lo:
        return False
    if lo[0] > 0:
        return hi[0] == lo[0]
    return hi[:2] == lo[:2]

manifest, refs = load(sys.argv[1]), load(sys.argv[2])
if manifest.get("gameVersion") != "1.44.1":
    raise SystemExit(f"error: {sys.argv[1]} gameVersion is {manifest.get('gameVersion')!r}, expected 1.44.1")
pinned = {d["id"]: d["version"] for d in refs.get("dependencies", [])}
for dep, rng in manifest.get("dependsOn", {}).items():
    if dep.startswith("System.IO.Compression"):
        print(f"manifest: {dep} {rng} (framework, not staged)")
        continue
    if dep not in pinned:
        raise SystemExit(f"error: dependency {dep!r} has no pinned version in refs-manifest.json")
    if not caret_ok(rng, pinned[dep]):
        raise SystemExit(f"error: dependency {dep} requires {rng}, pinned version is {pinned[dep]}")
    print(f"manifest: {dep} {rng} <= pinned {pinned[dep]}")
print(f"manifest: {manifest.get('id')} {manifest.get('version')} for game {manifest['gameVersion']} OK")
PY

if [[ "$BUILD" == 1 ]]; then
    command -v dotnet >/dev/null 2>&1 || fail_preflight "--build needs dotnet (run inside the dev container); existing DLL is present but was not rebuilt"
    log "building $MOD..."
    "$ROOT/scripts/build.sh" "$MOD" || fail_preflight "build failed for $MOD"
    [[ -f "$MOD_DLL" ]] || fail_preflight "build did not produce $MOD_DLL"
fi

MOD_SHA="$(sha256sum "$MOD_DLL" | awk '{print $1}')"
log "mod: $MOD"
log "built DLL: $MOD_DLL"
log "built DLL sha256: $MOD_SHA"

# Scratch instance. Default parent is a .smoke-test/ folder in the first
# writable ancestor of the pristine install (the pristine install's own
# parent is typically read-only too), so the reflink copy stays on the
# same filesystem; --scratch-dir overrides.
if [[ -z "$SCRATCH_PARENT" ]]; then
    d="$(dirname -- "$PRISTINE")"
    while [[ ! -w "$d" && "$d" != "/" ]]; do
        d="$(dirname -- "$d")"
    done
    [[ -w "$d" ]] || fail_preflight "no writable ancestor directory for scratch next to $PRISTINE (pass --scratch-dir)"
    SCRATCH_PARENT="$d/.smoke-test"
fi
SCRATCH_PARENT="$(abs_path "$SCRATCH_PARENT")"
mkdir -p "$SCRATCH_PARENT" || fail_preflight "cannot create scratch parent $SCRATCH_PARENT"
STAMP="$(date +%Y%m%d-%H%M%S)"
WORK="$SCRATCH_PARENT/$MOD-$STAMP"
[[ ! -e "$WORK" ]] || WORK="$WORK-$$"
GAME="$WORK/game"
COMPATDATA="$WORK/compatdata"
mkdir -p "$WORK" || fail_preflight "cannot create $WORK"
log "scratch: $WORK"

# Pristine hashes, recorded before any copy, re-checked after teardown.
sha256sum "$PRISTINE/Beat Saber.exe" "$PRISTINE/Beat Saber_Data/Managed/Main.dll" > "$WORK/pristine-before.sha256"

COPY_MODE="full"
if [[ "$(stat -c %d -- "$PRISTINE")" == "$(stat -c %d -- "$SCRATCH_PARENT")" ]]; then
    COPY_MODE="reflink"
fi
log "copy mode: $COPY_MODE (source device $(stat -c %d -- "$PRISTINE"), scratch device $(stat -c %d -- "$SCRATCH_PARENT"))"
if [[ "$COPY_MODE" == "reflink" ]]; then
    if ! cp -a --reflink=auto -- "$PRISTINE" "$GAME"; then
        log "reflink copy failed; retrying with a plain copy"
        rm -rf -- "$GAME"
        cp -a -- "$PRISTINE" "$GAME" || fail_preflight "copy of pristine install failed"
        COPY_MODE="full (reflink attempt failed)"
    fi
else
    cp -a -- "$PRISTINE" "$GAME" || fail_preflight "copy of pristine install failed"
fi
# Writable only on the scratch copy; on Btrfs this is metadata-only, so
# data extents stay shared with pristine until the game writes them.
chmod -R u+w -- "$GAME"

# Stage the mod and its dependency closure only.
rm -f -- "$GAME"/Plugins/*
cp -p -- "$MOD_DLL" "$GAME/Plugins/$(basename -- "$MOD_DLL")"
STAGED_PLUGINS=1
stage_file() { # stage_file <dest-rel> <refs-rel>
    local dest="$1" src="$2" staged
    [[ -f "$REFS/$src" ]] || fail_preflight "dependency not found in Refs: $src"
    mkdir -p -- "$(dirname -- "$GAME/$dest")"
    cp -p -- "$REFS/$src" "$GAME/$dest"
    local want got
    want="$(sha256sum "$REFS/$src" | awk '{print $1}')"
    got="$(sha256sum "$GAME/$dest" | awk '{print $1}')"
    [[ "$want" == "$got" ]] || fail_preflight "staged hash mismatch for $dest (refs $want != staged $got)"
    log "staged: $dest sha256=$got"
    [[ "$dest" == Plugins/* ]] && STAGED_PLUGINS=$((STAGED_PLUGINS + 1))
}
while IFS=: read -r dest src; do
    [[ -n "$dest" ]] || continue
    stage_file "$dest" "$src"
    # Libs/ deps carry their manifest as a sidecar in Refs/Plugins/.
    if [[ "$dest" == Libs/* && -f "$REFS/Plugins/$(basename -- "$dest" .dll).manifest" ]]; then
        cp -p -- "$REFS/Plugins/$(basename -- "$dest" .dll).manifest" "$GAME/Plugins/$(basename -- "$dest" .dll).manifest"
        log "staged: Plugins/$(basename -- "$dest" .dll).manifest"
    fi
done < <(deps_for "$MOD")
log "staged $STAGED_PLUGINS plugin DLL(s) in Plugins/ (mod + plugin dependencies)"

if [[ "$DRY_RUN" == 1 ]]; then
    log "dry-run: staged $GAME, not launching"
    if [[ "$KEEP" == 1 ]]; then
        log "kept scratch: $GAME"
    else
        rm -rf -- "$WORK"
    fi
    exit 0
fi

[[ -x "$PROTON" ]] || fail_preflight "proton not executable: $PROTON (pass --proton)"
[[ -d "$STEAM_CLIENT" ]] || fail_preflight "Steam client root not found: $STEAM_CLIENT (pass --steam-client)"
PROTON_DIR="$(dirname -- "$PROTON")"
log "proton: $PROTON"
log "steam client: $STEAM_CLIENT"
log "timeout: ${TIMEOUT}s (poll ${POLL}s)"

PROTON_PID=""
FRESH_LOG=""
TORN_DOWN=0
teardown_game() {
    if [[ "$TORN_DOWN" == 1 ]]; then
        return 0
    fi
    TORN_DOWN=1
    local rc=0
    if [[ -n "$PROTON_PID" ]] && kill -0 "$PROTON_PID" 2>/dev/null; then
        log "stopping proton process group $PROTON_PID"
        kill -TERM -- "-$PROTON_PID" 2>/dev/null || true
        local waited=0
        while kill -0 "$PROTON_PID" 2>/dev/null && [[ "$waited" -lt 10 ]]; do
            sleep 1; waited=$((waited + 1))
        done
        kill -KILL -- "-$PROTON_PID" 2>/dev/null || true
    fi
    local wineserver="$PROTON_DIR/files/bin/wineserver"
    if [[ -x "$wineserver" ]]; then
        WINEPREFIX="$COMPATDATA/pfx" "$wineserver" -k >/dev/null 2>&1 || true
    fi
    if ! sha256sum -c "$WORK/pristine-before.sha256" >/dev/null 2>&1; then
        echo "error: pristine install changed during the run!" >&2
        sha256sum -c "$WORK/pristine-before.sha256" 2>&1 | sed 's/^/  /' >&2
        rc=1
    else
        log "pristine install unchanged (hash check OK)"
    fi
    if [[ "$KEEP" == 1 ]]; then
        log "kept scratch: $WORK (game: $GAME, compatdata: $COMPATDATA, fresh log: ${FRESH_LOG:-<none>})"
    else
        rm -rf -- "$WORK"
    fi
    return $rc
}
on_exit() {
    local rc=$?
    teardown_game
    local torn=$?
    [[ "$torn" -eq 0 || "$rc" -ne 0 ]] || rc=$torn
    exit "$rc"
}
trap on_exit EXIT

# Snapshot time: only log files newer than this are from this run. This
# is the guard against a stale _latest.log producing a false pass.
LAUNCH_EPOCH="$(date +%s)"
# Proton expects STEAM_COMPAT_DATA_PATH to already exist (it takes
# $STEAM_COMPAT_DATA_PATH/pfx.lock on startup).
mkdir -p -- "$COMPATDATA" || fail_preflight "cannot create compatdata $COMPATDATA"
# Monitor mode puts the background job in its own process group
# (pgid == $!), so teardown can kill the whole proton/wine group.
set -m
(
    cd "$GAME" || exit 1
    STEAM_COMPAT_DATA_PATH="$COMPATDATA" \
    STEAM_COMPAT_INSTALL_PATH="$GAME" \
    STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM_CLIENT" \
    STEAM_COMPAT_APP_ID=620980 \
    SteamAppId=620980 SteamGameId=620980 SteamOverlayGameId=620980 \
    SteamEnv=1 \
    WINEDLLOVERRIDES=winhttp=n,b \
    DISPLAY="${DISPLAY:-:0}" \
    "$PROTON" run "$GAME/Beat Saber.exe" --no-yeet \
        > "$WORK/proton.stdout.log" 2>&1
) &
PROTON_PID=$!
set +m
log "launched proton (pid $PROTON_PID, process group $PROTON_PID); polling Logs/ for a new file..."

fresh_log() {
    find "$GAME/Logs" -type f -newermt "@$LAUNCH_EPOCH" -printf '%T@ %p\n' 2>/dev/null \
        | sort -n | tail -n 1 | awk '{print $2}'
}

markers_ok() {
    local logfile="$1"
    grep -q 'Plugins loaded' "$logfile" || return 1
    grep -q 'Game version 1.44.1' "$logfile" || return 1
    grep -qE 'MainSystemInit.*[Ii]nitialization was completed' "$logfile" || return 1
    # IPA lists every loaded plugin as "[INFO … | IPA] Name (id): version".
    # The mod's own line is the init/version evidence (its Plugin.cs
    # logs nothing itself).
    grep -qF "(${MOD}):" "$logfile" || return 1
    local found
    found="$(grep -oE 'Loading plugins from .* and found [0-9]+' "$logfile" | tail -n 1 | grep -oE '[0-9]+$' || true)"
    [[ -n "$found" && "$found" -ge "$STAGED_PLUGINS" ]] || return 1
    return 0
}

STATUS=1
REASON="timeout: menu-load markers not seen within ${TIMEOUT}s"
START="$(date +%s)"
while :; do
    FRESH_LOG="$(fresh_log)"
    if [[ -n "$FRESH_LOG" && -f "$FRESH_LOG" ]]; then
        if markers_ok "$FRESH_LOG"; then
            if kill -0 "$PROTON_PID" 2>/dev/null; then
                STATUS=0
                REASON="menu-load markers seen in fresh log"
                break
            fi
            REASON="markers seen but proton process exited"
            break
        fi
    fi
    if ! kill -0 "$PROTON_PID" 2>/dev/null; then
        REASON="proton process exited before menu-load markers appeared"
        break
    fi
    if [[ $(( $(date +%s) - START )) -ge "$TIMEOUT" ]]; then
        break
    fi
    sleep "$POLL"
done
ELAPSED=$(( $(date +%s) - START ))

if [[ -n "$FRESH_LOG" && -f "$FRESH_LOG" ]]; then
    log "fresh log: $FRESH_LOG"
    mod_hits="$(grep -ci "$MOD" "$FRESH_LOG" || true)"
    log "mod name '$MOD' appears $mod_hits time(s) in fresh log (informational)"
    if [[ "$STATUS" == 0 ]]; then
        fatal_hits="$(grep -nE 'Exception|MissingMethodException|TypeLoadException|TypeAnalyzerException|Could not load file or assembly|Could not init plugin|Could not load plugin|Uncaught exception|is missing dependency|previously ignored' "$FRESH_LOG" || true)"
        if [[ -n "$fatal_hits" ]]; then
            echo "FAIL: fatal signatures in fresh log:" >&2
            printf '%s\n' "$fatal_hits" | sed 's/^/  /' >&2
            STATUS=1
            REASON="fatal signatures in fresh log"
        fi
    fi
    if [[ "$SCREENSHOT" == 1 && "$STATUS" == 0 ]]; then
        if command -v import >/dev/null 2>&1; then
            import -window root "$WORK/screenshot.png" >/dev/null 2>&1 \
                && log "screenshot (corroboration only): $WORK/screenshot.png" \
                || log "screenshot capture failed (not a failure)"
        else
            log "screenshot requested but 'import' not found (not a failure)"
        fi
    fi
else
    log "no new log file appeared under $GAME/Logs"
fi
if [[ "$STATUS" != 0 ]]; then
    log "proton stdout (last 20 lines):"
    tail -n 20 "$WORK/proton.stdout.log" 2>/dev/null | sed 's/^/  /'
    if [[ -n "$FRESH_LOG" && -f "$FRESH_LOG" ]]; then
        log "fresh log (last 20 lines):"
        tail -n 20 "$FRESH_LOG" | sed 's/^/  /'
    fi
fi

if [[ "$STATUS" == 0 ]]; then
    log "PASS: $MOD reached the main menu in ${ELAPSED}s ($REASON)"
else
    log "FAIL: $MOD ($REASON)"
fi
exit "$STATUS"
