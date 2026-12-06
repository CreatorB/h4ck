# h4ck

Kumpulan tool akses perangkat jarak jauh. Saat ini baru satu tool: **SSH** (folder `ssh/`).
Repo publik; dipakai sendiri, bukan library orang lain.

Bagian dari workspace `../../`. **Aturan wajib, standar hasil, dan alur kerja ada di
`../../AGENTS.md`** (Claude Code memuatnya otomatis; alat lain wajib membacanya dulu).
Status, task, laporan, dan rahasia aplikasi ini dicatat di `../../work/`, bukan di repo ini.

## Peta

| Path | Isi |
|---|---|
| `README.md` | Indeks tool + installer sekali jalan per tool. |
| `ssh/` | Tool SSH: bootstrap, skrip pemasangan, runbook. |
| `ssh/install.ps1` | Bootstrap Windows: unduh dari raw URL GitHub, elevate, jalankan, cetak perintah login. |
| `ssh/install.sh` | Bootstrap Linux/macOS: unduh dari raw URL GitHub, jalankan dengan sudo. |
| `ssh/scripts/ssh-setup.sh` | Entry point lintas platform (bash). Windows mendelegasikan ke `ssh-setup.ps1`. |
| `ssh/scripts/ssh-setup.ps1` | Implementasi Windows: Windows Capability, `sshd_config`, `Set-LocalUser`, firewall, service. |
| `ssh/scripts/ssh-status.sh` | Cek layanan, port, firewall, autostart. |
| `ssh/docs/runbooks/ssh-server.md` | Prosedur per platform, pemecahan masalah, checklist QA. |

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

## Git

| Branch | Peran | Push tanpa tanya? |
|---|---|---|
| `dev` | Semua kerja harian | Ya |
| `staging` | Pra-produksi, sudah lolos tes | Tidak — tunggu instruksi |
| `main` | Produksi | Tidak — tunggu ACC hasil staging |

Tabel di atas adalah standar. Repo ini baru dibuat (branch `main` masih kosong), jadi
pembuatan commit pertama lewat `dev` lalu merge ke `main` sesuai alur di atas.

Commit kode di repo ini; catatan dan rahasia di-commit di repo workspace.
