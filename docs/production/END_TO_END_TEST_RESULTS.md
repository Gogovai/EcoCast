# EcoCast End-to-End Test Results

**Audit date:** 2026-11-07
**Baseline:** `7999c3e633412b2692ec1b9c75d72089a00dec7d`
**Test host:** Windows 11, Flutter 3.47.6, Dart 3.13.5

## 1. Method and Honest Scope

This audit separates three evidence classes:

1. **Automated tests that were executed** (`flutter analyze`, `flutter test`, coverage, `deno check`).
2. **Static/backend review** of RLS, RPCs, Edge Functions, migrations and configuration.
3. **Runtime end-to-end tests that were not executed** because the required device, staging credentials or sandbox accounts were unavailable.

A feature is marked **PASS** only where an executed test covers it. Widget/unit tests do not prove a production network flow; those flows are marked **BLOCKED** or **NOT RUN**.

## 2. Automated Results

| Check | Result | Evidence |
|---|---|---|
| `flutter pub get` | PASS | Dependencies resolved |
| `dart format --output=none --set-exit-if-changed lib test` | **FAIL** | 367 files checked, 267 would change |
| `flutter analyze` | **PASS** | 0 issues on final audit-worktree re-run (190.3 s) |
| `flutter test --reporter compact` | **PASS** | 169/169 tests, exit 0 |
| `flutter test --coverage` | **PASS** | 169/169 tests; 20.08% line coverage (3,692/18,388) |
| `deno check` on 9 Edge Functions | **PASS after fixes** | All 9 passed; Stripe required `--node-modules-dir=auto` |
| `deno lint` on 9 Edge Functions | **FAIL (style)** | 25 problems: inline imports, 2 unused catches, 1 explicit `any`; no repo lint config |
| `flutter build web --release --no-tree-shake-icons` | **PASS** | Final audit-worktree build: 416.6 s; 5.84 MB `main.dart.js` |
| `flutter build web --release` | **FAIL** | Non-constant `IconData` tree-shaking limitation |
| `flutter build apk --debug` | **FAIL (environment)** | Missing `jlink.exe` in configured JDK |
| `flutter build windows --release` | **FAIL (environment)** | Developer Mode/symlink support disabled |

Coverage artifact: `flutter/coverage/lcov.info`.

### 2.1 Final audit-worktree re-verification

The committed audit branch `audit/ecocast-complete-20261106` was rechecked on
2026-11-07:

- `flutter pub get`: PASS.
- `dart format --output=none --set-exit-if-changed lib test`: FAIL; 267 of 367
  Dart files would be reformatted. No mass-format change was applied.
- `flutter analyze`: PASS, 0 issues.
- `flutter test --coverage`: PASS, 169 tests; `lcov.info` reports 3,692 of
  18,388 lines hit (20.08%) across 129 files.
- The narrow-phone bottom-navigation regression test: PASS.
- `deno check`: all 9 Edge Function entrypoints passed. Eight passed with the
  default command; Stripe passed with `--node-modules-dir=auto` because the
  default check could not resolve `npm:@types/node`.
- GitHub Actions run 42170110970 for the audited baseline failed all six jobs
  before any steps ran. This is not a CI test result.

## 3. Automated Test Inventory

The 169 passing tests are concentrated in these areas:

- **Authentication/session:** `auth_errors_test.dart`, `auth_http_failure_test.dart`, `auth_state_test.dart`, `staging_verification_test.dart`, `welcome_screen_test.dart`, `environment_config_test.dart`.
- **Live rooms, comments, roles and permissions:** `live_comment_flow_test.dart`, `live_composer_test.dart`, `live_comment_composer_keyboard_test.dart`, `live_reaction_color_test.dart`, `live_recorder_test.dart`, `live_room_listener_render_test.dart`, `live_room_role_test.dart`, `live_voice_test.dart`, `microphone_permission_test.dart`, `listener_count_filter_test.dart`, `ambient_unavailable_test.dart`.
- **Podcast/playback/library/offline:** `player_no_audio_test.dart`, `standalone_episode_test.dart`, `episode_comment_input_test.dart`, `episode_upload_progress_test.dart`, `new_episodes_repository_test.dart`, `offline_cache_test.dart`, `bible_verse_shield_screen_test.dart`.
- **Live scripture:** `scripture_broadcast_test.dart`, `scripture_overlay_test.dart`.
- **Sharing:** `secure_share_urls_test.dart`, `share_destination_icons_test.dart`.
- **Monetization:** `send_gift_split_test.dart`.
- **UI/navigation/theme:** `bottom_nav_bar_test.dart`, `bottom_navigation_ui_test.dart`, `discovery_cards_interactions_test.dart`, `theme_test.dart`.

