#!/usr/bin/env bash
# Host-only release entry point (needs gh + python3). See scripts/release.py.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec python3 "$ROOT/scripts/release.py" "$@"
