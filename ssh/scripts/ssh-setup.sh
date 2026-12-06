#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_PASSWORD="12345678"
PASSWORD_AUTH="yes"
PERMIT_ROOT="no"
PASSWORD=""
PORT=""
USER_NAME=""
ROOT_LOGIN=0
AUTOSTART=1
DRY_RUN=0
STATUS_ONLY=0
RELAX_POLICY=0
CREATE_USER=0
PUBKEY=""
PUBKEY_URL=
OS=""
PASSWORD_FILE=""
TMP_FILES=""

usage() {
  cat <<EOF
Pemakaian: ssh-setup.sh [opsi]

Pasang server SSH, aktifkan sekarang, dan daftarkan autostart setelah reboot.
Windows, Linux, macOS, Android (Termux), dan iOS (jailbreak) didukung.

  --user NAMA              akun login SSH (default: pengguna saat ini)
  --port N                 port SSH 1-65535 (default: 22; Termux 8022)
  --password SANDI         sandi akun (default: H4CK_SSH_PASSWORD, lalu ${DEFAULT_PASSWORD})
  --root-login             izinkan login root memakai sandi
  --no-autostart           jangan daftarkan autostart saat boot
  --create-user            buat akun lokal kalau belum ada (dipakai bila akun utama adalah akun Microsoft)
  --pubkey                 public key operator (isi inline, path file, atau URL lewat --pubkey-url)
  --relax-password-policy  longgarkan kebijakan sandi Windows (butuh Administrator)
  --dry-run                tampilkan rencana, jangan mengubah apa pun
  --status                 hanya tampilkan status
  -h, --help               tampilkan bantuan ini
EOF
}

say() { printf '%s\n' "$*"; }
step() { printf '==> %s\n' "$*"; }
warn() { printf 'PERINGATAN: %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

cleanup() {
  local f
  if [ -n "$PASSWORD_FILE" ] && [ -f "$PASSWORD_FILE" ]; then
    rm -f "$PASSWORD_FILE"
  fi
  for f in $TMP_FILES; do
    rm -f "$f"
  done
}
trap cleanup EXIT

plan() {
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --user) USER_NAME="${2:?--user butuh nilai}"; shift 2 ;;
      --port) PORT="${2:?--port butuh nilai}"; shift 2 ;;
      --password) PASSWORD="${2:?--password butuh nilai}"; shift 2 ;;
      --root-login) ROOT_LOGIN=1; shift ;;
      --no-autostart) AUTOSTART=0; shift ;;
      --create-user) CREATE_USER=1; shift ;;
      --pubkey) PUBKEY="${2:?--pubkey butuh nilai}"; shift 2 ;;
      --pubkey-url) PUBKEY_URL="${2:?--pubkey-url butuh nilai}"; shift 2 ;;
      --relax-password-policy) RELAX_POLICY=1; shift ;;
      --dry-run) DRY_RUN=1; shift ;;
      --status) STATUS_ONLY=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) die "Opsi tidak dikenal: $1" ;;
    esac
  done
}

validate_target() {
  case "$PORT" in
    ''|*[!0-9]*) die "Port harus angka (contoh: 22)" ;;
  esac
  if [ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ]; then
    die "Port $PORT di luar rentang 1-65535"
  fi
  case "$USER_NAME" in
    *[!A-Za-z0-9._-]*) die "Nama akun hanya boleh huruf, angka, titik, garis bawah, dan strip" ;;
  esac
}

validate_password() {
  local nl
  nl='
'
  case "$PASSWORD" in
    *"$nl"*) die "Sandi tidak boleh berisi baris baru" ;;
  esac
}

is_ios() {
  [ -e /var/jb ] && return 0
  [ -d /Applications/Cydia.app ] && return 0
  uname -a 2>/dev/null | grep -qiE 'iPhone|iPad|iPod' && return 0
  return 1
}

is_android() {
  [ -d /data/data/com.termux/files/usr ] && return 0
  case "${PREFIX:-}" in *com.termux*) return 0 ;; esac
  return 1
}

detect_os() {
  local s
  s="$(uname -s 2>/dev/null || echo unknown)"
  case "$s" in
    MINGW*|MSYS*|CYGWIN*|Windows_NT) OS=windows ;;
    Darwin) if is_ios; then OS=ios; else OS=macos; fi ;;
    Linux) if is_android; then OS=android; else OS=linux; fi ;;
    *) OS=unsupported ;;
  esac
}

