# h4ck

Kumpulan tool untuk akses dan perbaikan perangkat jarak jauh. Tiap tool punya folder sendiri,
jadi URL raw-nya tetap stabil per tool dan bisa dipakai untuk installer "sekali jalan".

| Tool | Folder | Installer sekali jalan |
|---|---|---|
| SSH | [`ssh/`](ssh/) | Windows · Linux/macOS |

## Tool SSH

Sekali jalan di PC target (PowerShell sebagai Administrator, atau Terminal Linux/macOS):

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
5. Mencetak perintah login lengkap: `ssh akun-anda@ip`.

Detail, opsi, dan pemecahan masalah ada di [`ssh/README.md`](ssh/README.md) dan
[`ssh/docs/runbooks/ssh-server.md`](ssh/docs/runbooks/ssh-server.md).

## Menambah tool baru

Pola per tool: folder `<nama-tool>/` berisi `install.ps1`, `install.sh`, `scripts/`, dan
`docs/runbooks/`. Installer mengunduh skrip dari raw URL repo ini, jadi tidak ada dependensi
lokal — cukup satu perintah di perangkat target.
