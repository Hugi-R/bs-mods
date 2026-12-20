# 04 — Deployment

A build succeeding only proves it compiles. Deployment is the step that touches a real install, so
it must be reversible and verifiable.

## Where files go

| Output | Destination | Notes |
| --- | --- | --- |
| Your mod DLL | `<game>/Plugins/` | One DLL per plugin |
| Libraries your mod owns | `<game>/Libs/` | Usually installed by a mod manager, not shipped |
| `manifest.json` / zip | Mod manager or release | Not loaded directly from the game folder |

Never overwrite `Beat Saber_Data/Managed` unless you are intentionally patching the game (you
should not be).

Dependencies such as BSML, SiraUtil, SongCore, and BeatSaberPlaylistsLib belong to the user's
install. Deploy them only when you are explicitly repairing a known-missing dependency, and say so.

## Local deployment

```bash
GAME="/path/to/Beat Saber"
DLL="bin/Release/net48/MyMod.dll"
STAMP="$(date +%Y%m%d-%H%M%S)"

test -f "$GAME/Plugins/MyMod.dll" && \
  cp -p "$GAME/Plugins/MyMod.dll" "$GAME/Plugins/MyMod.dll.bak-$STAMP"

cp -p "$DLL" "$GAME/Plugins/MyMod.dll"

sha256sum "$DLL" "$GAME/Plugins/MyMod.dll"
```

The two hashes must match.

## Remote deployment (SSH)

Keep credentials out of the repo. Use an SSH config alias, an agent key, or environment variables:

```bash
export SSH_USER=steamos
export SSH_HOST=frame          # or an alias from ~/.ssh/config
export SSH_PASS=...            # optional; only when key auth is unavailable
```

Prefer key-based auth. If a password is unavoidable, `sshpass -e` (password from the environment)
keeps it out of `ps` output and shell history. Do not commit a credentials file.

The helper script handles backup and verification:

```bash
./scripts/deploy.sh \
  bin/Release/net48/MyMod.dll \
  "$SSH_USER@$SSH_HOST" \
  "/home/steamos/.local/share/BSManager/BSInstances/1.44.1 ARM" \
  Plugins
```

Steps it performs:

1. Compute the local SHA-256.
2. If the remote file exists, copy it to `<name>.bak-<timestamp>`.
3. Copy the new DLL.
4. Compute the remote SHA-256 and compare.
5. Report success/failure.

Quote remote paths containing spaces. A BSManager instance path often has a space before the
architecture suffix.

## Versioned backups

Use a timestamp so multiple deploys do not clobber one another:

```text
MyMod.dll.bak-20261206-141500
```

Keep at least the previous known-good build. If the game fails to start, restore it:

```bash
cp -p "MyMod.dll.bak-20261206-141500" MyMod.dll
```

## Verifying the right file loaded

- Compare SHA-256 local vs deployed.
- Check the log start time and that the plugin version matches the new one.
- Confirm the file timestamp in `Plugins/`.
- If the mod appears unchanged, the game may not have restarted; BSIPA loads plugins at startup.

## Do not deploy

- A Debug build unless you need the `.pdb`.
- Build output for the wrong architecture (x86-64 into an ARM install).
- A DLL compiled against dependency versions the target does not have.
- More than one plugin DLL with the same assembly name.

## Release zips

BSMT produces `MyMod-<version>-bs<gameVersion>-<hash>.zip` from `manifest.json`. Treat the zip as
the unit of release; keep the DLL and hash alongside it in your notes so a deployed file can be
traced back to a build.

## Post-deploy

1. Fully close and relaunch Beat Saber (not just reload the level).
2. Open `Logs/bs.log` and check for exceptions from your mod.
3. Run the smoke test in [05-testing-and-logs.md](05-testing-and-logs.md).
4. Record the deployed SHA-256 in the task/changelog.
