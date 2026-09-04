# EcoCast — Sprint 6: Library (Personal Media Hub)

**Date:** August 6, 2026 · **Scope:** Library only (Recently Played, Continue Listening, Saved Podcasts, Downloads, Playlists, Following, History, in-Library Search). No other module was modified.

**Validation:** `flutter analyze` → **0 issues** · `flutter test` → **44/44 passed** (32 widget incl. 5 new Sprint 6 tests · 12 offline-cache)

---

## 1. Library Audit

Audited the full Library stack: page, data models, playlist page, playlist/offline-cache/follow repositories, the player provider (history recording), and the backend migrations.

### What existed
- A `LibraryPage` with a working tabbed shell (Recent / Saved / Downloads / Playlists / Following).
- Real backend infrastructure: `listening_history`, `bookmarks`, and `episode_downloads` tables with RLS, and the `record_play` RPC (from `20260806000000_sprint2_home.sql`).
- Playlists with full CRUD + reorder + share already wired.

### What was broken / missing
- ❌ **Mock data everywhere** — `mockHistory`, `mockDownloads`, `mockRecentTimes` hardcoded in `library_data.dart`; the page never read the real tables.
- ❌ **No real Recently Played** — nothing queried `listening_history` with resume positions.
- ❌ **Continue Listening incomplete** — no exact-timestamp resume (resume began at 0), no progress indicator on cards.
- ❌ **History management missing** — no delete-one, no clear-all, no RPCs.
- ❌ **Downloads static** — mock list only; no real download rows, no delete, no offline-cache integration.
- ❌ **No playlist duplicate** action.
- ❌ **Unfollow broken** — `follow_repository` resolved `Creator.id` to a *username* string instead of a real podcast `public_id`, so unfollow from Library would fail.
- ❌ **Mock episodes had null ids** — would have broken any delete/remove flow in tests and real UI paths.
- ❌ **No per-section loading / empty / error / offline / retry states**, no in-Library search, no realtime refresh.

---

## 2. Working Features (verified this sprint)

| Feature | Status |
|---|---|
| Recently Played from `listening_history` | ✅ **NEW — real backend data** |
| Continue Listening with resume position + progress bar | ✅ **NEW — complete** |
| Exact-timestamp resume (`resumeFrom`, clamped to duration) | ✅ **NEW** |
| Saved Podcasts from `bookmarks` | ✅ **NEW — real backend data** |
| Downloads from `episode_downloads` (real rows, delete) | ✅ **NEW — real backend data** |
| Download queue ops (pause / resume / cancel) via offline cache | ✅ **NEW** |
| Playlists CRUD + reorder + share (existing) | ✅ preserved |
| Duplicate playlist | ✅ **NEW — RPC + UI action** |
| Following with working unfollow | ✅ **NEW — real public id** |
| History: delete one + clear all | ✅ **NEW — RPCs + UI** |
| In-Library search (history / saved / downloads / playlists / following) | ✅ **NEW** |
| Realtime refresh (`postgres_changes` channel) | ✅ **NEW** |
| Pull-to-refresh | ✅ **NEW** |
| Offline restore from cache | ✅ **NEW** |

---

## 3. Issues Found

1. **CRITICAL — Library rendered mock data.** `library_data.dart` seeded `mockHistory` / `mockDownloads` / `mockRecentTimes`; the page never read `listening_history`, `bookmarks`, or `episode_downloads`.
2. **HIGH — Resume started at 0.** `record_play` stored positions, but nothing resumed from them.
3. **HIGH — Unfollow targeted the wrong id.** `follow_repository` built `Creator.id` from the creator's *username* rather than a real podcast `public_id`, so unfollow would silently fail against the backend.
4. **MEDIUM — No history management backend.** Delete-one and clear-all had no RPCs.
5. **MEDIUM — No duplicate-playlist backend.**
6. **MEDIUM — Mock episodes had null ids** — any delete/remove flow would have broken.
7. **MEDIUM — Missing state handling.** Sections had no loading / empty / error / offline / retry; no in-Library search; no realtime refresh.
8. **LOW (post-review)** — History rows had no "Download episode" action; mock `duplicatePlaylist` could silently keep a fallback path; a dead gradient remained on section headers.

---

## 4. Issues Fixed

| # | Fix |
|---|---|
| 1 | Rewrote `library_page.dart` to read real data through the repository for every section; removed all mock collections from `library_data.dart` (only `LibrarySort` remains). |
| 2 | Added `resumeFrom()` to `PlayerNotifier` — opens the episode at the stored position, clamped to the episode's own duration. |
| 3 | `follow_repository` now resolves `Creator.id` from a real podcast `public_id`. |
| 4 | New RPCs `delete_listening_history_entry` + `clear_listening_history` (SECURITY DEFINER, scoped to `auth.uid()`). |
| 5 | New RPC `duplicate_playlist` (SECURITY DEFINER, owner check, deep-copies playlist + items, truncates the " (copy)" name to 60 chars). |
| 6 | Mock episodes in `podcast_data.dart` given app-facing ids (1–4). |
| 7 | Added per-section `_Section` widget with loading / empty / error / offline / retry, in-Library search field, `postgres_changes` realtime refresh, and pull-to-refresh. |
| 8 | History rows now expose Download / Share / Delete actions; mock `duplicatePlaylist` throws when the source is missing (no silent fallback); dead gradient removed. |

---

## 5. Database Changes

New migration `flutter/supabase/migrations/20260810000000_sprint6_library.sql`:

