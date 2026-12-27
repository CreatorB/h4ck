import test from "node:test";
import assert from "node:assert/strict";
import { cleanMarkdown, TRANSFORMS } from "../site/js/cleaner.js";

function only(key) {
  return Object.fromEntries(TRANSFORMS.map((item) => [item.key, item.key === key]));
}

function all() {
  return Object.fromEntries(TRANSFORMS.map((item) => [item.key, true]));
}

test("daftar transformasi memuat dua belas opsi", () => {
  assert.equal(TRANSFORMS.length, 12);
  assert.deepEqual(
    TRANSFORMS.map((item) => item.key),
    [
      "comments",
      "trailing",
      "tabs",
      "lineEndings",
      "blankLines",
      "trimBlank",
      "listMarkers",
      "headings",
      "headingMarkers",
      "zeroWidth",
      "emptyLinks",
      "multipleSpaces"
    ]
  );
});

test("penanda heading atx dihapus", () => {
  const result = cleanMarkdown("# Judul", only("headingMarkers"));
  assert.equal(result.text, "Judul");
  assert.equal(result.removed, 2);
});

test("penanda heading sampai enam tingkat dihapus", () => {
  const source = "# satu\n## dua\n### tiga\n#### empat\n##### lima\n###### enam";
  const result = cleanMarkdown(source, only("headingMarkers"));
  assert.equal(result.text, "satu\ndua\ntiga\nempat\nlima\nenam");
  assert.equal(result.removed, 27);
});

test("penanda heading di dalam code block tidak berubah", () => {
  const source = "```md\n# Judul\n```";
  const result = cleanMarkdown(source, only("headingMarkers"));
  assert.equal(result.text, source);
  assert.equal(result.removed, 0);
});

test("penanda heading dengan inline code hanya menyentuh bagian marker", () => {
  const result = cleanMarkdown("## `kode` teks", only("headingMarkers"));
  assert.equal(result.text, "`kode` teks");
  assert.equal(result.removed, 3);
});

test("baris tanpa teks setelah penanda heading tidak berubah", () => {
  const source = "#\n##\n###   ";
  const result = cleanMarkdown(source, only("headingMarkers"));
  assert.equal(result.text, source);
  assert.equal(result.removed, 0);
});

test("penanda heading bisa digabung dengan transformasi lain", () => {
  const source = "##   Judul  \n* butir";
  const result = cleanMarkdown(source, all());
  assert.equal(result.text, "Judul\n- butir");
});

test("komentar html satu baris dihapus", () => {
  const result = cleanMarkdown("Halo <!-- komentar --> dunia", only("comments"));
  assert.equal(result.text, "Halo  dunia");
  assert.equal(result.removed, 17);
});

test("komentar html multibaris dihapus", () => {
  const result = cleanMarkdown("Halo <!-- baris\ndua --> dunia", only("comments"));
  assert.equal(result.text, "Halo \n dunia");
  assert.equal(result.removed, 17);
});

test("komentar tanpa penutup tidak dihapus", () => {
  const result = cleanMarkdown("Halo <!-- tanpa penutup", only("comments"));
  assert.equal(result.text, "Halo <!-- tanpa penutup");
  assert.equal(result.removed, 0);
});

test("komentar di dalam inline code tidak dihapus", () => {
  const result = cleanMarkdown("Lihat `<!-- contoh -->` di sini", only("comments"));
  assert.equal(result.text, "Lihat `<!-- contoh -->` di sini");
  assert.equal(result.removed, 0);
});

test("spasi di akhir baris dihapus", () => {
  const result = cleanMarkdown("Halo   \nDunia\t", only("trailing"));
  assert.equal(result.text, "Halo\nDunia");
  assert.equal(result.removed, 4);
});

test("tab diganti empat spasi", () => {
  const result = cleanMarkdown("a\tb", only("tabs"));
  assert.equal(result.text, "a    b");
  assert.equal(result.removed, 1);
});

test("crlf dan cr menjadi lf", () => {
  const result = cleanMarkdown("a\r\nb\rc", only("lineEndings"));
  assert.equal(result.text, "a\nb\nc");
  assert.equal(result.removed, 2);
});

test("baris kosong berlebih jadi satu baris kosong", () => {
  const result = cleanMarkdown("a\n\n\n\nb", only("blankLines"));
  assert.equal(result.text, "a\n\nb");
  assert.equal(result.removed, 2);
});

test("baris kosong di dalam kode block dipertahankan", () => {
  const result = cleanMarkdown("```\na\n\n\nb\n```", only("blankLines"));
  assert.equal(result.text, "```\na\n\n\nb\n```");
  assert.equal(result.removed, 0);
});

test("baris kosong di awal dan akhir dibuang", () => {
  const result = cleanMarkdown("\n\nHalo\n\n\n", only("trimBlank"));
  assert.equal(result.text, "Halo\n");
  assert.equal(result.removed, 4);
});

test("penanda daftar asteris dan plus jadi minus", () => {
  const result = cleanMarkdown("* satu\n+ dua\n- tiga", only("listMarkers"));
  assert.equal(result.text, "- satu\n- dua\n- tiga");
  assert.equal(result.removed, 2);
});