These tests exercise widget state, repository logic and pure functions. They do not exercise Supabase, LiveKit, Stripe, Paystack, FCM/APNs or deep-link delivery.

## 4. Feature Test Matrix

Status legend: **PASS** = executed and verified; **FAIL** = executed and failed; **BLOCKED** = cannot execute with available environment/credentials; **NOT RUN** = no attempt.

### 4.1 Authentication and accounts

| Journey | Automated | Runtime E2E | Notes |
|---|---|---|---|
| Registration | Partial widget tests | **BLOCKED** | No test users/email inbox |
| Email verification | None | **BLOCKED** | Requires email delivery and test mailbox |
| Login/logout | Auth error/state widgets | **BLOCKED** | Supabase staging credentials not supplied |
| Password reset | None | **BLOCKED** | Requires email delivery |
| Session persistence/expiry | Partial state tests | **BLOCKED** | No long-lived device session |
| OAuth login | None | **BLOCKED** | Provider credentials not supplied |
| Profile editing | None | **BLOCKED** | No authenticated test account |
| Invalid credentials/network errors | `auth_errors_test`, `auth_http_failure_test` | **PASS (unit/widget)** | Error mapping verified locally |
| Account permissions | Static review | **BLOCKED** | Requires multi-role test accounts |

### 4.2 Podcast functionality

| Journey | Automated | Runtime E2E | Notes |
|---|---|---|---|
| Podcast creation | None | **BLOCKED** | Requires creator test account |
| Episode upload/publish | Upload-progress unit test | **BLOCKED** | No storage/network test |
| Discovery | `discovery_cards_interactions_test` | **BLOCKED** | Widget interaction only |
| Search/filter | `listener_count_filter_test` | **BLOCKED** | No live search endpoint test |
| Episode playback | `player_no_audio_test`, `standalone_episode_test` | **BLOCKED** | No device/audio asset playback |
| Pause/resume/seek | None | **BLOCKED** | Requires device/media session |
| Background playback | None | **BLOCKED** | Requires device |
| Downloads/offline | `offline_cache_test` | **BLOCKED** | Cache logic only |
| Likes/comments/follows | `episode_comment_input_test` | **BLOCKED** | No authenticated data flow |
| Playlists/saved content | None | **BLOCKED** | No authenticated test account |

### 4.3 Live audio and LiveKit

| Journey | Automated | Runtime E2E | Notes |
|---|---|---|---|
| Create live room | None | **BLOCKED** | LiveKit credentials/device unavailable |
| Join/leave room | Role/listener widget tests | **BLOCKED** | No real LiveKit room |
| Host/listener permissions | `live_room_role_test` | **BLOCKED** | RPC/static review only |
| Speaker requests/approval | Role tests (partial) | **BLOCKED** | No multi-user session |
| Microphone permissions | `microphone_permission_test` | **BLOCKED** | Permission flow mocked; no device |
| Mute/unmute | `live_voice_test` | **BLOCKED** | UI/state only |
| Participant counts | `listener_count_filter_test` | **BLOCKED** | No live presence data |
| Live comments/reactions | `live_comment_flow_test`, `live_reaction_color_test` | **BLOCKED** | Widget-level only |
| Background audio | `ambient_unavailable_test` | **BLOCKED** | No device |
| Disconnect/reconnect | None | **BLOCKED** | Requires network fault injection |
| Recording/playback/storage | `live_recorder_test` | **BLOCKED** | No egress/LiveKit test |
| Room termination/cleanup | Static review | **BLOCKED** | No runtime room |

### 4.4 Monetization

