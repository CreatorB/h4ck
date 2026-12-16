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
2. Mematikan kewajiban tanda tangan SMB di sisi klien:
   `Set-SmbClientConfiguration -RequireSecuritySignature $false -EnableSecuritySignature $false`.
3. Reset Winsock (`netsh winsock reset`).
4. Reset stack TCP/IP (`netsh int ip reset`).
5. Membersihkan cache DNS (`ipconfig /flushdns`).
6. Mengecek hasilnya dan mencetak ringkasan.

Langkah 3 sampai 5 membuat Windows perlu restart agar berlaku penuh.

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

Yang diubah: `RestrictNullSessAccess=0`, `LimitBlankPasswordUse=0`, `RestrictAnonymous=0`,
restart `LanmanServer`, aturan firewall `File and Printer Sharing (SMB-In)` untuk port 445,
dan share diberi akses `Everyone`. Semua bisa dikembalikan:

```powershell
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters' -Name RestrictNullSessAccess -Value 1
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters' -Name LimitBlankPasswordUse -Value 1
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
   Set-SmbClientConfiguration -RequireSecuritySignature $true -EnableSecuritySignature $true -Confirm:$false
   ```
2. Reset Winsock dan TCP/IP membuang setting jaringan kustom (VPN, virtual adapter). Jalankan
   dari sesi remote dengan hati-hati, jangan lewat RDP yang sedang dipakai.

## Verifikasi

```powershell
Get-SmbClientConfiguration | Select-Object RequireSecuritySignature, EnableSecuritySignature
Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters' -Name AllowInsecureGuestAccess
```

Lalu coba buka `\\server\share` dari PC yang tadi gagal, dan restart Windows sekali.
