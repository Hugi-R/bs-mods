# 05 — Testing and logs

## Log locations

BSIPA writes to a `Logs` folder next to the game executable:

```text
<instance>/Logs/bs.log
```

Unity also writes its own `Player.log` (platform-dependent location). Plugin load errors and
exceptions from mods almost always show up in `bs.log`.

Typical paths:

| Platform | Path |
| --- | --- |
| Steam / Proton | `.../steamapps/common/Beat Saber/Logs/bs.log` |
| BSManager | `~/BSManager/BSInstances/<version>/Logs/bs.log` |
| Steam Frame | `/home/steamos/.local/share/BSManager/BSInstances/<version>/Logs/bs.log` |

If you cannot open the folder on the headset, copy it over SSH:

```bash
ssh "$SSH_USER@$SSH_HOST" "cat '/path/with spaces/Logs/bs.log'" > ./bs.log
```

Using `cat` over `ssh` avoids `scp` quoting differences between legacy and SFTP-based OpenSSH.

## Reading a log

Start at the end and work backwards. Useful searches:

```bash
grep -nE 'Exception|Error|Fatal' bs.log | tail -50
grep -n 'MyMod' bs.log
grep -n 'MissingMethodException\|TypeLoadException\|TypeAnalyzerException' bs.log
grep -n 'Could not load file or assembly' bs.log
```

A healthy startup should show your plugin initializing, no exceptions from your namespace, and the
menu loading.

## Smoke test

Minimum checks after every deploy:

1. **Game reaches the main menu.** A black screen is a failure even if the log looks “fine”.
2. **Plugin is listed / initialized.** Search the log for the plugin name or version.
3. **Open the mod's UI once.** Catch missing resources, null sprites, and DI failures.
4. **Exercise the main feature once.** A list, a detail view, a download, whatever the mod is for.
5. **No new exceptions** in `bs.log` after the interaction.
6. **Restart the game** and repeat step 1–2 to catch state-dependent load failures.

For headset-only testing, at least do steps 1, 2, and a quick UI open.

## Fatal signatures seen in practice

| Signature | Meaning |
| --- | --- |
| `TypeAnalyzerException` during startup | A dependency's attribute/type could not be analyzed; usually a version mismatch |
| `MissingMethodException: ...AffinityPatchAttribute..ctor` | SiraUtil below the version the mod was built against (3.4.0 needed) |
| `Could not load file or assembly 'X'` | Dependency missing from `Plugins/` or `Libs/` |
| `TypeLoadException` | Same class of dependency/ABI mismatch |
| Black screen with a clean-looking log | Often a DI/patch failure earlier in the log; search above the menu lines |
| `NullReferenceException` in UI init | Missing embedded resource, sprite, or view controller binding |
| Architecture / bad image error | Wrong CPU architecture DLL for the install |

## Collecting evidence for a bug report

Include:

- Game version and install type (Steam, BSManager, ARM).
- Mod version and manifest `dependsOn`.
- Versions of key dependencies actually installed.
- The relevant `bs.log` section (not the whole file if huge).
- Steps to reproduce and whether a fresh restart changes anything.

## Reproduce with the minimum

Disable or remove other mods to see whether a conflict is involved. If the mod works alone, add
mods back in groups. Most load failures come from dependency versions, not from your code.

## What “tested” means

“Built successfully” is not tested. “Deployed and the menu opens, the new feature works, and the log
is clean after a restart” is tested. Say which one you did.
