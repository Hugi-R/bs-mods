# Release checklist

Copy this into a task or PR description and tick items off.
See `docs/09-releases.md` for the strategy. Release script is host-only;
builds run in the container.

## Before releasing

- [ ] Target game version is `1.44.1` and `manifest.json` `gameVersion` matches
- [ ] Patches applied (`scripts/apply-patches.sh`) and tree is clean except the release commit
- [ ] `dependsOn` minimums match the DLLs in the reference tree
- [ ] `refs-manifest.json` dependency IDs verified (incl. SiraUtil `130` special-case)
- [ ] `gh auth status` shows `Hugi-R` with `repo` scope

## Build (container)

- [ ] `scripts/build.sh <Mod|all>` succeeded with `-p:DisableCopyToGame=True`
- [ ] Packaging produced `dist/<Mod>-<version>-bs1.44.1.zip` containing only `Plugins/<Mod>.dll`
- [ ] Sidecar metadata record matches the patched `manifest.json`

## Release (host)

- [ ] `scripts/release.sh --dry-run` shows the expected tag and index diff
- [ ] Release created with `--target <build SHA>` (tag did not already exist — no `--clobber`; bump version instead); asset uploaded and hash-verified
- [ ] `index.json` merged (not regenerated): previous versions retained (3 per game version), SiraUtil local package present
- [ ] Single index commit pushed to `main`; raw URL re-fetched and schema-valid

## Smoke test

- [ ] Encore adds `https://raw.githubusercontent.com/Hugi-R/bs-mods/main/index.json` and shows all packages
- [ ] PlaylistManager installs SiraUtil 3.4.0 (not BeatMods 3.3.1)
- [ ] Installed build is detected; a newer version offers "update available"
- [ ] Game launches, `Logs/bs.log` clean of the released mod's exceptions
- [ ] Deployed/verified SHA-256 recorded in the task notes
