# bs-mods

Central home for the Beat Saber mods maintained here, plus the shared
development notes and tools that used to live in the separate `bs-moddev`
repository (now merged into this one).

Mods are **git submodules pinned at upstream commits**, with local
1.44.1 work kept as patch files in `patches/` and applied by script.
See [AGENTS.md](AGENTS.md) before letting an agent change anything.

## Start here

| Document | What it covers |
| --- | --- |
| [docs/01-dev-environment.md](docs/01-dev-environment.md) | Containers, .NET SDK, tools, install layout |
| [docs/02-building.md](docs/02-building.md) | `BeatSaberDir`, `net48`, BSMT, Linux build issues |
| [docs/03-references-and-versions.md](docs/03-references-and-versions.md) | Pinning game/mod DLLs, `Refs` trees, version safety |
| [docs/04-deployment.md](docs/04-deployment.md) | `Plugins`/`Libs` layout, backups, local and remote deploys |
| [docs/05-testing-and-logs.md](docs/05-testing-and-logs.md) | Log locations, smoke tests, known fatal signatures |
| [docs/06-manifest-and-versioning.md](docs/06-manifest-and-versioning.md) | `manifest.json`, `gameVersion`, `dependsOn`, version bumps |
| [docs/07-api-compatibility.md](docs/07-api-compatibility.md) | Game-update breakages, decompiling, conditional compilation |
| [docs/08-troubleshooting.md](docs/08-troubleshooting.md) | Symptom → cause → fix table |

Checklists: [build](checklists/build.md), [deploy](checklists/deploy.md),
[post-launch](checklists/post-launch.md).

## Mods

All target game **1.44.1**. The submodule pin is an upstream commit; the
buildable tree is the pin plus its `patches/<Mod>/` files.

| Mod | Upstream | Pinned at | Patch notes |
| --- | --- | --- | --- |
| [MappingExtensions](mod-notes/MappingExtensions.md) | [Kylemc1413/MappingExtensions](https://github.com/Kylemc1413/MappingExtensions) | `origin/master` `1cfda03` | `patches/MappingExtensions/` (1.43 API + 1.44.1 manifest) |
| [PlaylistManager](mod-notes/PlaylistManager.md) | [rithik-b/PlaylistManager](https://github.com/rithik-b/PlaylistManager) | `origin/master` `7df198c` | `patches/PlaylistManager/` (1.44.1 port, BSML 1.14, SiraUtil ^3.4.0) |
| [BeatSaverVoting](mod-notes/BeatSaverVoting.md) | [Top-Cat/BeatSaverVoting](https://github.com/Top-Cat/BeatSaverVoting) | `origin/master` `5616be4` | `patches/BeatSaverVoting/` (1.44.1) |

Per-mod details (dependencies, gotchas, output paths) live in `mod-notes/`.

## Quick start

```bash
# 1. Clone with submodules, then apply the local patches on top of the pins.
git clone --recurse-submodules <bs-mods-url> bs-mods
cd bs-mods
./scripts/apply-patches.sh

# 2. Collect a reference tree from the exact 1.44.1 install to build against.
./scripts/collect-refs.sh "/path/to/1.44.1 install" Refs

# 3. Build (never copies into the game; deploy is a separate step).
./scripts/build.sh all          # or: ./scripts/build.sh PlaylistManager
```

On an immutable Linux host, run step 3 inside the dev container instead
of installing the SDK on the host. The repository ships an Ubuntu 26.04
[Dockerfile](Dockerfile) (Docker or Podman):

```bash
podman build \
  --build-arg USER_UID="$(id -u)" \
  --build-arg USER_GID="$(id -g)" \
  -t bs-mods .

podman run --rm --userns=keep-id --security-opt label=disable \
  -v "$PWD":/workspace/bs-mods:z \
  -w /workspace/bs-mods \
  bs-mods ./scripts/build.sh all
```

See [docs/01-dev-environment.md](docs/01-dev-environment.md) for
Podman/SELinux notes. Deploy with `./scripts/deploy.sh <dll> <user@host>
"<remote game dir>" [subdir]` (backup + SHA-256 check).

## Repository layout

```text
bs-mods/
├── README.md, AGENTS.md, mod-list.md
├── Dockerfile, docs/, checklists/, templates/   # from bs-moddev
├── scripts/           # collect-refs, deploy, apply/refresh-patches, build
├── mods/              # git submodules (pinned, see table above)
├── patches/           # superproject-owned patches applied on top of pins
├── mod-notes/         # per-mod notes (kept out of the submodules)
└── Refs/              # gitignored reference tree (not committed)
```

## Bumping a mod

1. Move the submodule pin: `cd mods/<Mod> && git fetch && git checkout <new upstream SHA>`,
   then `git add mods/<Mod>` in the superproject.
2. `./scripts/apply-patches.sh <Mod>` — fix any patch conflicts in the
   submodule working tree.
3. `./scripts/refresh-patches.sh <Mod> <patch-file> --force` to regenerate
   the patch file(s) from the fixed tree, and update `patches/<Mod>/README.md`.
4. `./scripts/build.sh <Mod>`, then smoke-test before deploying.

## Scope

- BSIPA-based Beat Saber PC mods; `net48` / C# projects built with the
  .NET SDK and BeatSaberModdingTools.
- BSML, SiraUtil, SongCore, BeatSaberPlaylistsLib, BeatSaverSharp.
- PC installs, BSManager instances, and ARM/Steam Frame style installs.
- Linux hosts, including immutable distributions.

Not covered: Quest/native modding, asset creation, gameplay design.

## Contributing

Keep additions generic and reusable. Mod-specific detail goes in
`mod-notes/<Mod>.md`; upstream changes belong in the upstream repo, with
this repo carrying only the pin bump and any regenerated patches.
