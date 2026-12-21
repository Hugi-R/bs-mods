# MappingExtensions

Superproject-owned notes for this mod, kept here (outside `upstream/`) so
they do not become patch noise. Shared rules live in the root `AGENTS.md`.

- Upstream: `https://github.com/Kylemc1413/MappingExtensions`, pinned at
  `origin/master` `1cfda03`; local 1.44.1 work is in `patches/`.
- Game target: **1.44.1**. `net472` / C# `latest`, nullable enabled,
  `TreatWarningsAsErrors=true` — keep builds warning-clean.
- Build: SDK-style, BSMT 2.0.0-beta7. No `../Refs` fallback:
  always pass `-p:BeatSaberDir`. Output:
  `upstream/MappingExtensions/bin/Release/net472/MappingExtensions.dll`.
- Dependencies: BSIPA ^4.3.7, SongCore ^3.16.0, BS Utils ^1.14.3.
- Gotcha: `FrameworkPathOverride=$(BeatSaberDir)\Beat Saber_Data\Managed`
  is set in the csproj; do not add a `Directory.Build.targets` without
  checking it does not conflict with that.

## Patches

Base (upstream pin): `Kylemc1413/MappingExtensions` `origin/master` @ `1cfda03`.

| Patch | Provenance |
|---|---|
| `patches/001-1.43-api.patch` | Local commit `3da1780` "Update to 1.43" (AmeliaGL0w0, 2026-05-03) — Harmony patch API adjustments. |
| `patches/002-manifest-1.44.1.patch` | Local commit `6f1bd9a` "Update manifest for Beat Saber 1.44.1" (Hugo, 2026-12-06) — `gameVersion` 1.43 → 1.44.1, version 1.7.7. |

Apply with `scripts/apply-patches.sh`. Regenerate after a submodule bump
with `scripts/refresh-patches.sh`.
