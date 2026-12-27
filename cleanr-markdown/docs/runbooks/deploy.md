# Runbook: deploy Be Cleanr Markdown ke GitHub Pages

Halaman statis. Sumber di repo `CreatorB/h4ck` branch `main` folder `cleanr-markdown/`,
tujuan di repo organisasi `creatorbe/tools` branch `gh-pages` folder
`be-cleanr-markdown/`. Alamat: `https://creatorbe.github.io/tools/be-cleanr-markdown/`.

## Cara biasa (workflow otomatis)

Setiap push ke `main` yang menyentuh folder `cleanr-markdown/` menjalankan
`.github/workflows/pages-cleanr-markdown.yml` di root repo:

1. Job `test` menjalankan `node --test` di folder `cleanr-markdown/`. Job publish hanya
   jalan kalau tes hijau.
2. Job `publish` mengkloning `creatorbe/tools` branch `gh-pages` lewat kunci deploy,
   menyalin `cleanr-markdown/site/` ke `be-cleanr-markdown/`, lalu mendorong dengan
   identitas bot.

Cek hasil:

```bash
gh run list --repo CreatorB/h4ck --limit 5
curl -s -o /dev/null -w '%{http_code}\n' https://creatorbe.github.io/tools/be-cleanr-markdown/
```

## Cara manual (kalau workflow gagal)

Butuh kunci privat deploy (`work/secrets/pages_deploy_be_cleanr_markdown` di workspace
h4ck) dan known_hosts GitHub:

```bash
install -m 700 -d ~/.ssh
(umask 077 && tr -d '\r' < <workspace>/work/secrets/pages_deploy_be_cleanr_markdown > ~/.ssh/deploy)
gh api meta --jq '.ssh_keys[] | "github.com " + .' > ~/.ssh/known_hosts
export GIT_SSH_COMMAND="ssh -i ~/.ssh/deploy -o IdentitiesOnly=yes"
git clone -q --depth 1 --branch gh-pages git@github.com:creatorbe/tools.git out
rm -rf out/be-cleanr-markdown
mkdir -p out/be-cleanr-markdown
cp -r cleanr-markdown/site/. out/be-cleanr-markdown/
cd out
git add -A
git -c user.name="CreatorB" -c user.email="creatorb45@gmail.com" commit -m "Publish be-cleanr-markdown manual"
git push origin gh-pages
```

## Jebakan

- Halaman baru butuh sekitar 10 detik setelah push sebelum status 200 terlihat.
- `creatorbe/tools` branch `gh-pages` punya `index.html` hub di root; jangan dihapus.
- Workflow harus berada di root repo (`.github/workflows/`), bukan di dalam folder app.
- Kunci privat deploy tidak boleh masuk repo; salinannya ada di `work/secrets/`.
