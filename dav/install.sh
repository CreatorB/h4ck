#!/usr/bin/env bash
set -euo pipefail

prefix="file"
port="8891"
bind="127.0.0.1"
user="h4ck"
password=""
allow_ip="127.0.0.1,192.168.0.0/16"
root_dir="$PWD"
release="dav-v1.1.0"
install_dir="$HOME/.local/bin"
autostart="ya"
dry_run="tidak"

while [ $# -gt 0 ]; do
  case "$1" in
    --root) root_dir="$2"; shift 2 ;;
    --prefix) prefix="$2"; shift 2 ;;
    --port) port="$2"; shift 2 ;;
    --bind) bind="$2"; shift 2 ;;
    --user) user="$2"; shift 2 ;;
    --password) password="$2"; shift 2 ;;
    --allow-ip) allow_ip="$2"; shift 2 ;;
    --release) release="$2"; shift 2 ;;
    --install-dir) install_dir="$2"; shift 2 ;;
    --no-autostart) autostart="tidak"; shift ;;
    --dry-run) dry_run="ya"; shift ;;
    *) printf 'argumen tidak dikenal: %s\n' "$1" >&2; exit 2 ;;
  esac
done

if [ -z "$password" ]; then
  password="$(head -c 12 /dev/urandom | base64 | tr -d '\n=+/' | cut -c1-12)"
fi

case "$(uname -m)" in
  x86_64) asset="h4ck-dav-linux-amd64" ;;
  aarch64|arm64) asset="h4ck-dav-linux-arm64" ;;
  *) asset="h4ck-dav-linux-amd64" ;;
esac

url="https://github.com/CreatorB/h4ck/releases/download/$release/$asset"
target="$install_dir/h4ck-dav"

printf '==> folder yang dibagikan : %s\n' "$root_dir"
printf '==> alamat listen         : %s:%s\n' "$bind" "$port"
printf '==> awalan URL            : /%s\n' "$prefix"
printf '==> user login            : %s\n' "$user"

if [ "$dry_run" = "ya" ]; then
  printf '== rencana (dry-run) ==\n'
  printf '1. unduh %s\n' "$url"
  printf '2. simpan ke %s\n' "$target"
  printf '3. jalankan: %s -root "%s" -addr %s:%s -prefix %s -user %s -pass <sandi> -allow-ip %s\n' "$target" "$root_dir" "$bind" "$port" "$prefix" "$user" "$allow_ip"
  printf '4. buat systemd --user service h4ck-dav.service supaya hidup lagi setelah reboot\n'
  printf '5. arahkan web server ke 127.0.0.1:%s dengan ProxyPass /%s\n' "$port" "$prefix"
  exit 0
fi

mkdir -p "$install_dir"
tmp_file="$(mktemp)"
printf '==> mengunduh %s\n' "$asset"
curl -fsSL "$url" -o "$tmp_file"
mv "$tmp_file" "$target"
chmod +x "$target"

printf '==> menjalankan server\n'
setsid nohup "$target" -root "$root_dir" -addr "$bind:$port" -prefix "$prefix" -user "$user" -pass "$password" -allow-ip "$allow_ip" > "$HOME/.local/share/h4ck-dav.log" 2>&1 &

if [ "$autostart" = "ya" ]; then
  printf '==> membuat systemd --user service\n'
  unit_dir="$HOME/.config/systemd/user"
  mkdir -p "$unit_dir"
  printf '%s\n' \
    '[Unit]' \
    'Description=h4ck WebDAV server' \
    'After=network.target' \
    '' \
    '[Service]' \
    "ExecStart=$target -root \"$root_dir\" -addr $bind:$port -prefix $prefix -user $user -pass $password -allow-ip $allow_ip" \
    'Restart=on-failure' \
    'RestartSec=30' \
    '' \
    '[Install]' \
    'WantedBy=default.target' > "$unit_dir/h4ck-dav.service"
  systemctl --user daemon-reload
  systemctl --user enable h4ck-dav.service
fi

sleep 2
printf '\nWebDAV siap.\n'
printf '  folder : %s\n' "$root_dir"
printf '  URL    : http://<ip>:%s/%s/\n' "$port" "$prefix"
printf '  user   : %s\n' "$user"
printf '  sandi  : %s\n' "$password"
printf '\nPetakan ke drive di Windows (cmd):\n'
printf '  net use W: http://<ip>:%s/%s /user:%s %s\n' "$port" "$prefix" "$user" "$password"
