#!/usr/bin/env bash
#
# Deploy a mod DLL with a timestamped backup and hash verification.
#
# Usage: deploy.sh <local-file> <user@host> <remote-game-dir> [subdir]
#
#   subdir   Destination inside the game install (default: Plugins)
#
# Auth:
#   Prefer SSH keys / ~/.ssh/config. For password auth, install sshpass and set
#   SSH_PASS in the environment; it is passed with -e so it never appears in
#   the process list.
#
# Optional env:
#   SSH_PORT   Remote SSH port (defaults to SSH config/22)
#
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: deploy.sh <local-file> <user@host> <remote-game-dir> [subdir]

  local-file       Built plugin DLL
  user@host        SSH destination
  remote-game-dir  Beat Saber install root on the remote
  subdir           Destination folder (default: Plugins)

Environment:
  SSH_PASS   Password for sshpass (optional; prefer keys)
  SSH_PORT   SSH port (optional; defaults to SSH config/22)
EOF
}

if [[ $# -lt 3 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 1
fi

LOCAL="$1"
TARGET="$2"
REMOTE_ROOT="${3%/}"
SUBDIR="${4:-Plugins}"

if [[ ! -f "$LOCAL" ]]; then
    echo "error: local file not found: $LOCAL" >&2
    exit 1
fi

LOCAL_NAME="$(basename "$LOCAL")"
REMOTE_DIR="$REMOTE_ROOT/$SUBDIR"
REMOTE_FILE="$REMOTE_DIR/$LOCAL_NAME"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_FILE="$REMOTE_FILE.bak-$STAMP"

# Quote a string for a POSIX remote shell.
shq() {
    printf "'%s'" "${1//\'/\'\\\'\'}"
}

SSH_OPTS=(-o ConnectTimeout=10)
if [[ -n "${SSH_PORT:-}" ]]; then
    SSH_OPTS+=(-p "$SSH_PORT")
fi

if [[ -n "${SSH_PASS:-}" ]]; then
    command -v sshpass >/dev/null 2>&1 || {
        echo "error: SSH_PASS is set but sshpass is not installed" >&2
        exit 1
    }
    # sshpass -e reads SSHPASS, not SSH_PASS.
    export SSHPASS="$SSH_PASS"
    SSH=(sshpass -e ssh "${SSH_OPTS[@]}")
else
    SSH=(ssh -o BatchMode=yes "${SSH_OPTS[@]}")
fi

LOCAL_SHA="$(sha256sum "$LOCAL" | awk '{print $1}')"

echo "local:  $LOCAL"
echo "sha256: $LOCAL_SHA"
echo "target: $TARGET:$REMOTE_FILE"

# Make sure the destination exists.
"${SSH[@]}" "$TARGET" "mkdir -p $(shq "$REMOTE_DIR")"

# Back up an existing file before overwriting it.
if "${SSH[@]}" "$TARGET" "test -f $(shq "$REMOTE_FILE")"; then
    echo "backup: $BACKUP_FILE"
    "${SSH[@]}" "$TARGET" "cp -p $(shq "$REMOTE_FILE") $(shq "$BACKUP_FILE")"
else
    echo "backup: (no existing file)"
fi

# Upload through ssh so paths with spaces need no special scp handling.
"${SSH[@]}" "$TARGET" "cat > $(shq "$REMOTE_FILE")" < "$LOCAL"

REMOTE_SHA="$("${SSH[@]}" "$TARGET" "sha256sum $(shq "$REMOTE_FILE")" | awk '{print $1}')"

echo "remote: $REMOTE_SHA"

if [[ "$LOCAL_SHA" != "$REMOTE_SHA" ]]; then
    echo "error: hash mismatch; deployment failed" >&2
    exit 1
fi

echo "ok: deployed $LOCAL_NAME"
echo "next: fully restart Beat Saber, then check Logs/bs.log"
