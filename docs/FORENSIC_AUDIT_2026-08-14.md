# EcoCast — Forensic Codebase Audit

**Auditor:** Codebuff · **Date:** August 14, 2026 · **Environment:** Windows, Flutter 3.44.6 / Dart 3.12.2
**Validation run (read-only):** `flutter analyze` → **No issues found** (95.5s) · `flutter test` → **52/52 passed** (~70s)

> ⚠️ **AUDIT ONLY** — no source files, migrations, dependencies, or tests were modified, created, or deleted.

---

## 1. Current State

| Question | Answer |
|---|---|
| **A. Branch** | **There is no git repository.** `find . -maxdepth 3 -name .git` returns nothing. No commits, no history, no diffs. The entire codebase is unversioned. |
| **B. Most recent meaningful implementation** | The active five-tab UI in `lib/screens/*` (zinc/purple "EcoCast web" design) plus the full Supabase backend in `supabase/migrations/` (38 migrations, through `20260825000000_sync_pricing_region.sql`). |
| **C. Unfinished changes** | No VCS to detect; forensic evidence shows a half-migrated state: 13 dead legacy feature pages, two design systems, two live-room implementations, two migration directories. |
| **D. Generated/build bloat** | Yes. `build/`, `.dart_tool/`, `android/.gradle`, `backend/EcoCast.API/bin` (Debug + Release .NET artifacts), plus **87 debug artifacts in the repo root** — `ui*.xml` Android UI dumps (~40 files), `sc.png`, `shot_current.png`, `threaddump.txt`, `*.ps1` token-extraction scripts, `session_export.json`, `.mint_session.js`, `.rt_session.json`, `web/seed_rt.html`, `web/seed_plain.html`. |
| **E. Partially-applied agent changes** | Yes — Sprint 11/12 features exist in repositories + SQL but the *active* screens don't use them (§3, §5, §6). `recordSearch` is called **nowhere**. |
| **F. Conflicting implementations** | Yes — two `LiveRoomScreen`s, two themes, `lib/features/*_page.dart` vs `lib/screens/*_screen.dart` for every tab, and `database/supabase/migrations/` (2 legacy) vs `supabase/migrations/` (38 authoritative). |

---

## 2. Architecture Map (Actual)

**Entry:** `lib/main.dart` → `EcocastApp` (`lib/app.dart`). Router: `lib/core/router/app_router.dart` (GoRouter). **Auth:** `lib/repositories/authentication_repository.dart` + `lib/screens/auth_screen.dart` (email + Google + Apple OAuth). Supabase client: `lib/core/config/supabase_config.dart` (hard-coded real anon key, project `rxhtbajuimtfnjbqhfji`).

### Two parallel UI generations coexist

| | ACTIVE UI | LEGACY (mostly dead) |
|---|---|---|
| Screens | `lib/screens/*.dart` (10,693 LOC, all 17 wired into the router) | `lib/features/*/...page.dart` — 13 pages **imported by nothing** (home_page, discover_page, live_page, library_page, notifications_page, profile_page, public_profile_page, player_page, podcast_page, settings_page, auth_page, login_page, app_lock_screen) |
| Theme | `lib/theme/app_theme.dart` — zinc + **purple** `#A855F7` | `lib/core/theme/*` — gold accent `#FFB300`, "Audiomack visual language" (used by live Admin/Creator pages + live-room *widgets* like `comment_input_widget.dart`, `gift_sheet.dart`) |
| Shared widgets | `lib/widgets/common.dart`, `mini_player.dart`, `bottom_nav_bar.dart` | `lib/core/widgets/*` (glass_container, floating_nav, apple_search_field, sheet_chrome…) — dead except via legacy pages |

### Live architecture per feature

- **Player:** `lib/features/player/player_provider.dart` (Notifier) → `EcoCastAudioEngine` (`audio_engine.dart`, just_audio + audio_service) with simulated-transport fallback. Real. Queue, resume, sleep timer, shuffle/repeat, position persistence via `recordPlay`/`savePosition`.
- **Home:** `lib/screens/home_screen.dart` → `lib/features/home/home_provider.dart` → `podcast_repository.dart` + offline cache (`home_cache.dart`). Real backend, realtime, pagination.
- **Discover:** `lib/screens/discover_screen.dart` → *direct* repository calls; **`discover_provider.dart` (Sprint 12 engine) is dead code.**
- **Live:** `lib/screens/live_discovery_screen.dart` → `live_room_list_provider.dart` (realtime, paginated) + `live_host_provider.dart`. Room: `lib/screens/live_room_screen.dart` → `live_reaction_provider`, `gift_provider`, `comment_provider`, `live_voice_service` (LiveKit). A **second, dead `LiveRoomScreen`** lives at `lib/features/live/live_room_screen.dart` (only its `LiveRoomRouteArgs` class is imported by the live screens).
- **Search:** `lib/screens/search_screen.dart` → `podcast_repository.discoverSearch()` (single call, no history/suggestions).
- **Notifications:** `lib/screens/notifications_screen.dart` → `notification_repository.dart` (Supabase, realtime).
- **Library/Profile/Settings:** `lib/screens/library_screen.dart`, `profile_screen.dart`, `settings_screen.dart` → repositories (playlist, profile, settings) — real data, some fake sections (§11–13).
- **Admin/Creator Studio/Wallet:** legacy `lib/features/admin/*`, `lib/features/creator/*`, `lib/features/wallet/*` — reachable via router, use `core/theme`. Admin gated via `has_admin_permission` (SQL, tier matrix) ✅; **creator routes are NOT role-gated** (§10).
- **Offline:** `lib/repositories/offline_cache_repository.dart` (Hive, 10 `CacheArea`s) — real; sync coordinator **never started** (§18).
- **Backend:** Supabase is the only backend the app talks to. `backend/EcoCast.API` (.NET) and `database/` are **unused legacy** directories; `infrastructure/Dockerfile.api` too.

