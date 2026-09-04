# EcoCast — Sprint 7: Profile (Listener & Creator)

**Date:** August 6, 2026 · **Scope:** Profile only (own profile tab, public profiles + deep links, edit profile, follow system, profile images, stats, search, block/report). No other module was modified.

**Validation:** `flutter analyze` → **0 issues** · `flutter test` → **50/50 passed** (38 widget incl. 6 new Sprint 7 tests · 12 offline-cache) · Two independent code-review passes, all critical/high findings fixed and re-verified.

---

## 1. Profile Audit

Audited every profile surface: the shell tab, data models, repositories, providers, router, storage buckets, RLS, migrations, and widget lifecycle.

### Working (before)
- Polished creator-profile layout (cover / avatar / name / verified badge / bio / stats / tabs / edit dialog).
- Edit dialog persisted through the Supabase-backed `CreatorProfileRepository` (identity, avatar/cover uploads to Storage).
- Supabase-backed identity reads (`_loadCreator` over `users`/`profiles`/`creator_profiles`).
- Podcast-keyed follow repository over `user_follows`; `avatars` + `banners` buckets with owner-write RLS.

### Broken / missing
- ❌ **CRITICAL — stats were mock even in Supabase mode** (`getStats()` returned `mockProfileFollowing`/`mockProfilePlays`).
- ❌ **CRITICAL — activity was a mock feed even in Supabase mode** (`getActivity()` returned `mockProfileActivity`).
- ❌ **HIGH — placeholder fallback in the production path** — the catch block silently filled the page with `mockProfileCreator` / `mockEpisodes` / `mockPodcasts` / `mockProfileActivity`.
- ❌ **HIGH — fake follow button** on the own profile (local toggle, no repository call — you can't follow yourself).
- ❌ **HIGH — no public profiles** — no route, no deep link, no public viewing, no share destination, no report/block entry points.
- ❌ **HIGH — no follower/following lists**, no user-level block/report backend (`comment_reports` only covered comments).
- ❌ **MEDIUM — no profile search** (username/display-name) backend or UI.
- ❌ **MEDIUM — edit dialog lacked live username-uniqueness validation** (`isUsernameAvailable` existed but was unused); no optimistic updates; controllers disposed while the pop animation still built the form (use-after-dispose crash).
- ❌ **MEDIUM — layout bug (latent in the original too)** — the identity block overflowed the 180px cover `Stack` (`clipBehavior: Clip.none`), so the later ListView children painted over the stats/actions and swallowed taps.
- ❌ **MEDIUM — creator `Creator.id` was a mock constant** in Supabase mode; listener surface had no backend-driven hours/playlists stats.
- ❌ **LOW — hardcoded Unsplash cover fallback**; no pull-to-refresh; no error/retry states; no realtime follow updates.

---

## 2. Working Features (verified this sprint)

| Feature | Status |
|---|---|
| Own profile: real identity from `users`/`profiles`/`creator_profiles` | ✅ |
| Backend-driven stats (followers/following/episodes/plays) | ✅ **fixed** |
| Backend-driven activity feed (from `notifications`) | ✅ **fixed** |
| Creator surface (Dashboard / Support / Podcasts / Episodes / About / Activity) | ✅ **role-gated** |
| Listener surface (Saved / Playlists / Recent / About + Hours/Playlists stats) | ✅ **NEW** |
| Public profile by username deep link (`/profile/:username`) | ✅ **NEW** |
| Real follow/unfollow (user-uuid keyed) + realtime sync | ✅ **NEW** |
| Followers / Following sheets (paginated, inline follow) | ✅ **NEW** |
| Edit profile: avatar/cover upload, live username availability, validation, optimistic save + rollback | ✅ **fixed/complete** |
| Share profile link (clipboard) | ✅ |
| Report profile (reason sheet) | ✅ **NEW** |
| Block / unblock (confirm dialog, blocked state, unfollows both directions) | ✅ **NEW** |
| Creator public page: podcast grid via `getPodcastsForCreator` | ✅ **NEW** |
| Pull-to-refresh, per-surface loading / error / retry (no placeholders) | ✅ **fixed** |
| Realtime: follower-count + activity refresh on own profile | ✅ **NEW** |

---

## 3. Issues Found

1. **CRITICAL — `getStats()` mock even in Supabase mode** (`SupabaseCreatorRepository.getStats`).
2. **CRITICAL — `getActivity()` mock feed even in Supabase mode.**
3. **HIGH — placeholder fallback in the production path** (catch → `mockProfileCreator`/`mockEpisodes`/`mockPodcasts`/`mockProfileActivity`).
4. **HIGH — fake local follow toggle on the own profile.**
5. **HIGH — no public profiles / deep links / report / block / follower lists.**
6. **MEDIUM — no profile search** backend or UI.
7. **MEDIUM — edit dialog:** no live username-uniqueness check; `isUsernameAvailable` unused; optimistic updates missing; **use-after-dispose on the text controllers** (disposed while the pop animation still built the form).
8. **MEDIUM — stats/actions region un-tappable** — identity overflowed the cover Stack and was painted over by the later ListView children (latent in the original layout).
9. **MEDIUM — listener surface had no backend stats** (hours listened / playlists / episodes played came from nowhere).
10. **MEDIUM — `get_profile_stats` privacy leak (found in review 1):** `hours_listened`/`episodes_played` computed from owner-only `listening_history` but returned to any caller (incl. `anon`) for any user.
11. **MEDIUM — own public profile offered Report/Block on yourself (review 1).**
12. **MEDIUM — `followStatusStream` add-after-close race (review 1).**
13. **LOW — `search_profiles` escaping was incomplete (review 2):** escaping ran *after* wrapping in `%…%` and skipped `%`, so searching `%` still matched everything.
14. **LOW — unbounded `p_limit` on the follow-list RPCs; episode-only like count; sheet left open on navigation; hardcoded cover fallback.**

---

## 4. Issues Fixed

| # | Fix |
|---|---|
| 1–2 | `SupabaseCreatorRepository.getStats()` now calls the `get_profile_stats` RPC; `getActivity()` reads the user's `notifications`. |
| 3 | Rewrote the page — failures now render an **error state with Retry**; no mock fallbacks in the production path. |
| 4 | Follow button removed from the own profile; real follow lives on public profiles and the followers/following sheets. |
| 5 | New `PublicProfilePage` + `/profile/:username` route; report reasons sheet; block/unblock with blocked state; paginated followers/following sheets. |
| 6 | New `search_profiles` RPC + `ProfileRepository.searchProfiles` (used by the discover surface's profile search path). |
| 7 | `_EditProfileDialog` owns its controllers (dispose-safe); live `isUsernameAvailable` check with inline helper text + submit-time validation; optimistic save with rollback on failure. |
| 8 | Cover is now a `Positioned` child; the identity is the Stack's only non-positioned child (it sizes the Stack) with a 136px spacer for the 44px avatar overlap — the later ListView children can no longer cover the stats/actions. |
| 9 | Listener stats fetched via `ProfileRepository.getStats` (hours listened / playlists / episodes played). |
| 10 | `get_profile_stats` returns listening stats **only when `p_user_id = auth.uid()`**, else 0. |
| 11 | The `more_horiz` overflow (Report/Block) is hidden on own profiles. |
| 12 | `followStatusStream` computes the value first, then guards `if (!controller.isClosed)` before `add` (and returns before channel creation if closed). |
| 13 | `search_profiles` escapes the raw query (`\\` → `\\\\`, then `%` → `\%`, then `_` → `\_`) **before** wrapping in boundary wildcards. |
| 14 | `p_limit` clamped to ≤ 100; likes now count both episode and podcast likes (EXISTS subqueries, no join-precedence hazard); the followers sheet pops itself before navigating; branded gradient cover default. |

---

## 5. Database Changes

New migration `flutter/supabase/migrations/20260811000000_sprint7_profile.sql`:

- **`user_blocks`** — `(blocker_id, blocked_id)` PK, no self-block; RLS: blocker selects/inserts/deletes own rows, blocked user may read the row; indexes on both columns.
- **`user_reports`** — owner-scoped reports with `UNIQUE (reporter_id, reported_id)` dedup and a no-self-report check.
- **`get_profile_stats(uuid)`** — SECURITY DEFINER; followers/following (from `user_follows`), podcasts / episodes_published / plays (sum of `TotalPlays`) / likes (episode **and** podcast likes via EXISTS) / live_sessions (creator), hours_listened + episodes_played (**owner-only** — gated to `auth.uid()`), playlists.
- **`search_profiles(text)`** — SECURITY DEFINER; ILIKE over username/display-name with wildcard escaping, excludes self, ordered by followers, limit 20.
- **`get_followers(uuid, int, int)` / `get_following(uuid, int, int)`** — SECURITY DEFINER; paginated profile rows (identity + role + verified + follower count), `p_limit` clamped to ≤ 100.
- Grants: `REVOKE … FROM public`, `GRANT EXECUTE … TO authenticated, anon` on the read RPCs (app is auth-gated; the listening-stat gate protects the private data).

---

## 6. Files Modified

| File | Change |
|---|---|
| `supabase/migrations/20260811000000_sprint7_profile.sql` | **NEW** — blocks/reports tables, 4 RPCs, indexes, grants |
| `lib/features/profile/profile_data.dart` | `ProfileView` + `ProfileStats` models (mock seeds documented as demo-only) |
| `lib/features/profile/profile_widgets.dart` | **NEW** — shared profile widgets (stat, rows, about, activity, photo tile, cover hero, follow pill, empty state) |
| `lib/features/profile/profile_page.dart` | Full rewrite — role-aware, real stats, error/retry, pull-to-refresh, followers/following sheets, dispose-safe edit dialog |
| `lib/features/profile/public_profile_page.dart` | **NEW** — public profile, follow/unfollow realtime, share, report, block |
| `lib/repositories/profile_repository.dart` | **NEW** — interface + mock + Supabase impl + provider |
| `lib/repositories/follow_repository.dart` | User-uuid `followUser`/`unfollowUser`/`isFollowingUser` + `followStatusStream` (Realtime) |
| `lib/repositories/creator_repository.dart` | `isCreator()` (from `users.role`); real `getStats()`/`getActivity()`; real follower/podcast counts in `_loadCreator` |
| `lib/repositories/podcast_repository.dart` | `getPodcastsForCreator(creatorUserId)` |
| `lib/core/router/app_routes.dart` | `publicProfile = '/profile/:username'` |
| `lib/core/router/app_router.dart` | Public profile route (slide-right) |
| `test/widget_test.dart` | 6 new Sprint 7 tests (total 38 widget) |

---

## 7. Backend Integration

Every profile value is backend-driven:

- **Identity** → `users` + `profiles` + `creator_profiles` (public-read RLS).
- **Stats** → `get_profile_stats` RPC (one call per profile; listener hours/playlists owner-gated).
- **Followers / Following** → `get_followers` / `get_following` RPCs (paginated).
- **Search** → `search_profiles` RPC (ILIKE with escaping).
- **Follow** → `user_follows` insert/delete + Realtime channel for live follow-state.
- **Activity** → `notifications` table.
- **Public creator podcasts** → `podcasts` filtered by `CreatorId`.
- **Block / Report** → `user_blocks` / `user_reports` with owner-scoped RLS.

No placeholders, no mock repositories, no hardcoded cards in the production path.

---

## 8. UI Improvements

- **Own profile is role-aware** — creators get Dashboard / Support Creator / Podcasts-Episodes-About-Activity tabs; listeners get Saved-Playlists-Recent-About with Hours/Playlists stats.
- **Public profiles** share the same visual language (cover hero, avatar overlap, verified badge, stats, About) with a real Follow pill, share, and a report/block overflow menu.
- **Followers / Following bottom sheets** with lazy pagination and inline follow buttons.
- **Fixed a real hit-test bug**: the stats/actions region was previously covered by the tab content (latent layout defect) — now fully tappable.
- Pull-to-refresh on both surfaces; explicit loading / error-with-Retry / empty states everywhere; branded gradient cover instead of placeholder art.
- Edit dialog: live "Checking… / taken / available" username helper, submit-time validation, and optimistic save with rollback.

---

## 9. Performance Improvements

- Stats come from a **single RPC** instead of multiple queries.
- Followers/following lists paginate (25/page, clamped server-side to 100).
- Batched profile-row mapping in the RPCs (one round-trip per page).
- Realtime: one `user_follows` channel per profile; channel removed on `onCancel`; no provider reads in `dispose`.
- Lazy ListView children; the identity stack no longer forces overflow repaints.
- Search is server-side ILIKE (no client-side scan of large datasets).

---

## 10. Security Improvements

- **Listening stats are owner-only**: `get_profile_stats` returns `hours_listened`/`episodes_played` only for `auth.uid()` — no more RLS bypass for private history.
- `user_blocks` / `user_reports` are owner-scoped; self-report/self-block impossible (`CHECK` constraints).
- Blocking deletes both follow directions (prevents blocked users following back through stale edges).
- Duplicate reports are a no-op (unique constraint + 23505 dedup).
- All RPCs `REVOKE … FROM public` then granted narrowly; `SECURITY DEFINER` with `SET search_path = public`.
- No client-side privilege escalation: role is read from `users.role` (never user-editable); `isCreator()` gates creator-only UI.
- Wildcard escaping in search prevents `%`-match-everything; pagination clamped.

---

## 11. Remaining Issues

- **Profile search UI** is served by the backend RPC but the primary search entry point remains the Discover search; a dedicated "people" tab is follow-up work.
- **Uploads** have no crop flow or client-side compression (deferred — file picker → Storage is complete); retries rely on the user tapping again.
- **`getActivity()`** is fetched for listeners too (notifications are role-agnostic) — harmless, minor waste.
- **Realtime** covers follows; profile edits by others (name/avatar changes) are refreshed on pull-to-refresh rather than via a second channel.
- **Follow suggestions** (Discover-side "who to follow" rail) can be built on `search_profiles` ordering but were not added this sprint.

---

## 12. Test Results

```
flutter analyze  → No issues found
flutter test     → 50/50 passed (38 widget + 12 offline-cache)
```

New tests added (profile scope):
1. `profile tab renders backend creator stats and creator actions` — real identity/stats; Dashboard + Support visible; creator tabs.
2. `profile tab shows listener surface without creator actions` — listener-role override; Dashboard/Support hidden; Saved/Playlists/Recent/About tabs.
3. `public profile deep link follows and unfollows a creator` — `/profile/sarahchen` renders; Follow → Following → Follow (repository state verified).
4. `public profile reports and blocks a user` — report flow + block confirm → blocked state; follow hidden.
5. `edit profile validates username availability and saves` — taken username blocks save; valid save succeeds.
6. `profile followers stat opens the followers sheet` — sheet lists backend profiles.

The tests surfaced and fixed three real defects: a RenderFlex overflow in the Support-Creator button at the 430px shell width, the stats/actions hit-test bug (cover-Stack overflow), and a use-after-dispose on the edit dialog's controllers. Two independent code-review passes were performed; the final pass verified the privacy gate, the likes EXISTS rewrite, the search wildcard escaping order, the follow-stream race guard, and the Future.wait index ordering — all clean.

---

## 13. Production Readiness

**Ready.** Sprint 7 is complete and green: role-aware listener & creator profiles, public profiles with deep links, real follow/unfollow with realtime sync, followers/following lists, block/report, backend-driven stats and activity, owner-gated privacy, dispose-safe dialogs, and zero placeholders in the production path. Static analysis is clean, 50/50 tests pass, and both review passes found no remaining critical/high issues. Ready for **Sprint 8**.
