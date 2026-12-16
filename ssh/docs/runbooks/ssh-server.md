# Runbook: server SSH lintas platform

Prosedur pasang, aktifkan, dan autostart server SSH di Windows, Linux, macOS, Android
(Termux), dan iOS.

## Prasyarat

| Platform | Prasyarat |
|---|---|
| Windows | Windows 10/11 dengan PowerShell 5.1+, hak Administrator, internet untuk unduh Windows Capability |
| Linux | Package manager standar (`apt-get`, `dnf`, `yum`, `zypper`, `pacman`, `apk`), hak root/sudo |
| macOS | Akun admin, `systemsetup` |
| Android | Termux, aplikasi Termux:Boot untuk autostart |
| iOS | Perangkat jailbreak dengan paket OpenSSH |

## Urutan standar

1. Cek rencana tanpa mengubah apa pun:
   ```bash
   bash scripts/ssh-setup.sh --dry-run
   ```
2. Jalankan pemasangan:
   ```bash
   bash scripts/ssh-setup.sh
   ```
3. Cek status (exit 0 = layanan aktif, exit 1 = layanan mati):
   ```bash
   bash scripts/ssh-status.sh
   ```
4. Uji login dari mesin lain:
   ```bash
   ssh -p 22 <akun>@<ip-perangkat>
   ```
5. Uji autostart: nyalakan ulang perangkat, tunggu 1 menit, ulangi langkah 4.

## Windows

```powershell
powershell -ExecutionPolicy Bypass -File scripts/ssh-setup.ps1
```

Isi yang dikerjakan:

1. `Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0` (lewati bila sudah ada).
2. Blok terkelola ditulis ke `C:\ProgramData\ssh\sshd_config` (UTF-8 tanpa BOM), salinan
   lama diberi akhiran `.bak-h4ck-<waktu>`.
3. `ssh-keygen -A` membuat host key yang belum ada; `sshd.exe -t` memvalidasi konfigurasi.
4. Sandi akun disetel dengan `Set-LocalUser`; kalau modul itu tidak tersedia (mis. Windows
   Server), skrip jatuh ke `net user`. Kegagalan berujung error, bukan peringatan.
5. Aturan firewall `OpenSSH-Server-In-TCP` dibuat atau diperbarui untuk port tujuan,
   profil `Private`.
6. `Set-Service sshd -StartupType Automatic` lalu `Restart-Service sshd` supaya konfigurasi
   baru langsung berlaku.

Catatan:

- Skrip mem elevate sendiri lewat UAC: jalankan sekali, lalu terima prompt Windows.
- `net user`/kebijakan sandi lokal bisa menolak sandi pendek (< 8 karakter) atau tanpa
  variasi: pakai `-RelaxPasswordPolicy` (minimum panjang 1, kompleksitas 0) atau pilih
  sandi yang comply.
- Akun Microsoft/Active Directory bisa menolak penggantian sandi. Untuk akun Microsoft (MSA),
  `net user` menolak dengan "system is not authoritative" dan OpenSSH memakai password akun
  Microsoft, bukan password lokal. Pakai akun lokal terpisah:
  ```bash
  bash scripts/ssh-setup.sh --user sshuser --create-user
  ```
  Akun itu dibuat lokal, dimasukkan ke group Administrators, lalu password-nya disetel dan
  login SSH memakai password itu.
- Sandi tidak masuk argumen baris perintah: skrip menulisnya ke berkas sementara lalu
  menghapusnya setelah dipakai.

## Linux

```bash
sudo bash scripts/ssh-setup.sh
```

1. Paket: `openssh-server` (Debian/Ubuntu/Fedora/RHEL) atau `openssh` (SUSE/Arch/Alpine).
   Perintah pasang menyesuaikan manager: `apt-get/dnf/yum install -y`, `zypper install -y`,
   `pacman -S --needed --noconfirm`, `apk add --no-cache`.
2. Blok terkelola ditulis ke `/etc/ssh/sshd_config`, salinan lama diberi akhiran
   `.bak-h4ck-<waktu>` dengan izin 600.
