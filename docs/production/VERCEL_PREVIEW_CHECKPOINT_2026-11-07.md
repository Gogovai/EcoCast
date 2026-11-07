# Vercel deployment checkpoint — EcoCast web-first

**Verified November 7, 2026.** This is a metadata checkpoint only. GitHub draft PR #77 remains unmerged.

## Authenticated Vercel discovery

- Project: `ecocast` (`prj_WakDtYjMzTljkSMSAdzApIGPnA1v`) on the connected Hobby account.
- Vercel project API reports `live: false` and framework `null`, with a production domain `ecocast.vercel.app` present. Domain ownership does **not** establish that the latest code is deployed to production.
- Latest inspected Git-preview deployment: `dpl_BZYDGzHmsXHEGExPHxsHjfdnqTpJ`, state **READY**, ref `fix/web-profile-privacy-rpc-20261107`, commit **`e19b2c156a7c657ac33d82cf2b219cf32bf4cb5a`**. Preview URL: `https://ecocast-r2egcf89q-gogovisamuel622-9626s-projects.vercel.app`.
- That preview's commit predates later fixes on the PR branch; **READY does not mean the current HEAD built or passed application tests**. Another earlier preview of commit `17230f6872ee9702f9f7e928620fe1dd8b66d7dd` is **ERROR**. Several rapid intermediate source pushes are CANCELED; cancellation is not proof of a code fault.
- Preview protection is enabled via Vercel SSO (`all_except_custom_domains`); unauthenticated browser probes of the preview/production domains could not establish UI functionality.
- Vercel's build-events endpoint responded with **404 Deployment not found** for both preview ID and hostname, even though the deployment metadata endpoint can read the preview. Do not claim the Vercel build output was inspected.
- Deployment and runtime logging calls using an explicit team scope returned inconsistent not-found/forbidden responses; project information was readable without that scope. Do not change permissions or billing automatically.
- Verified root `vercel.json`: `installCommand: bash build.sh`, `outputDirectory: flutter/build/web`, framework `null`, SPA catch-all rewrite. Root `build.sh` clones Flutter 3.47.2, runs `flutter pub get` and web release build with public `APP_ENV=production` and a matching Supabase URL/key pair. A second `flutter/vercel.json` exists for Flutter-root deployments; do **not** change root directory without checking actual Vercel project settings first.

## Safe go/no-go

1. Run `scripts/validate_ecocast_web.ps1` on the **latest PR HEAD** in local VS Code, fix analyzer/test/build errors and review all local formatter edits before committing.
2. After build passes, allow the Git integration to produce **one latest preview**, check that its Git SHA exactly equals the reviewed branch SHA, and inspect build output in the Vercel dashboard if API events remain unavailable.
3. Test authenticated and anonymous browser views, 320/375/768/1440 responsive layouts, deep links and OAuth callbacks, image uploads, stage requests, stage invitations/mic audio, two-user chat, media playback, and safe account logout. SSO previews may require owner access.
4. **Only promote/release a reviewed build after E2E.** Do not assume `READY`, a domain, a successful webhook or a database health result is proof of a working Flutter web release.
5. If the Vercel Hobby build limit is reached by source pushes, avoid pushing untested fixes individually: batch validated commits and use the existing preview after Git integration becomes available. Do not purchase a plan or bypass account controls without the owner's decision.

Existing deferred work remains: private draft recording Storage, Super Chat financial staging, authenticated privacy cutover, LiveKit Cloud worker, and owner-supplied payment/Play signing secrets.
