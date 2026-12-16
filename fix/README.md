# h4ck — perbaikan SMB

Skrip sekali jalan untuk memperbaiki akses folder berbagi Windows (SMB) dari PC yang
gagal membuka `\\server\share`.

Sumber prosedur: [How to fix Windows cannot access network shared folder](https://creatorbe.github.io/windows/2025/10/09/how-to-fix-windows-cannot-access-network-shared-folder.html)
(script batch di artikel itu, dipecah jadi langkah yang bisa diaudit dan diulang).

## Isi

| Path | Isi |
|---|---|
| `smb.ps1` | Implementasi Windows (PowerShell, butuh Administrator). |
| `smb.sh` | Entry point bash: Windows diarahkan ke `smb.ps1`, Linux menampilkan padanan manual. |

## Installer sekali jalan

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/fix/smb.ps1 | iex
```

Windows (Git Bash):

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/fix/smb.sh | bash
```

## Yang dilakukan skrip

1. Mengizinkan akses guest tanpa kredensial:
   `HKLM\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters\AllowInsecureGuestAccess = 1`.
2. Mengizinkan logon guest tanpa kredensial di sisi klien:
   `HKLM\SOFTWARE\Policies\Microsoft\Windows NT\System\EnableInsecureGuestLogons = 1`,
   nilai lokal `LanmanWorkstation\Parameters\EnableInsecureGuestLogons = 1`, dan
   `Set-SmbClientConfiguration -EnableInsecureGuestLogons $true`.
3. Mematikan kewajiban tanda tangan SMB di sisi klien:
   `Set-SmbClientConfiguration -RequireSecuritySignature $false -EnableSecuritySignature $false`.
4. Restart layanan `LanmanWorkstation` supaya kebijakan logon guest langsung berlaku.
5. Reset Winsock (`netsh winsock reset`).
6. Reset stack TCP/IP (`netsh int ip reset`).
7. Membersihkan cache DNS (`ipconfig /flushdns`).
8. Mengecek hasilnya dan mencetak ringkasan.

Langkah 4 membuat kebijakan guest berlaku tanpa restart PC. Langkah 5 sampai 7 membuat
Windows perlu restart agar berlaku penuh.

## Dua sisi harus diperbaiki

Akses `\\server\share` tanpa kredensial ditolak di dua tempat terpisah. Kalau hanya satu
sisi diperbaiki, PC klien tetap gagal dengan pesan
`You can't access this shared folder because your organization's security policies block
unauthenticated guest access`.

| Sisi | Yang harus ada |
|---|---|
| PC klien (yang membuka folder) | `EnableInsecureGuestLogons = 1` di `HKLM\SOFTWARE\Policies\Microsoft\Windows NT\System` (bukan `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System`, yang tidak dibaca Windows untuk kebijakan ini) plus nilai lokal di `LanmanWorkstation\Parameters`. Setelah nilai dipasang, restart layanan `LanmanWorkstation` supaya kebijakan dimuat ulang tanpa perlu restart PC. |
| PC server (yang holds folder) | `RestrictNullSessAccess = 0` di `HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters` **dan** di `HKLM\SYSTEM\CurrentControlSet\Control\Lsa`, `LimitBlankPasswordUse = 0`, share memberi akses `Everyone`, firewall port 445 untuk masuk. |

Skrip ini menangani sisi klien; jalankan `-ServerMode` di sisi server.

## Opsi

| Opsi | Fungsi |
|---|---|
| `--dry-run` | Menampilkan rencana tanpa mengubah apa pun. |
| `--skip-network-reset` | Lewati reset Winsock dan TCP/IP (butuh restart tidak langsung). |
| `--test-path UNC` | Setelah perbaikan, uji akses nyata ke folder berbagi (mis. `\\192.168.50.100\Server File`) dan cetak isinya. |
| `--server` | Mode server: siapkan mesin ini sebagai server share yang bisa diakses tanpa kredensial. |
| `--share NAMA` | Nama share yang diberi akses `Everyone` (mode server). |

## Mode server

Dijalankan di mesin yang holds folder berbagi:

```powershell
powershell -ExecutionPolicy Bypass -File smb.ps1 -ServerMode -ShareName 'Server File'
```

Yang diubah: `RestrictNullSessAccess=0` (di `LanmanServer\Parameters` dan di `Control\Lsa`),
`LimitBlankPasswordUse=0`, `RestrictAnonymous=0`, restart `LanmanServer`, aturan firewall
`File and Printer Sharing (SMB-In)` untuk port 445, akun `Guest` diaktifkan kalau mati, dan
share diberi akses `Everyone`. Semua bisa dikembalikan:

```powershell
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters' -Name RestrictNullSessAccess -Value 1
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters' -Name LimitBlankPasswordUse -Value 1
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name RestrictNullSessAccess -Value 1
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name LimitBlankPasswordUse -Value 1
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name RestrictAnonymous -Value 1
Restart-Service LanmanServer
```

Contoh sekaligus memperbaiki lalu menguji:

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/fix/smb.ps1 | iex
```

```powershell
powershell -ExecutionPolicy Bypass -File smb.ps1 -TestPath '\\192.168.50.100\Server File'
```

## Di Linux

Script batch asal hanya berlaku untuk Windows. Di Linux, padanannya disetel manual di
`/etc/samba/smb.conf`:

```
client signing = no
client min protocol = SMB2
```

Untuk sisi server yang mau menerima akses guest:

```
map to guest = Bad User
```

Skrip tidak mengubah file ini otomatis karena risikonya berbeda per distro.

## Catatan keamanan

1. `AllowInsecureGuestAccess=1` dan tanda tangan SMB dimatikan membuat folder berbagi
   menerima koneksi tanpa autentikasi. Terapkan hanya di jaringan tepercaya, dan kembalikan
   nilainya setelah masalah selesai:
   ```powershell
   Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters' -Name AllowInsecureGuestAccess -Value 0
   Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters' -Name EnableInsecureGuestLogons -Value 0
   Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\System' -Name EnableInsecureGuestLogons -ErrorAction SilentlyContinue
   Set-SmbClientConfiguration -EnableInsecureGuestLogons $false -Force -Confirm:$false
   Set-SmbClientConfiguration -RequireSecuritySignature $true -EnableSecuritySignature $true -Confirm:$false
   ```
2. Reset Winsock dan TCP/IP membuang setting jaringan kustom (VPN, virtual adapter). Jalankan
   dari sesi remote dengan hati-hati, jangan lewat RDP yang sedang dipakai.
3. Nama share yang mengandung spasi harus diapit di `cmd`: `dir "\\server\Server File"`.
   Tanpa kutip, `cmd` hanya mengambil bagian sebelum spasi dan muncul error
   `The network name cannot be found` padahal jalurnya benar.

## Verifikasi

```powershell
Get-SmbClientConfiguration | Select-Object RequireSecuritySignature, EnableSecuritySignature, EnableInsecureGuestLogons
Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters' -Name AllowInsecureGuestAccess
Get-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\System' -Name EnableInsecureGuestLogons
```

Lalu coba buka `\\server\share` dari PC yang tadi gagal, dan restart Windows sekali.
