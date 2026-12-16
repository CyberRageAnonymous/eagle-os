# Eagle OS website

Static download hub and documentation landing page for Eagle OS 1.0
"Genesis". The site is self-contained: no CDNs, external fonts, analytics,
trackers or third-party requests.

## Structure

```text
.
├── index.html              overview, toolkit, security, installation, wallpapers
├── features.html           detailed feature and specification tour
├── download.html           approved build, checksum, USB writing, install steps, FAQ
├── docs.html               manuals index, quick commands, administration FAQ
├── 404.html                not-found page (root-relative assets)
├── site.webmanifest        installable web app metadata
├── assets/
│   ├── css/site.css        shared design system and responsive layout
│   ├── js/boot.js          adds the js class before paint
│   ├── js/site.js          navigation, tabs, copy buttons, lightbox, manifest loader
│   ├── fonts/              local Space Grotesk and Fira Code (SIL OFL, licences included)
│   └── img/                Eagle OS branding, wallpapers, favicons, social cover
├── data/latest.json        machine-readable latest ISO metadata
├── tools/update_latest.py  validates and updates data/latest.json
├── serve.py                local static server with security headers
├── _headers                Netlify / Cloudflare Pages headers
├── deploy/nginx.conf.example
└── tests/check_site.py     static integrity, link, CSP and manifest checks
```

All pages are plain HTML, CSS and JavaScript. Content is readable without
JavaScript; the toolkit tabs fall back to showing every category, and the
download page's fallback text points to the Build Eagle OS workflow. The
manifest loader only enhances the version, size, checksum, run command and
download link when `data/latest.json` contains valid values.

