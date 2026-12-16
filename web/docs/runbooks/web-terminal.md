# Runbook: web terminal di shared hosting

Shell web untuk mesin yang tidak menyediakan SSH (shared hosting cPanel, hosting
murah). Dipakai untuk Composer, Git, Artisan, dan perintah biasa.

## 1. Pasang

Di shell hosting (cPanel Terminal):

```bash
curl -fsSL https://raw.githubusercontent.com/CreatorB/h4ck/main/web/install.sh | bash -- --dir ~/public_html --allow-ip 203.0.113.7
```

Tanpa cPanel Terminal: pakai `web/install.ps1` di PC sendiri, lalu unggah isi foldernya
ke `public_html` lewat File Manager atau FTP.

## 1b. Hosting tanpa terminal (cPanel File Manager atau FTP)

Kalau hosting tidak memberi shell sama sekali, siapkan berkasnya dari PC sendiri lalu
unggah lewat File Manager:

```powershell
powershell -ExecutionPolicy Bypass -File web/install.ps1 -Dir C:\temp\webroot `
  -Share /home/akun-kamu/share -Password 'sandi-terminal' -DavPassword 'sandi-dav'
```

Di hosting:

1. Buat folder share di luar `public_html` lewat File Manager (contoh `~/share`).
2. Unggah tiga berkas dari `C:\temp\webroot` ke `public_html`: `terminal.php`,
   `dav.php`, dan `.htaccess`.
3. Buka `https://domain-kamu/terminal.php` dan masuk dengan sandi yang dipakai di
   langkah 1.

Isi `.htaccess` hasil installer sudah berisi `SetEnv` untuk kedua sandi dan untuk
folder share, jadi tidak perlu mengedit berkas PHP. Apache tidak melayani berkas
`.htaccess` lewat HTTP, tapi isinya tetap tersimpan di dalam `public_html`; kalau
paling aman, pindahkan sandinya ke berkas `.h4ck-web-pass` dan `.h4ck-dav-pass` di luar
`public_html` lalu hapus dua baris `SetEnv` itu.

Kalau hosting tidak punya File Manager tetapi punya FTP, unggah tiga berkas yang sama
lewat FTP.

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

## 4. Setelah selesai

1. Hapus `terminal.php` dari hosting.
2. Hapus berkas sandi `.h4ck-web-pass` dan `.h4ck-dav-pass`.
3. Cabut aturan `.htaccess` blok `h4ck-web` bila sudah tidak diperlukan.
4. Ganti sandi kalau sempat dipakai di publik.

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
