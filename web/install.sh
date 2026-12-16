#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${H4CK_BASE_URL:-https://raw.githubusercontent.com/CreatorB/h4ck/main/web}"
WEB_DIR=""
SHARE_DIR=""
PASSWORD=""
DAV_PASSWORD=""
CONSOLE_NAME="terminal.php"
DAV_NAME="dav.php"
ALLOW_IPS=""
DRY_RUN=0
INSTALLED=()

usage() {
  printf '%s\n' "Pakai: install.sh [opsi]"
  printf '%s\n' ""
  printf '%s\n' "  --dir PATH          folder web root (default: folder saat ini)"
  printf '%s\n' "  --share PATH        folder share WebDAV, wajib di luar web root"
  printf '%s\n' "  --pass SANDI        sandi terminal, ditulis ke .h4ck-web-pass"
  printf '%s\n' "  --dav-pass SANDI    sandi WebDAV, ditulis ke .h4ck-dav-pass"
  printf '%s\n' "  --console-name NAMA nama berkas terminal (default: terminal.php)"
  printf '%s\n' "  --dav-name NAMA     nama berkas WebDAV (default: dav.php)"
  printf '%s\n' "  --allow-ip IP       batasi akses ke IP/subnet ini (bisa diulang)"
  printf '%s\n' "  --base-url URL      sumber unduhan lain"
  printf '%s\n' "  --dry-run           tampilkan rencana tanpa mengubah apa pun"
  printf '%s\n' ""
  printf '%s\n' "Contoh: bash install.sh --dir ~/public_html --share ~/share --dav-pass 'sandi-dav'"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dir) WEB_DIR="${2:?--dir butuh nilai}"; shift 2 ;;
    --share) SHARE_DIR="${2:?--share butuh nilai}"; shift 2 ;;
    --pass) PASSWORD="${2:?--pass butuh nilai}"; shift 2 ;;
    --dav-pass) DAV_PASSWORD="${2:?--dav-pass butuh nilai}"; shift 2 ;;
    --console-name) CONSOLE_NAME="${2:?--console-name butuh nilai}"; shift 2 ;;
    --dav-name) DAV_NAME="${2:?--dav-name butuh nilai}"; shift 2 ;;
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
if [ -z "${WEB_DIR_SET:-}" ]; then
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
fi
WEB_DIR="${WEB_DIR%/}"
[ -n "$SHARE_DIR" ] || SHARE_DIR="$(dirname "$WEB_DIR")/share"
SHARE_DIR="${SHARE_DIR%/}"
ALLOW_IPS="$(printf '%s' "$ALLOW_IPS" | sed 's/^[[:space:]]*//; s/[[:space:]][[:space:]]*/ /g')"
PARENT_DIR="$(dirname "$WEB_DIR")"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/h4ck-web.XXXXXX")"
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
  say "  folder share    : $SHARE_DIR"
  say "  berkas terminal : $WEB_DIR/$CONSOLE_NAME"
  say "  berkas WebDAV   : $WEB_DIR/$DAV_NAME"
  say "  aturan .htaccess: $WEB_DIR/.htaccess (blok h4ck-web)"
  say "  berkas sandi    : $PARENT_DIR/.h4ck-web-pass dan $PARENT_DIR/.h4ck-dav-pass"
  say "  berkas root     : $PARENT_DIR/.h4ck-dav-root"
  [ -n "$ALLOW_IPS" ] && say "  IP diizinkan    :$ALLOW_IPS"
  exit 0
fi

