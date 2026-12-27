# Be Cleanr Markdown

Perkakas web untuk merapikan teks markdown: tempel teks, pilih transformasi, salin atau
unduh hasilnya. Sepenuhnya berjalan di browser, tanpa akun, tanpa unduhan, tanpa build step.

- Aplikasi statis, bisa dilayani apa adanya dari `site/`.
- Teks diproses di perangkat sendiri, tidak ada yang dikirim ke server.
- Dua bahasa (Indonesia dan Inggris), pilihan bahasa disimpan di `localStorage`.
- Tanpa dependency dan tanpa build step: HTML, CSS, dan ES module murni.

## Cara pakai

1. Buka halaman, lalu tempel teks markdown ke panel **Teks masuk**.
2. Centang atau lepaskan transformasi yang diinginkan di daftar **Transformasi**.
3. Hasil bersih muncul di panel **Hasil** dan diperbarui otomatis sekitar 250 ms setelah
   mengetik atau mengubah centang.
4. Tekan **Salin** untuk menyalin hasil, atau **Unduh** untuk mengambil berkas `cleaned.md`.
   Tombol **Contoh** mengisi teks contoh yang sengaja rusak, **Kosongkan** mengosongkan
   semua.

Panel keluar menampilkan ringkasan tiga angka: karakter masuk, karakter keluar, dan
karakter dibuang.

## Daftar transformasi

| Kunci | Yang dikerjakan |
|---|---|
| `comments` | Hapus komentar HTML `<!-- ... -->`, termasuk yang multibaris |
| `trailing` | Hapus spasi di akhir tiap baris |
| `tabs` | Ganti tab dengan 4 spasi |
| `lineEndings` | Ubah `\r\n` dan `\r` menjadi `\n` |
| `blankLines` | Maksimal satu baris kosong berurutan |
| `trimBlank` | Buang baris kosong di awal dan akhir dokumen |
| `listMarkers` | Baris yang diawali `* ` atau `+ ` jadi `- `, penanda `- ` tidak diubah |
| `headings` | Heading setext jadi ATX: `Judul` + `====` jadi `# Judul`, `Judul` + `----` jadi `## Judul` |
| `headingMarkers` | Penanda heading ATX dihapus: `## Judul` jadi `Judul` |
| `zeroWidth` | Hapus U+200B, U+200C, U+200D, dan U+FEFF |
| `emptyLinks` | `[teks]()` jadi `teks`, gambar `![alt](alamat)` dibiarkan |
| `multipleSpaces` | Dua spasi atau lebih jadi satu spasi |

Semua transformasi aktif secara bawaan.

### Aturan penting

- Isi code block berpenanda ``` dan inline code `...` tidak diubah oleh transformasi
  berbasis teks. Yang tetap berlaku di dalam kode: `lineEndings`, `tabs`, `zeroWidth`, dan
  `trailing`.
- `multipleSpaces` berlaku untuk semua spasi beruntun di luar kode, termasuk indentasi. Jika
  daftar bertingkat atau blok kode indented harus utuh, lepaskan centang transformasi ini.
- `headings` hanya berlaku di luar code block, dan baris judul yang sudah memakai ATX
  (`# Judul`) tidak digabung dengan garis di bawahnya.
- Urutan transformasi: `lineEndings`, `zeroWidth`, `comments`, `multipleSpaces`,
  `emptyLinks`, `listMarkers`, `headings`, `headingMarkers`, `blankLines`, `trimBlank`,
  `trailing`, lalu `tabs`.
- `headingMarkers` hanya berlaku di luar code block dan inline code. Baris tanpa teks
  setelah penanda (mis. `#` polos) dibiarkan apa adanya.

### Arti angka "karakter dibuang"

Angka itu adalah jumlah karakter yang dibuang oleh transformasi, dijumlahkan. Karakter yang
diganti (misalnya `*` menjadi `-`) dihitung satu karakter, sedangkan karakter baru tidak
dihitung. Karena `tabs` menambah spasi, angka ini tidak selalu sama dengan selisih panjang
teks masuk dan teks keluar.

## Tema

Tiga tombol ikon di header: terang, gelap, dan ikut sistem. Pilihan tersimpan di
`localStorage` dengan kunci `be-cleanr-markdown.theme`, dan mode "ikut sistem" memakai
`prefers-color-scheme` lalu ikut berubah realtime saat preferensi sistem berubah.

## Struktur

| Path | Isi |
|---|---|
| `site/index.html` | Halaman, satu berkas untuk semua layar |
| `site/css/style.css` | Gaya, mobile first, palet terang dan gelap lewat variabel CSS |
| `site/js/cleaner.js` | Modul pembersih, tanpa DOM, bisa diuji sendiri |
| `site/js/app.js` | Antarmuka, statistik, pengunduhan hasil, dan pemilih tema |
| `site/i18n/en.json`, `site/i18n/id.json` | Teks antarmuka, kunci identik |
| `site/favicon.svg` | Ikon |
| `tests/cleaner.test.js` | Tes modul pembersih |
| `scripts/serve.js` | Server statis kecil untuk pengembangan |

## Menjalankan secara lokal

```bash
npm test          # jalankan tes modul pembersih
npm run serve     # http://127.0.0.1:8124/
```

Tidak ada build step. berkas di `site/` adalah situsnya.

## Menjalankan tes

Tes memakai `node --test` bawaan Node.js, tanpa dependency:

```bash
node --test
```

Cakupannya: tiap transformasi, kombinasi transformasi, code block dan inline code yang
tidak rusak, masukan kosong, masukan tanpa perubahan, serta penghitungan karakter
dibuang.

## Dipublikasikan

Target online: <https://creatorbe.github.io/tools/be-cleanr-markdown/>

Aplikasi ini bagian dari repo `CreatorB/h4ck` (branch `main` sebagai sumber), folder
`cleanr-markdown/`.

1. Workflow `.github/workflows/pages-cleanr-markdown.yml` di repo `CreatorB/h4ck`
   menjalankan `node --test` di folder `cleanr-markdown/`, lalu menyalin isi
   `cleanr-markdown/site/` ke folder `be-cleanr-markdown/` pada branch `gh-pages` repo
   `creatorbe/tools` memakai secret `PAGES_DEPLOY_KEY`.
2. Di repo `creatorbe/tools`, Pages diserve dari branch `gh-pages`, folder
   `/be-cleanr-markdown`.
3. Setelah push ke branch `main`, alur GitHub Actions menguji lalu menerbitkan.
4. Kunci privat deploy ada di `work/secrets/pages_deploy_be_cleanr_markdown` pada
   workspace h4ck.

## Lisensi

MIT, lihat [LICENSE](LICENSE).
