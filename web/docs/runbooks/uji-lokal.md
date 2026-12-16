# Runbook: uji lokal tanpa hosting

Buatmu uji terminal web dan folder sharing WebDAV di PC sendiri, tanpa hosting
cPanel. Server bawaan PHP sudah cukup untuk keduanya.

## 1. Prasyarat

| Kebutuhan | Keterangan |
|---|---|
| PHP 8 | `php -v`. Kalau belum ada, pasang PHP CLI. |
| Folder share | Folder lokal, contoh `D:\Folder Share`. |
| Service `WebClient` | Untuk memetakan WebDAV ke drive letter Windows. |

## 2. Jalankan server lokal

PowerShell, dari folder repo `apps/h4ck`:

```powershell
New-Item -ItemType Directory -Path C:\temp\webtest -Force | Out-Null
Copy-Item web\terminal\terminal.php, web\dav\dav.php C:\temp\webtest -Force
$env:H4CK_WEB_PASS='sandi-terminal'
$env:H4CK_DAV_PASS='sandi-dav'
$env:H4CK_DAV_ROOT='D:\Folder Share'
php -S 127.0.0.1:8899 -t C:\temp\webtest
```

Buka `http://127.0.0.1:8899/terminal.php` lalu masuk dengan `sandi-terminal`.

> Terminal web menjalankan perintah lewat `/bin/sh`, jadi di Windows perintahnya tidak
> jalan kecuali ada WSL. Untuk uji DAV/Antarmuka saja ini cukup.

## 3. Petakan share WebDAV ke drive Windows

PowerShell sebagai **Administrator**:

```powershell
Get-Service WebClient
Set-Service WebClient -StartupType Automatic
Start-Service WebClient
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\WebClient\Parameters' -Name BasicAuthLevel -Value 2
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\WebClient\Parameters' -Name FileSizeLimitInBytes -Value 1073741824
Restart-Service WebClient
```

Lalu di **Command Prompt** (PowerShell `New-PSDrive` tidak menjalankan redirector WebDAV):

```cmd
net use W: http://127.0.0.1:8899/dav.php /user:h4ck sandi-dav
dir W:\
```

Buka `W:\` dari Excel/WPS/LibreOffice seperti folder biasa, edit, lalu simpan.

Lepas drive setelah selesai:

```cmd
net use W: /delete /y
```

## 4. Uji lewat terminal

```cmd
curl -u :sandi-dav -X PROPFIND http://127.0.0.1:8899/dav.php/
curl -u :sandi-dav -T contoh.xlsx http://127.0.0.1:8899/dav.php/contoh.xlsx
curl -u :sandi-dav -o contoh.xlsx http://127.0.0.1:8899/dav.php/contoh.xlsx
curl -u :sandi-dav -X DELETE http://127.0.0.1:8899/dav.php/contoh.xlsx
```

## 5. Yang perlu diwaspadai saat uji lokal

1. `BasicAuthLevel=2` mengizinkan Basic Auth lewat HTTP. Jangan pakai di jaringan publik;
   untuk hosting pakai HTTPS.
2. `net use` menyimpan sesi di PC itu; `net use W: /delete` setelah selesai.
3. Server bawaan PHP tidak memproses `.htaccess`, jadi pembatasan IP hanya berlaku di
   hosting (Apache). Saat uji lokal, atur firewall Windows kalau perlu.
4. WebDAV tanpa locking: dua jendela Excel yang mengedit berkas sama akan saling
   menimpa.

## 6. Pemecahan masalah

| Gejala | Penyebab dan solusi |
|---|---|
| `net use` gagal dengan System error 53 | Service `WebClient` mati atau belum otomatis. Jalankan langkah 3. |
| `Logon failure` / 401 | Sandi WebDAV salah, atau `H4CK_DAV_PASS` tidak terbaca server yang sedang jalan. Pastikan variabel lingkungan disetel sebelum `php -S` dijalankan. |
| `500 Sandi WebDAV belum diatur` | `H4CK_DAV_PASS` tidak disetel. Isi ulang lalu jalankan ulang server. |
| Drive muncul tapi isinya kosong | `H4CK_DAV_ROOT` menunjuk folder yang salah; cek variabel lingkungan server. |
| `Z: The system cannot find the path specified` | Jalankan `net use` dari Command Prompt sebagai Administrator. |
| Excel tidak bisa menyimpan | Kunci berkas masih tertahan di proses lain; tutup dokumennya lalu simpan ulang. |
