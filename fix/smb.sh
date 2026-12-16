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
  -h, --help              tampilkan bantuan ini
EOF
}

say() { printf '%s\n' "$*"; }
step() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    --skip-network-reset) PASSTHROUGH+=(-SkipNetworkReset); shift ;;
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

run_windows() {
  step "Mengunduh skrip perbaikan SMB dari $BASE_URL"
  local tmp
  tmp="$(mktemp "${TMPDIR:-/tmp}/h4ck-smb.XXXXXX.ps1")"
  trap 'rm -f "$tmp"' EXIT
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$BASE_URL/smb.ps1" -o "$tmp"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$tmp" "$BASE_URL/smb.ps1"
  else
    die "curl atau wget tidak tersedia"
  fi

  step "Menjalankan perbaikan SMB"
  local args=(-NoProfile -ExecutionPolicy Bypass -File "$tmp")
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
