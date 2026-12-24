# Eagle OS website

Static download hub and documentation landing page for Eagle OS 1.0
"Genesis". The site is self-contained: no CDNs, external fonts, analytics,
trackers or third-party requests.

## Structure

```text
.
|-- index.html              overview, toolkit, security, installation, wallpapers
|-- features.html           detailed feature and specification tour
|-- download.html           approved build, checksum, USB writing, install steps, FAQ
|-- docs.html               manuals index, quick commands, administration FAQ
|-- 404.html                not-found page (root-relative assets)
|-- robots.txt              crawler rules and sitemap reference
|-- sitemap.xml             public page URLs for search engines
|-- google5a5592692a1e630a.html  Google Search Console verification
|-- site.webmanifest        installable web app metadata
|-- assets/
|   |-- css/site.css        shared design system and responsive layout
|   |-- js/boot.js          adds the js class before paint
|   |-- js/site.js          navigation, tabs, copy buttons, lightbox, manifest loader
|   |-- fonts/              local Space Grotesk and Fira Code (SIL OFL, licences included)
|   `-- img/                Eagle OS branding, wallpapers, favicons, social cover
|-- data/latest.json        machine-readable latest ISO metadata
|-- .well-known/security.txt RFC 9116 security contact
|-- _headers                Netlify / Cloudflare Pages headers
|-- _redirects              Netlify rewrite from .well-known/security.txt to security.txt
|-- netlify.toml            Netlify build command and publish directory
|-- tools/
|   |-- build_site.sh       builds the clean public dist/ directory
|   `-- update_latest.py    validates and updates data/latest.json
|-- serve.py                local static server with security headers
|-- deploy/nginx.conf.example
`-- tests/check_site.py     static integrity, link, CSP and manifest checks
```

`dist/` is the generated deploy directory (ignored by git); it contains only
the public pages, `_headers`, `_redirects`, `site.webmanifest`, `robots.txt`,
`sitemap.xml`, the Google verification file, `security.txt`, `data/`, `assets/`
and `.well-known/`. `robots.txt` and `sitemap.xml` use the current
`https://eagle-os.netlify.app/` origin; update them if the site moves to a
custom domain. The build copies `.well-known/security.txt`
to the root as `security.txt`; `_redirects` rewrites the RFC 9116 path to that
copy so the file stays reachable on Netlify Drop, which omits hidden
directories from uploaded archives.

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
to loopback by default, serves only whitelisted file types, blocks dotfiles
(except `.well-known/security.txt`) and directory listings, serves `404.html`
with a 404 status, and sends the site security headers on every response.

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

`data/latest.json` feeds the download page. Before the first approved
build is recorded, the manifest is in a `pending` state with `null` fields
and the pages show safe fallback text. The example below shows that pending
shape; the committed manifest contains the approved 1.0 build.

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
   HTTP range requests, without downloading the 3.6 GiB image.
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

Only publish the clean `dist/` directory, never the branch root (which
contains `serve.py`, `tools/`, `tests/`, `deploy/` and this README).

- **Netlify (Git integration):** connect the Eagle OS repository and set the
  production branch to `website`. `netlify.toml` runs
  `bash tools/build_site.sh` and publishes `dist`, so only public files are
  deployed. `_headers` in `dist/` adds CSP, HSTS, frame denial, MIME sniffing
  protection, permissions policy, COOP/CORP, cross-domain policy and cache
  rules; `404.html` and `.well-known/security.txt` are picked up
  automatically.
- **Netlify Drop:** run `bash tools/build_site.sh` and upload the resulting
  `dist` folder. It already contains `_headers`, `_redirects`, `404.html`,
  `security.txt` and `.well-known/security.txt`. Because Drop omits hidden
  directories, the `_redirects` rewrite is what keeps
  `/.well-known/security.txt` working there.
- **Cloudflare Pages:** set the build command to `bash tools/build_site.sh`
  and the output directory to `dist` (`_headers` is honored there too).
- **nginx:** point `root` at `dist` and start from
  `deploy/nginx.conf.example`, replacing the server name and certificate
  paths. It includes TLS redirect, security headers, 404 handling and cache
  rules.