resolve_user() {
  [ -n "$USER_NAME" ] && return 0
  USER_NAME="$(id -un 2>/dev/null || whoami)"
  [ -n "$USER_NAME" ] || die "Tidak bisa menentukan nama akun; pakai --user"
}

resolve_password() {
  [ -n "$PASSWORD" ] && return 0
  if [ -n "${H4CK_SSH_PASSWORD:-}" ]; then
    PASSWORD="$H4CK_SSH_PASSWORD"
    return 0
  fi
  if [ -f "$HOME/.config/h4ck/ssh-password" ]; then
    if command -v stat >/dev/null 2>&1; then
      perms="$(stat -c '%a' "$HOME/.config/h4ck/ssh-password" 2>/dev/null || echo '')"
      if [ -n "$perms" ]; then
        group_bit="${perms: -2:1}"
        other_bit="${perms: -1:1}"
        if [ "$group_bit" != "0" ] || [ "$other_bit" != "0" ]; then
          warn "Izin $HOME/.config/h4ck/ssh-password ($perms) terlalu longgar; perbaiki: chmod 600"
        fi
      fi
    fi
    PASSWORD="$(head -n1 "$HOME/.config/h4ck/ssh-password")"
    [ -n "$PASSWORD" ] && return 0
  fi
  PASSWORD="$DEFAULT_PASSWORD"
}

resolve_port() {
  [ -n "$PORT" ] && return 0
  if [ "$OS" = android ]; then PORT=8022; else PORT=22; fi
}

as_root() {
  local out
  if [ "$(id -u)" = 0 ]; then
    "$@"
    return $?
  fi
  if ! command -v sudo >/dev/null 2>&1; then
    die "Butuh hak root dan sudo tidak tersedia"
  fi
  if [ -t 0 ]; then
    sudo "$@"
    return $?
  fi
  out="$(sudo -n "$@" 2>&1)" || {
    printf '%s\n' "$out" >&2
    die "Perintah gagal (butuh hak root): $*"
  }
}

win_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -w "$1"
  else
    printf '%s' "$1"
  fi
}

lan_ip() {
  local ip=""
  if [ "$OS" = windows ]; then
    ip="$(powershell.exe -NoProfile -Command "\$idx=(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1).InterfaceIndex; (Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex \$idx -ErrorAction SilentlyContinue | Where-Object { \$_.IPAddress -notlike '169.254*' } | Select-Object -First 1).IPAddress" 2>/dev/null | tr -d '\r\n')"
    if [ -z "$ip" ]; then
      ip="$(ipconfig 2>/dev/null | tr -d '\r' | awk '
        tolower($0) ~ /ipv4/ {
          if (match($0, /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/)) {
            ip = substr($0, RSTART, RLENGTH)
            if (ip ~ /^192\.168\./) { print ip; found = 1; exit }
            if (first == "") first = ip
          }
        }
        END { if (!found && first != "") print first }
      ')"
    fi
    printf '%s' "$ip"
    return 0
  fi
  if command -v hostname >/dev/null 2>&1; then
    ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
  fi
  if [ -z "$ip" ] && command -v ip >/dev/null 2>&1; then
    ip="$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1)"
  fi
  if [ -z "$ip" ] && command -v ifconfig >/dev/null 2>&1; then
    ip="$(ifconfig 2>/dev/null | awk '/inet /{print $2}' | head -n1)"
  fi
  printf '%s' "$ip"
}

