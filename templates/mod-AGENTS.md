# AGENTS.md — <Mod Name>

Mod-specific instructions for AI/coding agents. Keep the shared background in the
root `AGENTS.md` of this repository and only record what is unique to this mod.

## Project facts

- Game version target: `<e.g. 1.44.1>` (single-version unless stated otherwise)
- Framework / language: `net48` / C# `<e.g. 9>`
- Build tool: BSIPA + BeatSaberModdingTools
- Key dependencies:
  - `SiraUtil` `>= <version>`
  - `BeatSaberMarkupLanguage` `>= <version>`
  - `<other>` `>= <version>`
- Deploy target: `<local path or SSH alias + instance path>`

## Build

```bash
# Build the image once from this repository:
#   docker build --build-arg USER_UID="$(id -u)" --build-arg USER_GID="$(id -g)" -t bs-mods .

docker run --rm \
  -v "$PWD":/workspace/<ModName> \
  -v "/path/to/Refs":/workspace/Refs \
  -w /workspace/<ModName> \
  bs-mods \
  dotnet build <ModName>.sln -c Release \
    -p:BeatSaberDir=/workspace/Refs \
    -p:DisableCopyToGame=True
```

## Deploy

```bash
./scripts/deploy.sh \
  bin/Release/net48/<ModName>.dll \
  "<user>@<host>" \
  "<remote instance path>" \
  Plugins
```

## Rules

- Do not change `manifest.json` `gameVersion` without explicit approval.
- Raise dependency minimums when you compile against newer APIs.
- Do not copy build output into a game install as part of a build.
- Back up and hash-verify every deployment.
- Do not commit secrets, logs, or local paths.
- Do not remove uncommitted user changes.

## Known project-specific gotchas

- `<e.g. BSML 1.14 removed synchronous sprite helpers; SpriteUtils is local>`
- `<e.g. this mod requires BeatSaberPlaylistsLib on the target install>`
- `<e.g. UI must be re-tested on Unity 6>`

## Verification

- [ ] Clean build (0 errors)
- [ ] Deployed DLL hash recorded
- [ ] Main menu loads, log clean
- [ ] Primary feature exercised
