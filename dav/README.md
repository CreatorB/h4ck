# Tool: WebDAV server untuk jaringan lokal

Server WebDAV mandiri (binary Go) untuk berbagi folder di jaringan rumah. Folder bisa
dibuka dan diedit dari PC lain, HP, atau Excel/WPS/LibreOffice, tanpa installer SMB dan
tanpa batas jumlah pengguna seperti share Windows.

## Sekali jalan

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/dav/install.ps1 | iex
```

Linux/macOS:

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/dav/install.sh | bash
```

## Isi folder

| Path | Isi |
|---|---|
| `main.go` | Server: flag `-addr`, `-root`, `-prefix`, `-user`, `-pass`, `-allow-ip`. |
| `ui.go` | UI file manager untuk browser: daftar berkas, unggah, buat folder, hapus. |
| `ui.html` | Template halaman daftar berkas (di-embed ke binary). |
| `main_test.go` | Tes PROPFIND, PUT, GET, DELETE, MKCOL, login, daftar IP, path traversal. |
| `install.ps1` | Pemasangan Windows: unduh binary, scheduled task, firewall, cetak URL. |
| `install.sh` | Pemasangan Linux/macOS: unduh binary, service `systemd --user`. |
| `docs/runbooks/webdav-lan.md` | Cara pakai, proxy Apache/Nginx, firewall, pemecahan masalah. |

## Opsi

| Flag | Bawaan | Keterangan |
|---|---|---|
| `-addr` | `127.0.0.1:8891` | Alamat listen. |
| `-root` | `.` | Folder yang dibagikan. |
| `-prefix` | `file` | Awalan URL tanpa garis miring depan. |
| `-user` | kosong | User Basic Auth. Kosong berarti tanpa login. |
| `-pass` | kosong | Sandi Basic Auth. |
| `-allow-ip` | kosong | Daftar IP/CIDR yang boleh mengakses, dipisah koma. |

## Kenapa pakai `golang.org/x/net/webdav`

Implementasi WebDAV di Go memakai `golang.org/x/net/webdav`, paket referensi dari
sub-repo resmi Go. Alasannya: klien Windows (WebClient), Office, dan Explorer
membutuhkan `LOCK`/`UNLOCK` yang benar, dan Paket ini sudah menangani detail protokol
itu. Tanpa dependensi luar, `PROPFIND`, `PUT`, dan `MKCOL` harus ditulis manual,
dan klien Windows sering gagal membukanya.

## UI di browser

Browser tidak bisa bicara protokol WebDAV, jadi `GET` pada folder dilayani halaman
HTML biasa: daftar berkas seperti file manager, plus formulir unggah, buat folder, dan
hapus. Klien WebDAV (Explorer, Office, `net use`) tetap memakai `PROPFIND`, `PUT`,
dan `DELETE` seperti biasa.

| Yang | Dipakai browser | Dipakai klien WebDAV |
|---|---|---|
| Melihat daftar | `GET` pada folder (HTML) | `PROPFIND` (207 Multi-Status) |
| Mengunggah | formulir `POST` | `PUT` |
| Membuat folder | formulir `POST` | `MKCOL` |
| Menghapus | tautan `?action=delete` | `DELETE` |

Tautan unduh memakai `?download=1` supaya berkas diunduh, bukan dibuka di browser.
Semua aksi lewat browser memakai token satu kali proses sebagai pelindung.

## Perbedaan dengan `web/dav/`

`web/dav/dav.php` adalah satu berkas PHP untuk hosting cPanel. Tool ini binary Go
untuk PC dan jaringan lokal. Keduanya bisa dipakai bersamaan.
