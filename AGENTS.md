# h4ck

Kumpulan tool akses perangkat jarak jauh dan perkakas web. Saat ini ada enam tool:
**SSH** (`ssh/`), **VNC** (`vnc/`), **Perbaikan SMB** (`fix/`), **Web terminal + share
WebDAV** (`web/`), **WebDAV server jaringan lokal** (`dav/`), dan **Be Cleanr Markdown**
(`cleanr-markdown/`). Repo publik; dipakai sendiri, bukan library orang lain.

Indeks tool ada di `AGENTS.md` ini dan README tiap tool. README di root repo sengaja
tidak ada: isinya tumpang tindih dengan peta di bawah.

Bagian dari workspace `../../`. **Aturan wajib, standar hasil, dan alur kerja ada di
`../../AGENTS.md`** (Claude Code memuatnya otomatis; alat lain wajib membacanya dulu).
Status, task, laporan, dan rahasia aplikasi ini dicatat di `../../work/`, bukan di repo ini.

## Peta

| Path | Isi |
|---|---|
| `ssh/` | Tool SSH: bootstrap, skrip pemasangan, runbook. || `ssh/install.ps1` | Bootstrap Windows: unduh dari raw URL GitHub, elevate, jalankan, cetak perintah login. |
| `ssh/install.sh` | Bootstrap Linux/macOS: unduh dari raw URL GitHub, jalankan dengan sudo. |
| `ssh/scripts/ssh-setup.sh` | Entry point lintas platform (bash). Windows mendelegasikan ke `ssh-setup.ps1`. |
| `ssh/scripts/ssh-setup.ps1` | Implementasi Windows: Windows Capability, `sshd_config`, `Set-LocalUser`, firewall, service. |
| `ssh/scripts/ssh-status.sh` | Cek layanan, port, firewall, autostart. |
| `ssh/docs/runbooks/ssh-server.md` | Prosedur per platform, pemecahan masalah, checklist QA. |
| `vnc/` | Tool VNC: pasang TightVNC, setel sandi, jalankan service, cetak alamat IP. |
| `vnc/install.ps1` | Bootstrap Windows: unduh dari raw URL GitHub, jalankan, cetak alamat VNC. |
| `vnc/install.sh` | Bootstrap Linux/macOS: unduh dari raw URL GitHub, jalankan dengan sudo. |
| `vnc/scripts/vnc-setup.ps1` | Implementasi Windows: MSI TightVNC 2.8.75, properti MSI resmi, registry, service, uji login RFB. |
| `vnc/scripts/vnc-setup.sh` | Implementasi Linux: paket server VNC, file sandi `~/.vnc/passwd`, jalankan Xvnc. |
| `vnc/docs/runbooks/vnc-server.md` | Prosedur per platform, pemecahan masalah, checklist QA. |
| `fix/` | Tool perbaikan SMB: atur akses guest, tanda tangan SMB, reset Winsock dan TCP/IP. |
| `fix/smb.ps1` | Implementasi Windows (butuh Administrator). |
| `web/` | Dua tool untuk shared hosting tanpa SSH: web terminal dan folder sharing WebDAV. |
| `web/terminal/terminal.php` | Shell web: login, `cd` persisten, history, helper Composer/Git/Artisan. |
| `web/terminal/install.sh` | Pemasangan di shell hosting Linux (cPanel Terminal), dengan `--dry-run`. |
| `web/terminal/install.ps1` | Penyiapan berkas dari PC Windows untuk unggah lewat File Manager atau FTP. |
| `web/terminal/setup.php` | Pemasangan satu berkas untuk hosting tanpa shell: unggah, buka di browser, selesai. |
| `web/terminal/docs/runbooks/web-terminal.md` | Runbook web terminal: pasang, pakai, ganti sandi, hapus. |
| `web/dav/dav.php` | Server WebDAV tanpa dependency: PROPFIND/GET/HEAD/PUT/DELETE/MKCOL/COPY/MOVE/LOCK/UNLOCK. |
| `web/dav/install.sh` | Pemasangan di shell hosting, sekalian membuat folder share di luar web root. |
| `web/dav/install.ps1` | Penyiapan berkas dari PC Windows. |
| `web/dav/setup.php` | Pemasangan satu berkas untuk hosting tanpa shell. |
| `web/dav/docs/runbooks/webdav-share.md` | Runbook WebDAV: petakan ke drive Windows, buka di Office, batasannya. |
| `web/docs/runbooks/uji-lokal.md` | Runbook uji lokal: server PHP bawaan + drive WebDAV di PC sendiri. |
| `fix/smb.sh` | Entry point bash: Windows diarahkan ke `smb.ps1`, Linux menampilkan padanan manual. |
| `dav/` | Tool WebDAV jaringan lokal: server WebDAV binary Go untuk folder di PC sendiri. |
| `dav/main.go` | Server: flag `-addr`, `-root`, `-prefix`, `-user`, `-pass`, `-allow-ip`. |
| `dav/main_test.go` | Tes PROPFIND, PUT, GET, DELETE, MKCOL, login, daftar IP, path traversal. |
| `dav/install.ps1` | Pemasangan Windows: unduh binary, scheduled task, firewall, cetak URL. |
| `dav/install.sh` | Pemasangan Linux/macOS: unduh binary, service `systemd --user`. |
| `dav/docs/runbooks/webdav-lan.md` | Runbook WebDAV LAN: pasang, proxy Apache/Nginx, firewall, pakai dari Excel. |
| `cleanr-markdown/` | Perkakas web Be Cleanr Markdown: bersihkan teks markdown di browser (HTML/CSS/JS tanpa build step). |
| `cleanr-markdown/site/` | Isi situs yang diterbitkan ke `https://creatorbe.github.io/tools/be-cleanr-markdown/`. |
| `cleanr-markdown/tests/cleaner.test.js` | Tes modul pembersih (node:test). |
| `cleanr-markdown/scripts/serve.js` | Server statis lokal `127.0.0.1:8124`. |
| `cleanr-markdown/docs/runbooks/deploy.md` | Runbook deploy manual ke GitHub Pages. |
| `.github/workflows/pages-cleanr-markdown.yml` | Tes lalu dorong `cleanr-markdown/site/` ke `creatorbe/tools` branch `gh-pages`. |

