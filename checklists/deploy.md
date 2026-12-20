# Deploy checklist

## Before deploying

- [ ] Build is green and the DLL hash is recorded
- [ ] Target install/version is the one you intended
- [ ] Game is fully closed
- [ ] Remote path is quoted (it often contains spaces)
- [ ] You know how to roll back (backup or previous build)

## Deploy

Local:

```bash
cp -p "$GAME/Plugins/MyMod.dll" "$GAME/Plugins/MyMod.dll.bak-$(date +%Y%m%d-%H%M%S)" 2>/dev/null || true
cp -p bin/Release/net48/MyMod.dll "$GAME/Plugins/MyMod.dll"
sha256sum bin/Release/net48/MyMod.dll "$GAME/Plugins/MyMod.dll"
```

Remote:

```bash
./scripts/deploy.sh bin/Release/net48/MyMod.dll "$SSH_USER@$SSH_HOST" "$REMOTE_INSTANCE" Plugins
```

- [ ] Previous version backed up with a timestamp
- [ ] New file copied to the correct folder (`Plugins/` or `Libs/`)
- [ ] Local and remote SHA-256 match
- [ ] No duplicate plugin DLL under another name
- [ ] Dependencies needed by the build are present on the target

## After deploying

- [ ] Game launched
- [ ] Log checked (`Logs/bs.log`)
- [ ] Smoke test passed (see `post-launch.md`)
- [ ] Deployed hash + version recorded in the task/changelog

## Rollback

```bash
cp -p "$GAME/Plugins/MyMod.dll.bak-YYYYmmdd-HHMMSS" "$GAME/Plugins/MyMod.dll"
```

- [ ] Game relaunched and healthy after rollback
