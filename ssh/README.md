# h4ck — tool SSH

Skrip pemasangan server SSH untuk Windows, Linux, macOS, Android (Termux), dan iOS.
Satu skrip: pasang server SSH, aktifkan sekarang, setel sandi akun, dan daftarkan
autostart supaya SSH hidup lagi setelah reboot.

Semua perintah di halaman ini dijalankan dari folder `ssh/` repo ini.

## Isi

| Path | Isi |
|---|---|
| `install.ps1` | Bootstrap Windows: unduh skrip dari raw URL GitHub, elevate ke Administrator, jalankan, cetak perintah login. |
| `install.sh` | Bootstrap Linux/macOS: unduh skrip dari raw URL GitHub, jalankan dengan sudo, cetak perintah login. |
| `scripts/ssh-setup.sh` | Entry point lintas platform (bash). Windows diarahkan ke `ssh-setup.ps1`. |
| `scripts/ssh-setup.ps1` | Implementasi Windows (PowerShell, butuh Administrator). |
| `scripts/ssh-status.sh` | Cek status layanan, port, firewall, dan autostart. |
| `docs/runbooks/ssh-server.md` | Prosedur per platform, pemecahan masalah, checklist QA. |

## Installer sekali jalan

Sekali jalankan di PC target, dari operator memakai VNC/remote desktop, atau dari server
lewat WinRM:

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/ssh/install.ps1 | iex
```

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/ssh/install.sh | bash
```

Hasilnya: server SSH aktif, autostart terdaftar, firewall terbuka, sandi akun target disetel
ke `12345678`, dan di layar muncul perintah login siap pakai.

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