## Perintah

```bash
# uji rencana tanpa mengubah apa pun:
bash ssh/scripts/ssh-setup.sh --dry-run
# pasang (butuh admin/root):
bash ssh/scripts/ssh-setup.sh
# cek status:
bash ssh/scripts/ssh-status.sh
# windows native (PowerShell sebagai Administrator):
powershell -ExecutionPolicy Bypass -File ssh/scripts/ssh-setup.ps1
# installer sekali jalan dari URL GitHub:
# irm https://raw.githubusercontent.com/CreatorB/h4ck/main/ssh/install.ps1 | iex
# curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/ssh/install.sh | bash
# uji tool VNC dan perbaikan SMB tanpa mengubah apa pun:
bash vnc/scripts/vnc-setup.sh --dry-run
powershell -ExecutionPolicy Bypass -File vnc/scripts/vnc-setup.ps1 -DryRun
powershell -ExecutionPolicy Bypass -File fix/smb.ps1 -DryRun
# uji tool web tanpa mengubah apa pun:
bash web/terminal/install.sh --dry-run --dir /tmp/webroot
bash web/dav/install.sh --dry-run --dir /tmp/webroot --share /tmp/share
php -l web/terminal/terminal.php && php -l web/dav/dav.php

# uji tool WebDAV jaringan lokal:
cd dav && go test ./... && go vet ./...
bash dav/install.sh --dry-run
powershell -ExecutionPolicy Bypass -File dav/install.ps1 -DryRun

# uji tool web Be Cleanr Markdown tanpa mengubah apa pun:
cd cleanr-markdown && node --test
node cleanr-markdown/scripts/serve.js
```

## Jebakan

- OpenSSH memakai **nilai pertama** kata kunci di `sshd_config`. Blok terkelola
  `# BEGIN h4ck-ssh` harus tetap di paling atas; jangan dipindah.
- `net user` di Windows ditolak oleh kebijakan sandi lokal (butuh >= 8 karakter dan
  variasi). Jalan keluar: `-RelaxPasswordPolicy` atau sandi lain.
