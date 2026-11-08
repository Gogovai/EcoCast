# EcoCast share, public profile and notifications audit

**Date:** 2026-11-08  
**Branch:** `fix/web-profile-privacy-rpc-20261107`  
**PR:** [#77](https://github.com/Gogovai/EcoCast/pull/77) (draft)  
**Deployment status:** GitHub source changes only; not merged or promoted to production web.

## Findings and fixes

| Surface | Verified gap | Repair | Required owner test |
|---|---|---|---|
| Share EcoCast app | No entry point in Settings About | Added “Share EcoCast” to Settings, opening the installed/native share chooser with the public app origin | Click Share EcoCast on Chrome and Android |
| Episode detail | Share button only copied hardcoded link | Replaced with universal share sheet and canonical episode metadata | Share → copy/WhatsApp/native |
| Full audio player | Share button only copied hardcoded link | Replaced with universal share sheet | Share a playing episode |
| Episode HTTPS deep link | `/episode/:id` was emitted by the share system but absent from GoRouter | Added `SharedEpisodePage`, targeted published-episode lookup, Play button and bounded `?t=` resume | Open `/episode/49` directly in signed-in and signed-out Chrome, share a `?t=90` link |
| Podcast detail | Actual routed `PodcastDetailsScreen` share icon had no callback | Opens universal share sheet with podcast details | Share a published podcast |
| Legacy podcast page | Share copied an unvarying hardcoded URL | Same universal share sheet | Verify if legacy route is exposed |
| Other users’ creator profile | Active `CreatorProfileScreen` had two inert Share actions | Toolbar and hero Share buttons now open the universal share sheet; removed dead overflow control | Open another account’s profile and share it |
| Secondary public profile | Only copied a hardcoded link | Uses same universal sheet | Validate if secondary screen is reached |
| Live room | Room link was gated behind optional analytics/invite-code queries | Fetches/share link first, best-effort analytics, recent shares and invite code afterward | Open live room and test Copy, WhatsApp, QR, native chooser, and invite code |
| Playlist | Actual playlist screen share icon had no action | Opens universal share sheet only for public playlists; explains why private playlists cannot be shared | Public playlist works, private denied |
| Share sheet timestamp/referral | Link field, Copy and QR returned plain URL while other destinations got `?t`/`?ref` | All presentation and copy actions use the same generated link | Copy and QR should match the destination |
| Other users’ profile | Optional role from owner-only `users` RLS, optional stats and public metadata could fail/appear absent | Uses public `profiles`, public creator records/content to infer creator status, and non-blocking fallback for stats; secondary page tolerates block-lookup failure | Profile loads from another signed-in account; verify creator badge/follow |
| Notification deletion | Actual routed `NotificationsScreen` had Archive but no Delete/Clear All | Per-item Delete with confirmation, menu Clear All with confirmation and owner-scoped server deletion; updates unread badge and removes stale offline cache | Delete one, then Clear All from a test account |
| Clear-all semantics | Old repository deleted only non-archived rows in 100-item batches | One owner-scoped PostgREST DELETE removes archived and unarchived rows atomically; existing `notifications_delete_own` RLS also limits to current user | Confirm archived are removed and other accounts unaffected |

## Live backend read-only verification

- `public.notifications` has owner-only RLS SELECT/UPDATE/DELETE policies (`auth.uid() = user_id`). The new DELETE is explicitly scoped by the signed-in user's ID. **No notification was deleted by this audit.**
- `public.users` has owner-only RLS SELECT; using it to display *another* user's public role is unreliable. `public.profiles` has an authenticated read grant; optional creator data is held in `public.creator_profiles` with a public-read policy. We did **not** broaden these grants or expose sensitive user fields.
- Vercel config files already rewrite unknown paths to `index.html`, supporting SPA navigation when the destination Flutter route exists.
- Room sharing continues to use canonical `/live-room/:id`, which is routed.

## Automated regression coverage added

- `flutter/test/public_profile_cross_user_test.dart`: another user's public identity still loads if optional stats fail and owner-only users data is inaccessible.
- `flutter/test/share_destination_links_test.dart`: canonical podcast, episode, creator, live room, playlist and audiobook links plus timestamp/referral checks.
- `flutter/test/live_share_link_resilience_test.dart`: room link remains available if optional analytics/invite services fail.

## Known limitations and release gates

- The generic `ShareContentType.communityPost` helper can emit `/post/:id`, but no community-post-specific share control or route was found. Do **not** claim post deep links work until a real post detail route and backend lookup are implemented.
- The app's public profile and episode links currently still follow the app router's signed-out onboarding/sign-in policy. Validate that post-login destination restoration works; public anonymous content browsing is a distinct product decision and may require separate RLS/grant review.
- A copy or native chooser being opened does not prove the destination recipient can resolve/pay/play the linked content. Validate from a second signed-in account and an unauthenticated browser.
- These new files and modifications have **not** been run through `flutter analyze`, `flutter test`, or web build in this conversation. The previous successful **195-test** gate covers the *prior* local tree, not this audit.
- No GitHub Actions repair, store credentials, Paystack/mobile money work, mobile signing, production web deployment or merge was performed.

## Local handoff

Preserve all worktree edits in `D:\Projects\EcoCast` and `D:\Projects\EcoCast-Validation`. Back up changed files, selectively restore updated files from `origin/fix/web-profile-privacy-rpc-20261107`, format them, run focused tests, full analyzer/tests/web release build, then real Chrome end-to-end.

