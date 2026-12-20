# PlaylistManager — mod notes

Shared rules live in the root `AGENTS.md` (from `bs-moddev`). This file is
kept here, not inside the submodule, so it does not become patch noise.

- Upstream: `https://github.com/rithik-b/PlaylistManager`, pinned at
  `origin/master` `7df198c`; all 1.44.1 work is in
  `patches/PlaylistManager/001-1.44.1.patch` (captured from a dirty
  working tree, see that patch's README).
- Game target: **1.44.1**. `net48` / C# 9, nullable off.
  Output: `bin/Release/net48/PlaylistManager.dll`.
- Dependencies: BSIPA ^4.3.0, SongCore ^3.16.0, BSML ^1.14.0,
  SiraUtil ^3.4.0, BeatSaberPlaylistsLib ^1.7.0, BeatSaverSharp ^3.4.5.
- Gotchas (from the 1.44.1 patch):
  - BSML 1.14 removed the synchronous `Utilities.FindSpriteInAssembly` /
    `LoadSpriteRaw`. The patch keeps local copies in
    `PlaylistManager/Utilities/SpriteUtils.cs`.
  - Platform user lookup moved to `OculusStudios.Platform.Core.IPlatform`
    (`user.displayName`); the old async `IPlatformUserModel` is gone.
  - SongCore save-data lookup is now
    `Loader.CustomLevelLoader._loadedBeatmapSaveData`.
  - `PlaylistManager/Directory.Build.targets` makes the game's Managed
    assemblies win over .NET Framework reference assemblies on Linux.
- The upstream repo ships `img/` (~329 MB of GIFs); submodule clones are
  heavy. Do not strip files from the submodule.
