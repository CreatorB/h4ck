# Runbook: server WebDAV untuk jaringan lokal

Server WebDAV mandiri (binary Go) untukcomputer sendiri di jaringan rumah. Folder yang
dibagikan bisa dibuka dari PC lain, HP, atau Excel/WPS/LibreOffice, tanpa installer
SMB dan tanpa batas jumlah pengguna.

Bedakan dengan `web/dav/`:

| Tool | Bentuk | Cocok untuk |
|---|---|---|
| `web/dav/dav.php` | satu berkas PHP di hosting cPanel | hosting yang tidak punya shell |
| `dav/` | binary Go di PC/LAN | folder lokal, tanpa hosting, opened dari jaringan |

## Memasang di Windows

```powershell
# rencana tanpa mengubah apa pun:
powershell -ExecutionPolicy Bypass -File dav/install.ps1 -DryRun

# pasang (folder default: %USERPROFILE%\Server File):
powershell -ExecutionPolicy Bypass -File dav/install.ps1 -Root "D:\Server File" -Password "sandi-kamu"

# paramater lain:
#   -Port 8891        port listen
#   -Bind 127.0.0.1   alamat listen (0.0.0.0 kalau mau tanpa proxy)
#   -Prefix file      awalan URL
#   -User h4ck        user Basic Auth
#   -AllowIp "127.0.0.1,192.168.0.0/16"
#   -NoAutostart      jangan buat scheduled task
```

Installer mengunduh binary dari GitHub Release, menyimpannya di
`%LOCALAPPDATA%\h4ck\dav.exe`, membuat scheduled task `h4ck-webdav` (ATLOGON, auto
restart), lalu menjalankan server.

## Memasang di Linux

```bash
bash dav/install.sh --dry-run
bash dav/install.sh --root "/srv/berkas" --password "sandi-kamu"
```

Installer membuat service `systemd --user` bernama `h4ck-dav.service`.

## Mengganti port 80 supaya URL bersih

Server aslinya listen di `127.0.0.1:8891` (hanya dari komputer sendiri), lalu web
server meneruskan. Di Apache:

```apache
# BEGIN h4ck-webdav
LoadModule proxy_module modules/mod_proxy.so
LoadModule proxy_http_module modules/mod_proxy_http.so

ProxyPass /file http://127.0.0.1:8891/file
ProxyPassReverse /file http://127.0.0.1:8891/file
# END h4ck-webdav
```

Di Nginx:

```nginx
location /file/ {
    proxy_pass http://127.0.0.1:8891/file/;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-Proto $scheme;
    client_max_body_size 0;
    proxy_request_buffering off;
}
```

Setelah config web server diubah, muat ulang:

```bash
# apache
sudo apachectl graceful
# nginx
sudo nginx -s reload
```

## Firewall

Kalau server listen di `127.0.0.1`, tidak perlu membuka port baru: web server yang
sudah RuleLL. Kalau listen di `0.0.0.0`, buka portnya:

```powershell
New-NetFirewallRule -DisplayName "h4ck WebDAV (8891)" -Direction Inbound -Action Allow -Protocol TCP -LocalPort 8891 -Profile Private
```

## Membuka di browser

Alamat `http://<ip-pc>/file/` menampilkan daftar berkas seperti file manager:
nama, ukuran, waktu ubah, tautan unduh, dan hapus. Di bagian atas ada formulir unggah
berkas dan buat folder baru.

| Tindakan | Yang terjadi |
|---|---|
| Klik nama folder | Masuk ke folder (breadcrumb di atas bisa diklik) |
| Klik nama berkas | Berkas dibuka atau diunduh (pakai `?download=1` untuk unduh) |
| Unggah berkas | Formulir `POST`, berkas masuk ke folder aktif |
| Buat | Formulir `POST`, folder baru dibuat di folder aktif |
| Hapus | Menghapus berkas atau folder (kosongkan recycle bin) |

Browser biasa tidak bisa membaca daftar WebDAV, jadi halaman HTML ini yang dipakai
untuk melihat isi lewat browser. Untuk dealings dari Excel/Office tetap pakai drive
yang dipetakan (`net use`).

## Memakai dari PC lain

```cmd
net use W: http://192.168.50.100/file /user:h4ck sandi-kamu
dir W:\
```

Lalu buka `W:\` dari Excel/WPS/LibreOffice. Untuk melepas drive:

```cmd
net use W: /delete /y
```

## Uji cepat

```bash
curl -u h4ck:sandi-kamu -X PROPFIND http://192.168.50.100/file/ -o /dev/null -w '%{http_code}\n'
```

Hasil yang benar: `207` (Multi-Status). `401` berarti user atau sandi salah, `403`
berarti alamat pengenal tidak ada di daftar `-allow-ip`, `405` berarti alamat URL salah
(misal tanpa `/file`).

## Catatan keamanan

- Default memakai Basic Auth. Selalu isi `-password`, jangan kosongkan.
- Server hanya melayani folder yang diberikan `-root`; path traversal ditolak.
- `-allow-ip` membatasi sumber. Kalau web server mem-proxy dari `127.0.0.1`,
  `127.0.0.1` harus ada di daftar itu.
- Folder yang dibagikan jadi bisa ditulis dari jaringan. Jangan menaruh berkas
  sensitif di dalamnya, atau Batasi dengan aturan web server tambahan.
- Server WebDAV tidak mengunci berkas seperti share Windows: dua orang yang mengedit
  berkas sama bisa saling menimpa.

## Pemecahan masalah

| Gejala | Penyebab dan solusi |
|---|---|
| `curl` jawab 405 | URL salah; harus ada awalan `-prefix`, contoh `/file/`. |
| `curl` jawab 403 | Alamat tidak ada di `-allow-ip`; tambahkan `127.0.0.1` kalau lewat proxy. |
| `curl` jawab 401 | User atau sandi salah. |
| `net use` gagal dengan "system cannot find the file" | Prefix URL salah; coba `http://ip/file` tanpa garis miring akhir. |
| Windows Explorer tidak bisa buka | Cache WebClient; jalankan `net stop webclient` lalu `net start webclient` sebagai Administrator. |
| Excel tidak bisa mengedit | Excel butuh login Basic Auth tanpa HTTPS; pasang `BasicAuthLevel=2` di registry WebClient. |
| Server mati setelah reboot | Scheduled task hanya jalan saat user login; atau jalankan ulang manual. |
| Slow saat transfer berkas besar | Naikkan `ReadTimeout`/`WriteTimeout`, atau gzip lewat web server. |
