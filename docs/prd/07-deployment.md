# Deployment & Source Control

---

## Development Repository

**Decision:** Develop the Hugo site in a **new, separate repository** during
the build process.

**Rationale:**

- Keeps the existing Nuxt site intact and deployable throughout development
- Provides a clean Git history for the Hugo project
- Avoids branch confusion and merge complexity
- The existing repo remains available as a reference for content and behavior

**Recommended approach:**

1. **During development:** Create a new repo (e.g., `ofreport.com-hugo` or
   similar) for all Hugo development work
2. **At launch:** When the Hugo site is ready to go live:
   - Archive or rename the old Nuxt repo to `ofreport.com-nuxt`
   - Rename the Hugo repo to `ofreport.com` (or push to a fresh repo with
     that name)
   - Update Netlify to build from the new repo
3. **Post-launch:** The old repo remains archived as a historical reference

**Alternative:** If you prefer to keep everything in one repo, you could use
a long-lived `hugo-rebuild` branch, but this tends to create more complexity
than the separate-repo approach.

---

## `.gitignore`

Key entries for the Hugo project:

```text
# Hugo build output
public/
resources/_gen/

# Node modules
node_modules/

# Hugo stats (regenerated on build)
hugo_stats.json

# Tailwind Plus licensed snippets (must not be committed)
docs/tailwind_plus/

# OS files
.DS_Store
Thumbs.db

# Environment files
.env
```

---

## Netlify Configuration (`netlify.toml`)

`netlify.toml` at the repo root is the source of truth for the build, so this document doesn't copy it; a copy here would go stale with every Hugo bump. It defines:

- **Build command:** `npm ci && hugo --gc --minify && npx pagefind --site public`, publishing `public/`.
- **Pinned versions:** `HUGO_VERSION` (set in each of the three contexts: production, deploy-preview, branch-deploy) and `NODE_VERSION`. Keep `HUGO_VERSION` in step with `hugo-version` in `.github/workflows/ci.yml`.
- **Environments:** `HUGO_ENVIRONMENT = "production"` for production and `"preview"` for deploy previews and branch deploys, so preview URLs emit `noindex,nofollow`. Deploy previews also build with `--buildFuture`.
- **Redirects:** forced 301s from `page/1/` pagination URLs to their list roots, for SEO continuity.
- **Security headers:** applied site-wide.

---

## Build Performance

Hugo builds are near-instant for 223 articles. Expected build time: under 1
second for Hugo itself, plus a few seconds for Tailwind CSS processing.

---

## Domain & DNS

No changes needed — the site remains on the same domain (`ofreport.com`) and
Netlify hosting. Only the build command, publish directory, and source repo
change.
