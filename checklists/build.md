# Build checklist

Copy this into a task or PR description and tick items off.

## Before building

- [ ] Target game version identified: `__________`
- [ ] Target install path verified and quoted
- [ ] Reference tree collected for that exact version
- [ ] `manifest.json` `gameVersion` matches the target
- [ ] `dependsOn` minimums match the DLLs in the reference tree
- [ ] On Linux: `templates/Directory.Build.targets` present in the project
- [ ] No secrets or machine-specific absolute paths staged

## Build

```bash
dotnet build MyMod.sln -c Release \
  -p:BeatSaberDir="$PWD/Refs" \
  -p:DisableCopyToGame=True
```

(On immutable hosts, run the same command in the dev container built from this repo's
`Dockerfile`; see `docs/01-dev-environment.md`.)

- [ ] Restore succeeded
- [ ] 0 errors
- [ ] Warnings reviewed (not necessarily all fixed)
- [ ] Output exists: `bin/Release/net48/MyMod.dll`
- [ ] `sha256sum` recorded: `__________`
- [ ] Release zip (if expected) present and named with version + game version

## Sanity checks

- [ ] `manifest.json` inside the build matches the source manifest
- [ ] Embedded resources (icon, BSML, Description) are present
- [ ] Architecture matches the target (x86-64 vs ARM)
- [ ] No dependency DLL was accidentally copied next to the plugin
