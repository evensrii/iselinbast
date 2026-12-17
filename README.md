# iselinbast.no

Website for Iselin Bast, hosted on GitHub Pages.

## Folders

- `docs/`: the live website. GitHub Pages publishes this folder from the `main` branch.
- `old_website/`: an untouched copy of the site as downloaded from One.com. It is kept as a backup and is not published.

## Changes from the One.com export

- **Images:** the export loaded resized images from One.com's image CDN (`impro.usercontent.one`). Those images are now downloaded into `docs/onewebmedia/cdn/`, so the site no longer depends on One.com.
- **Domain:** canonical links, social-media tags and the sitemap point to `https://iselinbast.no`. Internal links are root-relative.
- **Removed:** server-only files that GitHub Pages cannot run: `.htaccess`, `sendmail.php` and `WebResource.axd`. The contact form will therefore not send messages.
- **Added:** `CNAME` for the custom domain, and `.nojekyll` so the files are served exactly as they are.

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

Remove any other A, AAAA or CNAME records for `@` and `www`. Once DNS has updated, turn on **Enforce HTTPS** under Settings → Pages.

## Local preview

```
powershell -ExecutionPolicy Bypass -File tools\serve.ps1
```

Then open http://localhost:8000. Pages are served the same way as on GitHub Pages, so links without `.html` work.
