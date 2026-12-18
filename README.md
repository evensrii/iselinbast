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

- **New exhibition:** add a file in `src/pages/utstillinger/` with `layout: exhibition`. Use `group: own` for Iselin's own exhibitions and `group: other` for "Andre utstillinger". The `start` date sets the order. The four newest exhibitions appear on the front page by themselves.
- **Art-form pages** (`layout: artform`): every image on them can show up in the random "Smakebiter" gallery on the front page. Add `data-no-random` to a `<figure>` to keep an image out. `cover:` picks the image shown on the Kunstformer overview.

## French version

The build makes every page twice: in Norwegian at its usual address and in French under `/fr/` (`/kunstformer/maleri/` becomes `/fr/kunstformer/maleri/`). The NO/FR button in the top bar and the link in the footer switch between them. Write pages in Norwegian only; the French text comes from `src/i18n/fr.txt`, which pairs each Norwegian text with its French translation:

```
no: Tidligere utstillinger
fr: Expositions passées
```

- A text is matched whole: a paragraph, list item, heading, caption or image `alt`, or a header field such as `title`, `venue` or `dates`. If you change a Norwegian text, change its `no:` line too, or the French page shows the Norwegian text.
- `fr: =` keeps the Norwegian text unchanged (names and exhibition titles).
- After adding or changing pages, run `perl tools/build.pl --extract site`. The build then reports how many texts lack a translation and adds them to the end of `fr.txt` with an empty `fr:` line to fill in.
- Links in a translation keep their Norwegian address (`href="/cv/"`); the build points them to the French page.
- The lightbox labels are in `src/assets/site.js`.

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

## Domain

The site is published at https://iselinbast.no, with HTTPS enforced. `www.iselinbast.no` and the old address https://evensrii.github.io/iselinbast/ redirect there.

Always publish with `perl tools/build.pl` (no options). It writes `docs/CNAME`, which keeps the domain connected.

`perl tools/build.pl --base /iselinbast` builds the site for the sub-folder address https://evensrii.github.io/iselinbast/ instead (no `CNAME`, and search engines are asked not to index it). It was used before the domain was connected, and should only be used again if the domain is removed under Settings → Pages.

## DNS for iselinbast.no (managed at Uniweb)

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
