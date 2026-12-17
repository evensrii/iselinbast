# iselinbast.no

Website for Iselin Bast, hosted on GitHub Pages.

## Folders

- `src/`: the source of the website. Edit the site here.
  - `src/pages/`: one file per page. The file's path sets its address: `src/pages/kunstformer/maleri.html` becomes `/kunstformer/maleri/`.
  - `src/img/`: images. Each image has a large version (`NN.jpg`, at most 1600 px) and a thumbnail (`t/NN.jpg`, 640 px).
  - `src/assets/`: style sheet, script and favicon. `src/media/`: videos.
- `tools/build.pl`: builds the website from `src/` into `docs/`.
- `docs/`: the built website. GitHub Pages publishes this folder from the `main` branch. Do not edit it by hand: the next build overwrites it.
- `old_website/`: an untouched copy of the old site as downloaded from One.com. It is kept as a backup and is not published.

## Editing a page

Each file in `src/pages/` starts with a header of `key: value` lines, then a line with `---`, then the page's HTML:

```
title: Til Jorden
menu: Utstillinger
layout: exhibition
group: own
year: 2024
start: 2024-06-01
venue: Galleri Vera
place: Drøbak
dates: 1. – 30. juni 2024
poster: /img/utstillinger-til-jorden-2024/01.jpg
---
<div class="prose">
<p>Tekst om utstillingen …</p>
</div>
<div class="gallery">
  <figure><a href="/img/utstillinger-til-jorden-2024/02.jpg"><img src="/img/utstillinger-til-jorden-2024/t/02.jpg" alt="Tittel" loading="lazy"></a><figcaption>Tittel</figcaption></figure>
</div>
```

The header keys are listed at the top of `tools/build.pl`. Some of them:

- **New exhibition:** add a file in `src/pages/utstillinger/` with `layout: exhibition`. Use `group: own` for Iselin's own exhibitions and `group: other` for "Andre utstillinger". The `start` date sets the order. The four newest exhibitions appear on the front page and in the menu by themselves.
- **Art-form pages** (`layout: artform`): every image on them can show up in the random "Smakebiter" gallery on the front page. Add `data-no-random` to a `<figure>` to keep an image out. `cover:` picks the image shown on the Kunstformer overview.

## Adding images

`tools/resize.ps1` makes the large image and the thumbnail. It reads a list of tab-separated lines (source file, output name):

```
powershell -ExecutionPolicy Bypass -File tools\resize.ps1 -List list.tsv -OutDir src\img -MaxSize 1600
powershell -ExecutionPolicy Bypass -File tools\resize.ps1 -List thumbs.tsv -OutDir src\img -MaxSize 640
```

## Building and previewing

```
perl tools/build.pl site
powershell -ExecutionPolicy Bypass -File tools\serve.ps1 -Root site -Port 8002
```

Then open http://localhost:8002. The preview server resolves addresses the same way GitHub Pages does. `site/` is ignored by git.

To publish, build into `docs/`, then commit and push:

```
perl tools/build.pl
```

The build also writes redirects from the old One.com addresses (such as `/21658444/441247425`) to the new pages, plus `sitemap.xml`, `robots.txt` and `404.html`.

## Temporary address, and switching to iselinbast.no

Until the domain is connected, the site is published at https://evensrii.github.io/iselinbast/. It is built with

```
perl tools/build.pl --base /iselinbast
```

This prefixes every address with `/iselinbast`, leaves out the `CNAME` file and asks search engines not to index the temporary address.

To switch to iselinbast.no:

1. Set up the DNS records below at Uniweb.
2. Build without `--base` (`perl tools/build.pl`). This writes `docs/CNAME` again. Commit and push.
3. On GitHub, under Settings → Pages, enter `iselinbast.no` as the custom domain. Once the check passes, turn on **Enforce HTTPS**. The github.io address then redirects to iselinbast.no by itself.

## DNS for iselinbast.no (at Uniweb)

| Type  | Name | Value                 |
|-------|------|-----------------------|
| A     | @    | 185.199.108.153       |
| A     | @    | 185.199.109.153       |
| A     | @    | 185.199.110.153       |
| A     | @    | 185.199.111.153       |
| AAAA  | @    | 2606:50c0:8000::153   |
| AAAA  | @    | 2606:50c0:8001::153   |
| AAAA  | @    | 2606:50c0:8002::153   |
| AAAA  | @    | 2606:50c0:8003::153   |
| CNAME | www  | evensrii.github.io    |

Remove any other A, AAAA or CNAME records for `@` and `www`.
