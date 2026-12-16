#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${H4CK_BASE_URL:-https://raw.githubusercontent.com/CreatorB/h4ck/main/vnc}"
DEFAULT_PASSWORD="1345121"
PASSWORD=""
PORT="5900"
HTTP_PORT="5800"
VERSION="2.8.75"
PASSTHROUGH=()

while [ $# -gt 0 ]; do
  case "$1" in
    --password) PASSWORD="${2:?--password butuh nilai}"; shift 2 ;;
    --port) PORT="${2:?--port butuh nilai}"; PASSTHROUGH+=(--port "$2"); shift 2 ;;
    --http-port) HTTP_PORT="${2:?--http-port butuh nilai}"; PASSTHROUGH+=(--http-port "$2"); shift 2 ;;
    --version) VERSION="${2:?--version butuh nilai}"; PASSTHROUGH+=(--version "$2"); shift 2 ;;
    --base-url) BASE_URL="${2:?--base-url butuh nilai}"; shift 2 ;;
    --) shift; PASSTHROUGH+=("$@"); break ;;
    *) PASSTHROUGH+=("$1"); shift ;;
  esac
done

[ -n "$PASSWORD" ] || PASSWORD="${H4CK_VNC_PASSWORD:-$DEFAULT_PASSWORD}"

TMP="$(mktemp "${TMPDIR:-/tmp}/h4ck-vnc.XXXXXX")"
cleanup() { rm -f "$TMP"; }
trap cleanup EXIT

say() { printf '%s\n' "$*"; }
step() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

step "Mengunduh skrip pemasangan dari $BASE_URL"
if command -v curl >/dev/null 2>&1; then
  curl -fsSL "$BASE_URL/scripts/vnc-setup.sh" -o "$TMP"
elif command -v wget >/dev/null 2>&1; then
  wget -qO "$TMP" "$BASE_URL/scripts/vnc-setup.sh"
else
  die "curl atau wget tidak tersedia"
fi
chmod +x "$TMP"

step "Menjalankan pemasangan server VNC"
if [ "$(id -u)" = 0 ]; then
  H4CK_VNC_PASSWORD="$PASSWORD" "$TMP" "${PASSTHROUGH[@]+"${PASSTHROUGH[@]}"}" --base-url "$BASE_URL"
elif command -v sudo >/dev/null 2>&1; then
  sudo H4CK_VNC_PASSWORD="$PASSWORD" "$TMP" "${PASSTHROUGH[@]+"${PASSTHROUGH[@]}"}" --base-url "$BASE_URL"
else
  die "Butuh hak root (sudo tidak tersedia)"
fi