3. `sshd -t` memvalidasi konfigurasi.
4. `chpasswd` menyetel sandi akun tujuan. Kalau ditolak `pam_pwquality` (minimal 8
   karakter), ganti sandi atau longgarkan `/etc/pam.d/common-password`.
5. `systemctl enable` (autostart) lalu `systemctl restart` (konfigurasi baru berlaku).

Masalah umum:

- `ssh.service` vs `sshd.service`: skrip memilih nama layanan yang terdaftar di sistem.
- `systemctl` tidak ada (init sysv): skrip memakai `service ssh restart` dan
  `update-rc.d ssh defaults`.

## macOS

```bash
sudo bash scripts/ssh-setup.sh
```

1. Blok terkelola ditulis ke `/etc/ssh/sshd_config`, lalu `sshd -t` memvalidasi.
2. `systemsetup -setremotelogin on` menyalakan Remote Login; launchd (`com.openssh.sshd`)
   otomatis menjalankan `sshd` saat boot dan per koneksi.
3. `dscl . -passwd /Users/<akun> <sandi>` menyetel sandi akun lokal.

Catatan: urutan menulis config dulu, baru menyalakan Remote Login, supaya kebijakan baru
berlaku sejak koneksi pertama. Akun dari Active Directory atau Google Workspace tidak punya
sandi lokal; atur lewat System Settings > Users & Groups.

## Android (Termux)

```bash
bash scripts/ssh-setup.sh
```

1. `pkg install openssh`.
2. `passwd` menyetel sandi akun Termux; perintah ini butuh terminal interaktif, jadi
   jalankan manual bila skrip memperingatkan.
3. `sshd -p 8022` menjalankan server. Port 22 butuh `su` (root), bukan opsi tanpa root.
4. Autostart: skrip `~/.termux/boot/ssh-server` dibuat (chmod 700). Pasang aplikasi
   Termux:Boot, aktifkan boot script-nya, lalu nyalakan ulang perangkat.

Koneksi: `ssh -p 8022 <akun-termux>@<ip>`; nama akun Termux bisa dicek dengan `whoami`
(misalnya `u0_a123`).

## iOS

Stock iOS tidak punya `sshd` dan tidak bisa dipasang lewat skrip. Skrip mendeteksi jailbreak
lewat `/var/jb` atau `/Applications/Cydia.app`:

- Jailbreak: OpenSSH sudah ada. Blok terkelola ditulis ke `/etc/ssh/sshd_config`, sandi
  akun `mobile` disetel, `com.openssh.sshd` dijalankan launchd saat boot.
- Tanpa jailbreak: pilih salah satu dari app SSH server pihak ketiga (autostart lewat
  Shortcuts), terowongan (Tailscale/Cloudflare Tunnel), atau jailbreak dengan paket OpenSSH.

## Pemecahan masalah

| Gejala | Penyebab | Solusi |
|---|---|---|
| `Permission denied` saat login | Sandi akun belum(disalah) setel | Jalankan `passwd` manual, cek `ssh -v` |
| `Connection refused` | Layanan mati atau port beda | `bash scripts/ssh-status.sh`, cek port |
| `Connection timed out` | Firewall memblokir | Buka port di firewall Windows (profil Private); cek jaringan |
| SSH mati setelah reboot | Autostart tidak terdaftar | `systemctl enable ssh`, atau cek `~/.termux/boot/ssh-server` |
| Port berubah tapi tidak bisa masuk | Firewall diarahkan ke port baru, sshd masih di port lama | `systemctl restart ssh` / `Restart-Service sshd` (sudah dilakukan skrip) |
| Windows: `The password does not meet the password policy requirements` | Kebijakan sandi lokal | Jalankan ulang dengan `-RelaxPasswordPolicy` atau pakai sandi lain |
| Windows: `The system is not authoritative for the specified account` | Akun Microsoft (MSA) | Pakai akun lokal terpisah: `--user sshuser --create-user` |
| Debian/Ubuntu: `chpasswd` gagal | `pam_pwquality` minimal 8 karakter | Pakai sandi minimal 8 karakter atau longgarkan kebijakan PAM |
| Termux: `passwd` gagal | Butuh terminal interaktif | Jalankan `passwd` manual di Termux |
| `sshd` gagal start di Linux | Konfigurasi salah | `sshd -t` untuk validasi, `journalctl -u ssh -n 50` |

