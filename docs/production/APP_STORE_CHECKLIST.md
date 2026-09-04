# EcoCast — App Store Checklist

**Status legend:** ✅ done/verified · ⬜ to do (with note)

> ⚠️ iOS cannot be built or verified in this Windows environment. Everything
> below marked ⬜ requires macOS + Xcode + an Apple Developer account.

---

## 1. Identity & Signing

| Item | Status | Notes |
|---|---|---|
| Bundle ID (`io.ecocast.app`) | ✅ | `ios/Runner.xcodeproj` |
| Apple Developer Program membership | ⬜ | Required ($99/yr) |
| App Store Connect app record | ⬜ | Create "EcoCast" |
| Distribution certificate + provisioning profile | ⬜ | Manage in Xcode |
| `flutter build ios --release` | ⬜ | Requires macOS |
| Archive + upload (Transporter / Xcode) | ⬜ | |

## 2. Capabilities & Entitlements

| Item | Status | Notes |
|---|---|---|
| Sign in with Apple entitlement | ⬜ | `com.apple.developer.applesignin` — required for Apple sign-in |
| Apple URL scheme `io.ecocast.app` | ⬜ | `Info.plist` `CFBundleURLTypes` (deep-link callback) |
| Push notifications capability | ⬜ | Only when push ships (FCM/APNs) |
| Background modes (audio) | ⬜ | `audio` background mode — only when audio engine ships |
| Network client | ✅ | ATS allows HTTPS (Supabase is HTTPS) |

## 3. Privacy (required by App Review)

| Item | Status | Notes |
|---|---|---|
| Privacy Policy URL | ⬜ | Required in App Store Connect + app |
| Privacy Nutrition Labels | ⬜ | Declare email, name, UGC, purchases, analytics |
| Usage descriptions (`NSPhotoLibraryUsageDescription`, etc.) | ⬜ | Needed only if photo access used; `file_selector` uses the document picker (no permission prompt) |
| Account deletion | ✅ | In-app self-service delete (matches guideline 5.1.1(v)) |
| UGC moderation | ⬜ | Comments/live rooms → report + block controls in place for live; podcast comments report is pending (see Remaining Issues) |

## 4. Store Listing

| Item | Status | Notes |
|---|---|---|
| App name + subtitle | ⬜ | |
| Description | ⬜ | |
| Screenshots (6.7″/6.5″/5.5″ + iPad) | ⬜ | Capture after audio engine lands |
| App icon (1024×1024, no alpha) | ⬜ | |
| App Preview video (optional) | ⬜ | |
| Review notes (demo credentials) | ⬜ | Provide test account + note demo mode |

## 5. In-App Purchases

| Item | Status | Notes |
|---|---|---|
| Coin purchase IAP products | ⬜ | Only when payment provider ships (Stripe or StoreKit) |
| Premium subscription product | ⬜ | |
| App Review sandbox testers | ⬜ | |

## 6. Release

| Item | Status | Notes |
|---|---|---|
| Version 1.0.0-rc.1 | ⬜ | First TestFlight build |
| Internal + external testers (TestFlight) | ⬜ | |
| Export compliance | ⬜ | Standard HTTPS only — no encryption questions beyond default |

---

## Blocking items (in order)

1. macOS build environment + Apple Developer account
2. Sign in with Apple entitlement + URL scheme (already referenced by code)
3. Privacy nutrition labels + privacy policy
4. Audio engine (player is simulated) before external testing
5. IAP products if coins are sold via App Store
