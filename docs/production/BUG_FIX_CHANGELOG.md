# EcoCast Bug Fix Changelog

**Audit date:** 2026-11-07
**Audit branch:** `audit/ecocast-complete-20261106`
**Baseline:** `7999c3e633412b2692ec1b9c75d72089a00dec7d`

All changes below are committed on the audit branch. No production deployment was performed.

## 1. Critical Fix

### 1.1 Paystack webhook crash (mobile-money-checkout)

**File:** `flutter/supabase/functions/mobile-money-checkout/index.ts`
**Lines:** originally 198 and 210
**Severity:** Critical
**Status:** Fixed locally; requires deployment to take effect

**Defect:** `handleWebhook` declared an outer `const data = event.data ?? {}` and then redeclared `const { data, error }` inside both the `charge.success` and `refund.processed` branches. Because the inner `const data` is block-scoped, references to `data.reference`, `data.amount`, and `data.transaction` earlier in each branch resolved to the inner binding before initialization. Every Paystack success or refund webhook therefore threw:

```
ReferenceError: Cannot access 'data' before initialization
```

**Impact:** Mobile-money purchases could be charged without coins being credited, and refunds would not be recorded. Paystack would receive HTTP 500 and retry the webhook.

**Correction:** Aliased the RPC results:

- `const { data: completion, error } = await serviceClient.rpc('complete_paystack_charge', ...)`
- `const { data: refund, error } = await serviceClient.rpc('refund_paystack_charge', ...)`

Both error messages now reference `completion`/`refund`. Runtime behavior is unchanged except that the crash is removed.

**Verification:** `deno check` passes. An end-to-end Paystack sandbox webhook test was not possible because no Paystack sandbox credentials or public callback URL were supplied. This fix must be validated in staging before production deployment.

## 2. Edge Function Type Errors

### 2.1 push-notify

**File:** `flutter/supabase/functions/push-notify/index.ts`
**Severity:** Medium (type-check failure; runtime behavior preserved)

- Line 128 and 247: `pemToBytes(...)` returns `Uint8Array<ArrayBufferLike>`, which the current TypeScript/DOM typings do not accept as `BufferSource` for `crypto.subtle.importKey`. Added explicit `as BufferSource` casts.
- Lines 330-335: The dynamic PostgREST select string (`push_enabled${prefColumn ? ... : ''}`) produces a `ParserError` type under the current Supabase JS typings. Renamed the raw result to `settingsRow` and cast it to `Record<string, unknown> | null` before property access.

**Verification:** `deno check` passes; no behavior change intended.

### 2.2 rss-feed

**File:** `flutter/supabase/functions/rss-feed/index.ts`
**Severity:** Medium (type-check failure; runtime behavior preserved)

The untyped `.maybeSingle()` result was inferred as an array-like/parser type, causing `TS7015` on string indexing. Renamed the result to `showRow` and cast it to `Record<string, unknown> | null`. The public feed logic (published shows, published non-premium episodes) is unchanged.

**Verification:** `deno check` passes.

## 3. Flutter Compile and Test Fixes

These changes were required to reach a clean analyzer and a green test suite.

| File | Defect | Correction |
|---|---|---|
| `lib/features/creator/creator_application_flow.dart` | Missing `FileOptions` import | Added the import |
| `lib/core/share/share_urls.dart` | Invalid nullable return | Return `result ?? (null, null)` |
| `lib/repositories/studio_repository.dart` | String interpolation produced a literal `$_userId/` path | Changed to `'$_userId/'` |
| `lib/features/notifications/notifications_page.dart` | Context used after an `await` | Added `if (!context.mounted) return;` |
| `lib/features/live/comments/comment_input_widget.dart` | Composer button construction/layout issue | Simplified the icon button implementation |
| `lib/widgets/bottom_nav_bar.dart` | Label overflow | Added `maxLines: 1`, ellipsis, centered label |
| `test/environment_config_test.dart` | Expectations did not match dev/staging defaults | Hardened assertions and `isConfigured` checks |
| `test/episode_upload_progress_test.dart` | Fake repository missed interface methods | Added `deleteEpisode` and premium upload parameter |
| `test/share_destination_icons_test.dart` | Invalid `const` usage | Removed `const` from `MaterialApp` |
| `test/live_comment_composer_keyboard_test.dart` | Missing async pumps/focus state | Added pumps and focus expectations |
| `test/live_composer_test.dart` | Missing async pumps | Added pumps and expectations |