- **Other hosts:** upload only `dist` and reproduce the headers from
  `_headers`. Do not serve the site over plain HTTP in production; HSTS
  assumes HTTPS everywhere.

HSTS sets `max-age=31536000` without `includeSubDomains`. Add
`includeSubDomains` only once every subdomain of the custom domain uses
HTTPS; a subdomain that is still HTTP-only would break for a year.
`_headers` applies to the whole site and cannot vary by host, so host-specific
HSTS requires an Edge Function.

Before going live:

1. Connect the domain and enable HTTPS. Add HSTS once HTTPS is confirmed.
2. Add absolute `og:image`, `og:url` and canonical URLs to the pages if the
   domain is known; the current `og:image` is relative for self-contained
   local use.
3. Update `data/latest.json` with the current build using the updater.
4. Run `python3 tests/check_site.py`, `bash tools/build_site.sh` and a quick
   local pass with `serve.py`.
5. Confirm the CSP still allows no inline code. There are no inline scripts,
   event handlers or style attributes; keep it that way when editing.

## Design and security notes

- **Palette and identity:** dark charcoal/black surfaces with cobalt, cyan and
  metallic silver accents drawn from the Eagle OS GRUB/Plymouth branding.
  Logo, favicons, wallpapers and social cover come from the Eagle OS branding
  assets; wallpapers are converted to WebP at 1600x900 and 640x360.
- **Fonts:** Space Grotesk (variable, latin) and Fira Code (variable, latin)
  are bundled as WOFF2 with their SIL Open Font License files in
  `assets/fonts/`. No font requests leave the origin.
- **Content security policy:** `default-src 'self'`, `script-src 'self'`,
  `style-src 'self'`, `font-src 'self'`, `img-src 'self' data:`,
  `connect-src 'self'`, `manifest-src 'self'`, `worker-src 'none'`,
  `frame-src 'none'`, `media-src 'none'`,
  `require-trusted-types-for 'script'`, `frame-ancestors 'none'`,
  `form-action 'none'`, `object-src 'none'`, `base-uri 'self'`. All scripts
  are external files under `assets/js/`.
- **Progressive enhancement:** mobile navigation, tabs, checksum/code copy,
  the wallpaper lightbox and manifest hydration are optional enhancements.
  Reduced-motion preferences disable reveal transitions and smooth scrolling.
- **Accessibility:** semantic landmarks, skip link, visible focus rings,
  4.5:1-targeted text contrast, keyboard-operable tabs with arrow/Home/End
  keys, native `<dialog>` lightbox with labelled controls, live region
  announcements for copy actions, descriptive image alt text, and accessible
  names on icon-only links.
- **Download details:** the download page states that builds are GitHub
  Actions artifacts (not Releases) retained for 30 days, that GitHub sign-in
  may be required, that downloads are SHA-256 verified without release signing
  in v1.0, and that Secure Boot must remain disabled.

## Current release facts

The site documents Eagle OS 1.0 "Genesis" (Debian 13 trixie, custom
6.12.121-eagle kernel, amd64 install-only hybrid BIOS/UEFI ISO):

- **Two-entry text boot menu:** plain console GRUB menu with no graphical
  theme, splash image or Utilities submenu. On a fresh boot the menu is visible
  for 10 seconds with **Install Eagle OS** as the default; once
  `/etc/eagle-os/installed` is found on an installed disk, **Boot installed
  Eagle OS** becomes the default and auto-boots after a 2-second hidden delay.
  Hold Esc (or Shift) during those 2 seconds to show the menu.
- **Toolkit:** 529 packages (144 core plus a 385-package extended set) with
  99 launchers under **Applications > Eagle Security**.
- **Updates:** automatic apt timers are disabled; run
  `sudo apt update && sudo apt upgrade` manually for package updates. A new
  Eagle OS release with a newer custom kernel requires a fresh installation,
  not an apt upgrade.
- **Downloads:** GitHub Actions `iso` artifacts (30-day retention, sign-in may
  be required), verified by SHA-256 only; there is no release signing in v1.0.
  Secure Boot must stay disabled.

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
