# Runbook: folder sharing lewat WebDAV

Goal: file di hosting bisa dibuka dan diedit dari aplikasi lokal (Excel, WPS,
LibreOffice) seperti memakai folder berbagi Windows.

## Prasyarat

| Kebutuhan | Keterangan |
|---|---|
| `web/dav/dav.php` terpasang | Lihat `web/README.md`. |
| Folder share | Default satu level di luar web root, contoh `/home/akun/share`. |
| Service `WebClient` Windows | Dipakai untuk memetakan URL WebDAV ke drive. |
| HTTPS | Sangat disarankan; tanpa itu sandi terkirim terbuka. |

## 1. Pastikan service WebClient jalan

Di PowerShell sebagai Administrator:

```powershell
Get-Service WebClient
Set-Service WebClient -StartupType Automatic
Start-Service WebClient
```

Kalau `WebClient` tidak ada, pasang dari Optional Features: **Settings > Apps >
Optional features > More > Add a feature > SMB1.0/CIFS Client** (Windows 11 masih
menyediakan fiturnya).

## 2. Izinkan Basic Auth lewat HTTP (hanya kalau hosting bukan HTTPS)

```powershell
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\WebClient\Parameters' -Name BasicAuthLevel -Value 2
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\WebClient\Parameters' -Name ClientAuthLevel -Value 1
Restart-Service WebClient
```

`BasicAuthLevel` bawaannya `1` (hanya HTTPS). Dengan `2`, Basic Auth boleh lewat HTTP.

## 3. Naikkan batas ukuran berkas (bawaan 50 MB)

```powershell
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\WebClient\Parameters' -Name FileSizeLimitInBytes -Value 1073741824
Restart-Service WebClient
```

## 4. Petakan ke drive letter

Pakai Command Prompt (PowerShell `New-PSDrive -Root` tidak selalu menjalankan
redirector WebDAV):

```cmd
net use W: https://domain-kamu/dav.php /user:nama-kamu sandi-kamu
dir W:\
```

Lewat Explorer: **This PC > klik kanan > Map network drive > pilih drive > centang
"Connect to a website" > isi `https://domain-kamu/dav.php`** lalu login dengan user
nama bebas dan sandi WebDAV.

## 5. Buka dari aplikasi lokal

1. Buka Excel/WPS/LibreOffice.
2. `File > Open` > pilih drive `W:`.
3. Klik dua kali berkas `.xlsx`/`.xls`/`.csv`.
4. Edit, lalu `Ctrl+S` — perubahan tersimpan ke hosting lewat WebDAV.

LibreOffice bisa melihat berkas Windows yang terkunci Office sebagai `.~lock.nama#`
di folder share; hapus berkas itu kalau Office sudah menutup dokumennya.

## Update dari GitHub

Unduh `dav.php` terbaru dari repo, lalu unggah ke hosting untuk menggantikan berkas
lama. Folder share dan sandi tidak berubah karena keduanya dibaca dari berkas
`.h4ck-dav-root` dan `.h4ck-dav-pass` (atau `SetEnv` di `.htaccess`) di luar berkas
`dav.php` sendiri.

## Batasan yang harus disepakati pemakai

| Batas | Artinya |
|---|---|
| Tidak ada locking | Dua orang mengedit berkas sama = berkas terakhir menimpa. Pakai hosting yang mendukung lock, atau Google Sheets/OneDrive untuk kerja berdua. |
| Lambat untuk berkas besar | Setiap simpan mengunggah seluruh berkas. Untuk arsip besar, pakai server file (Nextcloud/SFTP) atau `rclone mount`. |
| Batas unggah PHP | `upload_max_filesize` dan `post_max_size` di hosting membatasi ukuran `PUT`. |
| Kredensial tersimpan | `net use` menyimpan sesi di PC itu; pakai `net use W: /delete` setelah selesai. |

## Alternatif: rclone mount ( lebih stabil untuk berkas besar )

Butuh [WinFsp](https://winfsp.dev/) dan rclone:

```cmd
rclone config create h4ckdav webdav vendor other url https://domain-kamu/dav.php user nama-kamu pass sandi-kamu
rclone mount h4ckdav: X: --vfs-cache-mode writes
```

Drive `X:` muncul di Explorer, bisa dibuka dari Office, dan rclone menyimpan salinan
lokal sementara sehingga lebih cepat.

## Pemecahan masalah

| Gejala | Penyebab dan solusi |
|---|---|
| `System error 53 / network path not found` | Service `WebClient` mati, atau URL salah. Cek `Get-Service WebClient`. |
| `Logon failure` / `401` | Sandi WebDAV salah. Uji dengan `curl -u :sandi -X PROPFIND https://domain-kamu/dav.php/`. |
| `500 Sandi WebDAV belum diatur` | Berkas `.h4ck-dav-pass` belum diisi di luar web root. WebDAV sengaja menolak melayani sampai sandi diatur. |
| `Gagal mengunduh dav.php` | Hosting memblokir koneksi keluar ke GitHub. Pakai kolom cadangan di formulir setup.php, atau unggah `dav.php` langsung lalu edit nilai `GANTI-SANDI-INI` di dalamnya. |
| `The system cannot find the path specified` saat memetakan | Nama folder WebDAV harus diawali `https://` dan layanan WebClient harus berjalan. |
| File yang diunggah tidak muncul | Folder share berbeda dari yang dibaca `dav.php`. Folder share dicatat installer di berkas `.h4ck-dav-root` satu level di luar web root, dan di `SetEnv H4CK_DAV_ROOT` di blok `.htaccess`. Cek keduanya, atau jalankan ulang installer dengan `--share` yang benar. |
| `Error 0x80070035` / path tidak ditemukan di drive | Berkas WebClient tidak punya izin baca; jalankan prompt sebagai Administrator. |
| Excel tidak bisa menyimpan | Kunci berkas dari proses lain masih ada, atau drive WebDAV terputus (koneksi 30 menit idle). Simpan ulang setelah menyambung kembali. |
