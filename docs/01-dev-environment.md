# 01 — Development environment

Goal: build `net48` Beat Saber mods reliably, including on Linux hosts where installing the .NET
SDK system-wide is undesirable (immutable distros such as SteamOS, Bazzite, Silverblue).

## What you need

| Tool | Why |
| --- | --- |
| .NET SDK (10.0 LTS recommended; 8.0/9.0 also work) | Builds the `net48` project with MSBuild |
| Git | Source control |
| `unzip` / `curl` | Install SDK, unpack releases |
| `ssh` / `scp` | Deploy to a headset or second machine |
| `sshpass` (optional) | Password-based SSH for scripted deploys |
| Mono utilities (optional) | `monodis` to inspect assembly versions |

You do **not** need Unity, a headset, or a Windows machine to compile a mod. You do need the
managed DLLs from a real install (see [03-references-and-versions.md](03-references-and-versions.md)).

## Dev container

On SteamOS/Bazzite/Silverblue (and anywhere else you do not want a system-wide SDK), use the
[Dockerfile](../Dockerfile) in this repository. It is based on Ubuntu 26.04 and provides:

- .NET SDK 10.0 (Ubuntu's LTS package)
- `git`, `curl`, `unzip`, `zip`, `jq`, `file`
- `openssh-client` and `sshpass` for [remote deployment](04-deployment.md)
- `mono-devel`, which includes `monodis` for [assembly inspection](03-references-and-versions.md)
- an unprivileged `dev` user with a configurable UID/GID

Game and mod DLLs are **not** baked into the image. Mount a real install or a collected `Refs/`
tree and pass `BeatSaberDir` exactly as you would outside the container.

### Build the image

Match your host UID/GID so the container can write to bind-mounted source trees:

```bash
docker build \
  --build-arg USER_UID="$(id -u)" \
  --build-arg USER_GID="$(id -g)" \
  -t bs-mods .
```

Podman uses the same command:

```bash
podman build \
  --build-arg USER_UID="$(id -u)" \
  --build-arg USER_GID="$(id -g)" \
  -t bs-mods .
```

The base image is pinned to `ubuntu:26.04`; rebuild after pulling Dockerfile changes. The
container does not need to run as root, and `dotnet --info` is run during the image build so a
broken SDK fails the build early.

### Open a development shell

From the mod repository, mount its source and a reference tree. Keep the source on the host; do not
copy it into the image. (The image is built once from this repository, as shown above.)

```bash
docker run --rm -it \
  -v "$PWD":/workspace/MyMod \
  -v "/path/to/Refs":/workspace/Refs \
  -w /workspace/MyMod \
  bs-mods bash
```

On rootless Podman, add `--userns=keep-id` so the container's `dev` user maps to your host UID:

```bash
podman run --rm -it --userns=keep-id \
  --security-opt label=disable \
  -v "$PWD":/workspace/MyMod \
  -v "/path/to/Refs":/workspace/Refs \
  -w /workspace/MyMod \
  bs-mods bash
```

Notes:

- On SELinux hosts, either add `:z`/`:Z` to bind mounts or use `--security-opt label=disable`.
  `:Z` relabels the host directory; use `label=disable` for shared drives where relabelling is
  undesirable.
- You can mount a real install instead of `Refs/`:
  `-v "/path/to/Beat Saber":/workspace/BeatSaber` and
  `-p:BeatSaberDir=/workspace/BeatSaber`.
- Quote paths with spaces. BSManager instance names often end in `1.44.1 ARM`.

### Run a build in one shot

```bash
docker run --rm \
  -v "$PWD":/workspace/MyMod \
  -v "/path/to/Refs":/workspace/Refs \
  -w /workspace/MyMod \
  bs-mods \
  dotnet build MyMod.sln -c Release \
    -p:BeatSaberDir=/workspace/Refs \
    -p:DisableCopyToGame=True
```

Add `--userns=keep-id --security-opt label=disable` after `run` when using rootless Podman.
The image contains no game files, so a build without a mounted install or `Refs/` fails at
reference resolution; that is expected.

### Distrobox alternative

If you already use distrobox, create an Ubuntu 26.04 container with the same package set:

```bash
distrobox create --name bs-mods --image ubuntu:26.04
distrobox enter bs-mods
sudo apt-get update
sudo apt-get install -y \
  ca-certificates dotnet-sdk-10.0 curl file git unzip zip jq libicu-dev \
  openssh-client sshpass mono-devel
dotnet --info
```

Distrobox bind-mounts your home and common mounts automatically. For a source tree on a
non-standard mount, pass `--additional-mount` when creating the container.

## Beat Saber install layouts

Paths vary by launcher. Always resolve the install before building.

| Layout | Typical path |
| --- | --- |
| Steam (Linux/Proton) | `.../steamapps/common/Beat Saber` |
| BSManager (per version) | `~/BSManager/BSInstances/<version>` |
| BSManager on Steam Frame | `/home/steamos/.local/share/BSManager/BSInstances/<version>` |
| Custom | anywhere; must contain `Beat Saber.exe` and `Beat Saber_Data/` |

A usable install contains at least:

```text
Beat Saber/
├── Beat Saber.exe
├── Beat Saber_Data/
│   └── Managed/          # game assemblies
├── Libs/                  # shared mod libraries
├── Plugins/               # installed mods
└── Logs/                  # bs.log after launch
```

`Libs/` and `Plugins/` may be missing in a fresh install until BSIPA and dependencies are installed.

## Version manager and multiple installs

Keep one install per game version. Do not build against a mix of versions: a DLL compiled against
1.44.1 can fail at runtime on 1.40.8 with `MissingMethodException` even when the source “looks”
compatible. Point `BeatSaberDir` at exactly one install per build.

## Headset-less testing

You can launch the game on a desktop without a headset. SteamVR/OpenXR will complain, and the
game may render poorly, but plugin initialization and logs still work. This is usually enough to
catch load-time and dependency errors.

For real gameplay checks, deploy to the headset (see [04-deployment.md](04-deployment.md)).

## ARM / Steam Frame notes

Steam Frame is `aarch64`. Use a matching install (for example BSManager's `1.44.1 ARM`) and ARM
builds of BSIPA/Proton. Mixing x86-64 plugin DLLs into an ARM install fails at load time with a
bad-image or architecture error. Record the install path with spaces carefully and quote it
everywhere.

The dev container follows the host architecture: on an `aarch64` host it is `arm64`. Point it at an
ARM install or ARM `Refs/` tree, and do not reuse an x86-64 reference tree from a desktop.

## Reproducibility checklist

- [ ] Container image built from this repo's [Dockerfile](../Dockerfile) (or SDK version printed
      with `dotnet --info` on a non-containerised setup)
- [ ] Target install version recorded
- [ ] Reference tree collected and hashed (see docs 03)
- [ ] Build runs with `DisableCopyToGame=True`
- [ ] No secrets in the repo
