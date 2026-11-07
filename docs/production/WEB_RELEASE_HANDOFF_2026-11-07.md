# EcoCast web-first release: source audit, deployment boundary and VS Code handoff

**Checkpoint:** 2026-11-07 UTC
**Repository:** `Gogovai/EcoCast`, draft PR #77 / branch `fix/web-profile-privacy-rpc-20261107`
**Release status:** **HOLD** — this is an audited *source branch*, not a compiled/tested production artifact.

## Correct interpretation of completion

- **Live Supabase, verified:** project healthy; 128 applied migration versions; 7 compatible feature-parity tables restored with RLS; ended-room invariant trigger present; 0 ended rooms marked recording/music-playing; 2 missing FK indexes added and rechecked; anon profile/recording-metadata privileges denied. Active functions include `mobile-money-checkout` v34 and `finalize-live-recording` v28.
- **GitHub branch, not built:** code corrections for web file-picker MIME, podcast artwork, stage invitations, background-audio errors, LiveKit end/recording, responsive four-column live stage, comment overflow, safe production startup, real profile avatar placeholder and honest verification display. Tests were committed, **not run**.
- **External deployments not asserted:** LiveKit Python background-music worker has NOT been deployed; Netlify PR preview is not a verified Flutter release. Vercel project is not live; an earlier PR commit `e19b2c1` is READY in a protected preview while current PR HEAD is newer. See `VERCEL_PREVIEW_CHECKPOINT_2026-11-07.md`. GitHub Actions runner provisioning fails independently. **All nine app Edge Function entrypoint sources matched the active Supabase versions after safely deploying `push-notify` v29 and `rss-feed` v17; function activation is not an E2E success test.**
- **Not safe to cut over yet:** authenticated profile/member RLS restrictions; `super_chats` financial table/coin debit; private recording drafts (objects remain in public audio bucket); historic `fan_clubs` compatibility (old bigint version does not match modern UUID/tier design).
- **Explicit user deferrals:** Paystack/Mobile Money provider secrets and transaction sandbox webhook verification, Play Store signing and listings, and native iOS/Android/Windows release. Never paste a secret into a commit or build command.

## Application-wide source audit — from launch to logout

| Journey | Source review result | Further proof needed |
|---|---|---|
| Startup, branding, splash | Production fail-closed initialization; corrected dead onboarding Skip; avatar picker validates format and 5 MiB bucket cap | Flutter compile, slow/offline/error launch, reload/deep-link |
| Welcome, register, login | Removed duplicated dangling login/register source, restored email/password validation, and added form regression tests; self-only profile RPC | Real email signup, wrong-password, verification and logout on web |
| OAuth / password recovery | Callback/reset routes exist; auth refresh/redirect handling inspected | Google callback URL and PKCE round trip, expired reset |
| Discover, search, navigation | Grids and shell/source reviewed; header avatar has a 48dp tap target | Browser screenshots 320/375/768/1440, typography/keyboard focus |
| Listener & creator profile | Removed fake stock-photo identity and unconditional checkmark; secured empty OAuth initials and contact-field copy; profile editing/read paths inspected | Real avatar upload/cache refresh, creator-role and owner edit |
| Creator Studio / podcast upload | MP3 filename and artwork-picker path fixes on branch; draft/publish controls inspected | MP3/M4A upload, progress, cancel, storage, playback, chapter data |
| Library, history, playlist, player | Repo/data providers and UI available; legacy demo fallback in development remains intentional | Signed-in read/write, empty/offline/error states, skip/speed/seek |
| Live room entry & audio | Entry/host ownership recovery and LiveKit role syncing reviewed | Two real accounts, browser autoplay/mic permissions, disconnect/rejoin |
| Stage invitations / call in | Fixed broken Accept: now calls `respond_stage_invitation`; decline, durable notification, and missed-invite read; co-host invite requires consent before promotion | Host/listener independent sessions, expired/pending/duplicate invites and real mic publish |
| Live stage layout/avatar bubbles | Fixed panel-responsive seats; use actual mic mute flag (not speaking activity) for mic badges; fixed long name/reply overflow; added widget regressions | `flutter test`, screenshots at narrow text scale, semantics/touch audit |
| Live room comments & moderation | Optimistic send rollback and speaker request/error flows reviewed | Two-party chat, pinned/deleted messages, slow mode, bans, reconnect |
| Live recording & room music | MP3 MIME/Egress pending/End flow fixes on branch; Supabase finalize v28 drafts; ended-room trigger active | Real Egress mix/playback, private draft storage, Cloud worker deploy |
| Wallet, Super Chat, donations | Transaction RPC proposal remains staged but missing `super_chats` table; no sandbox debit test | Independent staging, wallet/coin concurrency, duplicate/aborted refunds |
| Notifications, settings & logout | Account settings and auth sign-out navigation reviewed; durable stage-invite notification listener added | Realtime notification, role changes, account deletion and session invalidation |
| Administration, fan clubs, moderation | Role-gated routes, modern tier-backed club model inspected | Staff-only authorization and tenant isolation on real sessions |

