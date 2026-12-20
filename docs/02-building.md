# 02 — Building

Beat Saber mods are class libraries targeting **.NET Framework 4.8** (`net48`). Modern .NET SDKs
can compile `net48` on Linux, but the reference assemblies they use by default are Microsoft's, not
the Mono/Unity assemblies shipped with the game. That mismatch causes the classic Linux build
failures described below.

## Minimal project shape

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net48</TargetFramework>
    <OutputType>Library</OutputType>
    <LangVersion>9</LangVersion>
    <Nullable>disable</Nullable>
    <LocalRefsDir Condition="Exists('..\Refs')">..\Refs</LocalRefsDir>
    <BeatSaberDir Condition="'$(BeatSaberDir)' == ''">$(LocalRefsDir)</BeatSaberDir>
  </PropertyGroup>

  <ItemGroup>
    <Reference Include="Main">
      <HintPath>$(BeatSaberDir)\Beat Saber_Data\Managed\Main.dll</HintPath>
      <Private>False</Private>
      <Publicize>True</Publicize>
    </Reference>
    <!-- game DLLs: Beat Saber_Data\Managed\*.dll
         mod DLLs:  Plugins\*.dll, Libs\*.dll -->
  </ItemGroup>
</Project>
```

Rules of thumb:

- `<Private>False</Private>` for everything the game or another mod provides. Never copy those
  DLLs next to your plugin.
- `<Publicize>True</Publicize>` only when you need internal members. It requires the
  `BepInEx.AssemblyPublicizer.MSBuild` package.
- Point `HintPath` at the *reference tree*, not a hard-coded machine path.

## `BeatSaberDir` and the `Refs` fallback

`BeatSaberDir` is the root of an install or of a collected reference tree. A common pattern:

```xml
<LocalRefsDir Condition="Exists('..\Refs')">..\Refs</LocalRefsDir>
<BeatSaberDir>$(LocalRefsDir)</BeatSaberDir>
```

Then a command-line value overrides it:

```bash
dotnet build MyMod.sln -c Release \
  -p:BeatSaberDir="/path/to/Refs" \
  -p:DisableCopyToGame=True
```

Prefer passing `BeatSaberDir` explicitly in automation so a stale `Refs/` folder cannot silently
win.

## Why `Directory.Build.targets` is needed on Linux

MSBuild resolves `net48` framework types from the targeting pack before it considers your
`HintPath`s. On Linux the Microsoft reference assemblies can shadow the game's Mono assemblies, so
types like `Queue<T>`, `Math.Clamp`, or Unity types resolve inconsistently or fail with
"type is defined in an assembly that is not referenced".

Fix: prepend the game's `Managed` folder to `TargetFrameworkDirectory` on non-Windows builds.
Copy [../templates/Directory.Build.targets](../templates/Directory.Build.targets) into the mod
project (next to the `.csproj`). It is picked up automatically by the SDK.

Remove this file only if you are on Windows or you have another reason to prefer the Microsoft
reference assemblies.

## `DisableCopyToGame`

BSMT can copy the built plugin into `BeatSaberDir/Plugins` after a successful build. That is
convenient on a dev machine and dangerous in automation: it can overwrite a live install without a
backup.

- Always pass `-p:DisableCopyToGame=True` for local and CI builds unless you explicitly want the
  copy.
- Some projects also set it automatically for `CIBuild` or NCrunch; keep that behavior.

## BSMT properties

BeatSaberModdingTools drives packaging and manifest validation. Keep these pinned and consistent:

```xml
<PackageReference Include="BeatSaberModdingTools.Tasks" Version="2.0.0-beta7">
  <PrivateAssets>all</PrivateAssets>
</PackageReference>
<PackageReference Include="BepInEx.AssemblyPublicizer.MSBuild" Version="0.4.2">
  <PrivateAssets>all</PrivateAssets>
</PackageReference>
```

`Directory.Build.props` typically declares:

```xml
<BSMTProjectType>BSIPA</BSMTProjectType>
<DisableZipRelease Condition="'$(Configuration)' != 'Release'">true</DisableZipRelease>
```

Release builds then produce a versioned zip from `manifest.json` plus the DLL.

## Build commands

Local install:

```bash
dotnet build MyMod.sln -c Release \
  -p:BeatSaberDir="/path/to/Beat Saber" \
  -p:DisableCopyToGame=True
```

Reference tree inside the repo:

```bash
dotnet build MyMod.sln -c Release \
  -p:BeatSaberDir="$PWD/Refs" \
  -p:DisableCopyToGame=True
```

Inside the dev container from [01-dev-environment.md](01-dev-environment.md):

```bash
docker run --rm \
  -v "$PWD":/workspace/MyMod \
  -v "/path/to/Refs":/workspace/Refs \
  -w /workspace/MyMod \
  bs-mods \
  dotnet build MyMod.sln -c Release \
    -p:BeatSaberDir=/workspace/Refs \
    -p:DisableCopyToGame=True
```

With rootless Podman, add `--userns=keep-id --security-opt label=disable` after `run`, and use
`:z`/`:Z` on the bind mounts if SELinux is enforcing.

## Verifying the output

```bash
ls -l bin/Release/net48/
sha256sum bin/Release/net48/MyMod.dll
```

Confirm the result is a managed DLL of the right architecture for the target install. Do not
deploy until the build is clean (0 errors) and you know which dependency versions the target
install actually has.

## Common build problems

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `MSB3644` / reference assemblies not found | Missing `net48` targeting pack | Use game `Managed/` or install `Microsoft.NETFramework.ReferenceAssemblies` |
| `CS0012` type defined in an assembly that is not referenced | Microsoft reference assemblies shadowing game DLLs | Add `Directory.Build.targets` |
| `Queue<T>`/`Math.Clamp` resolve oddly | Same as above | Same as above |
| `Publicize` fails | Publicizer package missing or unpinned | Add `BepInEx.AssemblyPublicizer.MSBuild` |
| Build tries to write into the game | `DisableCopyToGame` not set | Pass `-p:DisableCopyToGame=True` |
| `manifest.json` validation error | `gameVersion`/`dependsOn` mismatch | See [06-manifest-and-versioning.md](06-manifest-and-versioning.md) |
| Unity types missing | `UnityEngine.*` references not listed | Add the exact module DLLs from `Managed/` |

## CI notes

- Restore NuGet packages from `packages.lock.json` if the project uses lock files.
- Do not embed a real install path in CI. Download/pin the reference DLLs or build in an image
  that contains them.
- Cache the SDK and NuGet packages; the mod build itself is fast.