| Journey | Automated | Runtime E2E | Notes |
|---|---|---|---|
| Subscription access | Static RLS/RPC review | **BLOCKED** | No subscriber test account |
| Premium content permissions | Static RLS review | **BLOCKED** | `episodes` table is empty; no premium data |
| Wallet balances | Static RPC review | **BLOCKED** | No authenticated wallet |
| Coins and gifts | `send_gift_split_test` | **BLOCKED** | Split math only; no RPC call |
| Creator earnings | Static review | **BLOCKED** | No creator account |
| Withdrawals | Static review | **BLOCKED** | Must not trigger real withdrawal |
| Stripe callbacks/webhooks | Static review | **BLOCKED** | No Stripe sandbox keys/CLI |
| Paystack callbacks/webhooks | Static review; critical TDZ fix | **BLOCKED** | No Paystack sandbox credentials |
| Failed/duplicate/cancelled payments | Static idempotency review | **BLOCKED** | Requires sandbox event replay |

### 4.5 Sharing and deep links

| Journey | Automated | Runtime E2E | Notes |
|---|---|---|---|
| Share podcast/episode/profile/live/playlist/audiobook/post | `share_destination_icons_test` (icons) | **BLOCKED** | Native share sheet not exercised |
| WhatsApp/Telegram/Facebook/Instagram/X | `share_destination_icons_test` | **BLOCKED** | No installed apps/device |
| Copy link/QR | `secure_share_urls_test` | **PASS (unit)** | URL construction/security logic |
| Cancelled native share | None | **BLOCKED** | Requires device share sheet |
| Cold/warm deep links | None | **BLOCKED** | Requires installed build/device; static review found Android `assetlinks.json` and iOS associated-domains configuration missing from the repository |
| Invalid/unauthorized links | `secure_share_urls_test` (partial) | **BLOCKED** | No live link handler test |

### 4.6 Additional areas

| Area | Status | Evidence/Notes |
|---|---|---|
| Notifications | **BLOCKED** | Edge Function statically reviewed; no FCM/APNs credentials/device |
| Search/discovery backend | **PARTIAL** | Widget tests only; RLS/static review |
| Moderation/admin | **PARTIAL** | RPC/RLS reviewed; admin UI not executed |
| Creator dashboard | **BLOCKED** | No creator account |
| Settings | **PARTIAL** | `environment_config_test`, `theme_test`; profile/settings UI not exercised |
| Accessibility/responsive | **PARTIAL** | `welcome_screen_test` short viewport, bottom-nav tests; no manual screen-reader audit |
| Loading states | **PARTIAL** | Widget tests cover some loading/error states |
| Empty states | **PARTIAL** | Widget tests cover some empty states |
| Offline behavior | **PARTIAL** | `offline_cache_test`; no airplane-mode device test |
| Error recovery | **PARTIAL** | Auth error tests; no network-fault integration test |
| Local Chrome release smoke | **PARTIAL** | Release bundle loaded and reached `#/onboarding`; app ran in demo mode and logged `Bad state: Supabase is not configured`; authenticated/backend flows were unavailable |

## 5. Runtime E2E Blockers

| Blocker | Affected journeys |
|---|---|
| No Android emulator/AVD and no physical device; APK build blocked | All Android device journeys, permissions, deep links, push |
| Windows build blocked by Developer Mode | Windows desktop runtime |
| No iOS/macOS host | iOS Universal Links, APNs, App Store build |
| No Supabase staging users/email inbox | Auth registration, verification, reset, OAuth |
| No Stripe/Paystack sandbox credentials or webhook tunnel | All payment and refund journeys |
| No LiveKit credentials/public staging room | Live audio, recording, reconnection |
| No FCM/APNs credentials | Push delivery |
| No Docker/local Supabase stack | pgTAP/database adversarial tests |

## 6. Verdict

- Executed Flutter automated tests: **PASS (169/169)**.
- Local Chrome release smoke: **PARTIAL**; it confirms Flutter startup/navigation only, not a configured application flow.
- Static/backend review: **completed for security-critical paths**.
- End-to-end functional testing across authentication, podcast, live, monetization, sharing and notifications: **NOT RUN / BLOCKED**.
- No unexecuted journey is reported as passed.
