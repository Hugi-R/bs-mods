# PlaylistManager patches

Base (upstream pin): `rithik-b/PlaylistManager` `origin/master` @ `7df198c`.

| Patch | Provenance |
|---|---|
| `001-1.44.1.patch` | Uncommitted working-tree changes in `../PlaylistManager` captured 2026-12-20 (11 modified files + 2 new files). Ports the mod to Beat Saber 1.44.1: `OculusStudios.Platform.Core` instead of `PlatformUserModel`, SongCore `Loader.CustomLevelLoader` instead of `Collections.GetLoadedSaveData`, BSML 1.14 local `Utilities/SpriteUtils.cs` (sync sprite helpers removed from BSML), `Directory.Build.targets` for Linux game-assembly priority, manifest 1.7.3 → 1.8.0 / 1.37.4 → 1.44.1, SiraUtil ^3.4.0. |

This patch was captured with `git diff HEAD` plus `git diff --no-index`
for the two untracked files; the sibling repo was not modified to do so.

Apply with `scripts/apply-patches.sh`. Regenerate after a submodule bump
with `scripts/refresh-patches.sh`.
