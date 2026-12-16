# h4ck — tool VNC

Skrip pemasangan server VNC (TightVNC) untuk Windows dan Linux.
Satu skrip: unduh TightVNC, pasang, setel sandi, jalankan sebagai service, buka firewall,
lalu tampilkan alamat IP supaya langsung bisa disambung dari viewer.

Semua perintah di halaman ini dijalankan dari folder `vnc/` repo ini.

## Isi

| Path | Isi |
|---|---|
| `install.ps1` | Bootstrap Windows: unduh skrip dari raw URL GitHub, jalankan, cetak alamat VNC. |
| `install.sh` | Bootstrap Linux/macOS: unduh skrip dari raw URL GitHub, jalankan dengan sudo. |
| `scripts/vnc-setup.ps1` | Implementasi Windows (PowerShell, butuh Administrator): unduh MSI, pasang, setel sandi, jalankan service, uji login. |
| `scripts/vnc-setup.sh` | Implementasi Linux (bash): pasang paket server VNC, tulis file sandi, jalankan Xvnc. Windows diarahkan ke `vnc-setup.ps1`. |
| `docs/runbooks/vnc-server.md` | Prosedur per platform, pemecahan masalah, checklist QA. |

## Installer sekali jalan

Sekali jalankan di PC target:

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/vnc/install.ps1 | iex
```

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/vnc/install.sh | bash
```

Hasilnya: TightVNC aktif sebagai service, sandi `1345121` terpasang, port 5900 terbuka di
firewall, dan di layar muncul baris alamat VNC siap pakai.

## Pakai cepat

```bash
bash scripts/vnc-setup.sh --dry-run
bash scripts/vnc-setup.sh
vncviewer <ip-perangkat>:5900
```

Windows tanpa Git Bash:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/vnc-setup.ps1
```

## Opsi

| Opsi | Fungsi |
|---|---|
| `--password SANDI` | Sandi VNC. Default: `H4CK_VNC_PASSWORD`, lalu `1345121`. Maksimal 8 karakter (batas TightVNC). |
| `--port N` | Port RFB (viewer). Default 5900. |
| `--http-port N` | Port web/Java viewer. Default 5800. |
| `--display N` | Nomor display Linux. Default 1 (port 5901). |
| `--version X` | Versi TightVNC untuk Windows. Default 2.8.75. |
| `--with-viewer` | Windows: pasang TightVNC Viewer juga, bukan hanya Server. |
| `--no-verify` | Lewati uji login VNC setelah pemasangan. |
| `--dry-run` | Menampilkan rencana tanpa mengubah apa pun. |

## Yang dilakukan skrip

| Platform | Pasang | Aktifkan | Konfigurasi |
|---|---|---|---|
| Windows | MSI resmi TightVNC 2.8.75 (32/64-bit) | Service `tvnserver`, startup `Automatic` | Properti MSI: port 5900/5800, autentikasi VNC, firewall, wallpaper disembunyikan, mirror driver |
| Linux | Paket `tightvncserver` (Debian/Ubuntu) atau `tightvnc` (Fedora/openSUSE) | `Xvnc`/`Xtightvnc` pada display `:1`, unit systemd `h4ck-vnc.service` | File sandi `~/.vnc/passwd`, port 5901, firewall ufw/firewalld |

Sandi disimpan dengan format obfuscasi DES yang sama dipakai UltraVNC, TigerVNC, dan
TightVNC (kunci tetap 8 byte), sehingga file `~/.vnc/passwd` bisa dibaca server VNC
mana pun. Di Windows sandi ditulis ke `HKLM\Software\TightVNC\Server\Password`.

## Verifikasi

Skrip menguji sendiri lewat protokol RFB: setelah service jalan, skrip melakukan handshake
VNC ke alamat IP LAN perangkat (port 5900) memakai sandi yang dipasang. Hasilnya printed
sebagai `Status sandi : terverifikasi (login VNC berhasil)` atau peringatan kalau belum
bisa diverifikasi.

Handshake ke `127.0.0.1` sengaja tidak dipakai sebagai utama: TightVNC secara bawaan
menolak koneksi dari loopback (`AllowLoopback=0`), jadi server menjawab "0 security type"
untuk alamat itu. Kalau IP LAN tidak ditemukan, skrip jatuh ke loopback dan memberi
peringatan jelas.

Manual:

```bash
vncviewer <ip-perangkat>:5900
```

## Catatan keamanan

1. Repo ini publik, jadi sandi bawaan `1345121` di skrip bisa dibaca siapa pun. Ganti lewat
   `--password` atau `H4CK_VNC_PASSWORD` sebelum perangkat dipakai di jaringan publik.
2. TightVNC hanya memakai 8 karakter pertama sandi; sandi lebih panjang dipotong.
3. Port 5900 (dan 5800) dibuka untuk semua profil jaringan Windows. Persempit ke profil
   `Private` bila PC hanya terhubung ke jaringan tepercaya.
4. Password VNC disimpan terobfuskasi, bukan terenkripsi: siapa pun yang bisa membaca
   registry atau `~/.vnc/passwd` bisa membacanya. Jangan pakai sandi yang dipakai di tempat
   lain.
5. File sandi Linux disimpan dengan mode 600 dan folder `~/.vnc` milik user yang menjalankan
   server.
