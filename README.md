# 

> **Repo ini sekedar showcase.** Yang utama berisi **HELPER** untuk membantu menyelesaikan
> beberapa tujuan, contohnya — `ssh/` untuk memasang server SSH sekali jalan dari GitHub dan banyak lagi,
> walaupun sebagian kecil saja yang terpublish.
> 
> Adapun yang kedua adalah **AGENTIC AI** bagaimana meng-orkestra-sikan AI
> secara rapi versi saya, walaupun sekedar clue, tapi saya rasa sudah cukup mewakili, inshaAllah.

## Clue: AGENTIC AI

```
// STRUKTUR AGENTIC 
// master init yg melakukan strukturisasi global config aturan baku keseluruhan proyek

my-agents/                      <- repo lokal: template & perkakas (tidak dipublik)
├── template/                   <- kerangka yang disalin ke tiap proyek
│   ├── AGENTS.md               <- aturan baku
│   └── CLAUDE.md               <- @AGENTS.md
├── scripts/                    <- init-project.sh, workspace.sh, doctor.sh, ...
├── docs/runbooks/              <- prosedur yang dibaca saat dibutuhkan
└── work/                       <- status, task, laporan, secrets

// SAMPLE PROYEK HASIL INIT
// biasanya saya buat 1 perusahaan sebagai 1 workspace

creatorbe-workspace/            <- workspace lokal (nama disamarkan, isi tetap terpisah)
├── AGENTS.md                   <- aturan lintas aplikasi dalam 1 perusahaan/server/group
├── CLAUDE.md
├── docs/runbooks/
├── work/                       <- status, task, laporan, secrets (rahasia ikut commit)
└── apps/
    ├── h4ck/                   <- repo ini (publik)
    │   ├── AGENTS.md
    │   ├── CLAUDE.md
    │   ├── ssh/                <- tool: pasang server SSH sekali jalan
    │   │   ├── install.ps1     <- bootstrap Windows (unduh dari raw GitHub)
    │   │   ├── install.sh      <- bootstrap Linux/macOS
    │   │   ├── scripts/        <- logika per platform
    │   │   └── docs/runbooks/  <- prosedur, bukti trial, jebakan (warning, lesson learned)
    │   └── ...                 <- eksperimen agen AI lain, dicatat di sini
    └── <app lain>/             <- tiap aplikasi = repo git sendiri di dalam apps/
```

**Kenapa ada `AGENTS.md` dan `CLAUDE.md`?**

- `AGENTS.md` adalah **kontrak kerja** yang dibaca agen apa pun (Claude Code, Codex, OpenCode,
  Cursor): aturan, perintah yang benar, jebakan, dan alur `work/`. Satu sumber, semua alat.
- `CLAUDE.md` cuma **satu baris** penunjuk `@AGENTS.md`, supaya Claude Code memuat aturan yang
  sama tanpa duplikasi dan tanpa dua versi yang berbeda, jadi semua AI Coding Agent bisa baca dengan baik.
- `work/` adalah **memori kerja** (status, task, laporan, keputusan). Tanpa itu, tiap sesi
  baru mulai dari nol dan hasil eksperimen lama hilang. (bahkan bisa memiliki banyak profile claude berbeda dalam 1 env, claudeMinimax, claudeMax, claudePro, putus sesi dan resume dari model lain karena yang terpenting itu context)
- `skill`, saya sendiri penganut no skill supaya tidak menjadikan tembok pembatas, kecuali ketika pengerjaan model AI mulai bias dan habis waktu untuk mencari referensi, kita bantu mereferensikan senjata yang tepat dari pengalaman kita sebelumnya, bi'idznillah.
- Selebihnya selalu uptodate, saat proyek ini dibuat saya sudah menggunakan herdr kisaran 2 bulanan lalu dan 4 profile claude cli dengan custom model dimana tiap mulai sesi sudah jalan beberapa plugin untuk menghemat token.

## 

> *Adaptif bukan adiktif,*
> *yang tertinggal berpotensi tidak berkembang*
> *dan yang bergantung bisa jadi terkungkung.*
>
> "Dan Allah mencintai apabila seseorang mengerjakan suatu amalan/pekerjaan secara
> profesional" — lakukan sebaik mungkin, kuasai dan optimalisasi.

## Tool

| Tool | Folder | Installer sekali jalan |
|---|---|---|
| SSH | [`ssh/`](ssh/) | Windows · Linux/macOS |
| VNC | [`vnc/`](vnc/) | Windows · Linux |
| Perbaikan SMB | [`fix/`](fix/) | Windows · Linux |
| Web terminal | [`web/terminal/`](web/terminal/) | Hosting cPanel/Linux · Windows |
| Folder sharing WebDAV | [`web/dav/`](web/dav/) | Hosting cPanel/Linux · Windows |
| Be Cleanr Markdown | [`cleanr-markdown/`](cleanr-markdown/) | Halaman statis (GitHub Pages) |