case "$SHARE_DIR" in
  "$WEB_DIR"|"$WEB_DIR"/*) die "folder share harus berada di luar web root ($WEB_DIR)" ;;
esac
SHARE_DIR_PHP="$SHARE_DIR"
if command -v cygpath >/dev/null 2>&1; then
  converted="$(cygpath -m "$SHARE_DIR" 2>/dev/null || true)"
  if [ -n "$converted" ]; then
    SHARE_DIR_PHP="$converted"
  fi
fi

mkdir -p "$WEB_DIR" "$SHARE_DIR" || die "gagal membuat folder: $WEB_DIR / $SHARE_DIR"
chmod 0755 "$SHARE_DIR" 2>/dev/null || true

step "Mengunduh berkas dari $BASE_URL"
fetch "$BASE_URL/terminal.php" "$WORK/terminal.php"
fetch "$BASE_URL/dav.php" "$WORK/dav.php"
for f in terminal.php dav.php; do
  [ -s "$WORK/$f" ] || die "berkas $f kosong setelah diunduh"
  head -c 5 "$WORK/$f" | grep -q '<?php' || die "berkas $f bukan PHP yang valid"
done

step "Memasang berkas ke $WEB_DIR"
cp "$WORK/terminal.php" "$WEB_DIR/$CONSOLE_NAME" || die "gagal menulis $WEB_DIR/$CONSOLE_NAME"
INSTALLED+=("$WEB_DIR/$CONSOLE_NAME")
cp "$WORK/dav.php" "$WEB_DIR/$DAV_NAME" || die "gagal menulis $WEB_DIR/$DAV_NAME"
INSTALLED+=("$WEB_DIR/$DAV_NAME")
chmod 0644 "$WEB_DIR/$CONSOLE_NAME" "$WEB_DIR/$DAV_NAME" 2>/dev/null || true

if [ -n "$PASSWORD" ]; then
  printf '%s' "$PASSWORD" > "$PARENT_DIR/.h4ck-web-pass" || die "gagal menulis $PARENT_DIR/.h4ck-web-pass"
  chmod 0600 "$PARENT_DIR/.h4ck-web-pass" 2>/dev/null || true
  step "Sandi terminal ditulis ke $PARENT_DIR/.h4ck-web-pass"
else
  step "Sandi terminal belum diatur"
  say "  Buat berkas $PARENT_DIR/.h4ck-web-pass berisi satu baris sandi, atau"
  say "  tambahkan SetEnv H4CK_WEB_PASS \"sandi-anda\" di blok .htaccess di bawah"
fi

if [ -n "$DAV_PASSWORD" ]; then
  printf '%s' "$DAV_PASSWORD" > "$PARENT_DIR/.h4ck-dav-pass" || die "gagal menulis $PARENT_DIR/.h4ck-dav-pass"
  chmod 0600 "$PARENT_DIR/.h4ck-dav-pass" 2>/dev/null || true
  step "Sandi WebDAV ditulis ke $PARENT_DIR/.h4ck-dav-pass"
else
  step "Sandi WebDAV belum diatur"
  say "  WebDAV akan menolak semua permintaan sampai sandi diisi."
  say "  Buat berkas $PARENT_DIR/.h4ck-dav-pass berisi satu baris sandi, atau"
  say "  tambahkan SetEnv H4CK_DAV_PASS \"sandi-anda\" di blok .htaccess di bawah"
fi

printf '%s' "$SHARE_DIR_PHP" > "$PARENT_DIR/.h4ck-dav-root" || die "gagal menulis $PARENT_DIR/.h4ck-dav-root"
chmod 0600 "$PARENT_DIR/.h4ck-dav-root" 2>/dev/null || true
step "Folder share dicatat di $PARENT_DIR/.h4ck-dav-root"

HTACCESS="$WEB_DIR/.htaccess"
HTACCESS_TMP="$WEB_DIR/.htaccess.h4ck.tmp"
BLOCK_START="# BEGIN h4ck-web"
BLOCK_END="# END h4ck-web"
if [ -f "$HTACCESS" ]; then
  cp "$HTACCESS" "$HTACCESS.bak-h4ck-$(date +%Y%m%d%H%M%S)"
  sed "/^${BLOCK_START}\$/,/^${BLOCK_END}\$/d" "$HTACCESS" > "$HTACCESS_TMP"
else
  : > "$HTACCESS_TMP"
fi
{
  printf '%s\n' "$BLOCK_START"
  printf '%s\n' "Options -Indexes"
  printf '%s\n' "SetEnv H4CK_DAV_ROOT \"$SHARE_DIR_PHP\""
  if [ -n "$PASSWORD" ]; then
    printf '%s\n' "SetEnv H4CK_WEB_PASS \"$PASSWORD\""
  fi
  if [ -n "$DAV_PASSWORD" ]; then
    printf '%s\n' "SetEnv H4CK_DAV_PASS \"$DAV_PASSWORD\""
  fi
  if [ -n "$ALLOW_IPS" ]; then
    printf '%s\n' "<Files \"$CONSOLE_NAME\">"
    printf '%s\n' "  Require ip $ALLOW_IPS"
    printf '%s\n' "</Files>"
    printf '%s\n' "<Files \"$DAV_NAME\">"
    printf '%s\n' "  Require ip $ALLOW_IPS"
    printf '%s\n' "</Files>"
  fi
  printf '%s\n' "$BLOCK_END"
} >> "$HTACCESS_TMP"
mv "$HTACCESS_TMP" "$HTACCESS" || die "gagal menulis $HTACCESS"
step "Aturan .htaccess ditulis di $HTACCESS"
[ -n "$ALLOW_IPS" ] && say "  Akses dibatasi ke:$ALLOW_IPS" || say "  Akses dibebas dari IP mana pun (tambahkan --allow-ip untuk membatasi)"

INSTALLED=()

say ""
say "=== SIAP ==="
say "Terminal : $WEB_DIR/$CONSOLE_NAME"
say "WebDAV   : $WEB_DIR/$DAV_NAME"
say "Share    : $SHARE_DIR"
say ""
say "Alamat webnya pakai nama domain hosting kamu, contoh:"
say "  https://domain-kamu/$CONSOLE_NAME"
say "  https://domain-kamu/$DAV_NAME"
say ""
say "Windows supaya file bisa dibuka di Excel/WPS/LibreOffice:"
say "  1. File Explorer > kanan klik 'This PC' > Map network drive > 'Connect to a website'"
say "  2. Isi https://domain-kamu/$DAV_NAME (user: nama bebas, password: sandi WebDAV)"
say "  3. Buka drive itu dari Excel/WPS/LibreOffice seperti folder biasa"
say ""
say "PERINGATAN:"
say "  1. Ganti sandi terminal dan sandi WebDAV sebelum dipakai"
say "  2. Scanner internet mencari terminal.php; ganti nama berkasnya kalau perlu"
say "  3. Hapus berkas ini dari hosting setelah selesai, atau batasi IP"
say ""
say "Hosting tanpa shell (cPanel File Manager atau FTP):"
say "  unggah satu berkas setup.php ke public_html, lalu buka:"
say "  https://domain-kamu/setup.php?k=kunci-kamu"
say "  Formulirnya memasang terminal, WebDAV, sandi, dan aturan .htaccess"
