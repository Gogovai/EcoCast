# EcoCast — Google Play Store Checklist

**Status legend:** ✅ done/verified · ⬜ to do (with note)

---

## 1. App Identity & Assets

| Item | Status | Notes |
|---|---|---|
| Application ID (`io.ecocast.app`) | ✅ | `android/app/build.gradle.kts` |
| App name | ✅ | "EcoCast" |
| App icon (512×512 + adaptive) | ⬜ | Need adaptive icon + legacy icon set |
| Feature graphic (1024×500) | ⬜ | Required for store listing |
| Screenshots (phone, ≥2; tablet optional) | ⬜ | Capture after audio engine lands |
| App category | ✅ | Audio → Podcasts |
| Contact email + website | ⬜ | Set in Play Console |
| Short description (≤80 chars) | ⬜ | e.g. "Podcasts, live rooms & creator economy" |
| Full description (≤4000 chars) | ⬜ | |

## 2. Build & Signing

| Item | Status | Notes |
|---|---|---|
| Release build | ✅ | `flutter build apk --release` → 57.7 MB |
| App Bundle (AAB) for Play | ⬜ | `flutter build appbundle` (required for new apps) |
| Upload keystore | ⬜ | Create dedicated release keystore; store safely |
| Signing config in Gradle | ⬜ | Reference keystore from `key.properties` (not committed) |
| Version codes / names | ⬜ | Bump per release; `versionCode` monotonic |
| minSdk / targetSdk | ✅ | Flutter defaults; verify target = latest Play requirement |
| 64-bit support | ✅ | Flutter ARM64 + x64 by default |

## 3. Compliance

| Item | Status | Notes |
|---|---|---|
| Privacy Policy URL | ⬜ | Legal page in app + Play Console; required |
| Data Safety form | ⬜ | Declare collected data (email, name, usage) |
| Content rating questionnaire | ⬜ | Likely "Everyone / Everyone 10+" — complete it |
| Children's privacy (COPPA) | ⬜ | If targeting <13, declare it |
| User-generated content | ⬜ | Comments/live rooms = UGC → declare moderation controls |
| Account deletion policy | ✅ | In-app self-service delete (`delete_account` RPC) — must also match Play requirement |
| Ads / In-app purchases | ⬜ | Coin purchases → declare IAP; no ads |

## 4. Technical

| Item | Status | Notes |
|---|---|---|
| Release ProGuard rules | ✅ | `proguard-rules.pro` present |
| Internet permission | ✅ | Required by Supabase |
| Deep links | ⬜ | Verify `intent://` scheme `io.ecocast.app` |
| Google OAuth SHA-1/SHA-256 | ⬜ | Register release signing cert in Google Cloud + Supabase |
| Background audio | ⬜ | Only after audio engine ships |
| Crash reporting / analytics | ⬜ | Add Crashlytics (or Sentry) for production |

## 5. Testing Rollout

| Item | Status | Notes |
|---|---|---|
| Internal testing track | ⬜ | First upload to internal testing |
| Closed testing (14-day) | ⬜ | Required for new personal accounts |
| Test on device matrix | ⬜ | Minimum Android 8+ representative devices |
| In-app update flow | ⬜ | Optional |

---

## Blocking items (in order)

1. Audio engine (player is simulated)
2. Release keystore + AAB signing
3. Privacy policy + Data Safety form
4. Store assets (icon, feature graphic, screenshots)
5. Play account testing requirements (14-day closed test for new accounts)
