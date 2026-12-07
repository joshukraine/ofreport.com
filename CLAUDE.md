# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

OFReport.com is a missionary family blog (Joshua and Kelsie Steele) rebuilt from Nuxt.js 2 to Hugo and live on the Hugo codebase since 2026-06-23. The site has 223 blog articles spanning 2008–2026, 5+ static pages, and 25 tags. Full requirements are in the `docs/prd/` directory (start with `README.md`; see `ROADMAP.md` for build phases).

The original Nuxt.js 2 source lives in the sibling directory `../ofreport.com-nuxt2/` (relative to this repo root). Consult it when matching the old site's design or migrating content — e.g. `pages/` for page layouts, `components/` for Vue components being ported to shortcodes, and `tailwind.config.js` for the old custom utility values.

## Development Approach

**Developer-directed, AI-assisted.** Joshua directs the decisions and wants to follow the reasoning — surface trade-offs and rejected alternatives, and explain the _why_ behind a design choice. He is fluent in Hugo (this site has been live on it since 2026-06-23, and he has shipped others since); treat Hugo concepts as given rather than explaining them. Explain the decision, not the syntax. See `docs/prd/00-overview.md` for details.

## Development Workflow

All work flows through GitHub Issues. The full pipeline is:

1. **Plan**: When discussing new features or multi-step work, the output of planning should be one or more GitHub issues. Each issue needs a clear title, description, and acceptance criteria. Create the issues before starting implementation.
2. **Implement**: Use `/resolve-issue <number>` to implement each issue on a feature branch with a structured workflow.
3. **Pull Request**: Use `/create-pr --issue <number>` to open a PR linking to the resolved issue.
4. **Merge**: PRs should pass build verification (`hugo --gc --minify`) before merging.

Additional conventions:

- Commit messages use Conventional Commits format but do NOT reference issue numbers. Issue linking happens in the PR description via "Closes #N".
- Small, unrelated housekeeping changes (typos, README updates) can be committed directly to main without an issue or PR.

## Build Commands

```bash
# Dev server (with live reload and drafts)
hugo server -D

# Production build
hugo --gc --minify

# Install npm dependencies (Tailwind CSS, Alpine.js)
npm install

# Create new blog post
hugo new content blog/YYYY-MM-DD-slug-title.md
```

## Tech Stack

- **Hugo** static site generator with Go templates
- **Tailwind CSS v4** via Hugo's built-in `css.TailwindCSS` pipe (not PostCSS)
- **Alpine.js** for minimal interactivity (mobile menu, search palette) — bundled via `js.Build` from `assets/js/main.js` through `partials/scripts.html` (fingerprinted + SRI, version pinned by `package-lock.json`; no CDN)
- **Cloudinary** for all image hosting/transforms (cloud name: `dnkvsijzu`)
- **GLightbox** for image lightbox on article pages
- **Netlify** for hosting, forms, and deployment
- **Mailchimp** for newsletter signup (inline forms only)

## Architecture

### Content Model