Source inspection does **not** replace running Flutter analyzer, widget tests, integration tests or a full browser interaction test. A success claim must be tied to a real execution result.

## Risk register — do not “deploy everything” blindly

1. **Financial critical:** `docs/production/sql/RESTORE_SUPER_CHATS_PENDING.sql` has not been applied. It affects coin balances and creator/platform ledger splits. Test authorization, idempotency, concurrent spend, refunds and duplicate creator wallets in a truly separate staging database before production.
2. **Confidentiality critical:** `finalize-live-recording` drafts exist behind episode RLS, but their `audio` Storage objects are public. Design private upload + signed playback + deliberate publish/promotion before representing unpublished audio as private.
3. **Auth privacy:** `docs/production/sql/WEB_PRIVACY_HARDENING_PENDING.sql` would alter authenticated queries. Test new front-end RPC usage and listener/host/member isolation before switching grants/RLS in production.
4. **LiveKit Cloud:** the corrected Python worker is only in source. Do not claim room music works until LiveKit Cloud deployment and two-user audio test prove it.
5. **Migration divergence:** repository contains 131 Flutter migration files, live DB records 128; three legacy/consolidated repo-only versions require staged CLI reconciliation. Never mark applied without matching live schema.
6. **External release gate:** Flutter runtime unavailable to the GitHub/Supabase connectors; Vercel build rate limits and GitHub Actions runner issues cannot be bypassed by database changes.
7. **Security advisors:** review 19 anon-callable and 116 authenticated-callable SECURITY DEFINER functions individually; check intentional API exposure; enable leaked-password protection in the Supabase Auth dashboard when available. Do not revoke working RPCs indiscriminately.

## Professional UI principles used in the source pass

Flutter [adaptive and responsive design](https://docs.flutter.dev/ui/adaptive-responsive) recommends using a control's actual layout constraints, not global screen orientation, to size it. Flutter [UI accessibility guidance](https://docs.flutter.dev/ui/accessibility/ui-design-and-styling) recommends testing enlarged text, adequate contrast, and minimum 48dp Android touch targets. These are review criteria, not a claim that the app meets every guideline.

## One-command VS Code handoff

Run the committed `scripts/validate_ecocast_web.ps1` from the repo root in **PowerShell** after fetching this branch and installing Flutter. It runs dependency resolution, formatting check, analyzer, all widget tests, web release build and optional Python agent checks; it **stops on failures**. It does not merge, deploy, spend money or print credentials.

After local success, manually test **separate** Chrome/incognito sessions: real signup/login -> Discover -> profile/avatar -> creator episode upload/play -> live room host/listener -> invite/decline/accept/cohost -> microphone sound in listener -> chat/replies/moderation -> mixed music/recording -> preview draft/publish -> settings/logout. Capture browser logs and exact failing files in the PR. Only then review the remaining staging-dependent SQL, LiveKit deployment and final merge.

**Never mark PR #77 ready for review just because a source check passed. Keep release HOLD until every required runtime gate has evidence.**

## Vercel preview/source parity checkpoint

The connected Vercel project reports `live=false`; one older PR commit `e19b2c1` has a READY preview, but this does not contain subsequent Flutter fixes. Build events are inaccessible via the connected API (404), preview is SSO-protected and UI validation is pending. See [VERCEL_PREVIEW_CHECKPOINT_2026-11-07.md](VERCEL_PREVIEW_CHECKPOINT_2026-11-07.md). Keep PR as draft and production unchanged.

## Follow-up code integrity and cleanup

- Found and removed source corruption in both routed Flutter auth screens: incomplete email regexes plus duplicated trailing Dart blocks after the class closing brace. Corrected registration email vs short-password validation; added `auth_form_validation_test.dart`.
- Fixed dead profile onboarding Skip behavior with a tested-by-source navigation route and committed `profile_setup_skip_test.dart`. Avatar input checks JPG/PNG/WebP, non-empty bytes and the live `avatars` bucket's 5-MiB size limit.
- Fixed empty OAuth user initials and contact phone loss on immutable profile changes; added `app_user_identity_test.dart`.
- Fixed silent speaker erroneously showing a muted microphone: UI now reads `isMuted || isForceMuted` instead of voice-activity `speaking`, with a widget regression test.
- Removed unreferenced generated Android QA hierarchy dumps `qa1.xml`–`qa8.xml` and `qa_probe.txt` from the repair branch; retained actual source, fixtures, migrations and design references.
- Refreshed `docs/production/OWNER_CREDENTIALS_LATER_2026-11-07.md` to isolate Paystack/Mobile Money and Play Store secrets the owner will supply later; **no live secrets were changed**.
- Production source/deployment comparison: `push-notify` now v29, `rss-feed` now v17, all other application functions equal the working-branch source. Both retain existing `verify_jwt=false` settings; no live push delivery or external RSS subscriber test was run.
