# 09 — Releases

Mods are published as GitHub Releases plus an `index.json` on `main`, so
Encore users can install and upgrade them from a custom repository:

```
https://raw.githubusercontent.com/Hugi-R/bs-mods/main/index.json
```

## Decisions

| Decision | Choice |
| --- | --- |
| Distribution | One GitHub Release per `(mod, mod version, game version)`; `index.json` on `main` |
| Game version | Single target: `1.44.1`. Scripts parameterized by `(mod, gameVersion)` anyway |
| Tag / asset | `<ModName>-<ModVersion>-bs<GameVersion>` / `<tag>.zip` |
| Identity | None claimed. Packages are distinct from BeatMods entries |
| Platforms | `["steampc"]` for every version (Encore platform is store-based: Steam Linux and Steam Frame are both `steampc`) |
| Retention | All GitHub Releases kept forever. `index.json` keeps the latest **3** versions per `(package, gameVersion)` — enough for Encore's hash-based installed detection to offer smooth upgrades |
| Dependencies | Every `dependsOn` entry maps to `beatmods:<id>`, except **SiraUtil**, which is published as a local package from its upstream GitHub release (see below) |
| Build / release split | Container builds ready-to-use artifacts; host script does `gh` + `index.json` |
| Repo header | `id`: `hugi-r.bs-mods`, `name`: "Hugi's BS Mods", `owner`: "Hugi-R" |
| Re-release | No `--clobber`: an existing tag aborts the run; bump the mod version instead. Exception: re-running after an unlisted release is allowed only if the existing asset hash matches exactly (no overwrite) |

## Encore constraints

- `index.json` is fetched over HTTPS only; `raw.githubusercontent.com/.../main/index.json`
  (or a `github.com/.../blob/main/index.json` URL, which Encore rewrites) works.
  A bare repo URL does not — it would resolve to `github.com/.../index.json`.
- Schema v1 (`schemaVersion: 1`): `id`, `name`, `owner`, `packages[]`
  (max 50 versions/package, 4 MiB listing). Each version needs `version`,
  `gameVersions`, `platforms`, `downloadUrl` (HTTPS), `hash` (archive,
  `md5`/`sha256` only), `dependencies`, and — for PC — non-empty `files[]`
  whose paths start with `Plugins/` or `Libs/`.
- Encore filters by exact `gameVersions` match, then picks the highest
  semver. It has no dependency version-range field: dependencies are IDs only.
- Install verifies the archive hash and each listed file's hash, then
  installs **only** the listed files. Unlisted zip entries are ignored.
- Installed mods are identified by hashing local DLLs against `files[].hash`
  of **every listed version** — hence index retention, not release retention,
  controls upgrade smoothness. Unlisted builds fall back to BeatMods MD5
  lookup / "external", losing the update-available state.
- `github.com/releases/download/...` redirects to `release-assets.githubusercontent.com`;
  Encore follows up to 5 HTTPS redirects, so this is fine.
- Listing cache: 30 min TTL, 5 min failure backoff, `ETag` revalidation.
  A pushed `index.json` fix may take a few minutes to show via the raw CDN.

## Why SiraUtil is a local package and the rest are `beatmods:<id>`

Checked against the BeatMods API on 2026-12-22 (1.44.1, steam):

| Dep | BeatMods | BeatMods 1.44.1 version | Decision |
| --- | --- | --- | --- |
| BSIPA | `1` | 4.3.8 (pin is 4.3.7) | `beatmods:1` — cannot be a local package (`IPA/…` layout, `isBsipa` hard-coded false for repo entries) |
| SongCore | `58` | 3.16.0 | `beatmods:58` |
| BS Utils | `22` | 1.14.3 | `beatmods:22` |
| BeatSaberPlaylistsLib | `176` | 1.7.2 | `beatmods:176` |
| BeatSaberMarkupLanguage | `96` | 1.14.1 | `beatmods:96` |
| BeatSaverSharp | `101` | 3.4.5 | `beatmods:101` |
| System.IO.Compression | `304` | 4.6.57 | `beatmods:304` |
| System.IO.Compression.FileSystem | `303` | 4.7.3056 | `beatmods:303` |
| **SiraUtil** | `130` | **3.3.1 only** | **Local package, 3.4.0 from upstream GitHub release** — `beatmods:130` would install 3.3.1, below PlaylistManager's `^3.4.0` minimum |

`beatmods:1` offering 4.3.8 instead of the tested 4.3.7 pin is accepted:
it is within `^4.3.7`. Dependency IDs come from `refs-manifest.json`
(whose `id` fields match `dependsOn` keys exactly, enriched with the
`projectId`s for BSML `96`, BeatSaverSharp `101`, System.IO.Compression
`304` and System.IO.Compression.FileSystem `303`; SiraUtil's `130` is
recorded but special-cased). System.IO.* is not in `refs-manifest.json`
(not needed to build) — it is in the script's mapping only.

