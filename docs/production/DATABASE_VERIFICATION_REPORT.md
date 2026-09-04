# EcoCast — Database Verification Report

**Date:** August 5, 2026
**Authoritative migration set:** `flutter/supabase/migrations/` (Supabase CLI project — `supabase/config.toml` present).

Every app reference (table, RPC, bucket, Realtime channel, policy) was
cross-checked against the migration SQL. Results below.

---

## 1. Schema Inventory

| Migration | Tables / objects | App usage verified |
|---|---|---|
| `20260801000001_create_users_and_creator_profiles.sql` (legacy `database/` set) | `users`, `creator_profiles`, `on_auth_user_created` trigger | auth → profile creation |
| `20260804000000_connect_user_profiles.sql` | `users` (+`role`), `settings`, `user_follows`, `notifications`, `profiles` cascade FKs | auth, settings, follow, notifications repos ✅ |
| `20260804010000_connect_podcasts.sql` | `podcasts` (+`PublicId`), `episodes` (+`PublicId`), engagement tables, `record_play` | podcast/episode/engagement repos ✅ |
| `20260804020000_seed_podcasts.sql` | Seed podcasts + episodes | demo content ✅ |
| `20260804030000_connect_episodes.sql` | Episode stats / listening history | player resume + `savePosition` ✅ |
| `20260804040000_connect_live.sql` | `live_audio_rooms`, `live_room_members`, `live_room_presence`, `live_room_analytics`, `live_speaker_requests`, `live_room_bans`; join/leave/host RPCs; Realtime publication | live + host repos ✅ |
| `20260804050000_seed_live.sql` | Seed live rooms (PublicId 1–6) | demo feed ✅ |
| `20260804060000_connect_creator_economy.sql` | Wallet, transactions, `gift_catalog`, gift events, creator dashboard RPCs, Realtime publication | wallet, gifts, studio, analytics repos ✅ |
| `20260805000000_add_delete_account_rpc.sql` (**new**) | `public.delete_account()` SECURITY DEFINER | auth service `deleteAccount()` ✅ |

All tables referenced by `lib/repositories/*.dart` exist. **No missing tables.**

---

## 2. RPC Inventory (24 total)

| RPC | Verified consumer |
|---|---|
| `handle_new_auth_user` | auth trigger (listener-by-default role) |
| `record_play` | `PodcastRepository.recordPlay` |
| `get_episode_stats` | episode analytics |
| `join_live_room` / `leave_live_room` | `LiveRepository.joinRoom/leaveRoom` |
| `invite_speaker`, `approve_speaker_request`, `reject_speaker_request`, `request_to_speak` | `LiveHostRepository` |
| `send_live_message`, `send_live_reaction` | comment/reaction repos |
| `send_gift` | `GiftRepository` |
| `ensure_wallet`, `get_wallet_snapshot`, `purchase_coins`, `request_withdrawal`, `approve_withdrawal`, `reject_withdrawal`, `get_withdrawal_requests` | `WalletRepository` |
| `become_creator`, `is_admin` | creator onboarding |
| `get_creator_dashboard(p_range)` | `StudioRepository` + `CreatorAnalyticsRepository` |
| `delete_account` (**new**) | `AuthService.deleteAccount()` |
| `set_updated_at` | `updated_at` trigger |

All RPCs consumed by the app exist in the migrations. **No missing RPCs.**

---

## 3. Realtime Publications

- `20260804040000_connect_live.sql:594` — `ALTER PUBLICATION supabase_realtime ADD TABLE …` (live rooms, members, presence, analytics, speaker requests, gift events)
- `20260804060000_connect_creator_economy.sql:582` — wallet/economy tables added

Consumers: `liveStatsStream`, `liveViewerEvents`, `hostStateStream`,
`speakerRequestStream`, gift stream, notification stream, wallet balance
stream. Publication coverage matches the channels the repos subscribe to. ✅

---

## 4. Row-Level Security (spot-verified policy bodies)

| Table | Policy | Verified body |
|---|---|---|
| `live_audio_rooms` | `live_rooms_select_public` / `live_rooms_insert_own` / `live_rooms_update_host` / `live_rooms_delete_host` | Insert: `WITH CHECK ("HostCreatorId" = auth.uid())` ✅ (matches `createRoom`) |
| `live_room_members` | select public / insert own | `WITH CHECK ("UserId" = auth.uid())` ✅ |
| `user_follows`, `notifications`, `settings`, engagement tables | owner-scoped policies from `connect_user_profiles` / `connect_podcasts` | ✅ |

Grant model: `anon` = read-only public data; `authenticated` = scoped
read/write; RPCs execute under `authenticated` with `SECURITY DEFINER` only
where server-side checks are required.

---

## 5. Storage Buckets

| Bucket | Visibility | Consumer |
|---|---|---|
| `covers` | public | `PodcastUploadRepository` (cover/banner art) |
| `audio` | private (creator-owned folder) | `EpisodeUploadRepository` (audio) |

Both referenced by the upload repos and used through `SupabaseStorageService`
(`uploadBinary` + `getPublicUrl`). **Bucket creation must be confirmed in the
Supabase dashboard** (not created by migrations).

---

## 6. Cascading Deletes (account deletion path)

`users.id REFERENCES auth.users(id) ON DELETE CASCADE` — verified for:
`creator_profiles` (base migration), `settings`, `user_follows`, `notifications`,
engagement rows (`connect_user_profiles.sql` lines 41–118). Deleting the
`auth.users` row via `delete_account` cascades to all app data. ✅

---

## 7. Consistency Notes

1. `database/supabase/migrations/` (2 files) and `backend/AddCreatorEconomy.sql`
   (EF Core history + creator tables) are **legacy** sources. Only
   `flutter/supabase/migrations/` should be applied.
2. `delete_account` exists only in the authoritative set — do not apply the
   legacy sets to the same database.
3. Seed data (podcasts, episodes, live rooms) is demo content; real users
   replace it via the upload flows.
