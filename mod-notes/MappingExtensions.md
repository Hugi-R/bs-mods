# MappingExtensions — mod notes

Shared rules live in the root `AGENTS.md` (from `bs-moddev`). This file is
kept here, not inside the submodule, so it does not become patch noise.

- Upstream: `https://github.com/Kylemc1413/MappingExtensions`, pinned at
  `origin/master` `1cfda03`; local 1.44.1 work is in `patches/MappingExtensions/`.
- Game target: **1.44.1**. `net472` / C# `latest`, nullable enabled,
  `TreatWarningsAsErrors=true` — keep builds warning-clean.
- Build: SDK-style, BSMT 2.0.0-beta7. No `../Refs` fallback:
  always pass `-p:BeatSaberDir`. Output: `bin/Release/net472/MappingExtensions.dll`
  (under `mods/MappingExtensions/MappingExtensions/`).
- Dependencies: BSIPA ^4.3.7, SongCore ^3.16.0, BS Utils ^1.14.3.
- Gotcha: `FrameworkPathOverride=$(BeatSaberDir)\Beat Saber_Data\Managed`
  is set in the csproj; do not add a `Directory.Build.targets` without
  checking it does not conflict with that.