Uji rantai installer tanpa mengubah apa pun (unduh skrip lalu cetak rencana):

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -DryRun -Branch dev
```

## Menjalankan dari server (PowerShell Remoting)

Untuk PC yang sudah ada WinRM (mis. PC lab), installer bisa didorong dari server tanpa
sentuh keyboard PC target:

```powershell
$cred = Get-Credential 'PC-GURU\user'
Invoke-Command -ComputerName 192.168.0.100 -Credential $cred -ScriptBlock {
  irm https://raw.githubusercontent.com/CreatorB/h4ck/main/ssh/install.ps1 | iex
}
```

Installer berjalan di sesi WinRM itu sendiri. Kalau sesi WinRM sudah elevated (akun
Administrator), pemasangan jalan penuh tanpa UAC. Kalau tidak, installer membuat scheduled
task sebagai SYSTEM, lalu membaca log hasilnya; scheduled task yang tidak jalan akan
berhenti maksimal 5 menit dengan pesan jelas, bukan menggantung.

## Perbaiki autostart setelah update Windows

Windows Capability `OpenSSH.Server` memasang service `sshd` dengan startup `Manual`. Kalau
pemasangan berhenti sebelum langkah terakhir (mis. kebijakan sandi menolak), autostart
tidak pernah terdaftar: setelah reboot atau update Windows, SSH tidak hidup lagi.

Perbaiki langsung di PC target (PowerShell sebagai Administrator):

```powershell
Set-Service sshd -StartupType Automatic
Start-Service sshd
```

Periksa hasilnya:

```powershell
Get-CimInstance Win32_Service -Filter "Name='sshd'" | Select-Object State, StartMode
```

Installer versi baru mendaftarkan autostart **tepat setelah** OpenSSH Server terpasang,
sehingga tetap berlaku walau langkah berikutnya gagal.

Sandy login dari **PowerShell bawaan Windows** (`C:/Windows/System32/OpenSSH/ssh.exe`)
atau **MSYS2** (`C:/msys64/usr/bin/ssh.exe`). Git Bash bawaan
(`C:/Program Files/Git/usr/bin/ssh.exe`) mengirim password dengan karakter tambahan
sehingga server menolaknya: "Permission denied" padahal sandinya benar.

## Opsi

| Opsi | Fungsi |
|---|---|
| `--user NAMA` | Akun login SSH. Default: pengguna saat ini. Hanya huruf, angka, titik, garis bawah, strip. |
| `--port N` | Port SSH 1-65535. Default 22, Termux 8022. |
| `--password SANDI` | Sandi akun. Default: `H4CK_SSH_PASSWORD`, lalu nilai bawaan di skrip. |
| `--root-login` | Mengizinkan login root memakai sandi. |
| `--no-autostart` | Tidak mendaftarkan autostart saat boot. |
| `--create-user` | Buat akun lokal kalau belum ada (dipakai bila akun utama adalah akun Microsoft). |
| `--pubkey` / `--pubkey-url` | Public key operator (isi inline, path file, atau URL) ditulis ke `administrators_authorized_keys` + ACL ketat. |
| `--relax-password-policy` | Melonggarkan kebijakan sandi Windows (butuh Administrator). |
| `--dry-run` | Menampilkan rencana tanpa mengubah apa pun. |
| `--status` | Hanya menampilkan status. |

## Yang dilakukan skrip

| Platform | Pasang | Aktifkan | Autostart |
|---|---|---|---|
| Windows | `OpenSSH.Server` (Windows Capability) | `Restart-Service sshd` | Startup type `Automatic` + aturan firewall |
| Linux | `openssh-server`/`openssh` sesuai package manager | `systemctl restart` | `systemctl enable` |
| macOS | `sshd` bawaan sistem | `systemsetup -setremotelogin on` | Tersimpan di launchd (`com.openssh.sshd`) |
| Android | `pkg install openssh` di Termux | `sshd -p 8022` | Skrip `~/.termux/boot/ssh-server` (butuh Termux:Boot) |
| iOS | OpenSSH bawaan jailbreak | `launchd` | `com.openssh.sshd` |

Konfigurasi server ditulis sebagai blok terkelola di `sshd_config`
(`Port`, `PasswordAuthentication yes`, `PubkeyAuthentication yes`), selalu di paling atas
karena OpenSSH memakai nilai pertama untuk tiap kata kunci. File asli dibackup dengan
akhiran `.bak-h4ck-<waktu>`. Setelah itu konfigurasi divalidasi (`sshd -t`) dan layanan
direstart supaya perubahan berlaku seketika.

## Catatan keamanan

1. Repo ini publik, jadi nilai sandi bawaan yang tertulis di skrip bisa dibaca siapa pun.
   Ganti lewat `--password` atau variabel `H4CK_SSH_PASSWORD` sebelum perangkat dipakai
   di jaringan publik.
2. Nilai bawaan `12345678` (8 karakter) memenuhi panjang minimum Windows dan
   Debian/Ubuntu, tetapi **tanpa variasi**: kalau kebijakan kompleksitas aktif
   (Windows "Password complexity requirements" / `pam_pwquality`), nilainya ditolak.
   Di Windows pakai `--relax-password-policy` sekali, atau pilih sandi yang comply.
3. Password authentication diaktifkan sesuai permintaan. Untuk pemakaian rutin, pakai
   key: `ssh-copy-id <akun>@<ip>` lalu matikan `PasswordAuthentication` di blok terkelola.
4. Port 22 dibuka di firewall Windows pada profil `Private` saja, dan aktif di platform
   lain. Batasi jaringan bila perlu.
5. Sandi tidak pernah diteruskan lewat argumen perintah ke PowerShell: skrip memakai
   berkas sementara yang dihapus setelah dipakai. Di macOS, `dscl` tetap sempat
   menampilkan sandi di daftar proses.
6. **Akun Microsoft di Windows**: OpenSSH memakai password akun Microsoft, bukan password
   lokal yang di-set skrip, dan `net user` menolak akun MSA. Pakai akun lokal terpisah:
   ```bash
   bash scripts/ssh-setup.sh --user sshuser --create-user
   ```
7. iOS tanpa jailbreak tidak punya `sshd`; skrip menampilkan alternatif, bukan mengarang
   instalasi.

## Verifikasi

```bash
bash scripts/ssh-status.sh
ssh -p 22 <akun>@<ip-perangkat>
reboot, lalu ulangi ssh -p 22 <akun>@<ip-perangkat>
```
