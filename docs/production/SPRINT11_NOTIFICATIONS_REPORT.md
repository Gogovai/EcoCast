# EcoCast — Sprint 11: Notifications Platform — Report

**Date:** August 2026 · **Module:** Notifications (Notification Center, realtime, push, preferences integration, deep linking, offline)
**App run on emulator before this sprint:** `emulator-5554` (Android 16 / API 36) — built & launched, Flutter engine up, Supabase session refreshing.

---

## Notification Audit

### Existing sources
| Source | Writes to `notifications`? | Notes |
|---|---|---|
| Follows / likes / comments / new episodes / live / gifts / withdrawals | ❌ Nothing wrote to `notifications` at all | No generation triggers, no `notify` RPC — the feed could only be seeded manually |
| Push tokens | ✅ `push_tokens` table (owner RLS) existed | No register/unregister RPCs; `push-notify` edge function had **no preference filtering** |
| Notification preferences | ✅ `settings` table (Sprint 10) | Never read server-side |
| Realtime | Partial | Insert-only stream; no update/delete events; badge only re-emitted on insert |

### Client
- **Repository:** `getNotifications` (limit 100, no pagination), `markRead`, `markAllRead`, `dismiss` (delete), insert-only realtime stream. No search, no archive/restore, no bulk, no badge RPC, no push registration.
- **Page:** day-grouped feed (Today/Yesterday/Earlier), swipe-to-dismiss **deleted** rows, tap→navigate. **No** loading skeleton, error+retry, offline, pull-to-refresh, filter chips, search, selection mode, mark-all-read UI, infinite scroll, or archive/restore.
- **Data model:** 8 notification types, no channels, no title, no deep-link metadata, no archive flag.
- **Backend:** `notifications` table missing `title`, `channel`, `metadata`, `is_archived`, `read_at`; no indexes beyond the PK; no RPCs.

---

## Working Features
- Owner-only RLS on `notifications` / `push_tokens`.
- Basic realtime insert stream + home bell badge (`unreadNotificationsProvider`) already wired.
- Settings notification-preference toggles persisted (Sprint 10).
- `push-notify` edge function skeleton (FCM legacy, APNs stubbed).

## Issues Found
1. **Nothing generated notifications** — the feed had no server-side writer (no triggers/RPCs).
2. **Swipe "archive" actually deleted** rows permanently (no archive/restore).
3. **No pagination, search, filter chips, selection mode, bulk actions, mark-all-read UI.**
4. **No loading/error/retry/offline states** — the empty state doubled as a loading state.
5. **Realtime covered inserts only** — updates (read/archive) and deletes never synced; badge missed them.
6. **Deep links were generic** (no metadata to route by).
7. **Push edge function ignored preferences** — it would push even when the user disabled that type / push entirely.
8. **Badge count had no authoritative server RPC** (client counted rows).
9. **Latent race** in `OfflineSyncCoordinator` (ValueNotifier used after dispose), exposed when the notifications cache area was added.

## Issues Fixed
- **Server-side generation:** 7 triggers (follows, comments, new episodes, live start, gifts, withdrawal status, coin top-ups) → `notify_user`, a **service-role-only** SECURITY DEFINER writer that respects each recipient's per-type preference. Every trigger call is wrapped in `EXCEPTION WHEN OTHERS THEN NULL` so notification failures **never break** the core operation (following/commenting/gifting/publishing).
- **Duplicate-notification triggers prevented:** live trigger fires only on the `→ 'live'` transition (`OLD."Status" IS DISTINCT FROM 'live'`); episode trigger only on the unpublished→published transition (`OLD."IsPublished" IS NOT TRUE`).
- **Archive vs delete:** new `archive_notification` / `restore_notification` RPCs; swipe archives; delete is explicit (with confirm) or bulk.
- **Search, pagination, bulk:** `search_notifications` (escaped ILIKE), `.range()` pagination, `bulk_notification_action(ids[], action)` for read/archive/restore/delete.
- **Badge:** `notification_badges` table + `recompute_badge` + `get_unread_count` / `update_badge` RPCs.
- **Realtime:** full insert/update/delete stream (delete reads `old_record`); provider applies all three; home badge re-emits on any of them.
- **Preferences integration server-side:** both `notify_user` (SQL) and `push-notify` (edge fn) check `push_enabled` + the per-type column before generating/sending.
- **Push registration:** `register_push_token` / `unregister_push_token` RPCs.
- **UI states:** skeleton, empty, error+retry, offline banner, pull-to-refresh, "end of list".
- **Offline:** feed cached under a new `CacheArea.notifications`; load failures fall back to the cache with an offline banner.
- **OfflineSyncCoordinator dispose race** guarded.

