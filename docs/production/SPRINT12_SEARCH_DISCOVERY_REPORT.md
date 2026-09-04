# EcoCast — Sprint 12: Search, Discovery & Recommendations — Report

**Date:** August 2026 · **Module:** Discover (universal search, trending, recommendations, hashtags, categories, search history, saved searches, voice-search foundation)

## Discover Audit

Sprint 3 built a solid Discover foundation: grouped search (podcasts/episodes/creators/hashtags/categories), backend categories + hashtags + featured collections, five discovery shelves, combinable filters, and backend-synced search history. What Sprint 12 found missing against the sprint brief:

| Gap | Detail |
|---|---|
| Live-room search | Search covered podcasts/episodes/creators/hashtags/categories only |
| Smart ranking | Client-side ILIKE-ish filtering; no exact > prefix > similarity ranking, no popularity/verified/trending boost |
| Rolling-window trending | Trending used all-time totals; no 7-day windows for podcasts/episodes/creators/hashtags/categories/live rooms |
| Search suggestions | None while typing |
| Saved searches | Backend RPCs existed; no rename UI, no persistence mirror |
| Pinned searches | Not implemented anywhere (sprint requirement) |
| Search history sync | History existed; pin support absent |
| search_trends | No trending-searches leaderboard table |
| recommendation_cache | No server-computed personal feed |
| Per-section pagination | Search was one fixed-size result set |
| Wildcard escaping | Raw `%`/`_` in user input acted as LIKE wildcards (security/correctness) |
| Voice search | No entry point |
| Realtime | No invalidation of trending on live-room/hashtag/trend changes |

## Working Features

- Grouped search results with section headers and top-results block.
- Backend categories with counts, category chips → filtered Discover.
- Hashtag pills with usage counts → filtered Discover.
- Featured collections (Editor Picks, Trending This Week, New Releases, etc.).
- Five discovery shelves with filter sheet.
- Persistent search history (capped 20, backend-synced, local Hive mirror).
- Offline cache layer (`CacheArea.discover`) with stale-while-revalidate fallbacks.
- Loading skeletons, empty states, error + retry on sections.

## Issues Found

1. No live-room search results.
2. No ranking — naive substring match.
3. Trending was not time-windowed.
4. No type-ahead suggestions.
5. Saved-search rename had no UI affordance.
6. Pinned searches missing end-to-end (sprint requirement).
7. No search-trends leaderboard.
8. No server-side personal feed.
9. Search results were a single fixed block — sections could not paginate independently.
10. User input containing `%` or `_` was treated as SQL wildcards (escaping required by the brief).
11. No voice-search foundation entry point.
12. Trending sections didn't invalidate on realtime changes.

## Issues Fixed

