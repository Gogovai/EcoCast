// ============================================================================
// EcoCast · rss-feed Edge Function
// ----------------------------------------------------------------------------
// Public RSS 2.0 + iTunes feed endpoint for podcast distribution. Every show
// gets a permanent feed URL that can be submitted to Apple Podcasts, Spotify
// for Creators, and Google Podcasts:
//
//   GET /functions/v1/rss-feed?show=<PublicId>
//
// The function reads through the ANON client: published podcasts and their
// published episodes are public via RLS, so no service-role key is used and
// no secret reaches the response. verify_jwt = false (see config.toml) so
// directory crawlers can fetch without a Supabase JWT.
//
// Env:
//   PUBLIC_BASE_URL — the public web root used for channel <link> and episode
//   page URLs (defaults to https://ecocast.vercel.app).
// ============================================================================

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
const anonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';

const anon = createClient(supabaseUrl, anonKey, { auth: { persistSession: false } });

const publicBaseUrl = (Deno.env.get('PUBLIC_BASE_URL') ?? 'https://ecocast.vercel.app').replace(/\/+$/, '');

// ── Helpers ────────
function xmlEscape(s: string): string {
  return s
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

function cdata(s: string): string {
  return '<![CDATA[' + s.replace(/\]\]>/g, ']]]]><![CDATA[>') + ']]>';
}

/// Intervals come back as "01:30:00" (Postgres) or "PT1H30M" (ISO 8601) →
/// return H:MM:SS for <itunes:duration>.
function durationToHms(raw: string | null | undefined): string {
  if (!raw) return '';
  if (/^PT/i.test(raw)) {
    const h = /(\d+)H/.exec(raw)?.[1] ?? '0';
    const m = /(\d+)M/.exec(raw)?.[1] ?? '0';
    const s = /(\d+)S/.exec(raw)?.[1] ?? '0';
    const total = Number(h) * 3600 + Number(m) * 60 + Number(s);
    if (total <= 0) return '0:00';
    const hh = Math.floor(total / 3600);
    const mm = Math.floor((total % 3600) / 60);
    const ss = total % 60;
    return hh > 0
      ? `${hh}:${String(mm).padStart(2, '0')}:${String(ss).padStart(2, '0')}`
      : `${mm}:${String(ss).padStart(2, '0')}`;
  }
  // Plain "HH:MM:SS" from Postgres interval.
  if (/^\d+:\d{2}:\d{2}$/.test(raw)) return raw;
  if (/^\d+:\d{2}$/.test(raw)) return raw;
  return raw;
}

function rfc822(d: string | null | undefined): string {
  if (!d) return '';
  const date = new Date(d);
  if (Number.isNaN(date.getTime())) return '';
  return date.toUTCString().replace('GMT', '+0000');
}