The site lives on the orphan `website` branch of the
[Eagle OS repository](https://github.com/CyberRageAnonymous/eagle-os); test
builds never change it. Publishing is approval-gated in the OS repository's
`Publish approved build` workflow.

## Local preview

```bash
python3 serve.py
# http://127.0.0.1:8080/
```

Options: `--bind ADDRESS`, `--port PORT`, `--directory PATH`. The server binds
to loopback by default, serves only whitelisted file types, blocks dotfiles and
directory listings, serves `404.html` with a 404 status, and sends the site
security headers on every response.

Run the static checks:

```bash
python3 tests/check_site.py
python3 tools/update_latest.py --help
```

The checks cover internal links and fragments, asset references, inline
style/handler bans, external-link hygiene, accessibility basics (single `h1`,
image dimensions/alt, ARIA ID references), manifest schema, local fonts and
the presence of the deployment security headers.

## Release manifest

`data/latest.json` feeds the download page. While no metadata has been
recorded, the manifest is in a `pending` state with `null` fields and the
pages show safe fallback text.

```json
{
  "schemaVersion": 1,
  "version": "1.0",
  "codename": "Genesis",
  "filename": "eagle-os-1.0-amd64.hybrid.iso",
  "sizeBytes": null,
  "sha256": null,
  "publishedAt": null,
  "runId": null,
  "downloadUrl": null,
  "workflowUrl": "https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml",
  "source": "pending"
}
```

Approved builds also add `artifactId`, and `downloadUrl` defaults to the
artifact download page (`.../actions/runs/<run-id>/artifacts/<artifact-id>`)
or to an optional external URL supplied at approval time.

### Approval-gated publishing

Builds are candidates only: the `Build Eagle OS` workflow uploads the `iso`
artifact and smoke-test logs but never edits this site. To publish one
approved run, the repository owner runs **Publish approved build** in the
Eagle OS repository's Actions tab, supplies that run's ID (and optionally an
external `download_url` once hosting exists), and approves the protected
`release` environment. The workflow:

1. Verifies the run is a successful `Build Eagle OS` run from `main`.
2. Reads the exact ISO size and `.sha256` from the artifact zip with two small
   HTTP range requests, without downloading the 2.5 GiB image.
3. Updates `data/latest.json` on the `website` branch and runs these site
   checks before committing.

Test builds therefore stay in Actions until explicitly approved. Artifacts
still expire after 30 days, and downloading one requires a GitHub sign-in; a
future external host only needs a new `download_url` input and no site code
changes.

To update the manifest manually instead:

```bash
python3 tools/update_latest.py \
  --run-id <run-id> \
  --artifact-id <artifact-id> \
  --size-bytes <uncompressed-iso-bytes> \
  --sha256 <iso-sha256> \
  --published-at <build-time-utc>
```

`sizeBytes` is the uncompressed `.iso` size, not the artifact zip size. The
updater validates every field, lowercases the checksum, stores UTC timestamps
with a `Z` suffix, and uses the artifact download page when `--artifact-id` is
given (otherwise the workflow run page). Use `--dry-run` to print the result
first. The workflow URL is fixed.

The site never inserts manifest data as HTML: values are validated against
strict patterns and written with `textContent`. Links accept only root-relative
paths or HTTPS URLs.

## Deployment

The site is a static directory. Upload the repository contents (excluding
`serve.py`, `tools/`, `tests/`, `deploy/` and this README if desired) to any
static host or object storage with a CDN.

- **Netlify / Cloudflare Pages:** deploy the directory as-is. `_headers` adds
  CSP, HSTS, frame denial, MIME sniffing protection, permissions policy,
  COOP/CORP and cache rules. The `404.html` file is picked up automatically.
- **nginx:** start from `deploy/nginx.conf.example`, replace the server name
  and certificate paths, and point `root` at the site directory. It includes
  TLS redirect, security headers, 404 handling and cache rules.
- **Other hosts:** reproduce the headers from `_headers`. Do not serve the
  site over plain HTTP in production; HSTS assumes HTTPS everywhere.

Before going live:

1. Connect the domain and enable HTTPS. Add HSTS once HTTPS is confirmed.
2. Add absolute `og:image`, `og:url` and canonical URLs to the pages if the
   domain is known; the current `og:image` is relative for self-contained
   local use.
3. Update `data/latest.json` with the current build using the updater.
4. Run `python3 tests/check_site.py` and a quick local pass with `serve.py`.
5. Confirm the CSP still allows no inline code. There are no inline scripts,
   event handlers or style attributes; keep it that way when editing.

## Design and security notes

- **Palette and identity:** dark charcoal/black surfaces with cobalt, cyan and
  metallic silver accents drawn from the Eagle OS GRUB/Plymouth branding.
  Logo, favicons, wallpapers and social cover come from the Eagle OS branding
  assets; wallpapers are converted to WebP at 1600×900 and 640×360.
- **Fonts:** Space Grotesk (variable, latin) and Fira Code (variable, latin)
  are bundled as WOFF2 with their SIL Open Font License files in
  `assets/fonts/`. No font requests leave the origin.
- **Content security policy:** `default-src 'self'`, `script-src 'self'`,
  `style-src 'self'`, `font-src 'self'`, `img-src 'self' data:`,
  `connect-src 'self'`, `frame-ancestors 'none'`, `form-action 'none'`,
  `object-src 'none'`. All scripts are external files under `assets/js/`.
- **Progressive enhancement:** mobile navigation, tabs, checksum/code copy,
  the wallpaper lightbox and manifest hydration are optional enhancements.
  Reduced-motion preferences disable reveal transitions and smooth scrolling.
- **Accessibility:** semantic landmarks, skip link, visible focus rings,
  4.5:1-targeted text contrast, keyboard-operable tabs with arrow/Home/End
  keys, native `<dialog>` lightbox with labelled controls, live region
  announcements for copy actions, descriptive image alt text, and accessible
  names on icon-only links.
- **Download honesty:** the download page states that builds are GitHub
  Actions artifacts (not Releases) retained for 30 days, that GitHub sign-in
  may be required, that downloads are SHA-256 verified without release signing
  in v1.0, and that Secure Boot must remain disabled.

## Content maintenance

Facts on the site mirror `README.md` and `docs/` in
[CyberRageAnonymous/eagle-os](https://github.com/CyberRageAnonymous/eagle-os).
When a new release changes version, kernel, package counts, download paths or
security defaults, update the HTML fallback copy and push the site changes to
the `website` branch; the publish workflow updates `data/latest.json` only for
approved builds. The footer year is filled in by JavaScript with a static
fallback.

Branding sources live in the OS repository under `config/branding/` (logo and
wallpaper PNGs). Font licence files are in `assets/fonts/`.
