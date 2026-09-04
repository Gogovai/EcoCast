# Podcast Distribution (RSS)

Every published EcoCast show has a permanent RSS 2.0 + iTunes feed that
podcast directories can crawl — the Podbean model.

## Feed URL

```
https://<project-ref>.supabase.co/functions/v1/rss-feed?show=<show-public-id>
```

- `show-public-id` is the show's `PublicId` (from the app URL `/show/<id>` or
  the Studio dashboard).
- The endpoint is unauthenticated (`verify_jwt = false`); it serves only
  **published** shows and **published** episodes with an audio file.
- Public audio URLs (the `audio` bucket is public) make every enclosure
  permanently fetchable — required by Apple, Spotify, and Google.

### Example

```
https://rxhtbajuimtfnjbqhfji.supabase.co/functions/v1/rss-feed?show=1
```

## Submit a show

Before submitting, the show needs, at minimum:

- A cover image (`covers` bucket), ideally 1400×1400–3000×3000 JPEG/PNG.
- Author + owner email set on the show (Podcast upload → *Distribution*
  section).
- At least one published episode with audio.

### 1. Apple Podcasts

1. Go to <https://podcastsconnect.apple.com> and sign in with an Apple ID.
2. **Add a Show** → paste the RSS feed URL → **Add**.
3. Apple validates the feed (takes up to a few hours); the show appears in
   Apple Podcasts once approved.
4. Tips that help approval: valid `<itunes:owner><itunes:email>`, explicit
   flag set correctly, complete show description.

### 2. Spotify

1. Go to <https://podcasters.spotify.com>.
2. **Get Started** → **Submit a podcast** → paste the RSS feed URL.
3. Spotify imports the last 200 episodes automatically and validates the
   feed (minutes to ~2 days).
4. Claim the show to unlock Spotify analytics.

### 3. Google Podcasts / Google Play Music (legacy)

Google Podcasts shut down in 2024; the RSS feed is still consumed by
Google Search ("Listen to this podcast" cards) and Google Assistant.
Previously: <https://podcastsmanager.google.com> — add the feed there.

### 4. Other directories

Pocket Casts, Overcast, Castro, and Podcast Addict all auto-discover shows
from an RSS URL in their "Add by URL" tools. iHeartRadio and Amazon Music
accept feed submissions through their creator portals.

## Configuration

| Env var           | Purpose                                        | Default                    |
| ----------------- | ---------------------------------------------- | -------------------------- |
| `PUBLIC_BASE_URL` | `<link>` and episode-page URLs in the feed     | `https://ecocast.vercel.app` |

Set locally / in the project:

```bash
supabase secrets set PUBLIC_BASE_URL=https://ecocast.vercel.app
```

## Testing a feed

```bash
# Published show 1 (JSON/XML output):
curl "https://rxhtbajuimtfnjbqhfji.supabase.co/functions/v1/rss-feed?show=1" | head -40

# Validate with the W3C feed validator:
# https://validator.w3.org/feed/#validate_by_input (paste the XML)
```

## Incremental notes

- Episodes flip to `published` automatically when scheduled
  (`publish_due_scheduled` RPC + pg_cron, see
  `20260904010000_podcast_hosting.sql`).
- Deleting an episode removes it from the feed; directories re-crawl on
  their own schedule (Apple ~daily, Spotify ~hourly).