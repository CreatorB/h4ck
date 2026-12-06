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
3. Cek status:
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
2. Blok terkelola ditulis ke `C:\ProgramData\ssh\sshd_config`, salinan lama diberi akhiran
   `.bak-h4ck-<waktu>`.
3. `ssh-keygen -A` membuat host key yang belum ada.
4. `net user <akun> <sandi>` menyetel sandi akun Windows.
5. Aturan firewall `OpenSSH-Server-In-TCP` dibuat atau diperbarui untuk port tujuan.
6. `Set-Service sshd -StartupType Automatic` lalu `Start-Service sshd`.

Catatan:

- Skrip mem elevate sendiri lewat UAC: jalankan sekali, lalu terima prompt Windows.
- `net user` ditolak bila kebijakan sandi lokal prohibits: gunakan `-RelaxPasswordPolicy`
  (minimum panjang 1, kompleksitas 0) atau pilih sandi yang memenuhi kebijakan.
- Akun Microsoft/Active Directory bisa menolak `net user`. Setel sandi lewat
  Pengaturan Pengguna atau pakai akun lokal.
- Setelah `Add-WindowsCapability`, `C:\ProgramData\ssh\sshd_config` dibuat otomatis;
  skrip menulis blok terkelola di paling atas supaya nilainya yang dipakai OpenSSH.

## Linux

```bash
sudo bash scripts/ssh-setup.sh
```

1. Paket `openssh-server` (Debian/Ubuntu/Fedora/RHEL) atau `openssh` (Arch/SUSE/Alpine).
2. Blok terkelola ditulis ke `/etc/ssh/sshd_config`, salinan lama diberi akhiran
   `.bak-h4ck-<waktu>`.
3. `chpasswd` menyetel sandi akun tujuan.
4. `systemctl enable --now ssh` (Debian) atau `sshd` (Fedora/Arch).

Masalah umum:

- `ssh.service` vs `sshd.service`: skrip memilih nama layanan yang terdaftar di sistem.
- `systemctl` tidak ada (init sysv): skrip memakai `service ssh start` dan
  `update-rc.d ssh defaults`.
- `sshd` gagal start: cek `journalctl -u ssh -n 50` dan `sshd -t` untuk validasi konfigurasi.

## macOS

```bash
sudo bash scripts/ssh-setup.sh
```

1. `systemsetup -setremotelogin on` menyalakan Remote Login; launchd (`com.openssh.sshd`)
   otomatis menjalankan `sshd` saat boot.
2. `dscl . -passwd /Users/<akun> <sandi>` menyetel sandi akun lokal.
3. Blok terkelola ditulis ke `/etc/ssh/sshd_config`.

Catatan: akun dari Active Directory atau Google Workspace tidak punya sandi lokal;
atur lewat System Settings > Users & Groups.

## Android (Termux)

```bash
bash scripts/ssh-setup.sh
```

1. `pkg install openssh`.
2. `passwd` menyetel sandi akun Termux. Bila `passwd` menolak input non-interaktif,
   jalankan `passwd` manual lalu ulangi.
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
| `Connection timed out` | Firewall memblokir | Buka port di firewall Windows; cek jaringan |
| SSH mati setelah reboot | Autostart tidak terdaftar | `systemctl enable ssh`, atau cek `~/.termux/boot/ssh-server` |
| Windows: `The password does not meet the password policy requirements` | Kebijakan sandi lokal | Jalankan ulang dengan `-RelaxPasswordPolicy` atau pakai sandi lain |
| Termux: `passwd` gagal | Butuh terminal interaktif | Jalankan `passwd` manual di Termux |
| `sshd` gagal start di Linux | Konfigurasi salah | `sshd -t` untuk validasi, `journalctl -u ssh -n 50` |

## Checklist QA

1. Prasyarat: akun punya hak admin/root, perangkat punya IP yang bisa dijangkau.
2. `bash scripts/ssh-setup.sh --dry-run` → rencana sesuai platform dan port.
3. `bash scripts/ssh-setup.sh` → tidak ada error; laporan "Layanan sshd: Running".
4. `bash scripts/ssh-status.sh` → port listening, autostart aktif.
5. Login dari mesin lain: `ssh -p <port> <akun>@<ip>` → masuk tanpa error.
6. Nyalakan ulang perangkat, tunggu 1 menit, ulangi langkah 5 → masih bisa masuk.
7. Cek `sshd_config`: blok `h4ck-ssh` ada, `PasswordAuthentication yes`.
