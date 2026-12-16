# Runbook: server VNC (TightVNC)

Prosedur pasang, periksa, dan pulihkan server VNC di PC target.
Semua perintah dijalankan dari folder `vnc/` repo ini (repo publik `CreatorB/h4ck`).

## Ringkas

| Goal | Perintah |
|---|---|
| Pasang di Windows | `irm https://raw.githubusercontent.com/CreatorB/h4ck/main/vnc/install.ps1` lalu `iex` |
| Pasang di Linux | `curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/vnc/install.sh` lalu `bash` |
| Rencana tanpa mengubah | `bash scripts/vnc-setup.sh --dry-run` |
| Periksa status | `powershell -File scripts/vnc-setup.ps1 -DryRun` (Windows) |

## Prasyarat

1. Windows 10/11 atau Windows Server, atau Linux dengan systemd dan `Xorg`/`Xvnc`.
2. Koneksi internet saat pemasangan (unduh MSI atau paket server).
3. Hak Administrator/root:-msiexec menulis registry HKLM, service, dan aturan firewall.
4. Port 5900 (viewer) dan 5800 (web) bebas dipakai.

## Pemasangan Windows

1. Jalankan dari PowerShell sebagai Administrator:
   ```powershell
   irm https://raw.githubusercontent.com/CreatorB/h4ck/main/vnc/install.ps1 | iex
   ```
2. Skrip mengunduh `tightvnc-2.8.75-gpl-setup-64bit.msi` (32-bit bila Windows 32-bit) dari
   `tightvnc.com`, memasang hanya komponen `Server`, lalu menulis konfigurasi lewat properti
   MSI resmi:

   ```
   ADDLOCAL=Server
   SERVER_REGISTER_AS_SERVICE=1
   SERVER_ADD_FIREWALL_EXCEPTION=1
   SET_USEVNCAUTHENTICATION=1 VALUE_OF_USEVNCAUTHENTICATION=1
   SET_PASSWORD=1 VALUE_OF_PASSWORD=<sandi>
   SET_RFBPORT=1 VALUE_OF_RFBPORT=5900
   SET_HTTPPORT=1 VALUE_OF_HTTPPORT=5800
   SET_ALLOWLOOPBACK=1 VALUE_OF_ALLOWLOOPBACK=0
   SET_REMOVEWALLPAPER=1 VALUE_OF_REMOVEWALLPAPER=1
   SET_USEMIRRORDRIVER=1 VALUE_OF_USEMIRRORDRIVER=1
   SET_POLLINGINTERVAL=1 VALUE_OF_POLLINGINTERVAL=1000
   ```
3. Verifikasi sandi: skrip membaca `HKLM\Software\TightVNC\Server\Password`. Bila properti
   MSI tidak menulis nilai itu, skrip menulisnya sendiri (format DES yang sama dengan
   UltraVNC/TigerVNC) lalu menyalakan ulang service.
4. Service `tvnserver` dijalankan dan disetel startup `Automatic`.
5. Uji login: skrip melakukan handshake RFB ke alamat IP LAN perangkat (port 5900). Baris
   `Status sandi : terverifikasi` berarti viewer pasti bisa masuk dengan sandi tersebut.
   Koneksi dari `127.0.0.1` ditolak TightVNC secara bawaan (`AllowLoopback=0`), jadi
   jangan pakai loopback sebagai alat cek.

## Pemasangan Linux

1. Jalankan:
   ```bash
   curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/vnc/install.sh | bash
   ```
2. Paket yang dipasang: `tightvncserver` (Debian/Ubuntu) atau `tightvnc` (Fedora/openSUSE).
   Server dijalankan sebagai `Xvnc`/`Xtightvnc` pada display `:1` (port 5901). Bila systemd
   tersedia, skrip membuat unit `h4ck-vnc.service`, mengaktifkannya (autostart saat boot),
   lalu menjalankannya. Tanpa systemd, Xvnc hanya berjalan sebagai proses latar.
3. File sandi ditulis ke `~/.vnc/passwd` (mode 600) memakai format obfuscasi DES standar
   VNC, dihitung dengan `openssl enc -des-ecb`.

   OpenSSL 3 memindahkan DES ke provider legacy. Skrip mencoba `openssl enc -des-ecb`
   dulu, lalu mencoba ulang dengan `-provider legacy -provider default`. Kalau keduanya
   gagal, pasang `tigervnc-tools` (menyediakan `tigervncpasswd`) atau pakai OpenSSL 1.1.

## Pemecahan masalah

| Gejala | Penyebab | Solusi |
|---|---|---|
| Installer menggantung setelah "Menjalankan lewat scheduled task sebagai SYSTEM" | Task Scheduler tidak menjalankan task (kebijakan mesin, antivirus) | Jalankan ulang; versi baru memakai jalur langsung saat sesi sudah Administrator |
| `GAGAL mengunduh MSI` | Tidak ada internet atau URL versi salah | Cek `https://www.tightvnc.com/download/2.8.75/`, ganti `--version` |
| `Port 5900 belum menerima koneksi lokal` | Service belum siap atau diblokir | `Get-Service tvnserver`, `netstat -ano | findstr 5900`, cek firewall |
| `Sandi belum bisa diverifikasi` | Properti MSI tidak berlaku | Buka `TightVNC Server Configuration` (Start menu), isi password, klik OK |
| `Error 0x80070005` saat menulis registry | Sesi bukan Administrator | Jalankan ulang dari PowerShell sebagai Administrator |
| Viewer tidak bisa masuk | Firewall / loopback / sandi | Cek `Get-NetFirewallRule -Name 'TightVNC-Server-In-TCP'`, matikan `AllowLoopback` |
| Linux: `Xvnc: no display` | Display sudah dipakai | Ganti `--display 2` (port 5902) |
| Linux: `Unable to open /home/user/.vnc/passwd` | Folder `.vnc` milik root | `chown -R user:user ~/.vnc` |

## Pemulihan

1. Hapus service dan paket:
   ```powershell
   Stop-Service tvnserver
   msiexec /x tightvnc-2.8.75-gpl-setup-64bit.msi /qn
   ```
2. Hapus aturan firewall:
   ```powershell
   Remove-NetFirewallRule -Name 'TightVNC-Server-In-TCP' -ErrorAction SilentlyContinue
   ```
3. Hapus konfigurasi:
   ```powershell
   Remove-Item -Path 'HKLM:\Software\TightVNC' -Recurse -Force
   ```
4. Di Linux: `pkill -f Xvnc` lalu hapus `~/.vnc`.

## Checklist QA

1. `bash scripts/vnc-setup.sh --dry-run` (Linux) atau `powershell -File scripts/vnc-setup.ps1 -DryRun` (Windows) tidak mengubah apa pun.
2. Setelah pemasangan, printed baris `=== SIAP ===` berisi `Alamat VNC : <ip>:5900`.
3. `Status sandi : terverifikasi (login VNC berhasil)`.
4. `Get-Service tvnserver` → `Running`, startup `Automatic`.
5. `netstat -ano | findstr 5900` → `LISTENING`.
6. Viewer VNC di perangkat lain bisa masuk dengan sandi yang Dizetel.
7. Setelah reboot, service jalan lagi tanpa intervention.
8. File sandi Linux mode 600 dan folder `~/.vnc` milik user server.
