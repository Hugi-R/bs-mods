# PlaylistManager

Superproject-owned notes for this mod, kept here (outside `upstream/`) so
they do not become patch noise. Shared rules live in the root `AGENTS.md`.

- Upstream: `https://github.com/rithik-b/PlaylistManager`, pinned at
  `origin/master` `7df198c`; all 1.44.1 work is in
  `patches/001-1.44.1.patch` (captured from a dirty working tree, see the
  provenance below).
- Game target: **1.44.1**. `net48` / C# 9, nullable off.
  Output: `upstream/PlaylistManager/bin/Release/net48/PlaylistManager.dll`.
- Dependencies (bumped 2026-12-21 to the versions installed on the
  Steam Frame 1.44.1 ARM instance): BSIPA ^4.3.7, SongCore ^3.16.0,
  BSML ^1.14.1, SiraUtil ^3.4.0, BeatSaberPlaylistsLib ^1.7.2,
  BeatSaverSharp ^3.4.5.
- Gotchas (from the 1.44.1 patch):
  - BSML 1.14 removed the synchronous `Utilities.FindSpriteInAssembly` /
    `LoadSpriteRaw`. The patch keeps local copies in
    `upstream/PlaylistManager/Utilities/SpriteUtils.cs`.
  - Platform user lookup moved to `OculusStudios.Platform.Core.IPlatform`
    (`user.displayName`); the old async `IPlatformUserModel` is gone.
  - SongCore save-data lookup is now
    `Loader.CustomLevelLoader._loadedBeatmapSaveData`.
  - `upstream/PlaylistManager/Directory.Build.targets` makes the game's
    Managed assemblies win over .NET Framework reference assemblies on
    Linux.
- The upstream repo ships `img/` (~329 MB of GIFs); submodule clones are
  heavy. Do not strip files from the submodule.

## Patches

Base (upstream pin): `rithik-b/PlaylistManager` `origin/master` @ `7df198c`.

| Patch | Provenance |
|---|---|
| `patches/001-1.44.1.patch` | Uncommitted working-tree changes in `upstream/` captured 2026-12-20 (11 modified files + 2 new files). Ports the mod to Beat Saber 1.44.1: `OculusStudios.Platform.Core` instead of `PlatformUserModel`, SongCore `Loader.CustomLevelLoader` instead of `Collections.GetLoadedSaveData`, BSML 1.14 local `Utilities/SpriteUtils.cs` (sync sprite helpers removed from BSML), `Directory.Build.targets` for Linux game-assembly priority, manifest 1.7.3 → 1.8.0 / 1.37.4 → 1.44.1, SiraUtil ^3.4.0. |

This patch was captured with `git diff HEAD` plus `git diff --no-index`
for the two untracked files; the submodule was not modified to do so.

Apply with `scripts/apply-patches.sh`. Regenerate after a submodule bump
with `scripts/refresh-patches.sh`.