### Tool SSH

Sekali jalankan di PC target (PowerShell sebagai Administrator, atau Terminal Linux/macOS):

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/ssh/install.ps1 | iex
```

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/ssh/install.sh | bash
```

Yang dikerjakan installer:

1. Memasang OpenSSH Server (Windows Capability / paket distro).
2. Menjalankan `sshd` dan mendaftarkan autostart agar hidup lagi setelah reboot.
3. Membuka port 22 di firewall.
4. Menyetel sandi akun yang sedang dipakai (`akun-anda`) — bawaan `12345678`.
5. Memasang public key operator ke `administrators_authorized_keys` dengan ACL ketat.
6. Mencetak perintah login lengkap: `ssh akun-anda@ip`.

Detail, opsi, dan pemecahan masalah ada di [`ssh/README.md`](ssh/README.md) dan
[`ssh/docs/runbooks/ssh-server.md`](ssh/docs/runbooks/ssh-server.md).

### Tool VNC

Sekali jalankan di PC target (PowerShell sebagai Administrator, atau Terminal Linux):

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/vnc/install.ps1 | iex
```

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/vnc/install.sh | bash
```

Yang dikerjakan installer:

1. Mengunduh MSI resmi TightVNC 2.8.75 (32/64-bit) dan memasang komponen Server.
2. Menyetel sandi VNC lewat properti MSI resmi (`SET_PASSWORD`/`VALUE_OF_PASSWORD`), lalu
   memverifikasi nilainya di `HKLM\Software\TightVNC\Server\Password`.
3. Menjalankan service `tvnserver` dengan startup `Automatic` dan membuka port 5900 di
   firewall.
4. Menguji login VNC lewat handshake RFB memakai sandi yang dipasang.
5. Mencetak alamat siap pakai: `Alamat VNC : <ip>:5900`.

Detail ada di [`vnc/README.md`](vnc/README.md) dan
[`vnc/docs/runbooks/vnc-server.md`](vnc/docs/runbooks/vnc-server.md).

### Tool Perbaikan SMB

Sekali jalankan di PC yang gagal membuka `\\server\share`:

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/fix/smb.ps1 | iex
```

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/fix/smb.sh | bash
```

Yang dikerjakan installer: mengizinkan akses guest tanpa kredensial (sisi klien),
mematikan kewajiban tanda tangan SMB di sisi klien, reset Winsock dan TCP/IP, serta
Membersihkan cache DNS. Akses tanpa kredensial juga butuh sisi server siap: jalankan
`smb.ps1 -ServerMode -ShareName 'Server File'` di PC yang holds folder.
Detail ada di [`fix/README.md`](fix/README.md).

### Tool Web Terminal

Shell web untuk shared hosting yang memblokir SSH: Composer, Git, Artisan, perintah biasa.

Hosting tanpa shell (cPanel File Manager atau FTP): unggah satu berkas
[`web/terminal/setup.php`](web/terminal/setup.php) ke `public_html`, lalu buka
`https://domain-kamu/setup.php?k=kunci-kamu`.

Di shell hosting (cPanel Terminal):

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/web/terminal/install.sh | bash
```

Di PC sendiri (Windows), lalu unggah isi foldernya ke `public_html`:

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/web/terminal/install.ps1 | iex
```

### Tool Folder Sharing WebDAV

Folder yang bisa dibuka dan diedit dari Excel/WPS/LibreOffice seperti folder berbagi
Windows, tanpa batas jumlah pengguna seperti SMB.

Hosting tanpa shell: unggah [`web/dav/setup.php`](web/dav/setup.php) ke `public_html`,
lalu buka `https://domain-kamu/setup.php?k=kunci-kamu`.

Di shell hosting (cPanel Terminal):

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/web/dav/install.sh | bash
```

Di PC sendiri (Windows), lalu unggah isi foldernya ke `public_html`:

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/web/dav/install.ps1 | iex
```

Ganti sandi sebelum dipakai, dan hapus berkasnya dari hosting setelah selesai.
Detail ada di [`web/README.md`](web/README.md).

### Tool Be Cleanr Markdown

Perkakas web untuk merapikan teks markdown: tempel teks, pilih transformasi (hapus
komentar, rapikan spasi, buang penanda heading, normalkan daftar), lihat hasil bersih,
lalu salin atau unduh. Tanpa build step, tanpa dependency, semua diproses di perangkat
sendiri.

```bash
cd cleanr-markdown && node --test
```

Terbit di <https://creatorbe.github.io/tools/be-cleanr-markdown/>.
Detail ada di [`cleanr-markdown/README.md`](cleanr-markdown/README.md).

## Menambah tool baru

Pola per tool: folder `<nama-tool>/` berisi `install.ps1`, `install.sh`, `scripts/`, dan
`docs/runbooks/`. Installer mengunduh skrip dari raw URL repo ini, jadi tidak ada dependensi
lokal — cukup satu perintah di perangkat target.
