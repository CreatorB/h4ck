# Runbook: web terminal di shared hosting

Shell web untuk mesin yang tidak menyediakan SSH (shared hosting cPanel, hosting
murah). Dipakai untuk Composer, Git, Artisan, dan perintah biasa.

## 1. Pasang

Di shell hosting (cPanel Terminal):

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/web/terminal/install.sh | bash -- --allow-ip 203.0.113.7
```

Dari PC Windows:

```powershell
irm https://raw.githubusercontent.com/CreatorB/h4ck/main/web/terminal/install.ps1 | iex
```

## 1b. Hosting tanpa terminal (cPanel File Manager atau FTP)

Kalau hosting tidak memberi shell sama sekali, unggah **satu berkas**:

1. Unduh `web/terminal/setup.php` dari repo ini (atau dari URL raw `main`).
2. Unggah ke `public_html`.
3. Buka `https://domain-kamu/setup.php?k=kunci-kamu`.

Formulirnya menanyakan sandi terminal dan batas IP opsional. Setelah tombol PASANG
ditekan, `terminal.php` terunduh ke `public_html`, `.htaccess` ditulis lengkap dengan
`SetEnv` untuk sandi, berkas sandi ditulis di luar `public_html`, lalu `setup.php`
menghapus dirinya sendiri.

Kunci `?k=` mencegah orang lain yang kebetulan membuka alamat tersebut memasang tool
dengan sandi pilihan mereka. Ganti kunci dengan apa pun yang kamu mau.

Kalau hosting punya FTP tapi tidak File Manager, unggah `setup.php` lewat FTP saja.

Kalau hosting memblokir koneksi keluar ke GitHub, formulirnya gagal mengunduh. Dua jalan
keluar:

1. Kolom cadangan di formulir: unggah `terminal.php` (dari repo ini) saat menekan PASANG.
2. Unggah `terminal.php` langsung ke `public_html`, lalu edit satu baris di dalamnya:
   cari `GANTI-SANDI-INI` dan ganti dengan sandi kamu. Pita peringatan merah di halaman
   terminal hilang setelah sandi diganti.

## 2. Ganti sandi

Sandi dibaca berurutan dari environment `H4CK_WEB_PASS`, berkas `.h4ck-web-pass` di luar
web root, lalu nilai bawaan di dalam `terminal.php`.

Cara paling aman (berkas di luar web root):

```bash
printf '%s' 'sandi-kamu' > ~/.h4ck-web-pass
chmod 600 ~/.h4ck-web-pass
```

Alternatif lewat `.htaccess` (jangan lupa HTTPS):

```apache
SetEnv H4CK_WEB_PASS "sandi-kamu"
```

Alternatif terakhir: edit `terminal.php`, ganti nilai `GANTI-SANDI-INI`.

Selama sandi masih bawaan, halaman terminal menampilkan pita merah peringatan.

## 3. Pakai

1. Buka `https://domain-kamu/terminal.php`.
2. Masukkan sandi.
3. Perintah dijalankan lewat AJAX; `cd` bertahan antar perintah; panah atas/bawah
   memanggil riwayat perintah.
4. Kolom GitHub menyimpan user dan token di sesi server (bukan di berkas), dipakai
   `git clone`/`git push` lewat HTTPS.

## 4. Update dari GitHub

### Cara A: tombol Update (repo ter-clone di hosting)

Sekali saja, jalankan di terminal:

```bash
git clone https://github.com/CreatorB/h4ck.git ~/h4ck
```

Setelah itu tombol **⟳ Update** di halaman terminal cukup diklik. Yang terjadi:

1. `git -C ~/h4ck pull --ff-only origin <branch>` (branch diambil dari clone yang ada,
   atau `H4CK_REPO_BRANCH`).
2. `web/terminal/terminal.php` dari clone disalin ke berkas yang sedang dipakai.

Sandi di dalam berkas ikut dibawa ke berkas baru: kalau `H4CK_WEB_PASS` tidak ada,
tombol Update membaca sandi dari berkas yang sedang dipakai lalu menuliskannya ke
`terminal.php` yang baru. Kalau `H4CK_WEB_PASS` terpasang, berkasnya tidak disentuh
(pangan env yang dipakai).

Kalau berkas di `public_html` dibuat sebagai symlink ke clone, `git pull` sudah cukup
tanpa perlu menyalin:

```bash
ln -sf ~/h4ck/web/terminal/terminal.php public_html/hsn.php
```

