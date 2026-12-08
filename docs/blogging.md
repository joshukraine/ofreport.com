# Writing and publishing a blog post

The whole path from a blank draft to a live post and its email, for when it has been a while.

## The short version

1. `hugo new content blog/YYYY-MM-DD-my-post.md`. The file name's date is the publish date and its full name is the URL.
2. Fill in the front matter (`description`, `tags`, `cover`, `caption`) and write the post.
3. Upload its photos with `scripts/upload-blog-images.rb` and a manifest in `scripts/blog-images/`. For a newsletter edition, also upload the PDF and add it to `data/archives.json`.
4. Preview with `hugo server -D`.
5. Set `draft: false`, open a PR, and check the deploy preview.
6. Merge. A post dated today or earlier goes live with that deploy. A post dated in the future goes live on its date by itself. Either way, Mailchimp emails it at its next daily check (9:00 Central).

The rest of this page is the detail behind each step.

## 1. Create the draft

```bash
hugo new content blog/2027-03-15-spring-update.md
```

The archetype (`archetypes/blog.md`) reads the file name:

- **URL:** the whole name becomes the slug, so this post lives at `/blog/2027-03-15-spring-update/`.
- **Date:** the leading `YYYY-MM-DD` becomes `date`, so the date in the URL and on the page agree. With no date in the name, it uses today.
- **Title:** the rest of the name, title-cased ("Spring Update"). Edit it freely; it doesn't affect the URL.

To move a post to another day, rename the file and change both `slug` and `date` to match. If its photos are already uploaded, rename their folder too (see step 3). Once a post is live, don't change its URL.

## 2. Front matter

