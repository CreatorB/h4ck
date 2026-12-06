# h4ck

> **Repo ini punya dua wajah.** Yang satu berisi **tool akses perangkat** untuk pekerjaan
> lapangan — `ssh/` untuk memasang server SSH sekali jalan dari GitHub, `rustdesk/` dan
> sejenisnya menyusul. Yang kedua adalah **buku catatan eksperimen agen AI**: tempat semua
> yang kita coba, gagal, dan berhasil dicatat, supaya tidak hilang dan bisa dipakai lagi.

## Clue: bentuk repo ini

```
my-agents/                      <- repo lokal: template & perkakas (tidak dipublik)
├── template/                   <- kerangka yang disalin ke tiap proyek
│   ├── AGENTS.md               <- aturan baku
│   └── CLAUDE.md               <- @AGENTS.md
├── scripts/                    <- init-project.sh, workspace.sh, doctor.sh, ...
├── docs/runbooks/              <- prosedur yang dibaca saat dibutuhkan
└── work/                       <- status, task, laporan, secrets

creatorbe-workspace/            <- workspace lokal (nama disamarkan, isi tetap terpisah)
├── AGENTS.md                   <- aturan lintas aplikasi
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
    │   │   └── docs/runbooks/  <- prosedur, bukti trial, jebakan
    │   └── ...                 <- eksperimen agen AI lain, dicatat di sini
    └── <app lain>/             <- tiap aplikasi = repo git sendiri di dalam apps/
```

**Kenapa ada `AGENTS.md` dan `CLAUDE.md`?**

- `AGENTS.md` adalah **kontrak kerja** yang dibaca agen apa pun (Claude Code, Codex, OpenCode,
  Cursor): aturan, perintah yang benar, jebakan, dan alur `work/`. Satu sumber, semua alat.
- `CLAUDE.md` cuma **satu baris** penunjuk `@AGENTS.md`, supaya Claude Code memuat aturan yang
  sama tanpa duplikasi dan tanpa dua versi yang berbeda.
- `work/` adalah **memori kerja** (status, task, laporan, keputusan). Tanpa itu, tiap sesi
  baru mulai dari nol dan hasil eksperimen lama hilang.

Workspace tempat repo ini berdiri sengaja memakai nama polos (`creatorbe-workspace`) supaya
isi repo tidak ikut menyinggung pihak lain; yang menghadap ke publik tetap folder `apps/`
berisi repo-repo milik sendiri. Aturan main repo tetap hidup di `my-agents`, salinannya
tinggal di tiap proyek.

## Nyanyian pendek untuk para teknisi

> *Adaptif bukan adiktif,*
> *otomasi boleh mati, tangan tetap jago.*
> *Alat boleh mati, cara tetap kita pakai;*
> *automation gugur bukan akhir, asal kita paham.*
> *Sistem hanya alat, keahlian milik kita sendiri,*
> *jadilah ahli sejati di bidangmu, bukan sekadar ikut-ikutan.*
>
> Dan sebab Allah mencintai apabila seseorang mengerjakan sesuatu dengan benar, bersih, dan
> profesional — jadi lakukan secukupnya, seprofesional mungkin.

## Tool

| Tool | Folder | Installer sekali jalan |
|---|---|---|
| SSH | [`ssh/`](ssh/) | Windows · Linux/macOS |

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

## Menambah tool baru

Pola per tool: folder `<nama-tool>/` berisi `install.ps1`, `install.sh`, `scripts/`, dan
`docs/runbooks/`. Installer mengunduh skrip dari raw URL repo ini, jadi tidak ada dependensi
lokal — cukup satu perintah di perangkat target.
