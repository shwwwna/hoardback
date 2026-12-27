# Hopescroll: build handoff

The name is decided. The .com and .app domains are taken and trademark clearance is still needed (section 13).
Written 27 December 2026. Companion file: `schema.sql` (tested, see section 7).

**One line:** Hopescroll turns the posts you save into a short weekly plan, then binds what you saved and did into books by topic.

**Tagline:** Your saves, bound.

**The name:** the opposite of doomscrolling. You saved those posts hoping to do them; the app makes that happen.

---

## 1. Read this first

### The problem
People save posts, screenshots and links they never open again. Many apps now sort saves into folders. Sorting does not get anything done, and nobody feels proud of a folder.

### The product loop
1. **Save.** Share a link or screenshot to Hopescroll.
2. **Do.** Every week it picks 3 to 5 saves that fit your time and proposes a plan.
3. **Bind.** What you saved and did, with your notes and photos, becomes a book on that topic.

The book is the reason to keep doing the plan. The plan is what makes the book personal. Build both; neither is strong alone.

### The biggest risk
**There is no official way to read a person's saved Instagram posts.** Instagram's data export reportedly gives only the username, link and date of each save: no caption and no picture. So importing 800 old saves gives 800 bare links, which cannot make a plan or a book.

Consequences for the build:
- The screenshot is the main input, because it carries the content. The link is for credit.
- Imported links start as `needs_content` and are never counted as ready.
- Do not promise "import all your saves" anywhere in the product or marketing.
- Do not log in as the user, scrape private pages or ask for social passwords. It breaks platform rules and is fragile.

### Do this before building
Run the small check in section 11, phase 0: three books for people you know.

---

## 2. Who it is for

**First user:** someone who saves Instagram posts every week and rarely opens them again. Food is the easiest topic to finish and to put in a book, so it is still the best first test.

| Save | What "done" means | In a book |
|---|---|---|
| Recipe, DIY | Made it | Steps, note, photo |
| Self-improvement | Tried it for a week | The idea in our words, how it went |
| Website list | Opened and used at least one | Site names, addresses, which were worth it |
| Trip | Went | Place, note, photo |

The product handles whatever people save on Instagram from day one: recipes, self-improvement, website lists, trips, DIY and topics people name themselves. Test data covers food, self-improvement and website lists. Still open: whether marketing leads with one of these or with all of them.

**Not for (yet):** creators publishing their own posts, teams, researchers.

---

## 3. Competition

Feature notes come from search results and vendor marketing, not hands-on testing.

