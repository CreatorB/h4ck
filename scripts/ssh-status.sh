#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETUP="$SCRIPT_DIR/ssh-setup.sh"

if [ ! -f "$SETUP" ]; then
  printf 'ERROR: %s tidak ditemukan\n' "$SETUP" >&2
  exit 1
fi

exec "$SETUP" --status "$@"
