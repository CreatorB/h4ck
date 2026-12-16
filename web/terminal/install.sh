#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${H4CK_BASE_URL:-https://raw.githubusercontent.com/CreatorB/h4ck/main/web/terminal}"
WEB_DIR=""
PASSWORD=""
CONSOLE_NAME="terminal.php"
ALLOW_IPS=""
DRY_RUN=0
INSTALLED=()

usage() {
  printf '%s\n' "Pakai: install.sh [opsi]"
  printf '%s\n' ""
  printf '%s\n' "  --dir PATH        folder web root (default: public_html bila ada)"
  printf '%s\n' "  --pass SANDI      sandi terminal, ditulis ke .h4ck-web-pass"
  printf '%s\n' "  --console-name NAMA nama berkas terminal (default: terminal.php)"
  printf '%s\n' "  --allow-ip IP     batasi akses ke IP/subnet ini (bisa diulang)"
  printf '%s\n' "  --base-url URL    sumber unduhan lain"
  printf '%s\n' "  --dry-run         tampilkan rencana tanpa mengubah apa pun"
  printf '%s\n' ""
  printf '%s\n' "Contoh: bash install.sh --pass 'sandi-anda' --allow-ip 203.0.113.7"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dir) WEB_DIR="${2:?--dir butuh nilai}"; shift 2 ;;
    --pass) PASSWORD="${2:?--pass butuh nilai}"; shift 2 ;;
    --console-name) CONSOLE_NAME="${2:?--console-name butuh nilai}"; shift 2 ;;
    --allow-ip) ALLOW_IPS="$ALLOW_IPS $2"; shift 2 ;;
    --base-url) BASE_URL="${2:?--base-url butuh nilai}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'ERROR: opsi tidak dikenal: %s\n' "$1" >&2; usage >&2; exit 1 ;;
  esac
done

say() { printf '%s\n' "$*"; }
step() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[ -n "$WEB_DIR" ] || WEB_DIR="$(pwd)"
case "$WEB_DIR" in
  */*) ;;
  *) WEB_DIR="$PWD/$WEB_DIR" ;;
esac
WEB_DIR="${WEB_DIR%/}"
case "$(basename "$WEB_DIR")" in
  public_html|www|htdocs|web) ;;
  *)
    for candidate in "$WEB_DIR/public_html" "$WEB_DIR/www" "$WEB_DIR/htdocs" "$(dirname "$WEB_DIR")/public_html" "$(dirname "$WEB_DIR")/www"; do
      if [ -d "$candidate" ]; then
        WEB_DIR="$candidate"
        break
      fi
    done
    ;;
esac
ALLOW_IPS="$(printf '%s' "$ALLOW_IPS" | sed 's/^[[:space:]]*//; s/[[:space:]][[:space:]]*/ /g')"
PARENT_DIR="$(dirname "$WEB_DIR")"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/h4ck-terminal.XXXXXX")"
cleanup() {
  for f in ${INSTALLED[@]+"${INSTALLED[@]}"}; do
    rm -f "$f"
  done
  rm -rf "$WORK"
}
trap cleanup EXIT

fetch() {
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$1" -o "$2"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$2" "$1"
  else
    die "curl atau wget tidak tersedia"
  fi
}

if [ "$DRY_RUN" = "1" ]; then
  step "Rencana (dry-run, tidak ada yang diubah)"
  say "  sumber unduhan : $BASE_URL"
  say "  web root        : $WEB_DIR"
  say "  berkas terminal : $WEB_DIR/$CONSOLE_NAME"
  say "  aturan .htaccess: $WEB_DIR/.htaccess (blok h4ck-web-terminal)"
  say "  berkas sandi    : $PARENT_DIR/.h4ck-web-pass"
  [ -n "$ALLOW_IPS" ] && say "  IP diizinkan    :$ALLOW_IPS"
  exit 0
fi

mkdir -p "$WEB_DIR" || die "gagal membuat folder: $WEB_DIR"

step "Mengunduh berkas dari $BASE_URL"
fetch "$BASE_URL/$CONSOLE_NAME" "$WORK/terminal.php"
[ -s "$WORK/terminal.php" ] || die "berkas kosong setelah diunduh"
head -c 5 "$WORK/terminal.php" | grep -q '<?php' || die "berkas bukan PHP yang valid"

step "Memasang $CONSOLE_NAME ke $WEB_DIR"
cp "$WORK/terminal.php" "$WEB_DIR/$CONSOLE_NAME" || die "gagal menulis $WEB_DIR/$CONSOLE_NAME"
INSTALLED+=("$WEB_DIR/$CONSOLE_NAME")
chmod 0644 "$WEB_DIR/$CONSOLE_NAME" 2>/dev/null || true

if [ -n "$PASSWORD" ]; then
  printf '%s' "$PASSWORD" > "$PARENT_DIR/.h4ck-web-pass" || die "gagal menulis $PARENT_DIR/.h4ck-web-pass"
  chmod 0600 "$PARENT_DIR/.h4ck-web-pass" 2>/dev/null || true
  step "Sandi ditulis ke $PARENT_DIR/.h4ck-web-pass"
else
  step "Sandi belum diatur"
  say "  Buat berkas $PARENT_DIR/.h4ck-web-pass berisi satu baris sandi, atau"
  say "  tambahkan SetEnv H4CK_WEB_PASS \"sandi-anda\" di blok .htaccess di bawah"
fi

HTACCESS="$WEB_DIR/.htaccess"
HTACCESS_TMP="$WEB_DIR/.htaccess.h4ck.tmp"
BLOCK_START="# BEGIN h4ck-web-terminal"
BLOCK_END="# END h4ck-web-terminal"
if [ -f "$HTACCESS" ]; then
  cp "$HTACCESS" "$HTACCESS.bak-h4ck-$(date +%Y%m%d%H%M%S)"
  sed "/^${BLOCK_START}\$/,/^${BLOCK_END}\$/d" "$HTACCESS" > "$HTACCESS_TMP"
else
  : > "$HTACCESS_TMP"
fi
{
  printf '%s\n' "$BLOCK_START"
  printf '%s\n' "Options -Indexes"
  if [ -n "$PASSWORD" ]; then
    printf '%s\n' "SetEnv H4CK_WEB_PASS \"$PASSWORD\""
  fi
  if [ -n "$ALLOW_IPS" ]; then
    printf '%s\n' "<Files \"$CONSOLE_NAME\">"
    printf '%s\n' "  Require ip $ALLOW_IPS"
    printf '%s\n' "</Files>"
  fi
  printf '%s\n' "$BLOCK_END"
} >> "$HTACCESS_TMP"
mv "$HTACCESS_TMP" "$HTACCESS" || die "gagal menulis $HTACCESS"
step "Aturan .htaccess ditulis di $HTACCESS"

INSTALLED=()

say ""
say "=== SIAP ==="
say "Terminal : $WEB_DIR/$CONSOLE_NAME"
say "Alamat   : https://domain-kamu/$CONSOLE_NAME"
say ""
say "PERINGATAN:"
say "  1. Ganti sandi sebelum dipakai, jangan dibiarkan bawaan"
say "  2. Scanner internet mencari terminal.php; ganti nama berkasnya kalau perlu"
say "  3. Hapus berkas ini dari hosting setelah selesai, atau batasi IP"
