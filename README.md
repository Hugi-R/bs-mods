# bs-mods
*I got tired of waiting for mods to be updated*

Add this custom source to Encore
```
https://raw.githubusercontent.com/Hugi-R/bs-mods/main/index.json
```

Central home for the Beat Saber PC mods maintained here, plus the shared
development notes and tools. Do not expect new features.

Mods are **git submodules pinned at upstream commits**, with local
work kept as patch files in `mods/<Mod>/patches/` and applied by script.

## Mods

Current game version target is **1.44.1**.

The submodule pin is an upstream commit; the
buildable tree is the pin plus its `mods/<Mod>/patches/` files.

| Mod | Upstream | Pinned at | Patch notes |
| --- | --- | --- | --- |
| [MappingExtensions](mods/MappingExtensions/README.md) | [Kylemc1413/MappingExtensions](https://github.com/Kylemc1413/MappingExtensions) | `origin/master` `1cfda03` | `mods/MappingExtensions/patches/` (1.43 API + 1.44.1 manifest) |
| [PlaylistManager](mods/PlaylistManager/README.md) | [rithik-b/PlaylistManager](https://github.com/rithik-b/PlaylistManager) | `origin/master` `7df198c` | `mods/PlaylistManager/patches/` (1.44.1 port, BSML 1.14, SiraUtil ^3.4.0) |
| [BeatSaverVoting](mods/BeatSaverVoting/README.md) | [Top-Cat/BeatSaverVoting](https://github.com/Top-Cat/BeatSaverVoting) | `origin/master` `5616be4` | `mods/BeatSaverVoting/patches/` (1.44.1) |

Per-mod details (dependencies, gotchas, output paths, patch provenance)
live in `mods/<Mod>/README.md`.

## Quick start

*Build scripts are only provided for Linux*

```bash
# 1. Clone with submodules, then apply the local patches on top of the pins.
git clone --recurse-submodules <bs-mods-url> bs-mods
cd bs-mods
./scripts/apply-patches.sh

# 2. Collect a reference tree from the exact 1.44.1 install to build against.
#    (Game assemblies are not downloadable; the mod/lib DLLs can alternatively
#    be fetched from the pinned sources in refs-manifest.json with
#    ./scripts/fetch-refs.sh — see docs/03-references-and-versions.md.)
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
├── Dockerfile, docs/, checklists/, templates/
├── scripts/           # collect-refs, deploy, apply/refresh-patches, build, smoke-test
├── mods/<Mod>/        # per-mod wrapper (superproject-owned):
│   │                   #   README.md (notes + patch provenance),
│   │                   #   patches/ (applied on top of the pin),
│   │                   #   upstream/ (git submodule, pinned)
└── Refs/              # gitignored reference tree (not committed)
```

## Docs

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
| [docs/09-releases.md](docs/09-releases.md) | Releases: Encore custom repo, GitHub Releases + `index.json` |

Checklists: [build](checklists/build.md), [deploy](checklists/deploy.md),
[post-launch](checklists/post-launch.md), [release](checklists/release.md).

[mod-list.md](mod-list.md): A list of mod repos, discovered while working on this project.

## Scope

BSIPA-based Beat Saber PC mods. Targeting Linux and Steam Frame.

Out of scope: Quest, Windows, adding new features to the mods.

## Contributing

- Issues: welcome.
- PR: open an issue first.

## AI disclosure

The entirety of this repo was made by and for AI agents, with minimal human edit. This is by design, I just want my mods to work on my device.

Currently using: Opencode, with Muse Glimmer 1.5 running localy on llama.cpp.
