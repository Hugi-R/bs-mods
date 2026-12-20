# 07 — API compatibility

Beat Saber updates move, rename, and delete APIs. A mod that compiled against one version can fail
to load or crash on another even when the source did not change.

## The compatibility contract

- Compile against the exact install you target.
- Set `manifest.json` `gameVersion` to that exact version.
- Either support one version, or build one artifact per version.
- Pin dependency minimums to the versions you compiled against.

There is no stable public API guarantee. Treat every game update as a potential breaking change.

## Finding changes after an update

1. Collect the old and new `Beat Saber_Data/Managed` folders.
2. Decompile both with ILSpy/dnSpy, or diff public API dumps.
3. Focus on types/members your mod uses: constructors, method signatures, namespaces, attributes.
4. Grep the new assembly for the type; if it moved, update `using`/reference.
5. If a member became internal, consider `Publicize` or a Harmony patch instead of copying the type.

Useful reflection snippet to confirm a member exists on the target:

```csharp
var t = typeof(SomeGameType);
Console.WriteLine(t.GetMethod("SomeMethod", BindingFlags.Public | BindingFlags.Instance));
```

## Categories of breakage seen in practice

### Renamed or moved types

The type still exists but in a different namespace/assembly. Fix references and rebuild. Symptoms:
`TypeLoadException`, compile error, or `MissingMethodException` at runtime.

### Constructor / signature changes

A dependency adds a required constructor argument. Building against the new version is fine; running
an old version fails. Example: `SiraUtil.Affinity.AffinityPatchAttribute` gained a constructor used
by newer compiled mods. The fix is to raise the dependency minimum, not to work around the error.

### Removed helper APIs

Convenience methods disappear. Example: BSML 1.14 removed synchronous
`Utilities.FindSpriteInAssembly` / `Utilities.LoadSpriteRaw`. The fix is to keep a local helper that
uses still-supported APIs (`Utilities.GetResource`, `ImageConversion.LoadImage`,
`Utilities.LoadSpriteFromTexture`).

### Platform/user API changes

The way a mod gets the current platform user changes between versions. On 1.44.1, prefer the
`OculusStudios.Platform.Core.IPlatform` abstraction injected through Zenject over older
`IPlatformUserModel` paths. Verify the interface exists in the target `Managed/` before using it.

### Unity upgrades

Game updates can bump Unity (for example to Unity 6). Rendering, texture creation, and UI behavior
change. See the Unity 6 notes below.

## Multi-version builds (only if required)

If you must support more than one game version:

- Use MSBuild properties (for example `-p:TargetGameVersion=1.44.1`) and `DefineConstants`.
- Guard version-specific code with `#if`.
- Produce and test a separate artifact per version.
- Do not ship a single DLL whose `gameVersion` claims multiple versions.

If the requirement is only “support the current version”, remove the scaffolding. Dead multi-version
conditionals hide real breakage and make builds non-reproducible.

## Unity 6 / BSML 1.14 gotchas

These bit a real 1.44.1 build:

### `Texture2D(0, 0, ...)` is invalid

Unity 6 rejects zero-sized textures. `LoadImage` then fails and sprites come back null, which shows
up as missing icons/buttons.

Use a small non-zero texture, for example:

```csharp
var texture = new Texture2D(2, 2, TextureFormat.RGBA32, false, false);
if (ImageConversion.LoadImage(texture, image))
{
    return BeatSaberMarkupLanguage.Utilities.LoadSpriteFromTexture(texture, pixelsPerUnit);
}
```

### Synchronous sprite helpers were removed

BSML 1.14 no longer exposes `FindSpriteInAssembly` / `LoadSpriteRaw`. Keep a local
`SpriteUtils` that:

- resolves `assembly:resource` paths,
- reads the resource with `BeatSaberMarkupLanguage.Utilities.GetResource`,
- loads it with `ImageConversion.LoadImage`,
- builds a sprite with `Utilities.LoadSpriteFromTexture`.

Add a reference to `UnityEngine.ImageConversionModule.dll`.

### UI/rendering changes

Test UI on the actual target build. A menu that renders on an older Unity version can be invisible
or mis-scaled on Unity 6.

## Migration checklist

- [ ] Target install version recorded
- [ ] Fresh reference tree collected
- [ ] Compile errors fixed against the new DLLs
- [ ] Removed/renamed APIs replaced with supported equivalents
- [ ] `manifest.json` `gameVersion` and `dependsOn` updated
- [ ] Build + deploy + smoke test on the target
- [ ] Log clean after a full restart
