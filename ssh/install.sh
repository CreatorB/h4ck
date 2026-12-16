#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${H4CK_BASE_URL:-https://raw.githubusercontent.com/CreatorB/h4ck/main/ssh}"
DEFAULT_PASSWORD="12345678"
PASSWORD=""
PORT=""
USER_NAME=""
PASSTHROUGH=()

while [ $# -gt 0 ]; do
  case "$1" in
    --user) USER_NAME="${2:?--user butuh nilai}"; PASSTHROUGH+=(--user "$2"); shift 2 ;;
    --port) PORT="${2:?--port butuh nilai}"; PASSTHROUGH+=(--port "$2"); shift 2 ;;
    --password) PASSWORD="${2:?--password butuh nilai}"; shift 2 ;;
    --) shift; PASSTHROUGH+=("$@"); break ;;
    *) PASSTHROUGH+=("$1"); shift ;;
  esac
done

[ -n "$PASSWORD" ] || PASSWORD="${H4CK_SSH_PASSWORD:-$DEFAULT_PASSWORD}"

TMP="$(mktemp "${TMPDIR:-/tmp}/h4ck-ssh.XXXXXX")"
cleanup() { rm -f "$TMP"; }
trap cleanup EXIT

say() { printf '%s\n' "$*"; }
step() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

step "Mengunduh skrip pemasangan dari $BASE_URL"
if command -v curl >/dev/null 2>&1; then
  curl -fsSL "$BASE_URL/scripts/ssh-setup.sh" -o "$TMP"
elif command -v wget >/dev/null 2>&1; then
  wget -qO "$TMP" "$BASE_URL/scripts/ssh-setup.sh"
else
  die "curl atau wget tidak tersedia"
fi
chmod +x "$TMP"

step "Menjalankan pemasangan server SSH"
if [ "$(id -u)" = 0 ]; then
  H4CK_SSH_PASSWORD="$PASSWORD" "$TMP" "${PASSTHROUGH[@]+"${PASSTHROUGH[@]}"}"
elif command -v sudo >/dev/null 2>&1; then
  sudo H4CK_SSH_PASSWORD="$PASSWORD" "$TMP" "${PASSTHROUGH[@]+"${PASSTHROUGH[@]}"}"
else
  die "Butuh hak root (sudo tidak tersedia)"
fi

ACCT="${USER_NAME:-$(id -un)}"
IP=""
if command -v hostname >/dev/null 2>&1; then
  IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
fi
[ -n "$IP" ] || IP="IP-PERANGKAT"

say ""
say "=== SIAP ==="
say "Perintah : ssh $ACCT@$IP ${PORT:+-p $PORT}"
say "Sandi    : $PASSWORD"