**Verification:**

- `flutter analyze`: 0 issues
- `flutter test`: 169/169 passed
- `flutter test --coverage`: 169/169 passed; 20.08% line coverage (3,692/18,388 lines)
- `deno check` across all 9 Edge Function entrypoints: exit 0
- `flutter build web --release --no-tree-shake-icons`: passed in 416.6 seconds on the final audit-worktree run; local Chrome smoke reached onboarding in demo mode, but logged that Supabase is not configured.

## 4. Unresolved Defects and Risks

| Issue | Severity | Status |
|---|---|---|
| `send_super_chat` references missing `public.super_chats`; the super-chat UI is dead code | High | Unresolved; requires migration/deployment decision |
| 9 tables from applied migration `20260907000000_podbean_feature_parity` are missing in production | High | Unresolved; schema drift |
| 12 production migrations are absent from the repo; 5 repo migrations are unapplied; 3 version mismatches | High | Unresolved; migration history reconciliation required |
| `profiles_select_public` exposes `contact_email` and `date_of_birth` columns to anon (values currently null; 21 rows readable) | Medium (latent) | Unresolved; column-level privileges/view recommended |
| Anon can read 97 live rooms, 287 membership rows (74 active), and 56 speaker requests, including host/user IDs and recording/background metadata | Medium | Unresolved; tighten RLS or expose a public view |
| `bible_scripture_cache` INSERT policy has `with_check = true` for `{public}` | Medium (latent) | Unresolved; empty table today |
| `send_live_message` accepts arbitrary `p_message_type`; members can spoof `'system'` | Medium | Unresolved; add allowlist/constraint |
| `approve_withdrawal`/`reject_withdrawal` do not lock the withdrawal row before reading status | Low | Unresolved; concurrent admin calls could double-process pending balance |
| Default `flutter build web --release` fails icon tree-shaking | Medium (build) | Documented; CI uses `--no-tree-shake-icons` |
| `dart format` gate reports 267 files would change | Low | Unresolved; intentionally not mass-formatted |
| Android build blocked by missing `jlink.exe` in configured JDK | Environment | Unresolved; install full JDK |
| Windows build blocked by disabled Developer Mode | Environment | Unresolved; enable symlink support |
| Generated Windows plugin registrant changes and `flutter/deno.lock` | Housekeeping | Resolved: generated changes restored and lockfile removed after validation |

## 5. Changed Files in This Audit

```
flutter/lib/core/share/share_urls.dart
flutter/lib/features/creator/creator_application_flow.dart
flutter/lib/features/live/comments/comment_input_widget.dart
flutter/lib/features/notifications/notifications_page.dart
flutter/lib/repositories/studio_repository.dart
flutter/lib/widgets/bottom_nav_bar.dart
flutter/supabase/functions/mobile-money-checkout/index.ts
flutter/supabase/functions/push-notify/index.ts
flutter/supabase/functions/rss-feed/index.ts
flutter/test/environment_config_test.dart
flutter/test/episode_upload_progress_test.dart
flutter/test/live_comment_composer_keyboard_test.dart
flutter/test/live_composer_test.dart
flutter/test/share_destination_icons_test.dart
```

Temporary validation artifacts (cleaned after verification):

```
flutter/windows/flutter/generated_plugin_registrant.cc
flutter/windows/flutter/generated_plugin_registrant.h
flutter/windows/flutter/generated_plugins.cmake
flutter/deno.lock
```

## 6. Regression Testing

| Check | Result |
|---|---|
| `flutter analyze` | PASS, 0 issues |
| `flutter test` | PASS, 169/169 |
| `flutter test --coverage` | PASS, 169/169; 20.08% line coverage |
| `deno check` (9 functions) | PASS, exit 0 |
| `deno lint` (9 functions) | FAIL style-only: 25 problems (inline imports, 2 unused catches, 1 explicit `any`); repo has no Deno lint configuration |
| `dart format --set-exit-if-changed` | FAIL: 267 files would change |