configure_unix_sshd() {
  local cfg="$1" tmp new backup
  step "Mengatur $cfg"
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] sisipkan blok terkelola ke %s\n' "$cfg"
    printf '[dry-run] Port %s, PasswordAuthentication %s, PermitRootLogin %s\n' "$PORT" "$PASSWORD_AUTH" "$PERMIT_ROOT"
    return 0
  fi
  tmp="$(mktemp "${TMPDIR:-/tmp}/h4ck-sshd.XXXXXX")"
  new="$tmp.new"
  TMP_FILES="$TMP_FILES $tmp $new"
  if [ -f "$cfg" ]; then
    backup="$cfg.bak-h4ck-$(date +%Y%m%d%H%M%S)-$$"
    as_root cp "$cfg" "$backup"
    as_root chmod 600 "$backup"
    grep -viE '^[[:space:]]*(Port|PasswordAuthentication|PubkeyAuthentication|PermitRootLogin)[[:space:]]' "$cfg" > "$tmp" || true
  else
    : > "$tmp"
  fi
  {
    printf '%s\n' '# BEGIN h4ck-ssh'
    printf 'Port %s\n' "$PORT"
    printf 'PasswordAuthentication %s\n' "$PASSWORD_AUTH"
    printf 'PubkeyAuthentication yes\n'
    printf 'PermitRootLogin %s\n' "$PERMIT_ROOT"
    printf '%s\n' '# END h4ck-ssh'
    cat "$tmp"
  } > "$new"
  as_root cp "$new" "$cfg"
  as_root chmod 600 "$cfg"
  rm -f "$tmp" "$new"
}

validate_sshd_config() {
  local bin
  for bin in /usr/sbin/sshd /usr/local/sbin/sshd "$(command -v sshd 2>/dev/null || true)"; do
    [ -n "$bin" ] && [ -x "$bin" ] || continue
    step "Validasi konfigurasi ($bin -t)"
    if ! as_root "$bin" -t; then
      die "Konfigurasi sshd tidak valid; lihat pesan di atas"
    fi
    return 0
  done
  warn "sshd tidak ditemukan untuk validasi konfigurasi; lanjutkan"
}

ensure_host_keys() {
  command -v ssh-keygen >/dev/null 2>&1 || return 0
  plan as_root ssh-keygen -A
}

resolve_pubkey() {
  [ -n "$PUBKEY_URL" ] && PUBKEY="$(curl -fsSL "$PUBKEY_URL" 2>/dev/null || wget -qO- "$PUBKEY_URL" 2>/dev/null)" && return 0
  [ -z "$PUBKEY" ] && return 0
  case "$PUBKEY" in
    ssh-*|ecdsa-*|sk-*) return 0 ;;
    *)
      if [ -f "$PUBKEY" ]; then
        PUBKEY="$(head -n 1 "$PUBKEY")"
      else
        die "Public key tidak valid: bukan inline, bukan path file"
      fi
      ;;
  esac
}

install_pubkey() {
  [ -n "$PUBKEY" ] || return 0
  local home dir
  home="$(getent passwd "$USER_NAME" 2>/dev/null | cut -d: -f6)"
  [ -n "$home" ] || home="/home/$USER_NAME"
  dir="$home/.ssh"
  mkdir -p "$dir"
  chmod 700 "$dir"
  touch "$dir/authorized_keys"
  grep -qxF "$PUBKEY" "$dir/authorized_keys" 2>/dev/null || printf '%s
' "$PUBKEY" >> "$dir/authorized_keys"
  chown -R "$USER_NAME" "$dir" 2>/dev/null || true
  chmod 600 "$dir/authorized_keys"
  step "Public key operator dipasang di $dir/authorized_keys"
}

ensure_unix_user() {
  if id "$USER_NAME" >/dev/null 2>&1; then
    return 0
  fi
  if [ "$CREATE_USER" != 1 ]; then
    die "Akun $USER_NAME tidak ada. Buat dulu dengan --create-user, atau pilih akun lain dengan --user."
  fi
  step "Membuat akun lokal $USER_NAME"
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] useradd -m -s /bin/bash %s\n' "$USER_NAME"
    return 0
  fi
  if command -v useradd >/dev/null 2>&1; then
    as_root useradd -m -s /bin/bash "$USER_NAME"
  elif command -v adduser >/dev/null 2>&1; then
    as_root adduser --disabled-password --gecos "" "$USER_NAME"
  else
    die "Tidak ada useradd/adduser untuk membuat akun $USER_NAME"
  fi
}

set_unix_password() {
  step "Menyandi akun $USER_NAME"
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] chpasswd untuk %s\n' "$USER_NAME"
    return 0
  fi
  if ! printf '%s:%s\n' "$USER_NAME" "$PASSWORD" | as_root chpasswd; then
    die "Gagal menyandi akun $USER_NAME. Kebijakan sandi sistem bisa menolak nilai ini (Debian/Ubuntu minimal 8 karakter)."
  fi
}

