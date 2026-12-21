# BeatSaverVoting

Superproject-owned notes for this mod, kept here (outside `upstream/`) so
they do not become patch noise. Shared rules live in the root `AGENTS.md`.

- Upstream: `https://github.com/Top-Cat/BeatSaverVoting` (maintained fork;
  original `Kylemc1413/BeatSaverVoting`), pinned at `origin/master`
  `5616be4`; 1.44.1 work is in `patches/001-1.44.1.patch`.
- Game target: **1.44.1**, version 2.4.8. `v4.7.2` / C# 9.
  Output: `upstream/BeatSaverVoting/bin/Release/BeatSaverVoting.dll`
  (no TFM subfolder).
- Project style: **old-style (non-SDK)** csproj, no BSMT Tasks, Publicizer
  0.4.1, `Microsoft.NETFramework.ReferenceAssemblies.net472`. Verify it
  builds under the .NET 10 SDK / Linux container before assuming a
  `build.sh` pass proves anything.
- Dependencies: as declared in the manifest, but the minimums are
  1.41.1-era (BSIPA ^4.2.0, BSML ^1.12.0, BS Utils ^1.11.0,
  SongCore ^3.13.0). Do not bump them silently — separate patch only.
- `upstream/BeatSaverVoting/Directory.Build.targets` (from the 1.44.1 patch)
  makes the game's Managed assemblies win on Linux. The `PostBuildEvent`
  copy into `Plugins` is Windows-only; `DisableCopyToGame` does not apply to
  this project the same way as BSMT ones.

## Patches

Base (upstream pin): `Top-Cat/BeatSaverVoting` `origin/master` @ `5616be4`
(the maintained fork; the original is `Kylemc1413/BeatSaverVoting`).

| Patch | Provenance |
|---|---|
| `patches/001-1.44.1.patch` | Local commit `b8a9799` "Update for 1.44.1" (Hugo, 2026-12-06) — `Directory.Build.targets` for Linux, `Microsoft.NETFramework.ReferenceAssemblies.net472`, Windows-only `PostBuildEvent` copy, manifest 2.4.7 → 2.4.8 / 1.41.1 → 1.44.1. |

Note: `dependsOn` minimums in the manifest are still 1.41.1-era values
(BSIPA ^4.2.0, BSML ^1.12.0, SongCore ^3.13.0). Leave them until tested;
do not bump silently.

Apply with `scripts/apply-patches.sh`. Regenerate after a submodule bump
with `scripts/refresh-patches.sh`.
