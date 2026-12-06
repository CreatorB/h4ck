# h4ck

Skrip pemasangan server SSH untuk Windows, Linux, macOS, Android (Termux), dan iOS.
Satu skrip: pasang server SSH, aktifkan sekarang, setel sandi akun, dan daftarkan
autostart supaya SSH hidup lagi setelah reboot.

## Isi

| Path | Isi |
|---|---|
| `scripts/ssh-setup.sh` | Entry point lintas platform (bash). Windows diarahkan ke `ssh-setup.ps1`. |
| `scripts/ssh-setup.ps1` | Implementasi Windows (PowerShell, butuh Administrator). |
| `scripts/ssh-status.sh` | Cek status layanan, port, firewall, dan autostart. |
| `docs/runbooks/ssh-server.md` | Prosedur per platform, pemecahan masalah, checklist QA. |

## Pakai cepat

```bash
bash scripts/ssh-setup.sh --dry-run
bash scripts/ssh-setup.sh
ssh -p 22 <akun>@<ip-perangkat>
```

Windows tanpa Git Bash:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/ssh-setup.ps1
```

## Opsi

| Opsi | Fungsi |
|---|---|
| `--user NAMA` | Akun login SSH. Default: pengguna saat ini. |
| `--port N` | Port SSH. Default 22, Termux 8022. |
| `--password SANDI` | Sandi akun. Default: `H4CK_SSH_PASSWORD`, lalu nilai bawaan di skrip. |
| `--root-login` | Mengizinkan login root memakai sandi. |
| `--no-autostart` | Tidak mendaftarkan autostart saat boot. |
| `--dry-run` | Menampilkan rencana tanpa mengubah apa pun. |
| `--status` | Hanya menampilkan status. |

## Yang dilakukan skrip

| Platform | Pasang | Aktifkan | Autostart |
|---|---|---|---|
| Windows | `OpenSSH.Server` (Windows Capability) | `Start-Service sshd` | Startup type `Automatic` + aturan firewall |
| Linux | `openssh-server`/`openssh` sesuai package manager | `systemctl start` | `systemctl enable` |
| macOS | `sshd` bawaan sistem | `systemsetup -setremotelogin on` | Tersimpan di launchd (`com.openssh.sshd`) |
| Android | `pkg install openssh` di Termux | `sshd -p 8022` | Skrip `~/.termux/boot/ssh-server` (butuh Termux:Boot) |
| iOS | OpenSSH bawaan jailbreak | `launchd` | `com.openssh.sshd` |

Konfigurasi server ditulis sebagai blok terkelola di `sshd_config`
(`Port`, `PasswordAuthentication yes`, `PubkeyAuthentication yes`).
File asli dibackup dengan akhiran `.bak-h4ck-<waktu>`.

## Catatan keamanan

1. Repo ini publik, jadi nilai sandi bawaan yang tertulis di skrip bisa dibaca siapa pun.
   Ganti lewat `--password` atau variabel `H4CK_SSH_PASSWORD` sebelum perangkat dipakai
   di jaringan publik.
2. Password authentication diaktifkan sesuai permintaan. Untuk pemakaian rutin, pakai
   key: `ssh-copy-id <akun>@<ip>` lalu matikan `PasswordAuthentication` di blok terkelola.
3. Port 22 dibuka di firewall Windows dan aktif di semua platform. Batasi jaringan bila perlu.
4. Windows bisa menolak sandi pendek (< 8 karakter) atau tanpa variasi. Kalau `net user`
   ditolak, jalankan ulang dengan `-RelaxPasswordPolicy` (PowerShell) atau pakai sandi lain.
5. iOS tanpa jailbreak tidak punya `sshd`; skrip menampilkan alternatif, bukan mengarang
   instalasi.

## Verifikasi

```bash
bash scripts/ssh-status.sh
ssh -p 22 <akun>@<ip-perangkat>
reboot, lalu ulangi ssh -p 22 <akun>@<ip-perangkat>
```