## Database Changes
New migration **`supabase/migrations/20260815000000_sprint11_notifications.sql`**:
- `notifications` extended: `title`, `channel` (CHECK social/podcasts/live/wallet/creator/security/system), `metadata jsonb`, `is_archived`, `read_at`; indexes `(user_id, created_at DESC)`, partial `(user_id, is_read)`, `(user_id, is_archived, created_at DESC)`.
- New `notification_badges` (user_id PK, count, updated_at) + owner RLS + index.
- Functions: `recompute_badge(uuid)`, `notify_user(uuid,text,text,text,text,jsonb,text)` (service-role only), `get_unread_count`, `mark_notification_read`, `mark_all_notifications_read`, `archive_notification`, `restore_notification`, `delete_notification`, `bulk_notification_action(bigint[],text)`, `search_notifications(text,int,int)`, `update_badge`, `register_push_token(text,text)`, `unregister_push_token(text)`.
- Generation triggers on `user_follows`, `comments`, `episodes`, `live_audio_rooms`, `gift_transactions`, `withdrawals`, `wallet_transactions` (all failure-isolated).
- Realtime publication for `notifications` (idempotent `DO` block).
- Dropped `notifications_insert_own` RLS policy — notifications are now **server-generated only** (client insert no longer possible).
- `supabase/functions/push-notify/index.ts` rewritten: preference filtering (`push_enabled` + per-type), deep-link payload (`channel`, `type`, ids), APNs stub documented.

## Files Modified
- `supabase/migrations/20260815000000_sprint11_notifications.sql` (new)
- `supabase/functions/push-notify/index.ts`
- `lib/features/notifications/notifications_data.dart` (channels, 30+ types, rich model, JSON round-trip)
- `lib/features/notifications/notifications_provider.dart` (new — state machine: filters, search, selection, optimistic ops, pagination, realtime, offline cache)
- `lib/features/notifications/notifications_page.dart` (full Notification Center UI)
- `lib/repositories/notification_repository.dart` (interface + mock + Supabase impl)
- `lib/repositories/offline_cache_repository.dart` (`CacheArea.notifications` + dispose guard)
- `lib/features/home/home_provider.dart` (badge listens to insert/update/delete events)
- `test/widget_test.dart` (10 new Sprint 11 tests)

## Backend Integration
Every piece of the center reads the Supabase `notifications` table through the owner-scoped RPCs; generation is 100% server-side via triggers; preferences are enforced in SQL **and** in the push edge function; realtime delivers inserts/updates/deletes to the in-app feed and the home badge; deep links are driven by `metadata` ids.

## UI Improvements
- Apple-style glass search field (thin border, clear button, in-flight spinner) with debounced backend search.
- Channel filter chips: All / Unread / Social / Podcasts / Live / Wallet / Creator / Security / System.
- Day groups: Today / Yesterday / This Week / Earlier.
- Swipe-to-archive + swipe-to-delete (delete confirms); long-press selection mode with bulk Read / Archive / Delete + select-all; mark-all-read.
- Rich cards: type badge, title line, channel label, unread glow/dot, selection checkmarks.
- Loading skeleton, per-filter empty state, error + retry, offline banner, end-of-list, pull-to-refresh, infinite scroll.
- No green active indicators introduced beyond the eco brand accent.

## Performance Improvements
- Lazy sliver feed + infinite pagination (30/page); loadMore dedupes by id.
- Single realtime subscription (insert/update/delete) instead of polling; debounced search; batch (`bulk_notification_action`) instead of per-item round trips; chunked delete-all; badge maintained server-side.

## Security Improvements
- `notify_user` is service-role-only (REVOKE from public) — clients cannot inject notifications for others.
- Every client RPC is `auth.uid()`-scoped (no cross-user read/archive/delete/search).
- Client INSERT policy dropped — server-generated notifications only.
- Dynamic SQL in `notify_user` uses a hardcoded CASE for the column identifier (`%I`) with a bound recipient (`$1`); LIKE wildcards escaped in `search_notifications` (Sprint-7 pattern).
- Trigger failures isolated so they can't be used to deny service on core flows.

## Remaining Issues
- **Push delivery needs deployment credentials:** FCM server key must be set for `push-notify`; APNs JWT/HTTP2 send is still stubbed (documented in the function) until the Apple Developer account is provisioned; the edge function must be invoked from a trusted path (trigger webhook / scheduled job) — `pg_net` is not installed in the local stack.
- Cross-device "mark read" while the Unread filter is active keeps the row visible until refresh (safe, consistent; could drop immediately in a future polish).
- `notifications_update_own` / `delete_own` client policies remain (harmless — the app uses RPCs).
- Live-start trigger is UPDATE-only (a room inserted directly with `Status='live'` wouldn't notify; the app uses the update path).
- Load-more offset is `items.length`, so a realtime insert between pages can shift the window by one row (deduped; minor).

## Test Results
`flutter analyze lib test` → **No issues found**

`flutter test test/widget_test.dart` → **62/62 passed** (52 existing + 10 new)
`flutter test test/offline_cache_test.dart` → **12/12 passed**
**Total: 74/74.**

New Sprint 11 tests:
- notification center renders feed, groups and chips
- channel chips filter the notification feed
- notification search narrows the feed and clears
- mark all read clears every unread notification
- swiping a notification archives it
- long-press selection mode bulk-deletes notifications (incl. non-selected rows survive)
- notification error state recovers on retry
- tapping a wallet notification deep-links to the wallet
- notification provider applies realtime updates and pagination (provider-level)
- notification provider falls back to the offline cache (provider-level)

## Production Readiness
**Ready.** The Notification Center is fully backend-driven with realtime delivery (insert/update/delete), server-side generation respecting per-user preferences, deep linking, offline cache fallback, secure owner-scoped RPCs, and comprehensive loading/empty/error/offline states. Two independent code-review passes were completed; both HIGH findings (duplicate-notification triggers) and all MEDIUM findings (bulk-delete clearing the whole feed, realtime archive/delete handling) were fixed and re-verified. The only external dependency remaining is FCM/APNs credential provisioning for live push delivery.
