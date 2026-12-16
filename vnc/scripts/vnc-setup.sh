#!/usr/bin/env bash
set -euo pipefail

DEFAULT_PASSWORD="1345121"
DEFAULT_PORT="5900"
DEFAULT_HTTP_PORT="5800"
DEFAULT_VERSION="2.8.75"
BASE_URL="${H4CK_BASE_URL:-https://raw.githubusercontent.com/CreatorB/h4ck/main/vnc}"
PASSWORD="${H4CK_VNC_PASSWORD:-}"
PORT="$DEFAULT_PORT"
PORT_SET=0
HTTP_PORT="$DEFAULT_HTTP_PORT"
VERSION="$DEFAULT_VERSION"
DISPLAY_NUM="1"
DRY_RUN=0
OS=""
SUDO_USER_NAME=""

usage() {
  cat <<EOF
Pemakaian: vnc-setup.sh [opsi]

Pasang server VNC, setel sandi, jalankan, lalu tampilkan alamat untuk sambung.

  --password SANDI        sandi VNC (default: H4CK_VNC_PASSWORD, lalu ${DEFAULT_PASSWORD})
  --port N                port RFB (default: ${DEFAULT_PORT})
  --http-port N           port web/Java viewer (default: ${DEFAULT_HTTP_PORT})
  --display N             nomor display Linux (default: ${DISPLAY_NUM})
  --version X             versi TightVNC untuk Windows (default: ${DEFAULT_VERSION})
  --base-url URL          sumber unduhan skrip (default: repo branch main)
  --dry-run               tampilkan rencana, jangan mengubah apa pun
  -h, --help              tampilkan bantuan ini
EOF
}

say() { printf '%s\n' "$*"; }
step() { printf '==> %s\n' "$*"; }
warn() { printf 'PERINGATAN: %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

TMP_CLEAN=""
cleanup() {
  if [ -n "$TMP_CLEAN" ]; then
    rm -f "$TMP_CLEAN"
  fi
}
trap cleanup EXIT

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --password) PASSWORD="${2:?--password butuh nilai}"; shift 2 ;;
      --port) PORT="${2:?--port butuh nilai}"; PORT_SET=1; shift 2 ;;
      --http-port) HTTP_PORT="${2:?--http-port butuh nilai}"; shift 2 ;;
      --display) DISPLAY_NUM="${2:?--display butuh nilai}"; shift 2 ;;
      --version) VERSION="${2:?--version butuh nilai}"; shift 2 ;;
      --base-url) BASE_URL="${2:?--base-url butuh nilai}"; shift 2 ;;
      --dry-run) DRY_RUN=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) die "Opsi tidak dikenal: $1" ;;
    esac
  done
}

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

is_root() { [ "$(id -u)" = 0 ]; }

run_root() {
  if is_root; then
    "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo "$@"
  else
    die "Butuh hak root (sudo tidak tersedia)"
  fi
}

run_as_user() {
  local user="$1"
  shift
  if is_root && [ -n "$user" ] && [ "$user" != "root" ]; then
    if command -v runuser >/dev/null 2>&1; then
      runuser -u "$user" -- "$@"
    elif command -v sudo >/dev/null 2>&1; then
      sudo -u "$user" -- "$@"
    elif command -v su >/dev/null 2>&1; then
      su -s /bin/sh -c "$(printf '%q ' "$@")" "$user"
    else
      "$@"
    fi
  else
    "$@"
  fi
}

plan() {
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

win_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -w "$1"
  else
    printf '%s' "$1"
  fi
}

detect_ip() {
  local ip=""
  if command -v hostname >/dev/null 2>&1; then
    ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
  fi
  if [ -z "$ip" ] && command -v ip >/dev/null 2>&1; then
    ip="$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n 1)"
  fi
  [ -n "$ip" ] || ip="IP-PERANGKAT"
  printf '%s' "$ip"
}

vnc_password_file() {
  local plain="$1" out="$2" key="e84ad660c4721ae0"
  command -v openssl >/dev/null 2>&1 || die "openssl tidak tersedia, tidak bisa menulis file sandi VNC"
  if printf '%s\0\0\0\0\0\0\0\0' "$plain" | head -c 8 | openssl enc -des-ecb -K "$key" -nopad > "$out" 2>/dev/null; then
    :
  elif printf '%s\0\0\0\0\0\0\0\0' "$plain" | head -c 8 | openssl enc -des-ecb -provider legacy -provider default -K "$key" -nopad > "$out" 2>/dev/null; then
    :
  else
    rm -f "$out"
    die "openssl tidak mendukung DES-ECB (butuh openssl 1.1 atau openssl 3 dengan provider legacy)"
  fi
  [ -s "$out" ] || die "File sandi VNC kosong hasil enkripsi"
  chmod 600 "$out"
}

install_linux_package() {
  step "Memasang paket server VNC"
  if command -v apt-get >/dev/null 2>&1; then
    plan apt-get update
    plan apt-get install -y tightvncserver
  elif command -v dnf >/dev/null 2>&1; then
    plan dnf install -y tightvnc
  elif command -v yum >/dev/null 2>&1; then
    plan yum install -y tightvnc
  elif command -v zypper >/dev/null 2>&1; then
    plan zypper --non-interactive install tightvnc
  elif command -v apk >/dev/null 2>&1; then
    plan apk add --no-cache tightvnc
  else
    if [ "$DRY_RUN" = 1 ]; then
      printf '[dry-run] pasang paket server VNC (tightvncserver / tigervnc-server)\n'
    else
      die "Package manager tidak dikenali. Pasang manual: tightvncserver / tigervnc-server"
    fi
  fi
}

