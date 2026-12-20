# 06 — Manifest and versioning

`manifest.json` is both metadata and the dependency contract. A wrong field can prevent the mod from
loading or make mod managers install an incompatible version.

## Minimal manifest

```json
{
  "$schema": "https://raw.githubusercontent.com/bsmg/BSIPA-MetadataFileSchema/master/Schema.json",
  "id": "MyMod",
  "name": "My Mod",
  "author": "You",
  "version": "1.0.0",
  "description": ["What the mod does."],
  "gameVersion": "1.44.1",
  "icon": "MyMod.Icons.Logo.png",
  "dependsOn": {
    "BSIPA": "^4.3.0",
    "SiraUtil": "^3.4.0"
  },
  "links": {
    "project-source": "https://github.com/you/MyMod"
  }
}
```

## Fields that matter

| Field | Guidance |
| --- | --- |
| `id` | Stable assembly-like identifier; do not rename casually |
| `version` | Semantic version of this release; bump on every release |
| `gameVersion` | Exact game version this build supports (see below) |
| `dependsOn` | Minimum dependency versions as caret ranges |
| `icon` | Embedded resource name, usually `Assembly.Icons.Logo.png` |
| `description` | Array of strings; `#![...]` pulls in an embedded `Description.md` |
| `links` | Home/source/donate; optional but useful |

## Single-version support

For a mod that supports exactly one game version, set an exact value:

```json
"gameVersion": "1.44.1"
```

Do not claim support for versions you have not built and tested. Multi-version support requires
conditional compilation and separate builds; if you are not doing that, an exact string is honest
and prevents mod managers from installing the DLL on an incompatible game.

When the game updates:

1. Build against the new install.
2. Fix API breaks.
3. Update `gameVersion` and any dependency minimums.
4. Bump `version`.

## Dependency ranges

`^X.Y.Z` means “compatible with X.Y.Z or newer within the same major version”, following the
loader's semantics. Set the minimum to the version you actually compiled against, not an older one
you assume is fine.

Examples for a modern 1.44.1 build:

```json
"dependsOn": {
  "BSIPA": "^4.3.0",
  "SongCore": "^3.16.0",
  "BeatSaberMarkupLanguage": "^1.14.0",
  "SiraUtil": "^3.4.0",
  "BeatSaberPlaylistsLib": "^1.7.0",
  "BeatSaverSharp": "^3.4.5"
}
```

If your code uses an API added in `3.4.0`, a `^3.3.0` minimum is a latent `MissingMethodException`.
This is exactly what happened with `SiraUtil.Affinity.AffinityPatchAttribute` and caused a black
main menu until SiraUtil was updated.

## Version bump checklist

- [ ] `manifest.json` `version` updated
- [ ] `manifest.json` `gameVersion` verified against the target install
- [ ] `dependsOn` minimums match the DLLs used for the build
- [ ] README/version tables updated if they exist
- [ ] Description/changelog updated
- [ ] Clean Release build
- [ ] Zip name/version matches the manifest
- [ ] Deployed DLL hash recorded

## Embedded resources

`manifest.json`, `Description.md`, icons, and BSML files are usually embedded:

```xml
<EmbeddedResource Include="manifest.json" />
<EmbeddedResource Include="Description.md" />
<EmbeddedResource Include="Icons\*.png" />
<EmbeddedResource Include="UI\Views\*.bsml" />
```

The resource name is `<RootNamespace>.<path with dots>`. If the icon or BSML path in code does not
match, the mod loads but the UI is blank or throws a null on open.

## Common manifest mistakes

| Mistake | Effect |
| --- | --- |
| `gameVersion` too broad or wrong | Mod manager installs onto an incompatible game |
| Minimum dependency too low | Runtime `MissingMethodException` / `TypeLoadException` |
| Missing dependency entirely | `Could not load file or assembly` |
| Icon resource name wrong | Missing icon or null in UI |
| `version` not bumped | Updates look identical; caching confusion |
| Invalid JSON (trailing comma) | Loader rejects metadata |