unix_service_name() {
  if command -v systemctl >/dev/null 2>&1; then
    if systemctl list-unit-files 2>/dev/null | grep -qE '^ssh\.service'; then
      printf 'ssh'
    else
      printf 'sshd'
    fi
  else
    printf 'ssh'
  fi
}

enable_unix_service() {
  local svc
  svc="$(unix_service_name)"
  step "Menyalakan layanan $svc"
  if command -v systemctl >/dev/null 2>&1; then
    if [ "$AUTOSTART" = 1 ]; then
      plan as_root systemctl enable "$svc"
    fi
    plan as_root systemctl restart "$svc"
  else
    plan as_root service "$svc" restart
    if [ "$AUTOSTART" = 1 ]; then
      if command -v rc-update >/dev/null 2>&1; then
        plan as_root rc-update add "$svc" default
      else
        plan as_root update-rc.d "$svc" defaults
      fi
    fi
  fi
}

port_is_listening() {
  local p="$1"
  if command -v ss >/dev/null 2>&1; then
    ss -ltn 2>/dev/null | grep -qE "[:.]${p}[[:space:]]" && return 0
  fi
  if command -v netstat >/dev/null 2>&1; then
    netstat -ltn 2>/dev/null | grep -qE "[:.]${p}[[:space:]]" && return 0
  fi
  return 1
}

setup_linux() {
  local mgr pkgs install_cmd
  if command -v apt-get >/dev/null 2>&1; then
    mgr=apt-get; pkgs="openssh-server"; install_cmd=(install -y)
  elif command -v dnf >/dev/null 2>&1; then
    mgr=dnf; pkgs="openssh-server"; install_cmd=(install -y)
  elif command -v yum >/dev/null 2>&1; then
    mgr=yum; pkgs="openssh-server"; install_cmd=(install -y)
  elif command -v zypper >/dev/null 2>&1; then
    mgr=zypper; pkgs="openssh"; install_cmd=(install -y)
  elif command -v pacman >/dev/null 2>&1; then
    mgr=pacman; pkgs="openssh"; install_cmd=(-S --needed --noconfirm)
  elif command -v apk >/dev/null 2>&1; then
    mgr=apk; pkgs="openssh"; install_cmd=(add --no-cache)
  else
    die "Package manager tidak dikenali. Pasang openssh-server manual, lalu ulangi."
  fi

  step "Memasang server SSH ($mgr: $pkgs)"
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] %s %s %s\n' "$mgr" "${install_cmd[*]}" "$pkgs"
  else
    as_root "$mgr" "${install_cmd[@]}" "$pkgs"
  fi

  configure_unix_sshd /etc/ssh/sshd_config
  ensure_host_keys
  validate_sshd_config
  ensure_unix_user
  set_unix_password
  resolve_pubkey
  install_pubkey
  enable_unix_service
}

setup_macos() {
  configure_unix_sshd /etc/ssh/sshd_config
  ensure_host_keys
  validate_sshd_config

  step "Mengaktifkan Remote Login (launchd com.openssh.sshd)"
  plan as_root systemsetup -setremotelogin on
  if [ "$DRY_RUN" = 0 ]; then
    as_root launchctl kickstart -k system/com.openssh.sshd >/dev/null 2>&1 || true
  fi

  step "Menyandi akun lokal $USER_NAME"
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] dscl . -passwd /Users/%s\n' "$USER_NAME"
  else
    warn "Di macOS, sandi terlihat singkat di daftar proses selama perintah berjalan."
    if ! as_root dscl . -passwd "/Users/$USER_NAME" "$PASSWORD"; then
      warn "Gagal menyandi akun lokal (akun dari Active Directory/Google?). Setel sandi lewat System Settings > Users & Groups."
    fi
  fi

  if [ "$AUTOSTART" = 1 ]; then
    step "Autostart: Remote Login tersimpan di launchd, sshd otomatis jalan saat boot"
  fi
}

