# h4ck — web terminal & folder sharing (WebDAV)

Tool untuk **shared hosting tanpa SSH**: shell web untuk administration, plus folder
sharing berbasis WebDAV sehingga file bisa dibuka dan diedit langsung dari
Excel/WPS/LibreOffice di PC pengguna, seperti memakai folder berbagi Windows.

## Isi

| Path | Isi |
|---|---|
| `terminal.php` | Shell web (PHP + JavaScript): login, `cd` persisten, history, helper Composer/Git/Artisan. |
| `dav.php` | Server WebDAV tanpa dependency: PROPFIND, GET, HEAD, PUT, DELETE, MKCOL, COPY, MOVE, LOCK, UNLOCK. |
| `install.sh` | Pemasangan di shell hosting (cPanel Terminal/SSH Linux). |
| `install.ps1` | Penyiapan berkas untuk diunggah lewat cPanel File Manager atau FTP. |
| `setup.php` | Pemasangan satu berkas untuk hosting tanpa shell: unggah, buka di browser, selesai. |
| `docs/runbooks/web-terminal.md` | Runbook web terminal: pasang, pakai, ganti sandi, hapus. |
| `docs/runbooks/web-share.md` | Runbook WebDAV: petakan ke drive Windows, buka di Excel/WPS/LibreOffice, batasannya. |
| `docs/runbooks/uji-lokal.md` | Runbook uji lokal: jalankan server PHP bawaan, petakan drive WebDAV di PC sendiri. |

## Pemasangan

**Hosting tanpa shell (cPanel File Manager atau FTP)** — unggah satu berkas:

1. Unduh `web/setup.php` dari repo ini.
2. Unggah ke `public_html`.
3. Buka `https://domain-kamu/setup.php?k=kunci-kamu` dan isi formulirnya.

Formulir itu mengunduh `terminal.php` dan `dav.php`, membuat folder share di luar
`public_html`, menulis aturan `.htaccess` beserta kedua sandi, lalu menghapus
`setup.php` dirinya sendiri.

**Hosting dengan shell (cPanel Terminal):**

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/web/install.sh | bash
```

**Di PC sendiri (Windows), lalu unggah isi foldernya ke `public_html`:**

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/web/install.ps1 | iex
```

Ketiganya schlup otomatis ke folder `public_html` kalau ada, dan bisa diberi argumen
sesuai kebutuhan.

Opsi penting:

| Opsi | Fungsi |
|---|---|
| `--dir PATH` / `-Dir` | Folder web root (default: folder sekarang). |
| `--share PATH` / `-Share` | Folder share WebDAV (default: satu level di luar web root). |
| `--pass SANDI` / `-Password` | Tulis sandi terminal ke berkas `.h4ck-web-pass` di luar web root. |
| `--dav-pass SANDI` / `-DavPassword` | Tulis sandi WebDAV ke berkas `.h4ck-dav-pass` di luar web root. |
| `--allow-ip IP` / `-AllowIp` | Batasi akses `.htaccess` ke IP atau subnet tersebut (bisa berulang). |
| `--console-name` / `--dav-name` | Nama berkas yang dipasang (default `terminal.php` dan `dav.php`). |
| `--dry-run` | Tampilkan rencana tanpa mengubah apa pun. |

## Sandi

`terminal.php` membaca sandi dari urutan ini:

1. environment `H4CK_WEB_PASS` (bisa lewat `SetEnv H4CK_WEB_PASS "..."` di `.htaccess`)
2. berkas `.h4ck-web-pass` satu level di luar web root
3. nilai bawaan di dalam `terminal.php` (`GANTI-SANDI-INI`)

`dav.php` memakai sandi sendiri: environment `H4CK_DAV_PASS`, lalu berkas
`.h4ck-dav-pass`, lalu nilai bawaan. Dua sandi dipakai supaya akses shell dan akses
berkas tidak terbuka bersamaan.

> **Wajib ganti sandi bawaan sebelum dipakai.** Halaman terminal menampilkan pita
> peringatan merah selama sandi masih bawaan. WebDAV lebih ketat: selama sandinya
> masih bawaan, `dav.php` menolak semua permintaan dengan `500` supaya share tidak
> terbuka untuk siapa pun yang tahu sandi bawaan repo.

## Folder share

Installer mencatat folder share di dua tempat supaya `dav.php` pasti memakai folder yang
sama:

- berkas `.h4ck-dav-root` satu level di luar web root
- `SetEnv H4CK_DAV_ROOT "<path>"` di blok `.htaccess`

Folder share wajib berada **di luar** web root. Kalau tidak, isinya bisa diakses lewat
HTTP tanpa sandi. Installer menolak `--share` yang menunjuk ke dalam web root.

## Batasan yang perlu diketahui

1. **WebDAV tanpa locking.** Dua orang mengedit berkas yang sama pada saat yang sama
   akan saling menimpa. Untuk berkas yang dikerjakan berdua, pakai Google Sheets/OneDrive
   atau folder bersama Windows.
2. **Shared hosting bisa lambat** untuk berkas besar, dan batas `upload_max_filesize`
   PHP tetap berlaku untuk `PUT`.
3. **Basic auth** tanpa HTTPS berarti sandi terkirim terbuka. Pakai HTTPS kalau
   hosting mendukungnya.
4. **Scanner internet** mencari `terminal.php`. Pakai `--console-name` untuk mengganti
   nama berkasnya; tautan logout menyesuaikan otomatis.
5. Tool ini memberi akses shell ke hosting. Hapus berkasnya dari hosting setelah selesai.

## Catatan versi

Sumber unduhan bawaan memakai branch `main`. Folder `web/` belum ada di `main` sebelum proses merge, jadi sementara
pakai sumber `dev`:

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/dev/web/install.sh | bash -- --dir ~/public_html
```

## Verifikasi

```bash
php -l terminal.php
php -l dav.php
bash install.sh --dry-run --dir /tmp/webroot
```

Uji lengkap di PC sendiri (tanpa hosting): `web/docs/runbooks/uji-lokal.md`.

Uji cepat dengan server bawaan PHP:

```bash
H4CK_WEB_PASS=test1234 H4CK_DAV_PASS=test1234 H4CK_DAV_ROOT=/tmp/share \
  php -S 127.0.0.1:8899 -t .
curl -u :test1234 -X PROPFIND http://127.0.0.1:8899/dav.php/
```