test("penanda daftar di dalam kode block tidak diubah", () => {
  const result = cleanMarkdown("```\n* satu\n+ dua\n```", only("listMarkers"));
  assert.equal(result.text, "```\n* satu\n+ dua\n```");
  assert.equal(result.removed, 0);
});

test("heading setext sama jadi atx", () => {
  const result = cleanMarkdown("Judul\n====", only("headings"));
  assert.equal(result.text, "# Judul");
  assert.equal(result.removed, 5);
});

test("heading setext garis jadi atx", () => {
  const result = cleanMarkdown("Sub\n----", only("headings"));
  assert.equal(result.text, "## Sub");
  assert.equal(result.removed, 5);
});

test("heading setext di dalam kode block tidak diubah", () => {
  const result = cleanMarkdown("```\nJudul\n====\n```", only("headings"));
  assert.equal(result.text, "```\nJudul\n====\n```");
  assert.equal(result.removed, 0);
});

test("karakter zero width dihapus", () => {
  const result = cleanMarkdown("a\u200Bb\u200Cc\u200Dd\uFEFFe", only("zeroWidth"));
  assert.equal(result.text, "abcde");
  assert.equal(result.removed, 4);
});

test("link kosong dihapus", () => {
  const result = cleanMarkdown("Lihat [tautan]() di sini", only("emptyLinks"));
  assert.equal(result.text, "Lihat tautan di sini");
  assert.equal(result.removed, 4);
});

test("gambar tanpa teks dibiarkan", () => {
  const result = cleanMarkdown("![gambar](gambar.png)", only("emptyLinks"));
  assert.equal(result.text, "![gambar](gambar.png)");
  assert.equal(result.removed, 0);
});

test("link dengan isi tidak dihapus", () => {
  const result = cleanMarkdown("[tautan](https://contoh.id)", only("emptyLinks"));
  assert.equal(result.text, "[tautan](https://contoh.id)");
  assert.equal(result.removed, 0);
});

test("spasi ganda jadi satu spasi", () => {
  const result = cleanMarkdown("a  b   c", only("multipleSpaces"));
  assert.equal(result.text, "a b c");
  assert.equal(result.removed, 3);
});

test("kode block tidak dirusak oleh spasi ganda", () => {
  const result = cleanMarkdown("```js\nconst a =  1;\n```", only("multipleSpaces"));
  assert.equal(result.text, "```js\nconst a =  1;\n```");
  assert.equal(result.removed, 0);
});

test("inline code tidak dirusak oleh spasi ganda", () => {
  const result = cleanMarkdown("Nilai `a  b` di sini", only("multipleSpaces"));
  assert.equal(result.text, "Nilai `a  b` di sini");
  assert.equal(result.removed, 0);
});

test("link kosong di dalam inline code tidak dihapus", () => {
  const result = cleanMarkdown("Lihat `[tautan]()` di sini", only("emptyLinks"));
  assert.equal(result.text, "Lihat `[tautan]()` di sini");
  assert.equal(result.removed, 0);
});

test("tab di dalam kode block diganti empat spasi", () => {
  const result = cleanMarkdown("```\na\tb\n```", only("tabs"));
  assert.equal(result.text, "```\na    b\n```");
  assert.equal(result.removed, 1);
});

test("input kosong menghasilkan keluaran kosong", () => {
  const result = cleanMarkdown("", all());
  assert.equal(result.text, "");
  assert.equal(result.removed, 0);
});

test("input bersih tidak berubah dan tidak ada karakter dibuang", () => {
  const source = "Paragraf tanpa masalah.\n";
  const result = cleanMarkdown(source, all());
  assert.equal(result.text, source);
  assert.equal(result.removed, 0);
});

test("kombinasi transformasi membersihkan dokumen", () => {
  const source = "<!-- catatan -->\n# Judul\n\n* satu\n+ dua\n- tiga\n\n[tautan]()\n";
  const result = cleanMarkdown(source, all());
  assert.equal(result.text, "Judul\n\n- satu\n- dua\n- tiga\n\ntautan\n");
  assert.equal(result.removed, 25);
});

test("opsi yang dinonaktifkan tidak mengubah teks", () => {
  const result = cleanMarkdown("a  b", only("comments"));
  assert.equal(result.text, "a  b");
  assert.equal(result.removed, 0);
});

test("jumlah karakter dibuang dihitung per transformasi", () => {
  const result = cleanMarkdown("a  b", only("multipleSpaces"));
  assert.equal(result.removed, 1);
  const resultTab = cleanMarkdown("a\tb", only("tabs"));
  assert.equal(resultTab.removed, 1);
  const resultZero = cleanMarkdown("a\u200Bb", only("zeroWidth"));
  assert.equal(resultZero.removed, 1);
});

test("semua transformasi aktif tidak merusak kode dan inline code", () => {
  const source = "```js\nconst a =  1;\n```\n\nTeks `a  b` dan `* satu`\n";
  const result = cleanMarkdown(source, all());
  assert.equal(result.text, source);
  assert.equal(result.removed, 0);
});
