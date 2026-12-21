# 03 — References and versions

The single most common source of “it compiles but crashes” is building against the wrong DLLs.
Pin references to the exact install you will run the mod on.

## Reference tree layout

Mirror the parts of a game install that your project references:

```text
Refs/
├── Beat Saber_Data/
│   └── Managed/          # game + Unity assemblies
├── Libs/                 # shared libraries (BSIPA-provided, BeatSaberPlaylistsLib, ...)
└── Plugins/              # installed mods (BSML, SiraUtil, SongCore, ...)
```

`HintPath`s like `$(BeatSaberDir)\Plugins\SiraUtil.dll` then work identically whether
`BeatSaberDir` points at a real install or at `Refs/`.

Do **not** copy the whole install (maps, assets, songs). Only the three folders above are needed.

## Collecting a reference tree

Use the helper:

```bash
./scripts/collect-refs.sh "/path/to/Beat Saber" Refs
```

It copies `Beat Saber_Data/Managed`, `Libs`, and `Plugins`, then writes `Refs/SHA256SUMS` so you
can tell later whether the tree matches what you built against. If the install still has BSIPA's
loader under `IPA/Data/Managed` (common before the game has been patched), the script merges it into
`Refs/Beat Saber_Data/Managed` so `IPA.Loader.dll` resolves from the same path as a patched install.

Why this matters: `/tmp` trees disappear after a reboot, network shares go stale, and a mod manager
can update a plugin between builds. A committed or archived `SHA256SUMS` plus the exact game
version is enough to reproduce a build.

## Rebuilding `Refs/` from downloads (after a clone)

The DLLs the mod projects reference are pinned,
with download URLs and SHA-256s, in [`../refs-manifest.json`](../refs-manifest.json).
Some of these exist only as BeatMods uploads,
not as GitHub releases; BeatMods versions are uploaded files, not a GitHub
mirror. Fetch them with:

```bash
./scripts/fetch-refs.sh            # into ./Refs; verifies zip and file hashes
```

Game assemblies under `Beat Saber_Data/Managed` are not redistributable and are not in the
manifest. If `fetch-refs.sh` warns that `Managed/Main.dll` is missing, fill it in from a
1.44.1 install with `scripts/collect-refs.sh` (or pull a complete tree from the Steam Frame
and re-run `fetch-refs.sh` over it). The other DLLs in a full collected `Refs/` (BeatLeader,
Chroma, …) are not needed to build these mods. To bump a dependency, update the manifest
entry (version, URL, zip and file hashes) and re-run `fetch-refs.sh`; do not trust a
BeatMods “latest for 1.44.1” listing alone — it filters on the manifest's declared game
version, not the release notes' compatibility range.

## What belongs where

| Folder | Provided by | Examples |
| --- | --- | --- |
| `Beat Saber_Data/Managed` | The game + BSIPA | `Main.dll`, `HMUI.dll`, `UnityEngine.CoreModule.dll`, `mscorlib.dll`, `IPA.Loader.dll` |
| `Libs` | BSIPA / core libs | `0Harmony.dll`, `BeatSaberPlaylistsLib.dll`, `BeatSaverSharp.dll`, `Hive.Versioning.dll` |
| `Plugins` | Installed mods | `BSML.dll`, `SiraUtil.dll`, `SongCore.dll` |

If a dependency is not present on the target install, the mod cannot load it. Either the user must
install it, or the mod must declare it in `manifest.json` `dependsOn`.

## Pinning dependency versions

Dependencies are ABI, not just API. A mod compiled against SiraUtil 3.4.0 can reference members
that simply do not exist in 3.3.x. At runtime that is:

```text
MissingMethodException: SiraUtil.Affinity.AffinityPatchAttribute..ctor(...)
```

The loader turns this into a `TypeAnalyzerException`, and the game can fail to show the main menu
(black screen).

Rules:

1. Build against the version you will ship with as the minimum.
2. Set `dependsOn` to that minimum, using a caret range:
   `"SiraUtil": "^3.4.0"`.
3. Do not assume a lower version works because it has “the same API”. Verify against the actual
   DLL if you want to lower the minimum.
4. Re-check minimums after a game update; bundled/canonical versions move.

Example hard minimums for a 1.44.1 build:

```json
"SongCore": "^3.16.0",
"BeatSaberMarkupLanguage": "^1.14.0",
"SiraUtil": "^3.4.0"
```

## Inspecting an assembly

With Mono utilities:

```bash
monodis --assembly Libs/BeatSaberPlaylistsLib.dll
monodis --assemblyref Plugins/SiraUtil.dll
```

Alternatives: ILSpy/dnSpy (GUI), `dotnet ildasm`, or a tiny reflection program:

```csharp
Console.WriteLine(AssemblyName.GetAssemblyName(path).Version);
```

Record the result next to the hash if you are comparing machines.

## Locking a build

Good practice for a release:

```text
Refs/SHA256SUMS
docs/build-notes.md   # game version + dependency versions + SDK version
```

Commit or archive both. If a build later behaves differently, diff hashes first before debugging
source.

## Updating references deliberately

When moving to a new game or dependency version:

1. Install/verify the new version in a separate instance.
2. Collect a fresh reference tree to a **new** directory; do not overwrite the working one until the
   build is green.
3. Diff the DLL list and versions against the old tree.
4. Build and smoke-test.
5. Only then replace the old tree and update `manifest.json`.

## Red flags

- A `HintPath` points at `/tmp`, a home directory, or an absolute path from another machine.
- `Refs/` mixes DLLs from multiple game versions.
- `manifest.json` minimum versions are lower than the DLLs you compiled against.
- Architecture mismatch (x86-64 DLLs in an ARM install).
