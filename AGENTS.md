# AGENTS.md

Instructions for AI and coding agents working on Beat Saber mods that use these notes.

Keep this file generic. Put mod-specific instructions in that mod's own `README.md`.

## Agent-human interaction

- When the human ask to write a plan, write it to `plans/`, it's an uncommited work folder for drafts and notes.

## Scope

- PC Beat Saber mods built with BSIPA and BeatSaberModdingTools (BSMT).
- `net48` / C# 9 projects compiled on Linux or Windows.
- BSML, SiraUtil, SongCore, BeatSaberPlaylistsLib, BeatSaverSharp.
- Steam/BSManager installs, including ARM/Steam Frame installs.
- Linux hosts, including immutable distributions that need the repository dev container for the SDK.

Out of scope: Quest/native modding, asset creation, gameplay design.

## Ground rules

1. **Target one exact game version unless the user explicitly asks for multi-version support.**
   Compile against the DLLs from the target install, not “latest from BeatMods”.
2. **Never invent APIs.** If a type or member is not visible in the reference assemblies, verify it
   with a decompiler or reflection before using it.
3. **Do not copy build output into the game by default.** Build with
   `-p:DisableCopyToGame=True`. Deployment is a separate, explicit step.
4. **Back up before overwriting** any file in a game install, and verify the hash after copying.
5. **Treat version bumps as intentional.** Update `manifest.json` (and any README/version table)
   together. Do not silently change `gameVersion`.
6. **Dependencies are owned by the user or a mod manager.** Do not ship other mods' DLLs in a
   release unless the project has always done so.
7. **Do not commit or read secrets.** SSH credentials and tokens (for example a
   `steamframe.env`) must stay out of git.
8. **Do not delete or overwrite uncommitted user work.** Inspect `git status` and `git diff` first.
9. **Keep the mod list current.** When you discover a mod that is missing from `mod-list.md`, or learn that a listed mod is outdated, embedded in another mod, or obsolete, update `mod-list.md` in the same change.

## Recommended workflow

1. Read `README.md` and the relevant `docs/` page.
2. Collect a reference tree from the target install:
   `scripts/collect-refs.sh "<game dir>" Refs`.
3. Build:
   ```bash
   dotnet build MyMod.sln -c Release \
     -p:BeatSaberDir="$PWD/Refs" \
     -p:DisableCopyToGame=True
   ```
   On an immutable host, run that inside the dev container described in
   `docs/01-dev-environment.md` (built from the repository `Dockerfile`).
4. Deploy with `scripts/deploy.sh` (backup + hash check), or copy manually following
   `docs/04-deployment.md`.
5. Launch and smoke-test using `docs/05-testing-and-logs.md`.
6. Bump `manifest.json` only when releasing.

## Build and language conventions

- Keep `TargetFramework` at `net48` and `LangVersion` at `9` unless the mod already targets
  something newer or the user asks to change it.
- Keep `Nullable` disabled for `net48` mods that predate nullable annotations.
- Prefer the game's managed assemblies over the .NET Framework reference assemblies on Linux.
  Copy `templates/Directory.Build.targets` into the project for this.
- Reference game DLLs with `<Private>False</Private>` (no copy-local) and mod DLLs from
  `Plugins/` or `Libs/`.
- Use `Publicize` only for assemblies that actually need internal access, and keep the
  publicizer package pinned.

## When something breaks

- Read the log first: `<instance>/Logs/bs.log`.
- Search for `Exception`, `MissingMethodException`, `TypeLoadException`,
  `Could not load file or assembly`, and `TypeAnalyzerException`.
- Check dependency versions in `manifest.json` against what is actually installed.
- See `docs/08-troubleshooting.md` for symptom → cause → fix entries.

## What to report back

When you finish a task, state:

- what changed (files),
- the build command and result,
- what was deployed and its SHA-256,
- what was smoke-tested,
- anything left uncommitted or unverified.

## Keep the docs updated

- Maintains the `docs` and `checklists` when workflows are updated.
- Consider the validity of the docs on a new clone. Avoid referencing file that may not exist. Avoid writing absolute path in the docs (except for the Steam Frame).
- If something broke during a workflow, ask the user if the documentations should be updated to cover the failure case.
- Update `mod-list.md` when new mods are discovered.