## Workflow

Follow `checklists/release.md`. In short:

1. Bump `version` in the patched `manifest.json` (and `gameVersion` /
   `dependsOn` if needed), then apply patches.
2. Package in the dev container (needs `dotnet`, `zip`, `jq`, `sha256sum`):

   ```bash
   podman run --rm --userns=keep-id --security-opt label=disable \
     -v "$PWD":/workspace/bs-mods:z -w /workspace/bs-mods \
     bs-mods ./scripts/package.sh <Mod|all>
   ```

   This runs `scripts/build.sh` with `-p:DisableCopyToGame=True`, then
   writes `dist/<tag>.zip` (only `Plugins/<Mod>.dll`) and
   `dist/<tag>.json` (sidecar metadata + hashes). The release script
   trusts only these records, never the raw `bin/` tree.
3. On the host (needs `gh` authenticated as `Hugi-R` with `repo` scope):

   ```bash
   ./scripts/release.sh <Mod|all> --dry-run   # inspect first
   ./scripts/release.sh <Mod|all>             # publish + update index.json
   ```

   Per mod it verifies the sidecar/zip hashes, creates the release with
   `--target <build SHA>` (the superproject commit that produced the
   build), re-downloads the asset to verify the hash, and only then
   merges `index.json` in a single commit on `main` and pushes.
   A failure before the index commit leaves `main` untouched; a failure
   after is recovered by re-running (identical-hash path).

## `index.json` generation

`scripts/release.py` reads the existing file and merges — never
regenerates from scratch. This preserves previous versions (retention),
future per-game-version branch merges, and manual corrections.

- Repo header: `schemaVersion: 1`, `id`: `hugi-r.bs-mods`,
  `name`: "Hugi's BS Mods", `owner`: "Hugi-R",
  `contactUrl`/`infoUrl` from the repo.
- One `package` per mod: `id`/`name`/`author` from the patched
  `manifest.json`. `summary` = first plain `description` string,
  `description` = all plain `description` strings joined with a blank
  line; `#![...]` embedded-file directives (e.g. PlaylistManager's
  `Description.md`) are dropped, not resolved — the plain strings fit
  Encore's limits and the full text stays in the zip. `category`
  omitted, so Encore defaults it to `other`. `sourceUrl`/`issuesUrl`
  from `links.project-source` (+ `/issues`); `iconUrl` omitted
  (manifest icons are embedded resources, not URLs). No `identity`.
- One `version` per retained build: `version`, `gameVersions: ["<game>"]`,
  `platforms: ["steampc"]`, `downloadUrl` (GitHub release asset),
  `fileSizeBytes`, `hash` (zip SHA-256), `files: [{ "path": "Plugins/<Mod>.dll",
  "hash": { "algorithm": "sha256", … } }]`, `dependencies` translated by
  the rule above (bare `SiraUtil` → local package id; everything else →
  `beatmods:<id>`).
- SiraUtil local package: generated from the `refs-manifest.json`
  `github-release` entry on every run — download, verify `zipSha256`
  and file SHA-256, then emit `version: "3.4.0"`, `gameVersions` from
  `refs-manifest.json`, `platforms: ["steampc"]`, `dependencies:
  ["beatmods:1"]`, and `files` = the DLL only (`.pdb`/`.xml` in the
  upstream zip are unlisted and ignored by Encore). Exactly one entry:
  the pinned version, not subject to the N-version retention. Package
  metadata comes from the BeatMods project `130` fetched at generation
  time (`https://beatmods.com/api/v3/mods/130?status=verified`): `name`,
  `summary` and `description` from the project, `author` from
  `authors[0].displayName`, `sourceUrl` from `gitUrl`, `issuesUrl` =
  `gitUrl` + `/issues`. Only the metadata is taken from BeatMods — the
  version, hashes and `downloadUrl` stay from `refs-manifest.json`
  (BeatMods' latest compatible SiraUtil is 3.3.1, not 3.4.0).
- Retention: per `(package, gameVersion)` keep the highest 3 versions
  by semver; drop older entries from the index only.
- The generated listing is validated locally against a mirror of
  Encore's zod schema (`modRepositoryListingSchema` in `../encore`)
  before anything is pushed.

## Deferred

- **Multi-game versions**: would need per-game-version `Refs` and patch
  sets (manifests bake in `gameVersion`). Parallel branches with a merged
  index are the likely approach, but the merge-based generator is designed
  not to fight it. Revisit only when a second game version is actually
  built and smoke-tested.
- **Identity claims**: revisit if/when the custom repo should supersede
  BeatMods entries rather than sit alongside them.
- **CI**: host-only until the flow is proven manually.