set_termux_password() {
  step "Menyandi akun Termux $USER_NAME"
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] passwd untuk %s\n' "$USER_NAME"
    return 0
  fi
  if ! command -v passwd >/dev/null 2>&1; then
    warn "Perintah passwd tidak ada. Pasang: pkg install shadow"
    return 0
  fi
  if [ ! -t 0 ]; then
    warn "passwd butuh terminal interaktif: jalankan passwd di Termux, masukkan sandi, lalu ulangi."
    return 0
  fi
  printf '%s\n%s\n' "$PASSWORD" "$PASSWORD" | passwd
}

setup_termux_boot() {
  local dir="$HOME/.termux/boot" f
  step "Menyiapkan autostart lewat Termux:Boot"
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] buat %s/ssh-server\n' "$dir"
    return 0
  fi
  mkdir -p "$dir"
  f="$dir/ssh-server"
  {
    printf '%s\n' '#!/data/data/com.termux/files/usr/bin/sh'
    printf '%s\n' 'command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock'
    printf 'exec sshd -p %s\n' "$PORT"
  } > "$f"
  chmod 700 "$f"
  say "Pasang aplikasi Termux:Boot, lalu nyalakan ulang perangkat."
}

setup_android() {
  step "Memasang OpenSSH di Termux"
  if command -v pkg >/dev/null 2>&1; then
    plan pkg install openssh -y
  elif command -v apt >/dev/null 2>&1; then
    plan apt install openssh -y
  else
    die "pkg/apt tidak ditemukan. Install Termux, lalu ulangi."
  fi

  set_termux_password

  step "Menjalankan sshd di port $PORT"
  plan sshd -p "$PORT"

  if [ "$AUTOSTART" = 1 ]; then
    setup_termux_boot
  fi
}

set_ios_password() {
  step "Menyandi akun mobile/root di iOS"
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run] passwd mobile\n'
    return 0
  fi
  if [ ! -t 0 ]; then
    warn "passwd butuh terminal interaktif: jalankan 'su' (sandi default alpine), lalu 'passwd mobile'."
    return 0
  fi
  printf '%s\n%s\n' "$PASSWORD" "$PASSWORD" | passwd mobile
}

setup_ios() {
  if [ -x /usr/sbin/sshd ]; then
    step "iOS jailbreak terdeteksi, OpenSSH sudah ada"
    configure_unix_sshd /etc/ssh/sshd_config
    ensure_host_keys
    validate_sshd_config
    set_ios_password
    step "Autostart: launchd menjalankan com.openssh.sshd saat boot (paket jailbreak)"
    if [ "$DRY_RUN" = 0 ]; then
      launchctl list 2>/dev/null | grep -q sshd || warn "Job launchd sshd belum terlihat; muat ulang perangkat."
    fi
  else
    step "iOS tanpa jailbreak: tidak ada sshd yang bisa dipasang lewat skrip"
    cat <<'EOF'
Pilihan yang bisa dilakukan:
  1. Jailbreak, lalu pasang paket OpenSSH (sshd aktif otomatis saat boot).
  2. Pakai aplikasi SSH server pihak ketiga (mis. MobileServer) dan aktifkan
     autostart lewat Shortcuts atau Background App Refresh.
  3. Akses perangkat iOS lewat SSH dari mesin lain dengan terowongan
     (Tailscale/Cloudflare Tunnel) memakai aplikasi SSH client.
EOF
  fi
}

write_password_file() {
  PASSWORD_FILE="$(mktemp "${TMPDIR:-/tmp}/h4ck-pass.XXXXXX")"
  chmod 600 "$PASSWORD_FILE"
  printf '%s' "$PASSWORD" > "$PASSWORD_FILE"
}

setup_windows() {
  local ps="$SCRIPT_DIR/ssh-setup.ps1" psw
  [ -f "$ps" ] || die "Berkas $ps tidak ditemukan"
  psw="$(win_path "$ps")"
  local args=(-NoProfile -ExecutionPolicy Bypass -File "$psw" -Port "$PORT")
  [ -n "$USER_NAME" ] && args+=(-User "$USER_NAME")
  [ "$ROOT_LOGIN" = 1 ] && args+=(-RootLogin)
  [ "$AUTOSTART" = 0 ] && args+=(-NoAutostart)
  [ "$RELAX_POLICY" = 1 ] && args+=(-RelaxPasswordPolicy)
  [ "$CREATE_USER" = 1 ] && args+=(-CreateUser)
  [ "$DRY_RUN" = 1 ] && args+=(-DryRun)
  [ "$STATUS_ONLY" = 1 ] && args+=(-Status)
  if [ "$STATUS_ONLY" = 0 ] && [ "$DRY_RUN" = 0 ]; then
    write_password_file
    args+=(-PasswordFile "$(win_path "$PASSWORD_FILE")")
  fi
  local rc=0
  powershell.exe "${args[@]}" || rc=$?
  cleanup
  PASSWORD_FILE=""
  say "Log detail: $(win_path "${TEMP:-/tmp}/h4ck-install.log")"
  return $rc
}

