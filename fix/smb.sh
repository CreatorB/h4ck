#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${H4CK_BASE_URL:-https://raw.githubusercontent.com/CreatorB/h4ck/main/fix}"
DRY_RUN=0
OS=""
PASSTHROUGH=()

usage() {
  cat <<EOF
Pemakaian: smb.sh [opsi]

Perbaiki akses folder berbagi Windows (SMB) dari mesin ini.

  --dry-run               tampilkan rencana, jangan mengubah apa pun
  --skip-network-reset    lewati reset Winsock dan TCP/IP
  --test-path UNC         uji akses ke folder berbagi, mis. //server/share
  --server                mode server: izinkan akses guest ke folder berbagi
  --share NAMA            nama share yang diberi akses Everyone (mode server)
  -h, --help              tampilkan bantuan ini
EOF
}

say() { printf '%s\n' "$*"; }
step() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

TMP_CLEAN=""
cleanup() {
  if [ -n "$TMP_CLEAN" ]; then
    rm -f "$TMP_CLEAN"
  fi
}
trap cleanup EXIT

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    --skip-network-reset) PASSTHROUGH+=(-SkipNetworkReset); shift ;;
    --test-path) PASSTHROUGH+=(-TestPath "$2"); shift 2 ;;
    --server) PASSTHROUGH+=(-ServerMode); shift ;;
    --share) PASSTHROUGH+=(-ShareName "$2"); shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "Opsi tidak dikenal: $1" ;;
  esac
done

detect_os() {
  local s
  s="$(uname -s 2>/dev/null || echo unknown)"
  case "$s" in
    MINGW*|MSYS*|CYGWIN*|Windows_NT) OS=windows ;;
    Linux) OS=linux ;;
    Darwin) OS=macos ;;
    *) OS=unknown ;;
  esac
}

win_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -w "$1"
  else
    printf '%s' "$1"
  fi
}

run_windows() {
  step "Mengunduh skrip perbaikan SMB dari $BASE_URL"
  TMP_CLEAN="$(mktemp "${TMPDIR:-/tmp}/h4ck-smb.XXXXXX.ps1")"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$BASE_URL/smb.ps1" -o "$TMP_CLEAN"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$TMP_CLEAN" "$BASE_URL/smb.ps1"
  else
    die "curl atau wget tidak tersedia"
  fi

  step "Menjalankan perbaikan SMB"
  local args=(-NoProfile -ExecutionPolicy Bypass -File "$(win_path "$TMP_CLEAN")")
  [ "$DRY_RUN" = 1 ] && args+=(-DryRun)
  if [ "${#PASSTHROUGH[@]}" -gt 0 ]; then
    args+=("${PASSTHROUGH[@]}")
  fi
  powershell.exe "${args[@]}"
}

run_linux() {
  step "Sistem Linux: perbaikan SMB berikut khusus Windows"
  say ""
  say "Periksa nilai di smb.conf sisi klien (sudoedit /etc/samba/smb.conf):"
  say "  client signing = no"
  say "  client min protocol = SMB2"
  say ""
  say "Akses guest tanpa kredensial di sisi server (smb.conf):"
  say "  map to guest = Bad User"
  say ""
  say "Tidak ada perubahan otomatis di Linux. Terapkan manual bila perlu."
}

detect_os
case "$OS" in
  windows) run_windows ;;
  linux) run_linux ;;
  macos) die "Perbaikan SMB ini hanya untuk Windows dan Linux." ;;
  *) die "Sistem operasi tidak didukung: $(uname -a)" ;;
esac