| Field | What to put |
| --- | --- |
| `title` | The headline. |
| `date` | Date only, quoted: `"2027-03-15"`. It is the publish date (see step 6). Never add a time. |
| `author` | Defaults to `Joshua Steele`. Change it for a post someone else wrote. |
| `description` | **The email excerpt.** Mailchimp emails the cover, then this text, then a "Read more" link. It is also the post's card text on `/blog/` and its link-preview text. Usually the post's opening paragraph. Plain text: Markdown isn't rendered. |
| `tags` | One or more existing tags, lowercase, multi-word tags hyphenated (`bible-first`, `good-and-evil`). See [ofreport.com/tags](https://ofreport.com/tags/) for the list. Newsletter editions get `newsletter`. Add a new tag only on purpose. |
| `cover` | The cover photo's Cloudinary public ID, e.g. `OFReport/2027-03-15-spring-update/cover`. A full Cloudinary URL works too. Shown on the post, its card, link previews and the email. |
| `caption` | Optional caption under the cover. Inline Markdown (a link, _emphasis_) works. It doubles as the cover's alt text. |
| `pdf` | Newsletter editions only: the PDF's file name, e.g. `OFR-Mar-Apr-2027.pdf`. Leave empty otherwise. |
| `slug` | Set by the archetype from the file name. Leave it. |
| `draft` | `true` while writing. **Set `false` before merging**, or the post never publishes. |

## 3. Photos

Photos live in Cloudinary under `OFReport/<post-slug>/`. Upload them with the script rather than the Cloudinary console: the console adds a random suffix to every ID (`IMG_4322_ke0gf4`), while the script uses the IDs you choose, so you can write the post before uploading.

1. **List them** in `scripts/blog-images/<post-slug>.tsv`, one per line, tab-separated: the word `image`, the public ID (a descriptive name under the post's folder), and the source (a local file path or a URL):

   <!-- markdownlint-disable MD010 -- the manifest is tab-separated, so the example keeps real tabs -->
   ```text
   image	OFReport/2027-03-15-spring-update/cover	~/Pictures/spring/IMG_4322.jpg
   image	OFReport/2027-03-15-spring-update/team-photo	~/Pictures/spring/IMG_4330.jpg
   ```
   <!-- markdownlint-enable MD010 -->

   `bin/copy_latest_slug.sh` copies the newest post's slug to the clipboard for the folder name.

2. **Upload:**

   ```bash
   op run --env-file <secrets file> -- ruby scripts/upload-blog-images.rb --manifest scripts/blog-images/<post-slug>.tsv
   ```

   Re-runs are safe; IDs that already exist are skipped.

3. **Verify:** the same command with `--verify` added (no credentials or `op run` needed). Every ID must deliver.
4. **Commit the manifest with the post**, as the record of where each photo came from.

**Credentials.** The upload key is a Master Admin key in the 1Password item **Cloudinary (Personal)** (lower roles can't upload). Don't confuse it with the ETO account's Cloudinary item, which points at a different cloud. The secrets file lives outside the repo and holds only 1Password references, which `op run` resolves for that one command:

```bash
CLOUDINARY_API_KEY=op://<vault>/<item>/<field>
CLOUDINARY_API_SECRET=op://<vault>/<item>/<field>
```

If the file is gone, recreate it from the 1Password item. Never put the key itself in the repo.

**If the slug changes after uploading,** rename the folder with the script, never in the Media Library (that would break the images). It's a dry run unless you add `--apply`, and it rewrites the post's references. Update the manifest's IDs by hand afterwards.

```bash
op run --env-file <secrets file> -- ruby scripts/cloudinary_rename_folder.rb OLD_SLUG NEW_SLUG --apply
```

## 4. Shortcodes

Copy these into the post body.

**A photo** (click to enlarge). `caption` is optional and doubles as alt text; pass `alt` for a photo with no caption.

```markdown
{{< figure src="OFReport/2027-03-15-spring-update/team-photo" caption="The team in Lviv" >}}
```

**A callout:** bold, centered text between two thick rules. With `pdf`, it adds a "Download PDF" link to the newsletter file; newsletter editions put one near the top, usually empty.

```markdown
{{< callout pdf="OFR-Mar-Apr-2027.pdf" >}}
{{< /callout >}}

{{< callout >}}
Watch the videos from our trip!

[UGO 2026](https://euroteamoutreach.org/ugo/2026)
{{< /callout >}}
```

**A button.** Centered by default. Add `outline=true` for the secondary style, `external=true` to open in a new tab, `align="left"` to left-align.

```markdown
{{< button href="https://ugoproject.org/" text="Visit ugoproject.org" external=true >}}
```

## 5. Newsletter editions

A newsletter edition is a post plus its PDF. Do these before merging, so the PDF is online by the time the post goes live.

1. **Export a web PDF** from Affinity (about 2 MB rather than 9 MB for print). Check that its QR codes still scan.
2. **Upload that one file** to the `content.ofreport.com` S3 bucket with the `personal` AWS profile, from the bucket's local mirror at `~/Sites/content.ofreport.com` (the PDF goes in its `ofr/` folder first):

   ```bash
   cd ~/Sites/content.ofreport.com
   aws s3 cp ofr/OFR-Mar-Apr-2027.pdf s3://content.ofreport.com/ofr/ --profile personal --acl public-read
   ```

   Don't use the mirror README's `aws s3 sync … --delete`: it would upload stray local files and delete anything that exists only in the bucket.

3. **Check it's served:** `curl -sI https://d21yo20tm8bmc2.cloudfront.net/ofr/OFR-Mar-Apr-2027.pdf` should return `200`.
4. **Add it to `data/archives.json`**, at the top of its year:

   ```json
   {
     "title": "Spring Update",
     "issue": "Mar/Apr 2027",
     "file": "OFR-Mar-Apr-2027.pdf",
     "date": "2027-03-15"
   }
   ```

   `date` must be the post's date. Production hides the entry until then, so the PDF appears in the archive with the post, not before it. Only posts trigger a scheduled build, so a later `date` here would keep the PDF hidden until some other build happens.

5. Set the post's `pdf` field and its `callout pdf=` to the same file name.

## 6. Preview

- **Locally:** `hugo server -D` shows drafts and future-dated posts.
- **Deploy preview:** every PR gets one. It shows future-dated posts (`--buildFuture`) and archive entries but **not drafts**, so set `draft: false` before relying on it.

## 7. How publishing works

Open a PR with `draft: false`, let CI pass, look over the deploy preview, and squash-merge. What happens next depends only on the post's date.

Production builds leave out posts dated after the build, so a post appears only when a production build runs on or after its date.

### Dated today or earlier

Merging deploys `main` to Netlify, and that deploy publishes the post. Nothing else to do.

Dates count from midnight **UTC**. Just after midnight in Ukraine it is still the previous day in UTC, so a post dated "today" there waits for the first scheduled run after midnight UTC instead (below).

### Dated in the future

Merge it and you are done. On its date it goes live by itself:

1. **Merging switches the schedule on.** `.github/workflows/arm-scheduled-publish.yml` runs on every push to `main` that touches `content/blog/`. If a non-draft post is dated after today, it enables the Scheduled Publish workflow.
2. **Scheduled Publish checks every four hours** (00:23, 04:23, 08:23, 12:23, 16:23, 20:23 UTC). `scripts/posts-due.sh` looks for a post that is not a draft, is dated today or earlier, and is missing from the production sitemap. Only then does it call a Netlify build hook (repo secret `NETLIFY_BUILD_HOOK`) to rebuild production. Otherwise nothing builds.
3. **The first run on the post's date publishes it,** normally the 00:23 UTC run (early morning in Ukraine, the evening before in Central time). That is well before Mailchimp's 9:00 Central check, so the email goes out the same day. The same build releases a newsletter's archive entry.
4. **The schedule switches itself off.** The next run finds the post live and nothing else scheduled, and disables Scheduled Publish. Between scheduled posts it makes no runs at all.

Because the check looks at the live sitemap rather than the calendar, each post builds once, and a late or skipped GitHub run is caught up by the next one. If a build fails, the post is still missing, the schedule stays on, and the next run tries again.

Several future posts at once work the same way: the schedule stays on until the last one is live.

**Whether the schedule is on lives in GitHub, not in the repo.** Check it with:

```bash
gh workflow list --all   # "Scheduled Publish  active" or "disabled_manually"
```

Off is the normal state when nothing is scheduled.

## 8. The email

Mailchimp's RSS campaign reads `https://ofreport.com/feed.xml` once a day at **9:00 Central** and emails any post newer than its last send: the cover, `description`, and a "Read more" link. Each post is emailed once.

The campaign's RSS Items block must use `*|RSSITEM:CONTENT_FULL|*` in the HTML version and `*|RSSITEM:CONTENT_TEXT|*` in the plain-text version. Mailchimp's default, `*|RSSITEM:CONTENT|*`, silently drops the cover. Check this if the campaign is ever rebuilt.

## 9. Check it worked

After the post's date (and the 9:00 Central check, for the email):

- The post loads at `https://ofreport.com/blog/<slug>/` and shows on `/blog/`.
- It is in `https://ofreport.com/sitemap.xml` and `/feed.xml`.
- For a newsletter, the PDF is listed on `/archives/` and its download link works.
- The email went out (Mailchimp → Campaigns).

**If a future-dated post didn't appear:**

1. Is it `draft: false`, with a date-only `date` that matches the file name?
2. Is the schedule on (`gh workflow list --all`)? Did a recent Scheduled Publish run fail? Look in the repo's Actions tab.
3. Run the check by hand. GitHub won't run a turned-off workflow, so enable it first:

   ```bash
   gh workflow enable "Scheduled Publish" && gh workflow run "Scheduled Publish"
   ```

   If a post is due it builds; if nothing is due or scheduled, the run switches the schedule back off. Safe at any time.

4. To see what the check sees, run the script locally: `scripts/posts-due.sh` (due and missing from the live sitemap) or `scripts/posts-due.sh --scheduled` (dated after today). Set `TODAY=YYYY-MM-DD` to try another date.

**If a newsletter PDF is missing from the archive** but the post is live, check that its `archives.json` `date` matches the post's date. A later date stays hidden until the next production build after it.