## Bukti trial di lab (PC guru, 192.168.0.100)

Diverifikasi 06-Des-2026 dari SERVERPC-ITS lewat WinRM, memakai installer dari repo
(branch `main`, raw GitHub):

| Langkah | Hasil |
|---|---|
| `Invoke-Command ... irm .../install.ps1 \| iex` | Installer jalan penuh; sesi WinRM elevated memakai jalur langsung, sesi non-elevated memakai scheduled task sebagai SYSTEM |
| OpenSSH Server di PC target | Terpasang dari Windows Capability (butuh internet) |
| `sshd_config` | Ditulis blok terkelola + default Windows (`Match Group administrators`, `AuthorizedKeysFile`, `Subsystem`) |
| Public key operator | Tertulis di `C:\ProgramData\sshdministrators_authorized_keys`, ACL `Administrators` + `SYSTEM` saja |
| Layanan | `sshd` Running, startup `Automatic` |
| Firewall | `OpenSSH-Server-In-TCP` True / Any / Allow, port 22 |
| Login password | `ssh user@192.168.0.100` → **berhasil** |
| Login public key | `ssh -i id_rsa user@192.168.0.100` → **berhasil** |

Empat jebakan yang ketemu saat trial dan sudah diperbaiki di skrip:

1. **Execution policy** memblokir berkas `.ps1` yang diunduh → installer memakai `Invoke-Expression`,
   bukan menjalankan berkas.
2. **WinRM tidak boleh menjalankan DISM** (`Access is denied`) → bila sesi WinRM tidak
   elevated, installer membuat scheduled task sebagai SYSTEM, lalu membaca log hasilnya.
   Sesi yang sudah Administrator memakai jalur langsung (tanpa scheduled task).
3. **Cache CDN `raw.githubusercontent.com`** (max-age 300 detik) menyajikan versi lama → installer
   mengunci ke commit SHA lewat GitHub API sebelum mengunduh.
4. **Konfigurasi baru harus memuat default Windows.** Kalau `sshd_config` hanya berisi blok
   terkelola, blok `Match Group administrators` hilang → public key untuk akun admin tidak
   pernah dibaca.

## Jebakan klien (bukan server)

| Gejala | Penyebab | Solusi |
|---|---|---|
| `Permission denied` padahal sandi benar | Git Bash bawaan (`C:/Program Files/Git/usr/bin/ssh.exe`) mengirim password dengan karakter tambahan | Pakai `C:/Windows/System32/OpenSSH/ssh.exe` atau `C:/msys64/usr/bin/ssh.exe` |
| Login lewat dialog kredensial Windows | Itu perilaku normal `ssh.exe` bawaan Windows: masukkan user + sandi di dialog itu | Pakai sandi yang dipasang installer |

## Checklist QA

1. Prasyarat: akun punya hak admin/root, perangkat punya IP yang bisa dijangkau.
2. `bash scripts/ssh-setup.sh --dry-run` → rencana sesuai platform dan port.
3. `bash scripts/ssh-setup.sh` → tidak ada error; laporan "Layanan sshd: Running".
4. `bash scripts/ssh-status.sh` → port listening, autostart aktif, exit code 0.
5. Login dari mesin lain: `ssh -p <port> <akun>@<ip>` → masuk tanpa error.
6. Nyalakan ulang perangkat, tunggu 1 menit, ulangi langkah 5 → masih bisa masuk.
7. Cek `sshd_config`: blok `h4ck-ssh` ada di paling atas, `PasswordAuthentication yes`.
