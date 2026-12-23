# Post-launch checklist

Run this after every deploy, and again after a full game restart.

## Startup

- [ ] Game reaches the main menu (no black screen)
- [ ] Plugin appears in the log as loaded/initialized
- [ ] Plugin version in the log matches the build
- [ ] No exception from the plugin's namespace before the menu loads

## Log

- [ ] Newest `Logs/*.log` (or `_latest.log`) has no new `Exception`, `MissingMethodException`,
      `TypeLoadException`, or `TypeAnalyzerException` entries
- [ ] No `Could not load file or assembly` for expected dependencies, and no
      `is missing dependency` / `previously ignored` (a dropped plugin still reaches the menu)
- [ ] Or, for the automated menu-load gate: `scripts/smoke-test.sh <Mod>` passes
      (see `docs/05-testing-and-logs.md`); that covers startup only, not UI/feature checks below

## UI and feature

- [ ] Mod's UI opens without a null-reference or blank panel
- [ ] Icons/sprites render (no missing images)
- [ ] One primary action works end to end
- [ ] Close and reopen the UI once

## Restart

- [ ] Fully quit the game and relaunch
- [ ] Main menu still loads
- [ ] No state-dependent failure

## Record

- [ ] Game version: `__________`
- [ ] Mod version: `__________`
- [ ] Deployed SHA-256: `__________`
- [ ] Tested by / date: `__________`
- [ ] Anything not tested, stated explicitly
