# 05 — Testing and logs

## Log locations

BSIPA writes to a `Logs` folder next to the game executable. BSIPA 4.3.8
(the BSIPA version in a patched 1.44.1 install) writes one
timestamped file per run, `YYYY.MM.DD.HH.mm.ss.log`, plus `_latest.log`
(a hard link to the newest run's file); superseded logs are compressed
to `.log.gz`. Older BSIPA versions used a single `Logs/bs.log` instead.

```text
<instance>/Logs/YYYY.MM.DD.HH.mm.ss.log
<instance>/Logs/_latest.log        # same inode as the newest run
```

Always read the newest timestamped file (or `_latest.log`) from the run
you just did — a stale log is the classic false-positive. Unity also
writes its own `Player.log` (platform-dependent location). Plugin load
errors and exceptions from mods almost always show up in the BSIPA log.

Typical paths:

| Platform | Path |
| --- | --- |
| Steam / Proton | `.../steamapps/common/Beat Saber/Logs/_latest.log` |
| BSManager | `~/BSManager/BSInstances/<version>/Logs/_latest.log` |
| Steam Frame | `/home/steamos/.local/share/BSManager/BSInstances/<version>/Logs/_latest.log` |

If you cannot open the folder on the headset, copy it over SSH:

```bash
ssh "$SSH_USER@$SSH_HOST" "cat '/path/with spaces/Logs/_latest.log'" > ./bs.log
```

Using `cat` over `ssh` avoids `scp` quoting differences between legacy and SFTP-based OpenSSH.

## Reading a log

Start at the end and work backwards. Useful searches:

```bash
LOG="$(ls -t Logs/*.log | head -1)"   # newest timestamped run, not _latest.log alone
grep -nE 'Exception|Error|Fatal' "$LOG" | tail -50
grep -n 'MyMod' "$LOG"
grep -n 'MissingMethodException\|TypeLoadException\|TypeAnalyzerException' "$LOG"
grep -n 'Could not load file or assembly' "$LOG"
grep -n 'missing dependency\|previously ignored' "$LOG"   # IPA dropped a plugin
```

A healthy startup should show your plugin initializing (IPA lists every
loaded plugin as `[INFO … | IPA] <Name> (<id>): <version>`, then
`[MainSystemInit] Initialization was completed`), no exceptions from
your namespace, and the menu loading.

## Automated Tier 1 smoke test

`scripts/smoke-test.sh <Mod>` is the automated menu-load gate. It needs
two inputs that are not part of this repo: a clean, patched 1.44.1
install with BSIPA and an empty `Plugins/` (a “pristine” install — how
and where you create it is up to you), and a `Refs/` tree collected
from a 1.44.1 install (`scripts/collect-refs.sh`). Point the script at
them with `--pristine` / `--refs` (or `SMOKE_PRISTINE` / `SMOKE_REFS`);
the built-in defaults only match the author's local layout and the
script fails preflight if they do not exist.

It never launches the pristine install: it reflink-copies it
(`cp -a --reflink=auto`, same filesystem; plain copy as fallback) to a
disposable scratch instance in a `.smoke-test/` folder next to it,
stages only the mod plus its *transitive* dependency closure from
`Refs/` (SongCore needs BSML + SiraUtil, BS Utils needs Ini Parser,
BeatSaberPlaylistsLib needs System.IO.Compression, …), launches with
Proton 11.0 and a fresh `STEAM_COMPAT_DATA_PATH`, and polls only log
files newer than launch time. It passes when the fresh log shows
`Plugins loaded`, the mod's `[INFO … | IPA] Name (id): version` listing,
`Game version 1.44.1`, and `MainSystemInit … completed`, with no fatal
signatures and the process alive — then kills the proton/wineserver
group and re-checks pristine hashes.

```bash
./scripts/smoke-test.sh MappingExtensions --pristine "/path/to/1.44.1 install"
./scripts/smoke-test.sh PlaylistManager --keep       # keep scratch + fresh log for inspection
./scripts/smoke-test.sh BeatSaverVoting --dry-run    # preflight + stage only, no launch
```

Requires Proton 11.0 and a Steam client root (overridable with
`--proton` / `--steam-client` / `SMOKE_*` env vars). `--build` rebuilds
first and therefore needs `dotnet` (dev container). A clean log proves
load/initialization only — it does not prove the menu rendered, and
`DynamicInit` patches can still fail later.

## Smoke test

Minimum checks after every deploy:

1. **Game reaches the main menu.** A black screen is a failure even if the log looks “fine”.
2. **Plugin is listed / initialized.** Search the log for the plugin name or version.
3. **Open the mod's UI once.** Catch missing resources, null sprites, and DI failures.
4. **Exercise the main feature once.** A list, a detail view, a download, whatever the mod is for.
5. **No new exceptions** in `bs.log` after the interaction.
6. **Restart the game** and repeat step 1–2 to catch state-dependent load failures.

For headset-only testing, at least do steps 1, 2, and a quick UI open.

## Fatal signatures seen in practice

| Signature | Meaning |
| --- | --- |
| `TypeAnalyzerException` during startup | A dependency's attribute/type could not be analyzed; usually a version mismatch |
| `MissingMethodException: ...AffinityPatchAttribute..ctor` | SiraUtil below the version the mod was built against (3.4.0 needed) |
| `Could not load file or assembly 'X'` | Dependency missing from `Plugins/` or `Libs/` |
| `'X' is missing dependency 'Y@^z'; ignoring` / `previously ignored` | Transitive dependency not staged (e.g. SongCore without BSML/SiraUtil); the dependent plugin is silently dropped even though the game still reaches the menu |
| `TypeLoadException` | Same class of dependency/ABI mismatch |
| Black screen with a clean-looking log | Often a DI/patch failure earlier in the log; search above the menu lines |
| `NullReferenceException` in UI init | Missing embedded resource, sprite, or view controller binding |
| Architecture / bad image error | Wrong CPU architecture DLL for the install |

## Collecting evidence for a bug report

Include:

- Game version and install type (Steam, BSManager, ARM).
- Mod version and manifest `dependsOn`.
- Versions of key dependencies actually installed.
- The relevant `bs.log` section (not the whole file if huge).
- Steps to reproduce and whether a fresh restart changes anything.

## Reproduce with the minimum

Disable or remove other mods to see whether a conflict is involved. If the mod works alone, add
mods back in groups. Most load failures come from dependency versions, not from your code.

## What “tested” means

“Built successfully” is not tested. “Deployed and the menu opens, the new feature works, and the log
is clean after a restart” is tested. Say which one you did.