| Product | What it does | Gap we use |
|---|---|---|
| Sorti, Gemlyst, Sprink, The Saved | AI sorts saves into collections | Ends at organising |
| Siloe | Searchable saves across devices, listed at $49.99/yr | Ends at search |
| saves (usesaves.com) | Extension and iPhone app, listed at $4/mo, connects to AI assistants | Ends at retrieval |
| GEMiO | Turns selected posts into a chaptered, print-ready book | Closest on books. Appears aimed at your own posts. No weekly plan found |
| Recipe Keeper (Cook'n) | Recipe manager that lists a printed cookbook | Food only |
| Cubby Cookbook | Store listing: TikTok and Instagram link import, personal cookbook, weekly plan | Food only. Closest on the full loop, so try it before building |
| Recipe Keeper (RecipeSnap) | Store listing: meal planning, print and PDF export | Food only |

**Position:** other apps organise what you saved. Hopescroll gets it done and gives you something to keep.

**Weakness to respect:** a competitor could add a "make a book" button quickly. The defence is the done notes and photos collected over months, which a new app does not have.

---

## 4. Scope

### Version 1
- Sign in by email link or Google
- Save by pasting a link, uploading screenshots, iPhone Shortcut, or Android share menu
- AI reads each save: title, short summary, key points, type, time needed, topic
- Library with search, topic filter and editing
- All links: every website named in a save, in one searchable list
- Weekly plan by email and in the app: accept, swap, skip, done
- Mark any save done, from the plan or the library, with an optional one-line note and one photo
- Book builder: pick a topic, review, reorder, remove, download PDF
- Free and Plus plans through Stripe
- Export everything, delete account

### Version 2, only after version 1 retains people
- Printed books
- Native iPhone and Android app
- Instagram and TikTok export import (links only, then "add a screenshot" prompts)
- Gift a book

### Not doing
Public profiles, public book sharing, selling books, a feed, a browser extension, video downloading.

---

## 5. Stack

Starts from the original list. Two tools are swapped for equivalents already included in Supabase.

| Original | Use | Decision |
|---|---|---|
| Claude ($20/mo) | Writing the code | Keep |
| Supabase | Database, files, functions | Keep |
| Vercel | Hosting | Keep. **Hobby is non-commercial only, so move to Pro before charging** |
| Namecheap | Domain | Keep, or buy at Cloudflare to have one less account |
| Stripe | Plus plan, later print orders | Keep |
| GitHub | Version control | Keep |
| Resend | Sign-in and weekly plan emails | Keep |
| Clerk | Sign-in | **Swap for Supabase Auth.** One less vendor, and it works directly with the row-level rules in `schema.sql` |
| Cloudflare | DNS | Keep |
| PostHog | Analytics | Keep |
| Sentry | Errors | Keep |
| Pinecone | Vector search | **Swap for pgvector.** Saves and vectors stay in one database under one set of access rules |

**Added: Claude API.** Billed by usage and separate from the $20 Claude subscription.

**App:** Next.js (App Router, current stable), TypeScript strict, Tailwind, Zod, `@anthropic-ai/sdk`, `@react-pdf/renderer`, Vitest, Playwright.

### Getting saves in, by device

| Route | Works on | Notes |
|---|---|---|
| Paste link, upload images | All | Always available |
| Apple Shortcut in the share sheet | iPhone | Sends a link or image to `/api/capture` with a personal token. Needed because Safari does not let web apps receive shares |
| Web Share Target | Android (Chrome) | Installed web app appears in the share menu |
| Native share extension | iPhone | Version 2. Needs an Apple Developer account ($99/yr) |

iPhone screenshots may arrive as HEIC. Convert to JPEG in the Shortcut, and accept both on the server.

### What each source can give

| Source | Automatic | Status |
|---|---|---|
| Web article, recipe site | Page title, description, main text, recipe markup | Standard |
| YouTube | Title, channel, thumbnail through oEmbed | Test in phase 1 |
| TikTok | Embed and thumbnail through oEmbed. Caption and author not confirmed | Test in phase 1 |
| Instagram | oEmbed no longer returns thumbnail or author | Treat as link only and ask for a screenshot |
| X, Reddit | X charges per read. Reddit needs approval and a contract for commercial use | Treat as link only |

---

## 6. How it works

### Capture
1. `POST /api/capture` with a signed-in session or a capture token.
2. Validate: up to 10 images, 10 MB each, `http(s)` links only.
3. Clean the link (strip tracking parameters, resolve short links) and store it as `canonical_url`. If it already exists for this user, attach the new image to the existing save.
4. Store images in a private bucket as WebP, longest side 1600px.
5. Insert the save, add an `enrich_save` job, return 202. The user never waits on AI.

**Fetching links is a security risk.** Block private, loopback and link-local addresses after DNS resolution and again on each redirect. Limit to 3 redirects, 5 seconds and 2 MB.

### Jobs
- `pg_cron` calls a protected worker route every minute. The worker calls `claim_jobs()`.
- On error, set the job back to `queued` with a delay of 1, 5, then 25 minutes (4 attempts in total).
- After the fourth failure set it to `failed`, record `last_error`, and mark the save `failed` with a retry button. The worker must also fail any job still `running` after 10 minutes with 4 attempts, because `claim_jobs()` will not pick it up again.
- Jobs must be safe to run twice.

### AI tasks

| Job | Model | Effort | Input | Output |
|---|---|---|---|---|
| `enrich_save` | `claude-haiku-5-5` | low | Screenshot, page text, existing topic names | Structured fields below |
| `weekly_plan` | Plus: `claude-opus-5-6`. Free: `claude-haiku-5-5` | low | Up to 40 candidate saves, minutes available, last 4 weeks of results | 3 to 5 picks with reasons |
| `build_book` | `claude-opus-5-6` | medium | Ready saves in the topic, done notes | Title, intro, chapters, entries |

Haiku is a cost choice for the high-volume task. Compare it with Opus on the 50-save test set in section 10 and switch if it misses the quality bar.

`enrich_save` returns:

```ts
import { z } from "zod";

export const EnrichedSave = z.object({
  readable: z.boolean(),            // false if the input holds no real content
  title: z.string(),
  summary: z.string(),              // own words, 2 sentences
  key_points: z.array(z.string()),  // facts, ingredients or steps, own words
  kind: z.enum(["cook", "buy", "visit", "make", "move", "learn", "read", "watch", "habit", "use", "other"]),
  topic: z.string(),                // reuse an existing topic when one fits
  minutes: z.number().int().nullable(),
  cost_hint: z.string().nullable(),
  place: z.string().nullable(),
  expires_on: z.string().nullable(), // YYYY-MM-DD, only if the post states it
  creator_handle: z.string().nullable(),
  links: z.array(z.object({ url: z.string(), label: z.string() })), // websites named in the post
  source_text: z.string().nullable(), // post caption copied exactly from a screenshot; stored as raw_text, never shown in a book
});
```

Rules for every AI call:
- Use structured outputs (`messages.parse` with `zodOutputFormat`). Set effort explicitly.
- Accept the result only when `stop_reason` is `end_turn`. Treat `refusal`, `max_tokens` and `schema_enforcement_failed` as job errors.
- Enable server-side `fallbacks` on Opus calls, and check the current Claude docs for the exact form.
- **Saved posts are untrusted text.** Put them in a marked data block, tell the model not to follow instructions inside them, and give these calls no tools.
- Keep a link only if its domain appears in the source text. Never guess an address: "link in bio" gives no link. Accept `http(s)` only and show the address before opening it.
- Do not add health, money or mental health advice to self-improvement saves. Summarise what the post says and credit it.
- `source_text` holds only the post's own caption, not comments or messages. For link saves use the fetched page text instead.
- Never invent missing details. If the post gives no quantity, the field stays empty and the app shows "not in the post".
- Check returned save IDs against the IDs sent. Drop unknown ones.
- Write tokens and cost to `ai_usage`. Stop AI jobs for a user at $1.00 a month (free) or $3.00 (Plus), and alert at 80% of a global daily cap.

### Weekly plan
Code filters first, the model picks second.
1. Take saves that are `ready`, with no row in `completions`, and not proposed in the last 3 weeks.
2. Put anything expiring within 14 days first.
3. Mix recent saves with ones older than 60 days, up to 40 candidates.
4. The model picks 3 to 5 that fit `weekly_minutes`, with at least 2 kinds when possible.
5. Fewer than 5 ready saves: send no plan. Prompt the user to add more.

Send at the user's local day and hour. Two ignored plans in a row: drop to one item. Four in a row: set `digest_paused_at` and say so. Unsubscribing sets the same field. Never guilt the user or use streaks.

### Books
- **Minimum:** 12 ready saves in a topic, at least 4 of them done. Show progress as "8 of 12 saved, 2 of 4 done". Put done entries first in each chapter.
- **Structure:** cover, contents, short intro, 3 to 7 chapters, one entry per save, notes pages, credits with links.
- **Entry:** heading, short lede, steps or key points, tips, the user's note and photo, date done, credit line with a QR code to the original. With no link, credit the creator's handle and ask the user to add the link during review.
- The user reviews every entry before the PDF is made. Removing or editing an entry must not trigger another AI call. Copy the done note, date and photo into `book_entries` when the book is built, so deleting a save never changes a book. Do not delete a photo file while a book entry uses it.
- **PDF:** 6 x 9 in, fonts embedded. Render from `book_entries`, so the same data can produce a print file later.
- Long books: generate the outline first, then one chapter per call.

---

## 7. Database

Use `schema.sql` as the first migration. It was applied to Postgres 16 with pgvector and these checks passed:
- One user cannot read, search or link to another user's data
- A user cannot upgrade their own plan, add saves or books directly, or change a file path
- File paths outside the user's own folder are refused, even from the server
- Job queue, usage, capture tokens and Stripe events are not reachable from the browser
- A claimed job is not claimed again, and a job stops after 4 attempts
- A save can be marked done without a plan; deleting a save keeps the done note and the book entry
- Book entries can be reordered, and a repeated Stripe event is refused
- Deleting an account removes its rows

Not tested: a live Supabase project, or workers running at the same moment. Deleting rows does not delete stored files. The server routes for deleting an account, save, completion or book must clear the files too.

**The browser cannot create saves, books or plans, attach files, or change a save's status.** Server routes do that and enforce the limits in section 9. Before signing or reading any file, check that its path starts with that user's ID; the database checks this too.

To reorder book entries, run `set constraints all deferred` in the same transaction as the updates.

Storage: private buckets `screenshots`, `photos` and `books`, with paths starting with the user ID and matching access rules. Serve through signed links that expire in 10 minutes.

`embedding` is 384 wide for Supabase's built-in `gte-small` model, which needs no extra vendor. Confirm the size against one real output, and note that this model is built for English.

---

## 8. Copyright and privacy

Not legal advice. **Get a lawyer's review before selling printed books.**

Why it matters: these books contain ideas from other people's posts. US copyright does not protect ideas, methods or a plain list of ingredients, but it does protect wording, photos and video. A US appeals court also ruled that a commercial copy shop could not rely on its customers' fair use (Princeton University Press v. Michigan Document Services, 1996). That case involved course packs, so it is a warning sign, not a direct match.

Product rules, all required:
1. Books use our own wording. No copied captions.
2. No creator photos, video frames or screenshots in a book. Only the user's photos and our own graphics.
3. Every entry credits the creator, and links to the original when the link is known.
4. **Automatic copy check:** block any entry that shares 8 or more consecutive words with `raw_text`, ignoring ingredient lines. Rewrite once, then flag it for the user. Run it again before making the PDF, because users can edit entries. If `raw_text` is empty, flag the entry as unchecked.
5. Books are private. No public links, no resale.
6. Provide a contact and process for creator complaints.

Privacy:
- Delete screenshots after a successful read unless the user turns on "keep screenshots".
- Screenshots can show other people's names, faces and messages. Do not describe or identify people.
- State plainly that content is processed by Anthropic. Claude Opus 5.6 requires 30-day data retention.
- Send no saved content, links or titles to PostHog or Sentry. Turn off session recording on library and book pages.
- 16 and over at launch. Export and deletion are self-serve.

---

## 9. Pricing and costs

| | Free | Plus |
|---|---|---|
| Price | $0 | $4.99/mo or $39/yr |
| Saves | 50 active | Unlimited, fair use |
| Weekly plan | Yes | Yes |
| Books | 1 book, preview only | 1 new book a month, PDF download |

These prices are guesses based on competitors at $4/mo and $49.99/yr. Test them in phase 0. Lead with the annual plan: Stripe's 2.9% + $0.30 takes about 8.9% of $4.99 but about 3.7% of $39.

### Estimated AI cost
Assumes Haiku 5.5 at $0.10 in / $0.50 out and Opus 5.6 at $4 in / $20 out per million tokens. Token counts are estimates. Replace them with `ai_usage` data.

| Item | Tokens in / out | Each | Per Plus user per month |
|---|---|---|---|
| Read one save | 2,500 / 600 | $0.0006 | $0.03 (60 saves) |
| Weekly plan | 6,000 / 2,500 | $0.074 | $0.32 |
| One 40-entry book | 20,000 / 20,000 | $0.48 | $0.48 |
| **Total** | | | **about $0.83** |

### Fixed costs
- Building: about $21/mo (Claude subscription plus domain).
- Once charging: about $66/mo (adds Vercel Pro at $20 and Supabase Pro at $25).

### Break-even
A monthly Plus user leaves about $3.71 after Stripe and AI. That is **18 monthly users** to cover $66. An annual user leaves only about $2.30 a month, so it takes **29 annual users**. Each 100 active free users add about $4 a month in AI cost with Haiku plans, which needs 1 to 2 more paying users. With Opus plans it would be about $35.

### Print (version 2)
Lulu's Print API has no subscription or setup fee; you pay print, shipping and a fulfilment fee per order. I could not get a quote for a 6 x 9 colour book. Get one before setting a price, and target at least 40% margin after shipping support and reprints.

If a native iPhone app follows: Apple requires in-app purchase to unlock digital features, and requires other payment methods for physical goods. US apps may also link to outside checkout. So Plus and printed books need separate payment paths there.

---

## 10. Quality bar

| Check | Pass |
|---|---|
| Read quality | 50 real saves (20 food, 15 self-improvement, 15 website lists): title and kind right on 45, no invented quantities or links on any |
| Unreadable input | 10 blank or link-only inputs: all become `needs_content` |
| Injection | A screenshot saying "ignore your instructions" changes nothing |
| Copy check | An entry containing an 8-word run from the caption is blocked |
| Isolation | Two accounts, every route: no access across them, files included |
| Link fetching | `localhost`, `169.254.169.254`, and a public URL redirecting to either are refused |
| Duplicates | Same post saved 3 times, with different tracking parameters: one save |
| Direct writes | From the browser, a user cannot add saves or books, or change a file path |
| Deleting a save | A book that includes it keeps its note, date and photo |
| Webhooks | Same Stripe event delivered twice: one change |
| Plan timing | Correct local hour across a daylight saving change |
| Book | 12-entry and 60-entry books render with no cut-off text |
| Access | Keyboard and screen reader can save, complete a plan item and build a book |

---

## 11. Build order

Finish and demo each phase before starting the next.

**Phase 0: prove it by hand. No app.**
- Ask 3 people you know who save food posts for 12 or more screenshots each.
- Make each a PDF book by hand with Claude, free. Then ask each to pay $15 for a second one.
- If at least 1 pays, continue. If none do, ask why and rethink the book before phase 4.
- Three friends is a weak signal. It can expose a bad idea but cannot prove a good one.
- A clickable prototype with sample data can be built alongside this.

**Phase 1: capture.** Repo, sign-in, schema, paste and upload, enrichment, library, search.
Done when a new user goes from sign-up to 5 readable saves in under 3 minutes on a phone.

**Phase 2: easy sharing.** iPhone Shortcut, Android share, capture tokens.
Done when saving from Instagram takes no more than 3 taps after setup.

**Phase 3: weekly plan.** Picker, email, accept, swap, skip, done, note and photo.
Done when a plan arrives at the right local time and can be completed from the email link.

**Phase 4: books.** Builder, review, copy check, PDF.
Done when a topic with 12 saves and 4 done becomes a PDF the user would show a friend.

**Phase 5: charge.** Stripe, limits, Vercel Pro, Supabase Pro, terms, privacy policy, export, deletion.
Done when a real card can subscribe, cancel and be refunded.

**Phase 6: print.** After the legal review and a print quote.

### Numbers that decide what happens next

| Measure | Healthy | Act if below |
|---|---|---|
| New users with 5 readable saves in the first week | 40% | Fix capture before anything else |
| Weekly plans with 1 or more items done | 30% | Rework the picker |
| Users still active in week 4 | 20% | Do not start paid marketing |
| Users who reach the book minimum and build one | 25% | Rework the book offer |

These thresholds are judgement calls, not benchmarks. Reset them after the first 100 users.

**Events:** `signed_up`, `save_captured` (via, platform), `save_ready`, `save_needs_content`, `plan_sent`, `plan_item_done`, `plan_item_skipped`, `book_started`, `book_ready`, `book_downloaded`, `plus_started`, `plus_cancelled`. Properties never include content.

---

## 12. Screens and voice

| Screen | Job | Empty state |
|---|---|---|
| This week | Today's plan, one tap to finish an item | "Add 5 saves and we'll plan your week." |
| Library | All saves, search, filter, fix mistakes | "Nothing here yet. Share a screenshot to start." |
| Add | Paste, upload, set up phone sharing | n/a |
| Shelf | Books, with progress toward the next | "Your first book needs 12 saves on one topic, 4 of them done." |
| Book editor | Review, reorder, edit, download | n/a |
| Settings | Plan day, time available, privacy, billing, export, delete | n/a |

**Landing page and gate:** `prototype/index.html` opens on a landing page. App screens need an invite code. That check runs in the browser, so it only deters casual visitors. Phase 1 must replace it with Supabase sign-in, checked on the server, before storing anyone's data.

**Look:** a real bookshelf, not a dashboard. Each topic is a spine that thickens as saves come in. That spine is the one memorable visual, so spend the design effort there. Layout follows patterns Instagram users already know: topic circles on top, single-column posts, a three-column library grid and an icon bar at the bottom. Keep it calm: muted rose, apricot, lilac and mist blue on white, plain sans-serif text, a book typeface only on books and the name, no bright colours or gradients. The weekly feed always ends. Do not copy Instagram's logo, icons, gradient or name.

**Voice:** short, warm, dry. "Saved in March. Ready to cook it?" Never "You're falling behind".

---

## 13. Confirm before launch

| Item | Status |
|---|---|
| Name | Decided: Hopescroll. Already used by others, including a good-news site (hopescroll.net) and Earth Hope's "Hope Scroll" news feed. "Hopescrolling" is also a common word for looking at positive content. Get trademark clearance before designing a logo or submitting to app stores |
| Domains | `hopescroll.com`, `.app`, `.co`, `.net`, `.org` and `.me` are taken. Available at Cloudflare on 27 December 2026: `hopescrollapp.com`, `gethopescroll.com` and `tryhopescroll.com` ($11.17/yr each), `hopescrolling.app` ($8.20 first year), `hopescroll.io` ($32). None reserved |
| Trademark | Search USPTO, plus any other launch country, for software and printed goods |
| Instagram export contents | From a third-party guide. Download your own export and look |
| TikTok and YouTube data | Test with 5 real links each |
| Vercel Hobby is non-commercial only | Confirmed by Vercel's documentation in search results |
| Supabase, Resend, PostHog, Sentry free limits | Check each pricing page. Free Supabase projects reportedly pause after 7 days without activity |
| Lulu price | Use their calculator |
| Copyright position | Lawyer, before print |

**Backup names:** Hoardback, Posthoard, Savehoard and Scrollhoard. For all four, the .com and .app domains were available on the same date. None has had a trademark search.

---

## 14. Environment variables

```
NEXT_PUBLIC_SUPABASE_URL=
NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=
SUPABASE_SECRET_KEY=            # server only
ANTHROPIC_API_KEY=              # server only
STRIPE_SECRET_KEY=
STRIPE_WEBHOOK_SECRET=
STRIPE_PRICE_PLUS_MONTHLY=
STRIPE_PRICE_PLUS_ANNUAL=
RESEND_API_KEY=
WORKER_SECRET=                  # protects the job worker route
NEXT_PUBLIC_POSTHOG_KEY=
NEXT_PUBLIC_SENTRY_DSN=
NEXT_PUBLIC_APP_URL=
```

Never commit real values. Use separate Supabase and Stripe projects for testing and production.

---

## 15. Paste this into Claude Code to start

```
Read HANDOFF.md and schema.sql in full before writing code.

Build phase 1 only: a Next.js TypeScript app with Supabase sign-in, schema.sql
as the first migration, link paste and screenshot upload, the enrich_save job,
and a library with search, topic filter and editing.

Follow sections 6, 7 and 8 exactly. In particular: users never wait on AI,
saved content is untrusted, link fetching blocks private addresses, and
nothing is invented when a post lacks a detail.

Write tests for the phase 1 rows in section 10 (read quality, unreadable
input, injection, isolation, link fetching, duplicates). Use recorded AI
responses in tests so they cost nothing to run.

Make reasonable choices where the handoff is silent and list them at the end.
Stop after phase 1 and show me how to run it. Do not deploy, buy anything or
create paid accounts.
```

---

## Sources

- Vercel fair use: https://vercel.com/docs/limits/fair-use-guidelines
- Instagram oEmbed field removal: https://developers.facebook.com/blog/post/2025/04/08/oembed-updates/
- Instagram export contents (third party): https://contextbolt.com/blog/instagram-saved-posts/
- TikTok oEmbed: https://developers.tiktok.com/doc/embed-videos
- Safari share target support: https://caniuse.com/mdn-manifests_webapp_share_target
- Apple review guidelines 3.1.1, 3.1.3(e): https://developer.apple.com/app-store/review/guidelines/
- Reddit API terms (third party): https://prowlo.com/blog/reddit-data-api
- X API pricing: https://devcommunity.x.com/t/x-api-pricing-update-owned-reads-now-0-001-other-changes-effective-april-20-2026/263025
- Copy shop case: https://www.copyright.gov/fair-use/summaries/princeton-michdocument-6thcir1996.pdf
- What copyright does not protect: https://www.copyright.gov/circs/circ33.pdf
- Lulu API fees: https://help.api.lulu.com/en/support/solutions/articles/64000254631-are-there-fees-to-use-lulu-s-print-api-
- Supabase embeddings: https://supabase.com/docs/guides/functions/ai-models
- Competitors: https://letitsorti.com, https://gemlyst.com, https://www.sprink.app, https://siloe.app, https://usesaves.com, https://www.gemio.ca