- Blog articles live in `content/blog/` with YAML frontmatter
- Static pages (`family.md`, `ministry.md`, etc.) live in `content/` root
- Data files (`archives.json`) in `data/`. Each newsletter entry has `title`, `issue`, and `file`, plus an optional `date` (`YYYY-MM-DD`, the same as the matching post's date). Production hides an entry until its date, so an issue merged early releases its PDF and post together; dev and deploy previews show everything.
- Tag taxonomy is the only taxonomy (`[taxonomies] tag = "tags"`). Multi-word tags are hyphenated in front matter (`bible-first`), never spaced; `partials/tag-label.html` turns hyphens into spaces wherever a tag is displayed.

### Article Frontmatter Schema

```yaml
---
title: "Article Title"
date: 2024-06-13
author: "Joshua Steele"
description: >-
  Plain text summary for listings and meta tags.
tags:
  - newsletter
  - ministry
  - bible-first
cover: "https://res.cloudinary.com/dnkvsijzu/..."
caption: "Photo caption text"
pdf: "OFR-Jul-Aug-2025.pdf"
slug: "2024-06-13-original-slug"
---
```

### URL Structure (SEO-critical — do not change)

- Articles: `/blog/:slug/` (configured via `[permalinks] blog = "/blog/:slug/"`)
- Tags: `/tags/{tag}/` (Hugo default taxonomy URL)
- RSS: `/feed.xml` (custom baseName, required for Mailchimp compatibility)

### Template Hierarchy

- `layouts/_default/baseof.html` — base template with head, header, main block, footer
- `layouts/blog/list.html` — blog listing with featured first article + 2-column grid
- `layouts/blog/single.html` — article page with cover image, meta, content, prev/next nav
- `layouts/taxonomy/` — tag listing and individual tag pages
- `layouts/partials/` — reusable components (head, header, footer, css, seo, cloudinary-url, etc.)
- `layouts/shortcodes/` — figure (image+lightbox), callout, button, svg

### Tailwind CSS v4 Integration

Uses Hugo's `css.TailwindCSS` function with deferred template execution. Requires:

- `[build.buildStats]` enabled in `hugo.toml` for class purging
- `assets/css/main.css` as entry point with `@import "tailwindcss"` and `@source "hugo_stats.json"`
- `layouts/partials/css.html` partial with `templates.Defer` in the `<head>`
- npm packages: `tailwindcss` and `@tailwindcss/cli`

### Cloudinary Image Handling

All images are on Cloudinary — no local image processing. The `partials/cloudinary-url.html` partial constructs optimized URLs with context-specific transformations:

- Article display: `c_scale,f_auto,q_auto:best`
- OG/social: `c_fill,f_auto,h_630,q_auto,w_1200`
- RSS: `c_scale,f_auto,q_auto,w_560`
- Preview cards: `c_scale,f_auto,q_auto,w_740` (featured) / `w_610` (regular)

### Key Site Parameters (`hugo.toml [params]`)

- `cloudinaryBase` — `https://res.cloudinary.com/dnkvsijzu`
- `pdfBase` — `https://d21yo20tm8bmc2.cloudfront.net/ofr/` (newsletter PDFs on CloudFront)
- `titleSuffix` — appended to page titles for SEO

## Shortcodes

| Shortcode | Usage |
|-----------|-------|
| `figure`  | `{{</* figure src="..." caption="..." alt="..." */>}}` — Cloudinary image with GLightbox |
| `callout` | `{{</* callout pdf="file.pdf" */>}}Content{{</* /callout */>}}` — highlighted box with optional PDF link |
| `button`  | `{{</* button href="..." text="..." */>}}` — CTA link; `outline=true` for the secondary variant, `external=true` for a new tab, `align="left"` to opt out of centering (centered by default) |
| `svg`     | `{{</* svg name="logo-name" */>}}` — inline SVG from `assets/img/` |

## New Post Images

Upload a post's photos with `scripts/upload-blog-images.rb`, not the Cloudinary console. Console uploads add a random suffix to every public ID (`IMG_4322_ke0gf4`); the script uses IDs you choose, so the post can be written before the upload.

1. List the photos in `scripts/blog-images/<post-slug>.tsv`, one per line, tab-separated: `image`, a public ID under `OFReport/<post-slug>/` with a descriptive name, and the source (a local file or a URL).
2. Upload: `op run --env-file <secrets file> -- ruby scripts/upload-blog-images.rb --manifest scripts/blog-images/<post-slug>.tsv`. Re-runs are safe; existing IDs are skipped.
3. Verify: the same command with `--verify` (no credentials needed). Every ID must deliver.
4. Reference the IDs in the post (`cover`, `figure src=`) and commit the manifest with it.

Credentials are `CLOUDINARY_API_KEY` / `CLOUDINARY_API_SECRET`, supplied from 1Password by `op run`; the key needs the Master Admin role. If a post's slug changes after upload, `scripts/cloudinary_rename_folder.rb OLD_SLUG NEW_SLUG [--apply]` renames its folder and rewrites the references. Update the post's manifest to the new IDs by hand.

## Tailwind Plus Workflow

The developer has a Tailwind Plus subscription. Licensed snippets go in `docs/tailwind_plus/` (gitignored) as design references. Read snippets for design patterns and Tailwind class usage, then build Hugo templates using those patterns — never copy verbatim.

## Content Migration

A Ruby migration script (`scripts/migrate.rb`, re-runnable) converted the 223 articles from the Nuxt source repo. Key transformations:

- Vue components (`<article-image>`, `<article-callout>`, etc.) → Hugo shortcodes
- `preview` frontmatter → `description` (markdown stripped)
- Tag `good and evil` → `good-and-evil`
- Add explicit `slug` field from filename

## Deployment

Netlify config in `netlify.toml`. Build command: `npm ci && hugo --gc --minify && npx pagefind --site public`. Hugo version pinned in the Netlify environment config.

**Future-dated posts publish themselves.** Production builds leave out posts (and date-gated `archives.json` entries) dated after the build time. `.github/workflows/scheduled-publish.yml` ("Scheduled Publish") runs every 4 hours (`23 */4 * * *`) and POSTs the Netlify build hook (repo secret `NETLIFY_BUILD_HOOK`) only when `scripts/posts-due.sh` finds a non-draft post dated on or before today (UTC) that is missing from the live sitemap. So a newsletter merged early goes live, with its RSS item and archive PDF, on the first run on or after its date, and runs in between build nothing. The schedule is on only while a post is waiting: `arm-scheduled-publish.yml` turns it on when a push to `main` leaves a future-dated post, and a run that finds nothing due or scheduled turns it off (`gh workflow list --all` shows the state). To check now: `gh workflow enable "Scheduled Publish" && gh workflow run "Scheduled Publish"`.