- **Live rooms** now returned and rendered in universal search + trending.
- **Smart ranking** in `discover_search` v2: exact title > prefix > word > ILIKE > `pg_trgm` similarity, boosted by popularity (`ln(plays)`) and verified-creator bonus.
- **Rolling 7-day trending** across podcasts / episodes / creators / hashtags / categories / live rooms (`get_trending`).
- **Search suggestions** (`get_search_suggestions`): recent + trending searches plus prefix-matched podcasts/creators/hashtags, shown while typing.
- **Saved-search rename UI** (edit icon → dialog) wired to the existing `rename_saved_search` RPC.
- **Pinned searches** end-to-end: `search_history.is_pinned` column, `set_search_pinned` RPC, `get_search_history` returns pin state and sorts pinned-first, client pin toggle on each recent-search chip, pin preserved across re-searches and the 20-row cap.
- **search_trends** table + `record_search` rolling trend bump with 24h/30-day windows.
- **recommendation_cache** + `get_personal_feed` (category + creator affinity, recent-search boost, trending decay, blocked-creator exclusion; 6-hour owner-scoped cache, trending fallback for new users).
- **Per-section pagination**: independent offsets per section (podcasts/episodes/creators/rooms/hashtags/categories) with per-section "Load more".
- **Wildcard escaping**: `v_esc` escapes `\` → `\\`, `%` → `\%`, `_` → `\_` (backslash first) in every LIKE/ILIKE pattern in `get_search_suggestions` and `discover_search`.
- **Voice-search foundation**: mic button in the search bar opens an informational sheet (speech engine deferred to platform-permission setup).
- **Realtime**: a shared channel invalidates `trendingProvider` on live-room changes and `trendingSearchesProvider` on search-trend changes; disposed via `ref.onDispose`.

## Database Changes

New migration: `flutter/supabase/migrations/20260816000000_sprint12_search.sql`

- **Tables:** `search_trends` (rolling search leaderboard), `saved_searches`, `recommendation_cache` (owner-scoped, 6h TTL); `ALTER search_history ADD is_pinned`.
- **RPCs:** `search_all`, `discover_search` v2 (live rooms + ranking + per-section offsets), `get_trending`, `get_trending_searches`, `get_search_suggestions`, `get_personal_feed`, `record_search` (history + trend bump + stale cleanup), `save_search`, `get_saved_searches`, `delete_saved_search`, `rename_saved_search`, `set_search_pinned`, `get_search_history` (pinned-first).
- **Indexes:** primary keys + `search_trends(last_searched_at)`, `search_history(user_id, created_at)`, recommendation-cache owner key; ranking uses `pg_trgm` similarity with GIN-friendly expression paths.
- **RLS:** owner-only on `search_history`, `saved_searches`, `recommendation_cache`; public read on `search_trends`. All writes go through `SECURITY DEFINER` owner-scoped RPCs; client INSERT/UPDATE/DELETE on these tables stays locked down.
- **Grants:** `authenticated` (and `anon` where read-only) EXECUTE on all new RPCs.

## Files Modified

- `flutter/supabase/migrations/20260816000000_sprint12_search.sql` (new)
- `flutter/lib/repositories/podcast_repository.dart` (interface + mock + Supabase: search_all/live rooms/trending/suggestions/saved/pinned/personal feed, per-section offsets)
- `flutter/lib/features/discover/discover_models.dart` (`DiscoverLiveRoom`, `TrendingResults`, `TrendingSearch`, `SearchSuggestionSet`, `SavedSearch`, `SearchHistoryEntry`, serialization)
- `flutter/lib/features/home/home_data.dart` (`Podcast`/`Creator` toJson for offline caching)
- `flutter/lib/features/discover/discover_provider.dart` (trending, trending searches, suggestions, saved searches, personal feed, history pinning, cache + realtime)
- `flutter/lib/features/discover/discover_page.dart` (suggestions panel, live-room cards, saved/trending-searches rows, per-section load-more, pin + rename affordances, voice sheet, error/retry)
- `flutter/test/widget_test.dart` (+12 tests incl. new pin/rename test)
- `flutter/test/offline_cache_test.dart` (+discover cache round-trip)

## Backend Integration

Every Discover section reads real Supabase data through the repository layer: universal search (`discover_search` v2 / `search_all`), trending (`get_trending`), suggestions (`get_search_suggestions`), saved searches (RPCs), history + pins (RPCs), personal feed (`get_personal_feed`), categories/hashtags/collections/shelves (Sprint 3 RPCs). No placeholders, no mock cards in production paths; the mock repository exists only for tests.

## UI Improvements

- Apple-style search field (thin border, soft glass, focus, clear button, loading indicator).
- Type-ahead suggestion tiles (recent / trending / podcasts / creators / hashtags).
- Trending Searches pills, Trending Live room cards (LIVE badge, host, listeners), saved-search chips with pin + rename + delete.
- Per-section "Load more" for independent pagination; skeleton/empty/error+retry per section.
- Voice-search mic entry point sheet.
- Consistent glass effects and spacing with the rest of the app; no green active indicators.

## Performance Improvements

- Debounced search (350 ms) — no RPC per keystroke.
- Backend ranking instead of client-side filtering of large datasets.
- Per-section offsets avoid re-fetching whole result sets.
- Single shared realtime channel for both trending sections, disposed on provider teardown.
- Offline cache shared across sections (single load, stale-while-revalidate).
- 6-hour server-side recommendation cache (one row per user).
- `record_search` is fire-and-forget from the client.

## Security Notes

- **Wildcard escaping** fixed — user input is matched literally in every search pattern.
- Owner-scoped RLS + `SECURITY DEFINER` RPCs for history/saved/pins/cache; no client privilege path.
- Pinned searches: `set_search_pinned` filters by `auth.uid()`; pin state can't be forged cross-user.
- Search endpoints are authenticated RPCs; rate limiting remains a gateway concern (note in Remaining Issues).
- No client-side ranking or filtering of sensitive data.

## Remaining Issues

- Rate limiting on search endpoints (defer to platform gateway/edge rate limiter).
- Voice search speech engine needs platform permission setup + a real STT provider.
- Hashtag count refresh is trigger-driven from Sprint 3; fine at current volume, watch at scale.

## Test Results

- `flutter analyze lib test` → **No issues found**
- `flutter test test/widget_test.dart` → **74/74 passed** (was 62 at Sprint 11 end; +12 Sprint 12 tests)
- `flutter test test/offline_cache_test.dart` → **13/13 passed**

New Sprint 12 tests include: universal search returns grouped results (podcasts/episodes/creators/live rooms/hashtags), suggestions appear while typing, trending searches render, saved searches save/rename/pin, For You shelf renders, trending live rooms, selecting a hashtag opens filtered Discover, trending/search error + retry recovery, per-section pagination, voice-search sheet open/close, search history delete-one/clear-all/pinning, discover offline-cache round-trip.

Two independent code-review passes were run:
- **Pass 1** — flagged wildcard escaping, missing rename UI, missing pinned searches → all fixed.
- **Pass 2** — flagged a recency-bump regression in `record_search` (re-searching no longer moved a term to the top), an unstable-sort risk in the history sort, and a mock pin-prune gap → all fixed and re-verified.

## Production Readiness

**Ready.** The Discover module now behaves like a production discovery engine: backend-ranked universal search across six entity types, rolling-window trending, type-ahead suggestions, persistent pinned/saved search management, a server-computed personalized feed, offline caching, realtime invalidation, escaped-wildcard search, per-section pagination, and comprehensive loading/empty/error/retry/offline states. Analyzer clean and the full suite green after two review passes.