| Environment | Default | Guna |
|---|---|---|
| `H4CK_REPO_DIR` | `~/h4ck` | Lokasi clone repo h4ck |
| `H4CK_REPO_BRANCH` | branch aktif di clone | Branch yang ditarik |

### Cara B: unduh manual lewat browser

1. Di halaman terminal klik **⟳ Cek versi**. Browser membandingkan versi terpasang
   dengan berkas terbaru di GitHub (server hosting tidak perlu bisa keluar ke internet,
   yang menentukan adalah browser).
2. Kalau ada versi baru, tautan unduh muncul. Unduh di browser, lalu unggah berkas itu
   ke hosting lewat File Manager untuk menggantikan berkas lama.
3. Refresh halaman terminal.

### Sandi tidak boleh ikut berubah

Pasang sandi di luar berkas:

| Cara | Isi |
|---|---|
| `.htaccess` di `public_html` | `SetEnv H4CK_WEB_PASS "sandi-kamu"` |
| berkas `.h4ck-web-pass` satu level di luar `public_html` | satu baris sandi |

Kalau sandinya masih diedit di dalam `terminal.php`, berkas hasil update akan
mengembalikan sandi ke bawaan.

## 5. Setelah selesai

1. Hapus `terminal.php` dari hosting.
2. Hapus berkas sandi `.h4ck-web-pass` dan `.h4ck-dav-pass`.
3. Cabut aturan `.htaccess` blok `h4ck-web` bila sudah tidak diperlukan.
4. Ganti sandi kalau sempat dipakai di publik.

## 6. Guard login

Guard bawaan: 5 kali gagal untuk satu klien, lalu kunci 15 menit. Kunci
berlaku per klien (alamat + User-Agent), bukan per alamat saja, supaya hosting
berbalik proxy yang memakai satu alamat untuk semua pengunjung tidak mengunci
semua orang sekaligus.

| Aturan | Nilai |
|---|---|
| Batas gagal per klien | 5, kunci 15 menit |
| Batas gagal per alamat | 10, kunci 15 menit (pengaman kalau User-Agent diputar-putar) |
| Jeda tiap percobaan gagal | 1 sampai 5 detik, bertambah |
| Sandi benar saat terkunci | tetap diterima; kunci hanya menahan tebakan salah |
| Berkas log | `<folder guard>/login.log` (default `../.h4ck-guard` di luar folder web) |
| Berkas state | `<folder guard>/login-state.json` |
| Folder guard | `H4CK_GUARD_DIR`, default satu level di luar folder web |

Halaman login menampilkan pita kuning "PERINGATAN: ada N percobaan login gagal
dari klien lain" selama ada kegagalan dari klien lain di jendela 15 menit.

Alamat klien diambil dari `REMOTE_ADDR`. Kalau hosting meneruskan alamat asli
lewat `X-Forwarded-For` atau `X-Real-IP`, set `H4CK_TRUST_PROXY=1` supaya guard
menghormati header itu. Tanpa flag tersebut header itu diabaikan, karena klien
bisa memalsukannya untuk melewati guard.

## Pemecahan masalah

| Gejala | Penyebab dan solusi |
|---|---|
| Halaman login tidak mau menerima sandi | Sandi dibaca dari env/berkas; cek `H4CK_WEB_PASS` dan isi berkas `.h4ck-web-pass` tanpa spasi di akhir. |
| `Failed to start process` | PHP di hosting tidak punya `proc_open` atau `shell_exec` yang diizinkan. |
| Perintah jalan tapi tidak ada output | `disable_functions` di `php.ini` memblokir fungsi shell. |
| `cd` selalu kembali ke awal | `open_basedir` membatasi; atau sesi kadaluarsa, login ulang. |
| Halaman kosong | PHP fatal error; buka `error_log` hosting atau `display_errors` sementara. |
| Git clone gagal | Token GitHub belum disimpan di kolom GitHub, atau token kedaluwarsa. |
| Lambat saat menjalankan perintah | Timeout PHP di hosting; jalankan lewat cron atau SSH kalau tersedia. |

## Catatan keamanan

1. Tool ini memberi shell penuh di akun hosting. Pasang hanya bila memang diperlukan.
2. Batasi akses lewat `--allow-ip` atau aturan `.htaccess` per IP.
3. Scanner internet mencari `terminal.php`; ganti nama berkasnya bila perlu
   (`--console-name console-2026.php`). Tautan logout menyesuaikan otomatis.
4. Jangan pernah menaruh sandi nyata di repo publik.
