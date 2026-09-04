# EcoCast — Security Checklist

**Status legend:** ✅ verified in code · ⬜ to do · ⚠️ partially in place

---

## 1. Authentication & Session

| Item | Status | Notes |
|---|---|---|
| Password hashing | ✅ | Supabase Auth (GoTrue, bcrypt) — no custom hashing |
| Persistent session | ✅ | `onAuthStateChange` + auto token refresh |
| Logout invalidates session | ✅ | `signOut(scope: global)` |
| Session used for all data access | ✅ | `auth.uid()` in RLS policies; `currentSession` guards |
| Email verification | ✅ | Register flow handles unverified state |
| Password reset | ✅ | Reset email + `updateUser(password)` callback |
| Brute-force protection | ✅ | Supabase Auth built-in rate limits |
| Delete account requires confirmation | ✅ | Double-confirm dialog + RPC self-delete only |

## 2. Authorization (RLS)

| Item | Status | Notes |
|---|---|---|
| RLS enabled on all app tables | ✅ | Policies in migrations (spot-verified bodies) |
| Public read = anon, writes = authenticated | ✅ | e.g. `live_rooms_insert_own WITH CHECK (HostCreatorId = auth.uid())` |
| Creator-only actions server-gated | ⚠️ | `become_creator` / `is_admin` RPCs exist; upload policies follow host/creator scoping — re-verify per table after real data |
| No client-side trust for roles | ✅ | Role changes go through RPCs, not raw table writes |
| `delete_account` RPC hardening | ✅ | SECURITY DEFINER, pinned `search_path = auth`, revoked from `public`, granted to `authenticated`, acts only on `auth.uid()` |

## 3. Server-Side Functions (RPCs)

| Item | Status | Notes |
|---|---|---|
| SECURITY DEFINER used only where needed | ✅ | Only for self-delete / admin-style ops |
| Search path pinned on definer functions | ✅ | `delete_account` uses `set search_path = auth` |
| Grant model least-privilege | ✅ | `authenticated` only; anon has no execute |
| Parameter validation | ✅ | Live RPCs check bans, lock state, ownership before acting |

## 4. Data & Uploads

| Item | Status | Notes |
|---|---|---|
| Storage buckets public/private correct | ✅ | `covers` public, `audio` private (creator folder) |
| File type validation | ⚠️ | File pickers restrict extensions; server-side MIME checks not yet verified |
| Upload size limits | ⚠️ | No explicit size caps in code — set bucket limits in dashboard |
| Secrets in client | ⚠️ | Supabase anon key is public by design (RLS is the boundary); service-role key must NEVER ship — confirm it isn't in the repo |
| API keys via `--dart-define` | ✅ | Credentials not hardcoded (placeholder defaults → demo mode) |

## 5. Input Validation

| Item | Status | Notes |
|---|---|---|
| Auth forms validate email/password | ✅ | Login/register enforce format + length |
| Upload forms validate required fields | ✅ | Title/description/audio required checks |
| Comment/chat input length caps | ✅ | Live comment limits + slow mode |
| SQL injection | ✅ | Supabase PostgREST parameterized queries only; no string-built SQL |
| XSS (web) | ✅ | Flutter renders text; no raw HTML |

## 6. Content Moderation (UGC)

| Item | Status | Notes |
|---|---|---|
| Live room bans / block | ✅ | `live_room_bans` + host block RPC |
| Room lock / followers-only gates | ✅ | `IsLocked`, `FollowersOnly` enforced in join RPC |
| Mute / remove speaker | ✅ | Host panel actions |
| Podcast comment report | ⬜ | No table/RPC yet (Remaining Issues B3) |
| Profanity/safety filters | ⬜ | None — add moderation service or 3rd-party filter |

## 7. Dependencies & Platform

| Item | Status | Notes |
|---|---|---|
| `flutter pub outdated` review | ⬜ | Run before release; pin stable versions |
| Android release signing | ⬜ | Dedicated keystore, never committed |
| ProGuard/R8 rules | ✅ | `proguard-rules.pro` present |
| Web: no service-role exposure | ✅ | Web build ships anon key only |
| Debug logging stripped | ✅ | `debugPrint` only (stripped in release); no `print` in release paths |
| Certificate pinning | ⬜ | Optional hardening for production |

---

## Top 5 action items

1. Confirm no service-role key/secret in repo or builds.
2. Set storage bucket upload limits + server-side MIME validation.
3. Add podcast comment reporting (table + RPC + moderation view).
4. Sign release builds with a dedicated keystore.
5. Run dependency audit + pin versions before the store cut.
