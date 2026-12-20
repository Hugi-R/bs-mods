# BeatSaverVoting — mod notes

Shared rules live in the root `AGENTS.md` (from `bs-moddev`). This file is
kept here, not inside the submodule, so it does not become patch noise.

- Upstream: `https://github.com/Top-Cat/BeatSaverVoting` (maintained fork;
  original `Kylemc1413/BeatSaverVoting`), pinned at `origin/master`
  `5616be4`; 1.44.1 work is in `patches/BeatSaverVoting/001-1.44.1.patch`.
- Game target: **1.44.1**, version 2.4.8. `v4.7.2` / C# 9.
  Output: `bin/Release/BeatSaverVoting.dll` (no TFM subfolder).
- Project style: **old-style (non-SDK)** csproj, no BSMT Tasks, Publicizer
  0.4.1, `Microsoft.NETFramework.ReferenceAssemblies.net472`. Verify it
  builds under the .NET 10 SDK / Linux container before assuming a
  `build.sh` pass proves anything.
- Dependencies: as declared in the manifest, but the minimums are
  1.41.1-era (BSIPA ^4.2.0, BSML ^1.12.0, BS Utils ^1.11.0,
  SongCore ^3.13.0). Do not bump them silently — separate patch only.
- `BeatSaverVoting/Directory.Build.targets` (from the 1.44.1 patch) makes
  the game's Managed assemblies win on Linux. The `PostBuildEvent` copy
  into `Plugins` is Windows-only; `DisableCopyToGame` does not apply to
  this project the same way as BSMT ones.