Deno.serve(async (req) => {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    return new Response('Method not allowed', { status: 405, headers: { Allow: 'GET, HEAD' } });
  }
  const url = new URL(req.url);
  const showParam = url.searchParams.get('show')?.trim() ?? '';

  if (!showParam) {
    return new Response(
      'Missing ?show=<podcast public id>. Try /functions/v1/rss-feed?show=1',
      { status: 400, headers: { 'Content-Type': 'text/plain' } },
    );
  }

  // Reject malformed IDs instead of turning "1abc" into podcast 1.
  if (!/^[0-9]+$/.test(showParam) || !Number.isSafeInteger(Number(showParam)) || Number(showParam) <= 0) {
    return new Response('Invalid podcast public id', { status: 400, headers: { 'Content-Type': 'text/plain' } });
  }
  const publicId = Number(showParam);

  // Resolve the show (published only).
  const { data: showRow, error: showError } = await anon
    .from('podcasts')
    .select(
      '"Id","PublicId","Title","Subtitle","Description","Author",' +
        '"Language","Country","Category","IsExplicit","CoverImageUrl",' +
        '"Copyright","Tags","Keywords","PublishedAt","UpdatedAt"',
    )
    .eq('PublicId', publicId)
    .eq('Status', 'published')
    .eq('IsPublic', true)
    .maybeSingle();
  const show = showRow as unknown as Record<string, unknown> | null;

  if (showError) {
    console.error('RSS podcast query failed', showError.code);
    return new Response('Feed temporarily unavailable', { status: 503, headers: { 'Cache-Control': 'no-store' } });
  }
  if (!show) {
    return new Response('Podcast not found or not published', { status: 404 });
  }

  const {
    data: episodes,
    error: episodesError,
  } = await anon
    .from('episodes')
    .select(
      '"PublicId","Title","Description","AudioUrl","Duration","PublishedAt",' +
        '"IsExplicit","Guid","Tags","EpisodeNumber","SeasonNumber"',
    )
    .eq('PodcastId', show['Id'])
    .eq('Status', 'published')
    .eq('IsPublished', true)
    // Premium episodes stay behind the paywall — never in the public feed.
    .eq('IsPremium', false)
    .not('AudioUrl', 'is', null)
    .order('PublishedAt', { ascending: false })
    .limit(500);

  if (episodesError) {
    console.error('RSS episode query failed', episodesError.code);
    return new Response('Feed temporarily unavailable', { status: 503, headers: { 'Cache-Control': 'no-store' } });
  }

  const showId = show['PublicId'] as number;
  const showUrl = `${publicBaseUrl}/podcast/${showId}`;
  const title = (show['Title'] as string) ?? 'Untitled';
  const description = (show['Description'] as string) ?? '';
  // Owner contact fields are private; RSS is an anonymous public endpoint.
  // Apple Podcasts no longer recommends the <itunes:owner> contact tag.
  const author = (show['Author'] as string) ?? '';
  // The UI stores display names ('English'); RSS needs an RFC 5646 code.
  const LANGUAGE_CODES: Record<string, string> = {
    English: 'en', Spanish: 'es', French: 'fr', German: 'de', Portuguese: 'pt',
    Italian: 'it', Dutch: 'nl', Japanese: 'ja', Korean: 'ko', Chinese: 'zh',
    Arabic: 'ar', Hindi: 'hi', Russian: 'ru', Turkish: 'tr', Swahili: 'sw',
    Yoruba: 'yo', Hausa: 'ha', Igbo: 'ig', Zulu: 'zu', Afrikans: 'af',
  };
  const language = LANGUAGE_CODES[(show['Language'] as string) ?? ''] ?? 'en';
  const category = (show['Category'] as string) ?? 'Podcast';
  const explicit = (show['IsExplicit'] as boolean) ? 'yes' : 'no';
  const cover = (show['CoverImageUrl'] as string) ?? '';
  const copyright = (show['Copyright'] as string) ?? '';
  const keywords = ((show['Keywords'] as string[]) ?? []).join(',');
  const tags = ((show['Tags'] as string[]) ?? []).join(',');
  const lastBuild = rfc822((show['UpdatedAt'] ?? show['PublishedAt']) as string | null);

  const items = ((episodes as any[]) ?? [])
    .map((ep) => {
      const epId = ep['PublicId'] as number;
      const epTitle = (ep['Title'] as string) ?? '';
      const epDesc = (ep['Description'] as string) ?? '';
      const epUrl = (ep['AudioUrl'] as string) ?? '';
      const audioUrl = xmlEscape(epUrl);
      const guid = (ep['Guid'] as string) ?? epUrl;
      const pubDate = rfc822(ep['PublishedAt'] as string | null);
      const duration = durationToHms(ep['Duration'] as string | null);
      const epExplicit = (ep['IsExplicit'] as boolean) ? 'yes' : 'no';
      const epTags = ((ep['Tags'] as string[]) ?? []).join(',');

      return `    <item>
      <title>${xmlEscape(epTitle)}</title>
      <description>${cdata(epDesc)}</description>
      <link>${publicBaseUrl}/episode/${epId}</link>
      <guid isPermaLink="${guid === epUrl ? 'true' : 'false'}">${xmlEscape(guid)}</guid>
      <pubDate>${pubDate}</pubDate>
      <enclosure url="${audioUrl}" type="audio/mpeg" length="0"/>
      ${duration ? `<itunes:duration>${xmlEscape(duration)}</itunes:duration>` : ''}
      <itunes:explicit>${epExplicit}</itunes:explicit>
      ${epTags ? `<itunes:keywords>${xmlEscape(epTags)}</itunes:keywords>` : ''}
    </item>`;
    })
    .join('\n');

  const xml = `<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd" xmlns:content="http://purl.org/rss/1.0/modules/content/">
  <channel>
    <title>${xmlEscape(title)}</title>
    <link>${showUrl}</link>
    <description>${cdata(description)}</description>
    <language>${xmlEscape(language)}</language>
    <lastBuildDate>${lastBuild}</lastBuildDate>
    <generator>EcoCast RSS</generator>
    ${author ? `<itunes:author>${xmlEscape(author)}</itunes:author>` : ''}
    ${keywords ? `<itunes:keywords>${xmlEscape(keywords)}</itunes:keywords>` : ''}
    ${copyright ? `<copyright>${xmlEscape(copyright)}</copyright>` : ''}
    <itunes:explicit>${explicit}</itunes:explicit>
    <itunes:category text="${xmlEscape(category)}"/>
    ${cover ? `<itunes:image href="${xmlEscape(cover)}"/>` : ''}

    <itunes:subtitle>${xmlEscape((show['Subtitle'] as string) ?? '')}</itunes:subtitle>
${items}
  </channel>
</rss>`;

  return new Response(req.method === 'HEAD' ? null : xml, {
    status: 200,
    headers: {
      'Content-Type': 'application/rss+xml; charset=UTF-8',
      'Cache-Control': 'public, max-age=600',
    },
  });
});
