# EcoCast — Sprint 13: Profile, Listener, Creator & Settings Polish

**Date:** August 2026 · **Module:** Profile / Listener / Creator / Settings

---

## Profile Audit

### My Profile (signed-in user)

| Area | Status |
|---|---|
| Profile photo / avatar | ✅ Backend (`creator_profiles.avatar_url` via storage upload) |
| Display name + username | ✅ Backend, editable with live uniqueness validation |
| Bio | ✅ Backend (`creator_profiles.bio`), 200-char limit |
| Followers / Following | ✅ Backend counts + paginated follower/following sheets |
| Creator status | ✅ Backend-driven (`users.role` → `creatorRepo.isCreator()`) |
| Edit Profile | ✅ Dialog with optimistic update + rollback on failure |
| Settings access | ✅ Glass gear button → Settings route |
| Playlists / Saved / Recent | ✅ Listener tabs fed by real repositories |
| Creator tools (Dashboard, Wallet) | ✅ Only visible when role is creator |

### Other User's Profile (public, deep-linked)

| Area | Status |
|---|---|
| Photo / name / @username | ✅ Backend (`get_public_profile`) |
| Verification badge | ✅ `verified` flag → orange verified icon |
| Bio / Joined / Website / Location | ✅ Backend |
| Follow / Following button | ✅ Realtime follow state, optimistic toggle + rollback |
| LIVE NOW banner | ✅ Creator's live room fetched from backend; tap → **full-screen Live Room directly** (no Live tab detour) |
| Podcasts list | ✅ Real creator podcasts, play/podcast deep link |
| Report / Block entry points | ✅ Reason picker + block confirmation, both persisted |
| Self-view | ✅ `_isOwn` — shows "Edit Profile" instead of Follow; no report/block |

### Creator-card navigation (critical rule)

Tapping a creator anywhere opens **that creator's profile, never the logged-in user's**:

- Home `home_page.dart:161` → `publicProfile` with the tapped username
- Discover `discover_page.dart:565`
- Podcast page creator row `podcast_page.dart:161`
- Library / Notifications / Search overlay / Followers sheet — all route by `username`
- Public profile itself routes by username (no user-id mixups)

✅ Verified on-device earlier: tapping "James Wilson" opened James Wilson's profile, not the tester's.

---

## Working Features

- Listener profile surface (Saved / Playlists / Recent / About) with zero creator controls
- Creator profile surface (Dashboard button, Support Creator, Podcasts / Episodes / Activity tabs)
- Public profile for any user via `/profile/<username>` deep link
- Follow/unfollow with realtime sync, optimistic UI, rollback
- Block/unblock with confirm dialog, blocked-state page
- Report with reason sheet → persisted backend
- Share profile → real deep link copied to clipboard
- Edit Profile: avatar/cover upload, username uniqueness check, optimistic save, rollback
- Stats: followers, following, episodes/plays (creator) vs hours/playlists (listener)
- LIVE NOW banner → direct full-screen room entry
- Settings → Creator Center: backend role-gated (listener → "Become a Creator" only; creator → full menu)
- Admin/moderator Administration section (role-gated)

---

## Issues Found

1. **Stale role badge on Profile** (blocker) — After a listener upgraded to creator through "Become a Creator", the Profile tab kept showing "Listener" surface (Hours/Playlists) while Settings correctly showed the creator menu. Root cause: the Profile page cached `_isCreator` from its initial load and never re-evaluated on role change because the tab lives in an IndexedStack.
2. **Riverpod assertion crash** (caused by the first fix attempt) — `ref.listen` was initially placed in `didChangeDependencies`, which Riverpod forbids ("ref.listen can only be used within the build method") → widget-tree assertion, failing 5 profile widget tests.
3. **Logout edge** (review finding) — the role listener would fire with `next == null` on logout and land the tab in an error state if it stayed alive.

## Issues Fixed

1. **Profile now reacts to role changes** — `ref.listen(currentUserProvider)` moved into `build()` (the only legal Riverpod location); fires `_loadData()` when `previous?.role != next.role` so a creator upgrade updates the badge + tabs **without logout/login**.
2. **Tab-activation refresh** — `didChangeDependencies` watches `ShellScope`; every time the Profile tab becomes visible (IndexedStack branch switch) it re-reads the backend role + stats, catching any external role change.
3. **Logout guard** — listener returns early when `next == null` (router owns the logout navigation; no spurious error state).
4. **First-build double-load avoided** — `initState._loadData()` sets `_loading = true` synchronously, so the activation check skips the redundant reload on mount.

## Database Changes

None required this sprint — role, profiles, creator_profiles, follows, blocks, reports and live-room lookups were already in place from Sprints 7/10/11 and verified. All reads go through existing owner/public RLS-scoped RPCs (`get_profile_stats`, `get_public_profile`, `get_live_room_for_creator`, follow/block RPCs).

## Files Modified

| File | Change |
|---|---|
| `flutter/lib/features/profile/profile_page.dart` | Role-reactive refresh (ref.listen in build), ShellScope tab-activation reload, logout null-guard |

## Backend Integration

- Role source of truth: `users.role` read via `currentUserProvider` (Supabase Auth + `users` row) — **no local boolean gates**
- Settings Creator Center branches on `user.isCreator` / `user.isStaff` reactively; listener branch shows only "Become a Creator"
- Public profile: `get_public_profile` + `get_stats` + `getPodcastsForCreator` + `getLiveRoomForCreator`
- Follow/unfollow/block/report all persist to backend with RLS owner checks
- Realtime follow stream keeps follower counts fresh without polling

## UI Improvements

- Consistent Audiomack orange accent (tabs, verified badge, buttons, live capsules) — **zero hardcoded green/red** found in a repo-wide sweep (`Colors.green`, `0xFF4CAF50`, `0xFFF44336` → 0 hits)
- Profile tabs underline + label use `AppColors.eco` when active
- LIVE NOW banner uses a live-red gradient (intentional live semantics) with tap → full-screen room
- Glass icon buttons, Apple-style grouped settings rows, large-title typography throughout

## Performance Improvements

- No duplicate first-load (activation check skips while `_loading`)
- Followers/following sheets paginate (25/page) instead of loading everything
- Profile reload is debounced by nature (only on role change or tab activation), not per-frame
- Realtime follow subscription cancelled in `dispose`

## Security Improvements

- Role-gated creator menu enforced server-side (RLS/RPC) — client merely mirrors `users.role`
- Blocked users: their podcasts + LIVE NOW are hidden from the blocked viewer
- Report reasons persisted; block/unblock idempotent with confirmation
- Public profile cannot report/block yourself (`_isOwn` guards)
- No creator-only route reachable from a listener UI (Dashboard/Wallet/Withdrawals gated)

## Remaining Issues

- None critical. Minor: tab activation reload re-fetches the full profile payload (consistent with pull-to-refresh semantics; could be narrowed to a role-only check if ever needed).

## Test Results

- `flutter analyze` → **No issues found**
- `flutter test` → **111/111 passed** (includes: profile tab creator surface, listener surface, edit-profile username validation, followers sheet, public-profile follow/unfollow, report/block, all shell tabs render)

## Production Readiness

✅ Sprint 13 complete. The Profile module cleanly separates My Profile / Other User Profile, listener vs creator surfaces, and Settings → Creator Center is fully backend-driven and updates immediately on role change (verified end-to-end on-device: "Become a Creator" → backend `role=creator` → creator menu + Wallet icon appear without re-login). Analyzer clean, full suite green, independent code review performed with all findings addressed.