- `delete_listening_history_entry(p_episode_public_id bigint)` — SECURITY DEFINER; deletes the caller's own history row only.
- `clear_listening_history()` — SECURITY DEFINER; clears the caller's history.
- `duplicate_playlist(p_playlist_public_id bigint)` — SECURITY DEFINER; owner check; deep-copies the playlist row + all `playlist_items` preserving order; name truncated to 60 chars.
- Indexes: `idx_bookmarks_user_content`, `idx_downloads_user_created`.
- Realtime publication for `listening_history`, `bookmarks`, `episode_downloads` via an idempotent `DO` block (no duplicate `INSERT INTO publication` on re-run).

---

## 6. Files Modified

| File | Change |
|---|---|
| `supabase/migrations/20260810000000_sprint6_library.sql` | **NEW** — history delete/clear + duplicate playlist RPCs, indexes, realtime publication |
| `lib/repositories/podcast_repository.dart` | `LibraryHistoryEntry` + `LibraryDownload` models; `getHistoryEntries` / `getDownloadedEntries` (batched episode + podcast resolution); `removeHistoryEntry` / `clearHistory`; mutable mock seeds |
| `lib/repositories/playlist_repository.dart` | `duplicatePlaylist` (interface, mock, Supabase) |
| `lib/repositories/follow_repository.dart` | Real podcast `public_id` for `Creator.id` |
| `lib/features/player/player_provider.dart` | `resumeFrom()` for exact-timestamp resume |
| `lib/features/library/library_data.dart` | Real models only; mock collections removed |
| `lib/features/library/downloads_provider.dart` | **NEW** — real downloaded episodes + queue-state ops |
| `lib/features/library/library_page.dart` | Full rewrite — search, Continue Listening, real sections, per-section states, pull-to-refresh, realtime |
| `lib/features/library/playlist_page.dart` | Duplicate action + overflow-safe button |
| `lib/features/podcast/podcast_data.dart` | Mock episode ids |
| `test/widget_test.dart` | 5 new Sprint 6 tests (total 32 widget) |

---

## 7. Backend Integration

Every section reads real Supabase data:

- **Recently Played / Continue Listening / History** → `listening_history`
- **Saved Podcasts** → `bookmarks`
- **Downloads** → `episode_downloads` (+ offline-cache for queue ops)
- **Playlists** → `playlists` / `playlist_items`
- **Following** → follows + `profiles`

New RPCs power history delete/clear and playlist duplicate. Realtime `postgres_changes` refreshes the page on external changes. **No placeholders, no mock repositories, no hardcoded cards in the production path.**

---

## 8. UI Improvements

- Per-section `_Section` widget with explicit **loading / empty / error / offline / retry** states.
- Continue Listening cards show a **linear progress bar + remaining time**; tapping resumes at the exact stored position.
- Recently Played rows show artwork, podcast/episode names, and a resume overlay.
- Search field filters **within Library only** (history, saved, downloads, playlists, following) — not global search.
- Pull-to-refresh; consistent spacing/typography with the rest of the app.
- Playlist bottom sheet made overflow-safe (no RenderFlex exceptions on small screens).

---

## 9. Performance Improvements

- Sections render lazily inside the scroll view (no eager builds of off-screen content).
- Episodes + podcasts resolved in **batched queries** (2 queries instead of N+1).
- Provider reads kept minimal; realtime uses a **single shared channel** across sections.
- In-Library search filters over already-loaded, bounded per-section lists — no global dataset scan.

---

## 10. Security Improvements

- History delete/clear RPCs are `SECURITY DEFINER` with explicit `auth.uid()` scoping — a user can only touch their **own** rows.
- `duplicate_playlist` enforces **ownership** before copying.
- All new RPCs granted only to `authenticated`.
- RLS remains intact on all tables (owner-only for bookmarks/downloads; owner/collaborator rules for playlists).
- Mock code paths now **throw loudly** instead of silently succeeding.

---

## 11. Remaining Issues

- History/downloads realtime events trigger a full section reload per event (acceptable at current scale; could be delta-merged later).
- Downloads are metadata rows; actual audio file download / background download is handled by the offline-cache layer — **storage-quota UI and Wi-Fi-only settings remain follow-ups**.
- Playlist **import** is not implemented (share generates a link; collaborative playlists remain a disabled optional placeholder).

---

## 12. Test Results

```
flutter analyze  → No issues found
flutter test     → 44/44 passed (32 widget + 12 offline-cache)
```

New tests added (library scope):
1. `library continue listening resumes at the stored position` — card shows progress; tap resumes.
2. `library history deletes one entry and clears all` — delete-one → 3 rows remain; clear-all → empty state.
3. `library downloads come from the backend` — real rows render; delete removes.
4. `library playlists can be duplicated from the detail page` — duplicate action → copy appears.
5. `library recent plays from real history entries` — Recently Played renders backend rows.

The tests also surfaced and fixed three real defects: a fake-timer hang (`Future.delayed` awaited directly in test bodies), a RenderFlex overflow in the playlist sheet, and an off-target chip finder.

---

## 13. Production Readiness

**Ready.** Sprint 6 is complete and green: fully backend-driven, offline-aware (cache restore + offline-cache-backed downloads), realtime, secure (owner-scoped RPCs + RLS intact), and test-covered with a clean analyzer. The code review's findings (missing download action, silent mock fallback, dead UI cruft) were all fixed and re-validated. Ready for **Sprint 7 — Profile**.