---

## 3–4. Sprint Claims vs. Actual

Sprint reports live in `docs/production/`; they are **claims**, several contradicted by the code. No reports exist for Sprints 2–5 (migrations `sprint2_home`…`sprint5_room_experience` exist; reports don't).

| Sprint | Claimed (report) | Actually implemented | Evidence | Status |
|---|---|---|---|---|
| 1 Auth | Session, OAuth, reset, 24/24 tests | Real (auth_screen + Supabase OAuth) | `lib/screens/auth_screen.dart:138-141` | ✅ (0 dedicated tests now) |
| 6 Library | History/playlists/downloads, 44/44 tests | Partial: real data, **dead tabs, dead search/filter buttons, static "Archived" block** | `lib/screens/library_screen.dart:86-105` (static `_tabs`, no onTap), `:115` (search button no onTap), `_ArchivedContent` (:445) no interaction | 🟡 |
| 7 Profile | Followers/following/playlists, 50/50 tests | **"Followed Creators" is hard-coded** (Sarah Chen/James Wilson/Priya Nair), Saved Playlists → hard-coded `id '1'` | `lib/screens/profile_screen.dart:430-437`, `:551` | 🔴 fake data in active screen |
| 8 Creator Dashboard | Studio w/ stats, 56/56 tests | Real studio UI (core/theme) but **no role gate on the route** | `lib/features/creator/creator_studio_page.dart` (no isCreator/redirect) | ⚠️ |
| 9 Wallet | Coins/wallet/withdrawals | Real: `get_wallet_snapshot`, `send_gift`, `request_withdrawal` RPCs + Stripe/Paystack edge fns; **gift split math broken** | see §9 | 🔴 |
| 10 Settings | 11 sections, 52/52 tests | Real; **role-gated Creator section works visually** | `lib/screens/settings_screen.dart:196-224` | ✅ UI only |
| 11 Notifications | Trigger generation, search, archive, bulk, badge, push, 74/74 tests | **Backend 100% real** (8 triggers, RPCs, realtime, service-role `notify_user`). **Active UI implements ~40%**: decorative search bar, no archive/bulk/selection/pagination/offline, live deep-links fall back to `mockLiveRooms` | `lib/screens/notifications_screen.dart:178-186,215-221`; backend `20260815000000_sprint11_notifications.sql` | 🟡 UI / ✅ backend |
| 12 Search/Discovery | Ranking, trending windows, suggestions, pinned, personal feed, per-section pagination, wildcard escape, 74/74 tests | **Backend fully real** (`20260816000000_sprint12_search.sql`). **Active UI uses ~10%**: Discover has **hard-coded categories** (`1.2k shows`) and **hard-coded trend chips** (`#AI Ethics`, `#MarketMeltdown`, `#HealthTech`); Search has no suggestions/history/saved/pins; **`recordSearch` is never called** → history always empty | `lib/screens/discover_screen.dart:196-207,290-300`; `lib/screens/search_screen.dart`; grep: `recordSearch` callers = none | 🔴 UI / ✅ backend |
| 13 Admin | Tier matrix, audit logs | Real (`20260817000000_sprint13_admin.sql`, `has_admin_permission`) | verified SQL + `admin_provider.dart` | ✅ |
| UI Polish | Apple-red accent `#FF3B30`, 102/102 tests, SearchOverlay, follow-first live rails | **Contradicted**: current accent is **purple `#A855F7`**; `SearchOverlay` is dead code; test count is 52 not 102; live rails are hard-coded | `lib/theme/app_theme.dart:20`; `lib/widgets/bottom_nav_bar.dart:63`; grep: `SearchOverlay` only in dead pages | 🔴 |

**Test-count reality check:** reports claim 24→44→50→56→74→87→102; the actual suite today is **52 tests** (widget_test 13, offline_cache 13, live_voice 5, home_live_gating 5, wallet_mobile_money 4, live_host_repository 2, responsive_smoke 2, settings_region 2, theme 2).

---

## 5. Notifications Audit

- **DB:** ✅ Complete. `notifications` extended (title/channel/metadata/is_archived/read_at) + indexes; `notification_badges`; 8 generation triggers (follow/comment/episode/live/gift/withdrawal/topup); `notify_user` service-role-only (REVOKE from public, `20260815000000_sprint11_notifications.sql:170-171`); realtime publication (idempotent, `:695`); RPCs: `mark_notification_read`, `mark_all_notifications_read`, `archive_notification`, `restore_notification`, `delete_notification`, `bulk_notification_action`, `search_notifications`, `get_unread_count`, `update_badge`, `register_push_token`, `unregister_push_token`.
- **Repository:** ✅ Full interface + Supabase impl (`lib/repositories/notification_repository.dart`), incl. insert/update/delete realtime.
- **Active UI:** 🟡 `lib/screens/notifications_screen.dart` — filters (5 chips), mark-all-read, realtime reload, day grouping, error/retry. **Missing:** search (bar is a static `Text`, `:215-221`), archive/restore/delete, selection/bulk, pagination, pull-to-refresh, skeleton, offline cache. Live-room deep-link falls back to `mockLiveRooms` (`:178-186`). `_allRead` is a local flag, not server state.
- **Push:** 🔴 **Dead end-to-end.** `registerPushToken`/`unregisterPushToken` exist but **no client code calls them** (no `firebase_messaging` dependency). `push-notify` edge function is real but **nothing invokes it**. No push delivery possible today.
- **Badge:** ✅ `unreadNotificationsProvider` in `home_provider.dart` listens to insert/update/delete + route return.

## 6. Search + Discovery Audit (Sprint 12)

**Backend (SQL) — all present and verified:** `search_all`, `discover_search` v2, `get_trending` (7-day), `get_trending_searches`, `get_search_suggestions`, `get_personal_feed`, `record_search`, `save_search`, `get_saved_searches`, `delete_saved_search`, `rename_saved_search`, `set_search_pinned`, `get_search_history`; tables `search_trends`, `saved_searches`, `recommendation_cache`; wildcard escaping; owner-scoped RLS + SECURITY DEFINER. **`20260816000000_sprint12_search.sql`.**

**Repository (`lib/repositories/podcast_repository.dart`) — all present:** `discoverSearch`, `getTrending`, `getTrendingSearches`, `getSearchSuggestions`, `getSavedSearches`, `getPersonalFeed`, `saveSearch`, `setSearchPinned`, `recordSearch`, history ops (`:1455-1710`).

**Active UI — uses almost none of it:**
- `lib/screens/discover_screen.dart`: **hard-coded** `_categories` (`'1.2k shows'`, `'842 shows'`…) at `:196-207` and `_TrendChip` `#AI Ethics/#MarketMeltdown/#HealthTech` at `:290-300`. Real: `getFeaturedCollections`, `getPopularCreators`, `getTrendingPodcasts`.
- `lib/screens/search_screen.dart`: pre-filled fake query `TextEditingController(text: 'Modern Technology')` (`:28`); tabs All/Podcasts/Creators/Live Rooms/Playlists where **Playlists is a placeholder**; dead "See all" labels; no suggestions, history, saved, pinned, trending searches, voice, or pagination; no `recordSearch` call.

### The three intended behaviors

| Intent | Actual |
|---|---|
| HOME SEARCH — no auto-navigate to Discover; search local then broaden, stay in context | 🟡 Home pill pushes `/search` (`home_screen.dart:57`) — a slide-up overlay **on the Home stack**; back returns Home, no tab switch. **Satisfies "don't navigate to Discover"**. But it is the *same universal search* with no local-first/broader fallback logic. |
| DISCOVER SEARCH — stays in Discover | ✅ Same overlay pattern (`discover_screen.dart:93`). |
| LIVE SEARCH — searches LIVE content from Live context | 🔴 Live pill also pushes the **same universal `/search`** (`live_discovery_screen.dart:96`), showing podcasts/creators alongside rooms — no live scoping despite the "Search live rooms..." hint. |

## 7. Home Audit

`lib/screens/home_screen.dart` — real data throughout: header (greeting + real name/avatar), hero slideshow (auto 5s timer, **properly cancelled in `dispose`**), trending podcasts (paginated via `TrendingNotifier`), Popular Creators (real `getPopularCreators`), Continue Listening (realtime `listening_history`), Live Audio Rooms (realtime + followed-first ordering). Loading/empty/error states present; offline cache in `home_cache.dart`.

Tap behavior:
- Hero slide tap → podcast detail / live room ✅; **hero "Listen Now" → `_playPodcast` → `playEpisode` → navigates to full player** (spec: play keeps you on screen — ❌, see §8).
- Trending card tap → podcast detail ✅.
- Creator card tap → `AppRoutes.publicProfile` with that creator's username ✅ (never own profile).
- Continue-listening row → resume + **pushes full player** (`_resumeEntry`, `:106-112`).
- Live card → room directly ✅.
- Search pill → `/search` ✅ (no tab change).

## 8. Audio Player Audit

Real and well-built: `player_provider.dart` + `audio_engine.dart` (just_audio + audio_service; lockscreen/headset; queue from podcast episodes; resume seek ≥30s; sleep timer; shuffle/repeat/speed; simulated-ticker fallback with proper cancellation; `ref.onDispose` cancels all subs/timers). Position persistence via `savePosition`; `recordPlay` best-effort. Mini player in `MainShell` + `MiniPlayerOverlay` on detail screens.

**Spec violation:** `playEpisode` in `lib/data/ecocast.dart:64-72` does `start()` **then `context.push(AppRoutes.player)`** — every play action (Home hero, Continue Listening, Discover trending episodes, Library resume/downloads, Podcast detail rows at `podcast_details_screen.dart:416`) **navigates to the full player** instead of staying on screen with the mini player appearing. No "play without navigate" path exists. Timer/subscription leaks: none found in the player; hero slideshow timer disposed; live-room channels cleaned up in `dispose`/`onDispose`.

## 9. Live System Audit

**Discovery:** `live_room_list_provider.dart` — real, realtime (debounced), paginated, followed-first via RPC `get_live_rooms` with `viewerId`. **But the UI doesn't expose its search/category APIs** (`setSearch`/`setCategory` never called; tabs All/Following/Trending/Local and category chips in `live_discovery_screen.dart` are **non-interactive**). Featured room "02:45:12" elapsed time is hard-coded (`:337`). "From People You Follow" is **hard-coded fake data with a dead "Join Now" button** (`:700-724`).

**Room:** `lib/screens/live_room_screen.dart` — rich: LiveKit voice (host publish / listener listen / stage approve-reject via `live_stage_provider`), raise hand, share sheet, comments with moderation, reactions, gifts. A **dead** Audiomack `LiveRoomScreen` also exists at `lib/features/live/live_room_screen.dart`.

**Reactions — matches spec:** Heart button (`comment_input_widget.dart` `_HeartHoldButton`): tap = 1 burst (`:244`), hold 280 ms → continuous ~7/s (`Timer.periodic` 150 ms, `:247-252`), release stops (`:255-262`); count updates via `liveReactionProvider.total` in the room header. Backend: `send_live_reaction` RPC + realtime on `live_room_reactions` ✅.

**Comments — matches spec:** send button appears only while typing (AnimatedSwitcher `:199-230`) ✅; multiline TextField → Enter inserts newline, no send-on-enter ✅; realtime via `comment_provider` ✅.

**Gifts — 🔴 FINANCIAL BUG (most important backend finding):**
`send_gift` in `20260804060000_connect_creator_economy.sql:161-252`:
```sql
v_creator_share  := round((v_cost * 0.05) * 0.70, 2);   -- 3.5% of cost
v_platform_share := round((v_cost * 0.05) * 0.30, 2);   -- 1.5% of cost
```
The buyer's full coin cost is deducted from `coins.Balance`, but only **5% of the value** is split (3.5% creator / 1.5% platform). **95% of every gift's value disappears from the economy.** Likely intent: `v_cost * 0.70 / v_cost * 0.30` (or an explicit 5% platform cut *of the creator share*). Wallets, `platform_revenue`, and analytics are all fed from these numbers. Client-side `sendGift` correctly applies `remaining_balance`; balance/catalog come from real DB. Realtime gift stream on `gift_transactions` ✅.

## 10. Creator / Listener / Profile Audit

- **Settings creator section (visual):** ✅ `settings_screen.dart` `_CreatorSection` (`:196-224`) — listener sees only "Become a Creator"; creator sees "Creator Dashboard".
- **Authorization logic:** 🔴 **Gates are UI-only.** Routes `/dashboard`, `/analytics`, `/withdrawal`, `/podcast-upload`, `/episode-upload` have **no role redirect**; `creator_studio_page.dart`, `creator_analytics_page.dart`, `withdrawal_page.dart`, `episode_upload_page.dart`, `podcast_upload_page.dart` contain **zero** `isCreator`/role checks. A listener deep-linking to `/dashboard` gets the Creator Studio surface.
- **`become_creator` RPC** real; `creator_register_page.dart` refreshes the role immediately ✅.
- **Other-creator routing:** ✅ All creator cards route to `/profile/:username` public profile (`home_screen.dart:82`, `discover_screen.dart:435`, `search_screen.dart:95`, `player_screen.dart:190`, `podcast_details_screen.dart:90`, `profile_screen.dart:458`). Own profile is a separate `/profile` route. No instance of routing someone else's card to the current user's profile.

## 11. Library Audit

Real data: Recent Activity (`getHistoryEntries`), Your Playlists (`getMyPlaylists`), Recently Downloaded (`getDownloadedEntries`). Resume works via `playEpisode` (navigates — §8). **Dead UI:** tabs are hard-coded `_tabs` with no tap handler (`library_screen.dart:86-105`); header search + filter buttons have **no onTap** (`:115-117`); "Archived Content" is a static block claiming "Long press an item to move it here" — no long-press exists (`:445-519`); "View History" non-interactive. No download *management* UI anywhere.

## 12. Profile Audit (own profile)

`lib/screens/profile_screen.dart`: header with real user, creator-dashboard card gated on `isCreator` ✅, Followed Creators (**hard-coded**, `:430-437`), Saved Playlists → **hard-coded `playlist id '1'`** (`:551`), Recent Activity, logout. Public profile: `lib/screens/creator_profile_screen.dart` — real `_publicProfileProvider` fetch by username. Profile navigation from all sources routes correctly (§10).

## 13. Settings Audit

`lib/screens/settings_screen.dart`: Account, Playback (speed/autoplay), Downloads & Storage, Notifications (3 toggles), Appearance (text scale), Creator (role-gated ✅), About, Logout. Persisted via `settingsProvider`/`save_settings`. **Only 3 of the ~25 preference columns** the backend `notify_user`/`push-notify` read are configurable from the UI. The settings subpage routes (`/settings/blocked|security|data`) exist but the active settings screen has no entries to them.

## 14. UI / Design System Audit

- Two full systems: `lib/theme/` (zinc/purple, Satoshi/CabinetGrotesk) for all 17 active screens; `lib/core/theme/` (gold `#FFB300`, glass/radius/spacing/typography tokens) for legacy features, Admin, Creator pages, **and some live-room widgets**.
- **The same live room mixes both** — scaffold uses zinc; `comment_input_widget.dart`, `gift_sheet.dart`, `creator_live_control_panel.dart` import `core/theme` (gold accent).
- **Three accent colors in the tree:** purple (active screens), gold (core/theme), red `#FF3B30` (claimed in UI_POLISH_REPORT). None match the report.
- Obsolete/duplicate: `lib/core/widgets/apple_search_field.dart`, `floating_nav.dart`, `app_shell.dart`, `sheet_chrome.dart`, `branch_entrance.dart`, `shell_scope.dart`, `section_entrance.dart`, `horizontal_scroll.dart` — dead or nearly dead. Two mini players. Two `app_theme.dart` files.
- App-name drift: "EchoCast" in `app.dart` title, audio channel, placeholders; project/domain are "EcoCast".

## 15. Navigation Audit

Routes (all in `app_router.dart`): `/splash`, `/login`, `/register`, `/forgot-password`, `/reset-password`, shell at `/` and `/home` (5 tabs), `/profile/:username`, `/podcast/:id`, `/playlist/:id`, `/player`, `/live-room`, `/search`, `/notifications`, `/settings(+/blocked|security|data)`, `/wallet`, `/dashboard`, `/creator-register`, `/creator-verification`, `/podcast-upload`, `/episode-upload`, `/analytics`, `/withdrawal`, `/creator-comments`, `/creator-followers`, `/admin(+/dashboard|users|moderation|financials|broadcast)`.

Issues:
1. **`/home` alias to `/` with different paths** — the badge re-emit logic (`home_provider.dart`) only fires when path is exactly `/home`; `MainShell` is also reachable at `/`, so the badge may not refresh after returning at `/`.
2. **`/live-room` is not deep-linkable** — rooms travel in `extra`; direct links silently get `mockLiveRooms.first`.
3. **`PlayerScreen` never receives its "pushed" podcast/episode** — the router registers `/player` without `extra`, so `player_screen.dart:30-41`'s promise is false; navigation shows whatever is already loaded.
4. `/settings/blocked|security|data` are orphaned from the active settings UI.
5. Play buttons routing to the full player (§8) — wrong destination per spec.

## 16. Supabase Database Audit

- 38 migrations in `supabase/migrations/` (authoritative) + **conflicting legacy set** `database/supabase/migrations/` (2 migrations, Aug 1) + stray `backend/AddCreatorEconomy.sql`.
- **Tables (48):** users, profiles, settings, notifications (+badges), creator_profiles, podcasts, episodes, listening_history, comments (+likes, reports), live_audio_rooms (+members, presence, analytics, speaker_requests, bans), gift_catalog, gift_transactions, coins, creator_wallets, wallet_transactions, platform_revenue, withdrawals, coin_packages, coin_package_prices, coin_purchases, subscriptions, push_tokens, playlists (+items, followers), search_history, saved_searches, search_trends, recommendation_cache, hashtags, categories, featured_collections, user_follows, podcast_follows, blocked_users, user_blocks, user_reports, admin_permissions, audit_logs, admin_banners, platform_announcements, verification_submissions/documents, payout_methods, episode_downloads, bookmarks, likes.
- **RLS:** 58 `ENABLE ROW LEVEL SECURITY` statements; no lowercase-created table lacks RLS.
- **RPCs:** ~120 defined. Every RPC called from Dart exists in SQL (verified by diff). Unused-in-Dart but present: `search_notifications`, `bulk_notification_action`, `get_personal_feed`, `get_search_suggestions`, `get_trending_searches`, `save_search`, `rename_saved_search`, `set_search_pinned`, `record_search`, `register_push_token`, `get_recommendations`, `search_profiles`, etc.
- **SECURITY DEFINER:** 30 migration files. Audited: `send_gift` (auth.uid + balance check — see §9 split bug), `become_creator`, `notify_user` (service-role only), `has_admin_permission` (tier-gated), `ensure_user_profile`. No obvious escalation found.
- **Realtime:** `notifications`, `live_audio_rooms`, `gift_transactions`, `listening_history`, `live_room_reactions` published; idempotent DO blocks used.

## 17. Edge Functions Audit

| Function | Purpose | Auth | Status |
|---|---|---|---|
| `livekit-token` | Mint LiveKit JWT; publish gated on host/co-host/speaker | Client JWT | ✅ Real, correct |
| `stripe-checkout` | Checkout create + webhook credit; regional `coin_package_prices` | JWT + Stripe webhook signature | ✅ Real |
| `mobile-money-checkout` | Paystack MoMo create/status/webhook, exactly-once credit | JWT + Paystack signature | ✅ Real |
| `push-notify` | Preference-filtered push; FCM legacy API; **APNs stubbed** | Service-role bearer | 🟡 Real but **no caller**, APNs incomplete, FCM key unset |

## 18. Offline / Cache Audit

`offline_cache_repository.dart` is well-engineered (Hive boxes per `CacheArea`, TTLs, dirty flags, dispose-safe `_setStatus`). **But:**
- 🔴 `offlineSyncCoordinatorProvider` is **never watched/started** — `start()` never called (only defined, `:669`). Auto-sync on reconnect does not run.
- 🔴 `DefaultNetworkStatus` always reports online; **no connectivity plugin** (`connectivity_plus` not a dependency). `connectivity_service.dart` unused.
- Per-area caches that are *live*: home (stale-while-revalidate). Discover cache is in the dead provider; the **active notifications screen never reads/writes the cache**.
- Dispose hygiene: `ref.mounted` guards on cache writes, `onDispose` cleanups on channels/timers/controllers. No ValueNotifier-after-dispose issues in live paths.

## 19. Security Audit

| Finding | Severity |
|---|---|
| **Live auth session tokens committed to the tree**: `session_export.json` (real access token for `gogovisamuel622@gmail.com`), `web/seed_rt.html` (full Supabase session with a **still-valid refresh token**, exp Aug 14 2026, `realtime.test@echocast.app`), `web/seed_plain.html` | **P0** — anyone with tree access can mint/refresh sessions |
| **Raw SQL against production auth**: `confirm_emails.json`, `verify_users.json`, `set_creator_role.json` (UPDATE auth.users / users.role) | P0 hygiene — admin-equivalent ops stored in tree |
| **Service-token extraction scripts**: `get_supabase_token.ps1`, `extract_supabase_token.ps1`, `debug_supabase_token.ps1` | P1 — facilitate key exfiltration if leaked |
| **Gift economy 95% value loss** (`send_gift` split math) | P1 financial integrity |
| **Creator routes ungated** (listener can open `/dashboard`, `/analytics`, `/withdrawal`) | P1 authorization gap (RLS still protects data) |
| Client INSERT policy dropped for notifications ✅; `notify_user` service-role-only ✅; `send_gift` scoped by auth.uid + balance ✅; RLS on all tables ✅ | OK |

## 20. Test Audit

- **52 tests total, all passing** (widget_test 13, offline_cache 13, live_voice 5, home_live_gating 5, wallet_mobile_money 4, live_host_repository 2, responsive_smoke 2, settings_region 2, theme 2). Analyzer clean.
- Most tests exercise **mock repositories / demo mode** (no Supabase client) — widget rendering + mock logic, not backend integration.

**Missing-test matrix:**

| Area | Coverage |
|---|---|
| Auth | sign-in/up/logout (mock) — no OAuth, no real Supabase, no RLS |
| Search | **none** |
| Notifications | **none** |
| Playback | mini-player show/hide; no engine/position/queue tests |
| Live | room enter (widget), reactions (mock), chat (mock); no host approve flow, no gift |
| Gifts/wallet | mobile-money mock pricing only; **no `send_gift` split test** (would have caught the bug) |
| Creator conversion | 5 gating tests ✅ |
| Profile routing | gating tests; no cross-user public-profile test |
| Offline | cache round-trips + coordinator edge ✅ (13) |
| Realtime | none (mock streams only) |
| Navigation | route guards (2) ✅ |

**Can tests pass while functionality is broken?** Yes — proven: the gift-split bug and the play-button-navigates bug both pass the suite; search/history/suggestions have zero tests.

## 21. Safe Validation Results

- `flutter analyze` → **No issues found** (95.5s).
- `flutter test` → **52/52 passed** (~70s).
- No build attempted (expensive; analyze+test sufficient). No files modified.

## 22. Code-Agent Stalling Evidence

1. **Two full UI generations coexisting** — `lib/screens/*` (purple zinc) vs `lib/features/*page.dart` + `lib/core/*` (gold Audiomack); 13 dead pages; two `LiveRoomScreen`s; two mini players; two themes.
2. **Sprint 12 engine built but never connected** — `discover_provider.dart` (740+ lines: suggestions, saved, pinned, personal feed, realtime) is dead code; the live Discover screen re-implements a thinner, partly **hard-coded** version.
3. **Sprint 11 backend built, UI half-wired** — repository + SQL complete; screen uses a decorative search bar and mock room fallback.
4. **Functions with no callers** — `recordSearch`, `registerPushToken`, `offlineSyncCoordinator.start()`, `getSearchSuggestions/getPersonalFeed/getSavedSearches/getTrendingSearches` (repo only), `SearchOverlay`, `apple_search_field`, `floating_nav`.
5. **Hard-coded fake data in active screens** — Discover categories + counts, Discover trend chips, Live "From People You Follow", Profile "Followed Creators", Search default query "Modern Technology", Playlists placeholder tab, Library "Archived Content" block, live-room `02:45:12` badge.
6. **Reports vs. code divergence** — test counts (102/87/74 claimed vs 52 actual), accent color (red claimed vs gold vs purple), SearchOverlay claimed but dead, "recent searches persist/clear" claimed but absent.
7. **Naming drift** — EchoCast vs EcoCast; two `app_theme.dart`; docs claim "StatefulShellRoute.indexedStack" while code uses a plain `IndexedStack` in `MainShell`.
8. **Placeholder widgets** — `_placeholderPodcast`, `_fallbackGift`, "Curated collections are on the way", "No creators yet", mock-first fallbacks in every repository.
9. **Leftover session/debug artifacts** — 87 files (UI dumps, sessions, token scripts, threaddump) in repo root + `web/` seeds.

## 23. Final Status Scorecard

| Area | Status | Notes |
|---|---|---|
| A. Overall project | 🟡 | Strong backend + core player/room; UI is a half-migrated parallel build with fake sections; unversioned |
| B. Architecture | 🟡 | Dual UI generations, dead pages, orphaned providers |
| C. Backend | 🟢 | Migrations/RPCs/RLS/edge functions real & comprehensive (gift-split math excepted) |
| D. UI | 🟡 | Consistent within active screens; two extra design systems linger; fake sections |
| E. Audio player | 🟢 | Real engine + persistence; play-button navigation violates spec (⚠️ behavior) |
| F. Search/Discovery | 🔴 | Backend great; active UI thin + hard-coded; history never written; Live search unscoped |
| G. Notifications | 🟡 | Backend complete; UI ~40%; push dead end-to-end |
| H. Live | 🟡 | Room/reactions/comments real; discovery sections fake; **gift split broken** |
| I. Creator/Listener | 🟡 | Visual gating ✅; route-level gating missing ❌ |
| J. Profile | 🟡 | Routing correct; followed-creators/playlists hard-coded |
| K. Library | 🟡 | Data real; tabs/filters/archive dead |
| L. Settings | 🟡 | Role-gated creator section ✅; sparse notification prefs vs 25 backend columns |
| M. Offline | 🟡 | Cache engine solid; sync never started; no real connectivity |
| N. Security | 🔴 | **Live session tokens + refresh tokens on disk**; creator routes ungated; gift economy math |
| O. Tests | 🟡 | 52 pass, analyze clean; mostly mock-level; zero coverage for search/notifications/gifts/backend |

## 24. Where EcoCast Is Actually Stuck — Top 10 Blockers

### 1. Gift economy destroys 95% of every transaction — 🔴 P0
- **Files:** `supabase/migrations/20260804060000_connect_creator_economy.sql:198-199`
- **Evidence:** `v_creator_share := round((v_cost * 0.05) * 0.70, 2); v_platform_share := round((v_cost * 0.05) * 0.30, 2)` — only 5% of coin value is distributed.
- **Why:** wallet balances, platform revenue, creator earnings, analytics all derive from these; the economy is fiction until fixed.
- **Depends on:** creator payouts, wallet, admin financials, gifting UX.
- **Next:** fix the split (70/30 of the full cost, or an explicit 5% platform cut off the creator share) + add a `send_gift` SQL test.
- **Priority:** **P0**

### 2. Live session tokens & admin SQL sitting in the project tree — 🔴 P0
- **Files:** `web/seed_rt.html`, `web/seed_plain.html`, `session_export.json`, `confirm_emails.json`, `verify_users.json`, `set_creator_role.json`, `get_supabase_token.ps1`/`extract_supabase_token.ps1`/`debug_supabase_token.ps1`, `.mint_session.js`, `.rt_session.json`
- **Evidence:** `seed_rt.html` embeds a real `access_token` + `refresh_token` (exp 1786688753 — Aug 14 2026) for `realtime.test@echocast.app`.
- **Why:** session/account hijacking if the tree is shared or pushed; production auth rows were modified from JSON "queries".
- **Depends on:** nothing — independent cleanup.
- **Next:** delete the artifacts, rotate the affected tokens/sessions.
- **Priority:** **P0**

### 3. Sprint 12 discovery engine built but disconnected — visible Discover/Search is hard-coded — 🔴 P1
- **Files:** `lib/screens/discover_screen.dart:196-207,290-300`; `lib/screens/search_screen.dart:28`; dead `lib/features/discover/discover_provider.dart`
- **Evidence:** hard-coded categories/counts/trend chips; pre-filled "Modern Technology" query; Playlists placeholder; `recordSearch` has zero callers.
- **Why:** the flagship "discovery" feature the reports claim is not what users see; history/suggestions/saved/pinned/trending searches never activate.
- **Depends on:** repository (done) + SQL (done). Only UI wiring remains.
- **Next:** point Discover/Search screens at `discover_provider.dart`/repository methods; call `recordSearch`; remove hard-coded data.
- **Priority:** **P1**

### 4. No version control — 🔴 P1 (process)
- **Files:** project root (no `.git` anywhere)
- **Evidence:** `git status` → `fatal: not a git repository` at every level.
- **Why:** every sprint report is unverifiable; partial agent changes can't be rolled back.
- **Depends on:** everything.
- **Next:** `git init` + baseline commit (after removing token artifacts).
- **Priority:** **P1**

### 5. Creator routes ungated — listeners can open Studio/Analytics/Withdrawals — 🔴 P1
- **Files:** `lib/core/router/app_router.dart` (`/dashboard`, `/analytics`, `/withdrawal`, `/podcast-upload`, `/episode-upload`); pages contain no role check.
- **Evidence:** grep for `isCreator|role` in those five pages → zero hits.
- **Why:** contradicts the "listeners see no creator management" requirement at the authorization layer; RLS is the only backstop.
- **Depends on:** `authUserProvider` (exists).
- **Next:** router redirect or page-level gate requiring `isCreator`.
- **Priority:** **P1**

### 6. Play buttons navigate to the full player instead of playing in place — 🟡 P1/P2
- **Files:** `lib/data/ecocast.dart:64-72` (`playEpisode`), used by `home_screen.dart`, `discover_screen.dart`, `library_screen.dart`, `podcast_details_screen.dart:416`.
- **Evidence:** helper pushes `AppRoutes.player` after `start()`.
- **Why:** violates the stated EcoCast interaction rule; user is yanked off the feed on every play.
- **Depends on:** `playerProvider` + mini player (both exist).
- **Next:** make `playEpisode` play-only; keep navigation on card taps (or a deliberate `playEpisodeAndOpen`).
- **Priority:** **P1** (P2 if full-player-open-on-play is the intended UX).

### 7. Push notifications dead end-to-end — 🟡 P1/P2
- **Files:** `supabase/functions/push-notify/index.ts`; `lib/repositories/notification_repository.dart`; no `firebase_messaging` dep.
- **Evidence:** no client calls `registerPushToken`; nothing invokes the edge function; APNs stubbed; FCM key unset.
- **Why:** the Sprint 11 push claim is unimplemented on the client; notifications are in-app only.
- **Depends on:** FCM config, edge function invocation path (trigger/webhook).
- **Next:** add FCM plugin + token registration at sign-in; wire an invocation path.
- **Priority:** **P1**

### 8. Live discovery rails are fake/non-interactive — 🟡 P1/P2
- **Files:** `lib/screens/live_discovery_screen.dart:700-724` (hard-coded "From People You Follow", dead Join Now), `:196-228` (non-interactive tabs/chips), `:337` (fake elapsed time).
- **Evidence:** `live_room_list_provider.setSearch/setCategory` exist but are never called by the UI.
- **Why:** the followed-first/trending/category discovery the reports describe isn't reachable.
- **Depends on:** provider (exists) + `followRepository` (exists).
- **Next:** wire tabs/chips to the provider; replace the fake rail with real followed-host rooms.
- **Priority:** **P2**

### 9. Notification Center UI under-uses a complete backend — 🟡 P2
- **Files:** `lib/screens/notifications_screen.dart:178-186,215-221`
- **Evidence:** decorative search bar; no archive/bulk/selection/pagination/offline; live deep-links resolve through `mockLiveRooms`.
- **Why:** backend RPCs (`archive_notification`, `bulk_notification_action`, `search_notifications`) are ready but unused by the UI.
- **Depends on:** repository (done) + SQL (done).
- **Next:** implement search field, swipe-archive, selection/bulk, load-more, and real room resolution for live notifications.
- **Priority:** **P2**

### 10. Offline sync is dormant — 🟡 P2/P3
- **Files:** `lib/repositories/offline_cache_repository.dart:669` (coordinator never started); `DefaultNetworkStatus` always online; no `connectivity_plus`.
- **Evidence:** grep shows the provider is only defined.
- **Why:** "auto-sync on reconnect" and true offline detection don't exist; stale caches persist indefinitely.
- **Depends on:** connectivity plugin.
- **Next:** add connectivity_plus, wire a real network-status source, start the coordinator at app boot.
- **Priority:** **P2**

---

## 25. Audit-Only Confirmation

✅ No source files modified · no migrations changed · no dependencies changed · no files created or deleted (other than this report) · no tests altered · no lint auto-fixes · no git operations (there is no git repo). Every conclusion is backed by the file/line evidence cited. `flutter analyze` and `flutter test` were run read-only and pass.

---

## Recommended Next Coding Agent Task

**ONE task:** *Fix the `send_gift` revenue split in `supabase/migrations/20260804060000_connect_creator_economy.sql` (lines 198–199) so the full gift value is distributed (70/30 creator/platform, or the agreed platform-cut formula), update the `coins`, `creator_wallets`, `platform_revenue`, and `wallet_transactions` flows consistently, and add a unit test for `send_gift`'s math that asserts creator_share + platform_share == expected split with no vanishing value.*

Rationale: it is the only P0 *code* defect; it silently corrupts every wallet/analytics/payout number the creator economy is built on, it can't be discovered by the existing 52 tests (which never exercise `send_gift`), and it blocks honest launch of the wallet feature the sprint reports already claim is complete.