find_vnc_binary() {
  local candidate
  for candidate in Xtightvnc Xvnc; do
    if command -v "$candidate" >/dev/null 2>&1; then
      printf '%s' "$candidate"
      return 0
    fi
  done
  return 1
}

open_firewall() {
  local port="$1"
  step "Membuka port $port di firewall"
  if command -v ufw >/dev/null 2>&1; then
    plan ufw allow "$port/tcp"
  elif command -v firewall-cmd >/dev/null 2>&1; then
    plan firewall-cmd --permanent --add-port="$port/tcp"
    plan firewall-cmd --reload
  else
    warn "Tidak ada ufw/firewalld. Buka port $port manual bila perlu."
  fi
}

setup_linux() {
  local vnc_bin passwd_dir passwd_file rfb_port log_file user_name

  install_linux_package

  vnc_bin="$(find_vnc_binary || echo Xvnc)"
  if [ "$DRY_RUN" != 1 ] && ! command -v "$vnc_bin" >/dev/null 2>&1; then
    die "Xvnc/Xtightvnc tidak ditemukan setelah pemasangan"
  fi

  user_name="${SUDO_USER:-$(id -un)}"
  if is_root && [ -n "${SUDO_USER:-}" ]; then
    passwd_dir="/home/$SUDO_USER/.vnc"
  else
    passwd_dir="$HOME/.vnc"
  fi
  passwd_file="$passwd_dir/passwd"

  step "Menyiapkan file sandi di $passwd_file"
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] mkdir -p %s\n' "$passwd_dir"
    printf '[dry-run] tulis 8 byte sandi terobfuskasi (mode 600)\n'
  else
    mkdir -p "$passwd_dir"
    vnc_password_file "$PASSWORD" "$passwd_file"
    if is_root && [ -n "${SUDO_USER:-}" ]; then
      chown "$SUDO_USER" "$passwd_dir" "$passwd_file" 2>/dev/null || true
    fi
    say "File sandi siap."
  fi

  if [ "$PORT_SET" = 1 ]; then
    rfb_port="$PORT"
  else
    rfb_port=$((5900 + DISPLAY_NUM))
  fi

  step "Menjalankan $vnc_bin pada display :$DISPLAY_NUM (port $rfb_port)"
  log_file="$passwd_dir/h4ck-vnc.log"
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] %s :%s -geometry 1920x1080 -depth 24 -rfbauth %s -rfbport %s -SecurityTypes VncAuth -desktop h4ck\n' \
      "$vnc_bin" "$DISPLAY_NUM" "$passwd_file" "$rfb_port"
  else
    if is_root && [ -n "${SUDO_USER:-}" ]; then
      run_as_user "$SUDO_USER" "$vnc_bin" ":$DISPLAY_NUM" -geometry 1920x1080 -depth 24 \
        -rfbauth "$passwd_file" -rfbport "$rfb_port" -SecurityTypes VncAuth -desktop h4ck \
        >"$log_file" 2>&1 &
    else
      "$vnc_bin" ":$DISPLAY_NUM" -geometry 1920x1080 -depth 24 \
        -rfbauth "$passwd_file" -rfbport "$rfb_port" -SecurityTypes VncAuth -desktop h4ck \
        >"$log_file" 2>&1 &
    fi
    sleep 2
    if ! kill -0 $! 2>/dev/null; then
      die "Server VNC gagal start. Log: $log_file"
    fi
    say "Log server: $log_file"
  fi

  open_firewall "$rfb_port"

  local ip
  ip="$(detect_ip)"
  say ""
  say "=== SIAP ==="
  say "Alamat VNC    : $ip:$rfb_port"
  say "Sandi         : $PASSWORD"
  say "Layar        : :$DISPLAY_NUM"
  say "Catatan       : viewer VNC (TightVNC/RealVNC/TigerVNC) isi alamat $ip port $rfb_port"
}

setup_windows_from_bash() {
  step "Menjalankan pemasangan Windows lewat PowerShell"
  TMP_CLEAN="$(mktemp "${TMPDIR:-/tmp}/h4ck-vnc.XXXXXX.ps1")"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$BASE_URL/scripts/vnc-setup.ps1" -o "$TMP_CLEAN"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$TMP_CLEAN" "$BASE_URL/scripts/vnc-setup.ps1"
  else
    die "curl atau wget tidak tersedia"
  fi
  local args=(-NoProfile -ExecutionPolicy Bypass -File "$(win_path "$TMP_CLEAN")" -Version "$VERSION")
  local pass_file=""
  if [ -n "$PASSWORD" ]; then
    pass_file="$(mktemp "${TMPDIR:-/tmp}/h4ck-pass.XXXXXX.txt")"
    chmod 600 "$pass_file"
    printf '%s' "$PASSWORD" > "$pass_file"
    args+=(-PasswordFile "$(win_path "$pass_file")")
  fi
  args+=(-Port "$PORT")
  args+=(-HttpPort "$HTTP_PORT")
  [ "$DRY_RUN" = 1 ] && args+=(-DryRun)
  powershell.exe "${args[@]}"
  rm -f "$pass_file"
}

parse_args "$@"
detect_os

[ -n "$PASSWORD" ] || PASSWORD="$DEFAULT_PASSWORD"
if [ "${#PASSWORD}" -gt 8 ]; then
  warn "TightVNC hanya memakai 8 karakter pertama dari sandi."
  PASSWORD="${PASSWORD:0:8}"
fi

case "$OS" in
  linux) setup_linux ;;
  windows) setup_windows_from_bash ;;
  macos) die "TightVNC tidak tersedia untuk macOS. Pakai Windows atau Linux." ;;
  *) die "Sistem operasi tidak didukung: $(uname -a)" ;;
esac