- Termux: `passwd` butuh terminal interaktif, dan port 22 butuh root. Bawaan 8022.
- iOS stock tidak punya `sshd`; jangan menjanjikan instalasi di sana.
- Skrip menyentuh `/etc/ssh/sshd_config` dan firewall: selalu ada `--dry-run` sebelum
  menjalankan, dan simpan `.bak-h4ck-*` bila perlu membatalkan.
- `H4CK_SSH_PASSWORD` dibaca dari environment; isi `~/.config/h4ck/ssh-password`
  (baris pertama) untuk dipakai tanpa mengetik ulang.
- Installer SSH versi lama selalu membuat scheduled task sebagai SYSTEM; kalau task tidak
  jalan, installer menggantung. Jalankan versi baru: sesi Administrator memakai jalur langsung.
- TightVNC hanya memakai 8 karakter pertama sandi. Sandi disimpan terobfuskasi DES
  (kunci tetap 8 byte, sama dengan UltraVNC/TigerVNC), bukan terenkripsi.
- Properti MSI `SET_PASSWORD`/`VALUE_OF_PASSWORD` kadang tidak berlaku; selalu cek
  `HKLM\Software\TightVNC\Server\Password` berisi 8 byte.
- OpenSSL 3 tidak punya DES-ECB di provider default; pakai `-provider legacy -provider default`.
- Perbaikan SMB mematikan tanda tangan SMB dan mengizinkan akses guest: hanya untuk
  jaringan tepercaya, kembalikan nilainya setelah masalah selesai.
- Kebijakan logon guest dibaca dari `HKLM\SOFTWARE\Policies\Microsoft\Windows NT\System`;
  path `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System` tidak berlaku
  untuk `EnableInsecureGuestLogons`.
- Akses `\\server\share` tanpa kredensial butuh dua sisi: klien
  (`EnableInsecureGuestLogons=1`) dan server (`RestrictNullSessAccess=0` di
  `LanmanServer\Parameters` **dan** `Control\Lsa`).
- WebDAV di `web/dav/dav.php` tidak mengunci berkas: dua orang mengedit berkas sama
  saling menimpa. Jangan menjanjikan fitur seperti folder berbagi Windows.
- WebDAV LAN (`dav/`) memakai `golang.org/x/net/webdav`, paket referensi resmi Go.
  Jangan menggantinya dengan implementasi manual: klien Windows butuh LOCK/UNLOCK
  yang benar supaya Explorer dan Office bisa membuka folder.
- Flag `-prefix` sengaja ditulis tanpa garis miring depan (`file`, bukan `/file`).
  Alasannya, MSYS/Git Bash mengubah argumen berawalan `/` jadi path Windows sehingga
  program berhenti saat start.
- Server WebDAV LAN defaultnya hanya listen di `127.0.0.1` danixa lewat proxy web
  server. Kalau listen di `0.0.0.0`, portnya harus dibuka di firewall.
- Kalau web server mem-proxy dari `127.0.0.1`, alamat itu wajib ada di `-allow-ip`.
- Pemetaan WebDAV ke drive Windows butuh service `WebClient` dan `BasicAuthLevel=2`
  kalau hosting tidak memakai HTTPS.
- Server bawaan PHP menormalisasi path, jadi uji path traversal harus lewat router
  yang meneruskan path mentah.
- `cleanr-markdown/` terbit ke GitHub Pages (`creatorbe/tools`), bukan ke hosting cPanel.
  Workflow-nya ada di root repo (`.github/workflows/`), bukan di dalam folder app.

## Git

| Branch | Peran | Push tanpa tanya? |
|---|---|---|
| `dev` | Semua kerja harian | Ya |
| `staging` | Pra-produksi, sudah lolos tes | Tidak — tunggu instruksi |
| `main` | Produksi | Tidak — tunggu ACC hasil staging |

Tabel di atas adalah standar. Repo ini baru dibuat (branch `main` masih kosong), jadi
pembuatan commit pertama lewat `dev` lalu merge ke `main` sesuai alur di atas.

Commit kode di repo ini; catatan dan rahasia di-commit di repo workspace.
