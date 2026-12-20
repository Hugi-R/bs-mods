# BeatSaverVoting patches

Base (upstream pin): `Top-Cat/BeatSaverVoting` `origin/master` @ `5616be4`
(the maintained fork; the original is `Kylemc1413/BeatSaverVoting`).

| Patch | Provenance |
|---|---|
| `001-1.44.1.patch` | Local commit `b8a9799` "Update for 1.44.1" (Hugo, 2026-12-06) — `Directory.Build.targets` for Linux, `Microsoft.NETFramework.ReferenceAssemblies.net472`, Windows-only `PostBuildEvent` copy, manifest 2.4.7 → 2.4.8 / 1.41.1 → 1.44.1. |

Note: `dependsOn` minimums in the manifest are still 1.41.1-era values
(BSIPA ^4.2.0, BSML ^1.12.0, SongCore ^3.13.0). Leave them until tested;
do not bump silently.

Apply with `scripts/apply-patches.sh`. Regenerate after a submodule bump
with `scripts/refresh-patches.sh`.
