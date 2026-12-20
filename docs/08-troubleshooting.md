# 08 — Troubleshooting

Symptom → likely cause → fix. Start with the log: `<instance>/Logs/bs.log`.

## Build time

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `MSB3644`: reference assemblies for `.NETFramework,Version=v4.8` not found | No `net48` targeting pack on Linux | Point at game `Managed/` or add `Microsoft.NETFramework.ReferenceAssemblies` |
| `CS0012`: type is defined in an assembly that is not referenced | Microsoft reference assemblies shadow game/Mono assemblies | Add `templates/Directory.Build.targets` |
| `Queue<T>`, `Math.Clamp`, or `Span` behave oddly | Same as above | Same as above |
| `CS0246` for a Unity/game type | Missing `Reference`/`HintPath` | Add the exact DLL from `Managed/` |
| `Publicize` target fails | Publicizer package missing or version drift | Add/pin `BepInEx.AssemblyPublicizer.MSBuild` |
| Build writes into the game | `DisableCopyToGame` not set | `-p:DisableCopyToGame=True` |
| `BeatSaberDir` ignored | Stale `Refs/` or property set in `.props` wins | Pass `-p:BeatSaberDir=...` explicitly on the command line |
| Restore fails in container | No network / wrong NuGet source | Check container network and NuGet config |

## Load time

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Mod not listed / not loaded | `gameVersion` or `id` mismatch, invalid JSON | Validate `manifest.json`, match target version |
| `Could not load file or assembly 'X'` | Dependency missing from `Libs/`/`Plugins/` | Install it, or add to `dependsOn` |
| `MissingMethodException` | Compiled against a newer dependency than installed | Raise installed dependency to the manifest minimum |
| `TypeLoadException` | Dependency/ABI mismatch | Same as above; check architecture too |
| `TypeLoadException` for `BeatSaverVoting.UI.VotingUI:_userModel` / `IPlatformUserModel` | BeatSaverVoting ≤ 2.4.6 references the removed `PlatformUserModel.dll` type | Use BeatSaverVoting 2.4.8+, which uses `OculusStudios.Platform.Core.IPlatform` |
| `TypeAnalyzerException` + black menu | A patch/attribute type failed to analyze, usually SiraUtil too old | Update SiraUtil to `>= 3.4.0` |
| Bad image / wrong format | WRONG CPU architecture DLL | Use the ARM build on ARM installs |

## Runtime / UI

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Black screen instead of main menu | Plugin load/patch failure (see log above menu lines) | Fix the first exception, usually a dependency version |
| Missing folder/button icons | `Texture2D(0, 0)` rejected on Unity 6 | Use a `2x2` texture before `LoadImage` |
| Blank UI / null on open | Wrong embedded resource path or BSML file name | Match `<RootNamespace>.<path>` |
| UI works, feature throws `NullReferenceException` | Uninitialized DI field or missing resource | Check constructor injection and null guards |
| Mod works first launch, fails after restart | State/cache written by the mod | Clear mod data; reproduce from clean state |
| Icons/text invisible on Unity 6 | Rendering/material changes | Re-test UI on target build, update BSML usage |

## Known harmless log errors

| Symptom | Cause | Action |
| --- | --- | --- |
| `LeaderboardCore` logs `PanelView_SetIsLoaded::TargetMethod()` → `NullReferenceException`, then `Error applying Harmony patches` | LeaderboardCore 1.7.0 (built for 1.37.4, uploaded Sep 2024) still targets `ScoreSaber.UI.Leaderboard.PanelView`. ScoreSaber 3.4.x moved that type to `ScoreSaber.Features.Leaderboards.UI.PanelView`, so `Assembly.GetType(...)` returns null. `PatchAll` aborts, so LeaderboardCore's legacy `IsLoadedChanged`, `ScoreUploaded`, and `ViewActivated` hooks never apply. | **Ignore.** ScoreSaber 3.4 drives its panel through LeaderboardCore's base view-controller classes, not those legacy hooks; leaderboards and score uploads work on 1.44.1. Re-check when LeaderboardCore ships a build targeting the new namespace. |

## Deployment

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Game behaves as if old DLL is still loaded | Not restarted / wrong `Plugins` folder | Fully quit and relaunch; verify path and hash |
| Deploy “succeeds” but file unchanged | Remote path has spaces and was split | Quote the remote path |
| Hash mismatch after copy | Partial transfer or wrong file | Re-copy, compare `sha256sum` |
| Two copies of the plugin | Duplicate DLL under another name | Remove the duplicate |

## Environment

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `dotnet` not found in the dev container | Image was not built from this repo's Dockerfile, or `PATH` was overridden | Rebuild the image; `dotnet --info` should run during the build. See [01-dev-environment.md](01-dev-environment.md) |
| Permission denied writing to a bind-mounted source tree | Container UID/GID does not match the host user, or SELinux denied the mount | Build with `--build-arg USER_UID=$(id -u) --build-arg USER_GID=$(id -g)`, run rootless Podman with `--userns=keep-id`, and use `:z`/`:Z` or `--security-opt label=disable` |
| Permission denied writing to install | Install owned by another user (SteamOS) | Deploy over SSH as the owner |
| `/tmp` reference tree vanished | Reboot cleaned `/tmp` | Re-collect refs; keep them under the repo or an archive |

## First-response procedure

1. Reproduce and capture `bs.log`.
2. Find the **first** exception, not the last cascade.
3. Compare installed dependency versions to `manifest.json`.
4. Verify the deployed hash and architecture.
5. Try with other mods disabled.
6. Only then change code.