status_unix() {
  local svc active
  svc="$(unix_service_name)"
  say "Sistem operasi : $OS"
  if command -v systemctl >/dev/null 2>&1; then
    active="$(systemctl is-active "$svc" 2>/dev/null || echo tidak diketahui)"
    say "Layanan $svc    : $active / autostart $(systemctl is-enabled "$svc" 2>/dev/null || echo tidak diketahui)"
  else
    active="tidak diketahui"
    say "Layanan $svc    : dicek manual (bukan systemd)"
  fi
  if port_is_listening "$PORT"; then
    say "Port $PORT      : listening"
  else
    say "Port $PORT      : belum listening"
  fi
  say "Konfigurasi    : $(grep -m1 '^PasswordAuthentication' /etc/ssh/sshd_config 2>/dev/null || echo tidak ditemukan)"
  say "IP lokal        : $(lan_ip)"
  say "Perintah        : ssh -p $PORT $USER_NAME@$(lan_ip)"
  [ "$active" = active ] || return 1
}

status_android() {
  local running="tidak berjalan"
  pgrep -f 'sshd' >/dev/null 2>&1 && running="berjalan"
  say "Sistem operasi : Android (Termux)"
  say "Proses sshd     : $running"
  if port_is_listening "$PORT"; then
    say "Port $PORT      : listening"
  else
    say "Port $PORT      : belum listening"
  fi
  say "Autostart       : $([ -x "$HOME/.termux/boot/ssh-server" ] && echo 'skrip Termux:Boot ada' || echo 'belum diatur')"
  say "IP lokal        : $(lan_ip)"
  say "Perintah        : ssh -p $PORT $USER_NAME@$(lan_ip)"
  [ "$running" = berjalan ] || return 1
}

status_ios() {
  local running="tidak berjalan"
  launchctl list 2>/dev/null | grep -q sshd && running="berjalan"
  say "Sistem operasi : iOS"
  say "launchd sshd    : $running"
  say "Perintah        : ssh -p $PORT mobile@$(lan_ip)"
  [ "$running" = berjalan ] || return 1
}

status_windows() {
  setup_windows
}

main() {
  parse_args "$@"
  detect_os
  resolve_user
  resolve_password
  resolve_port
  [ "$ROOT_LOGIN" = 1 ] && PERMIT_ROOT="yes"

  validate_target

  if [ "$STATUS_ONLY" = 1 ]; then
    local rc=0
    case "$OS" in
      windows) status_windows || rc=$? ;;
      android) status_android || rc=$? ;;
      ios) status_ios || rc=$? ;;
      linux|macos) status_unix || rc=$? ;;
      *) die "Sistem operasi tidak didukung: $(uname -a)" ;;
    esac
    return $rc
  fi

  validate_password

  if [ "$OS" = windows ]; then
    setup_windows || return $?
    return 0
  fi

  say "Sistem operasi : $OS"
  say "Akun           : $USER_NAME"
  say "Port           : $PORT"
  say "Sandi          : disembunyikan (panjang ${#PASSWORD} karakter)"
  say

  case "$OS" in
    linux) setup_linux ;;
    macos) setup_macos ;;
    android) setup_android ;;
    ios) setup_ios ;;
    *) die "Sistem operasi tidak didukung: $(uname -a)" ;;
  esac

  say
  say "Ringkasan"
  say "  Perintah  : ssh -p $PORT $USER_NAME@$(lan_ip)"
  say "  Autostart : $([ "$AUTOSTART" = 1 ] && echo aktif || echo tidak diaktifkan)"
  say "  Status    : jalankan scripts/ssh-status.sh"
}

main "$@"
