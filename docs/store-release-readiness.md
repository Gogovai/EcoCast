# EcoCast — App Store and Google Play release package (draft)
Updated 2026-11-06. This is a release preparation artifact, NOT proof of store approval.

## Listing copy
- App name: EcoCast
- Subtitle / short description (proposed): Podcasts, creators and live audio conversations.
- Full description (draft):
  Discover podcasts, follow creators, and join live audio conversations on EcoCast. Listen to episodes, explore new shows, take part in live rooms, and support creators. Creators can publish episodes and host interactive audio sessions. Optional subscriptions and purchases may be available where configured. Features vary by account, device and region.
- Category proposal: Entertainment or Music & Audio. Owner must confirm final classification.
- Support email and website: **OWNER MUST PROVIDE VERIFIED PUBLIC CONTACTS**.
- Privacy policy URL: **OWNER MUST PROVIDE LIVE PUBLIC URL AND LEGAL APPROVAL**.
- Terms of service URL: **OWNER MUST PROVIDE LIVE PUBLIC URL AND LEGAL APPROVAL**.

## Store privacy / data-safety inventory requiring owner confirmation
Confirm actual collection, transmission, retention, sharing and deletion for: email and account ID, display name/profile photos, microphone/live audio, recorded audio, creator uploads, messages/comments, follows, device push tokens, device identifiers, analytics/crash diagnostics, payments/subscription status, and any age verification fields. Do not submit speculative disclosures.

## Permissions and platform settings observed
- Android app ID: `com.ecocast.ecocast`. Release signing reads `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` and fails if missing.
- Android: INTERNET, RECORD_AUDIO, MODIFY_AUDIO_SETTINGS, BLUETOOTH_CONNECT, POST_NOTIFICATIONS, WAKE_LOCK, foreground media playback service, boot completed.
- iOS: NSMicrophoneUsageDescription for live voice rooms; background modes audio and remote-notification.
- OAuth callback scheme: `io.ecocast.app` on both platforms. Provider-side callback registration must match.
- Flutter pubspec version currently `1.0.0+1`; owner must approve release version/build numbering.
- Firebase Android config may be absent; build conditionally applies Google Services plugin. Do not claim push readiness without configured app and delivery test.

## Required real assets and checks
1. Launch the actual release app on Android and iOS devices; capture screenshots of onboarding, home, podcasts, live room, creator studio, player and account screens. No fabricated screenshots.
2. Confirm account deletion is discoverable in-app and functions, with policy-compliant handling of associated data.
3. Confirm music/content rights, recording consent and moderation/reporting flows with legal review.
4. Test microphone prompt, background playback, remote push permission and OAuth callback on devices.
5. Generate Android AAB using owner-controlled upload keystore; validate signing and installability.
6. Generate iOS IPA on macOS/Xcode using owner Apple Developer provisioning; validate TestFlight install.
7. Confirm privacy policy, terms, support URL, support email, content rating, age suitability, in-app purchases, store billing policies and jurisdictional compliance.
8. Complete Google Play Data safety and Apple App Privacy declarations from verified data flows.
9. Supply store artwork, icon, feature graphic and device-specific screenshots from actual builds.
10. Review both stores' latest submission requirements at submission time.

## Status
- Listing copy: DRAFT.
- Source manifest/Gradle review: INSPECTED.
- Legal/privacy: OWNER/LEGAL APPROVAL REQUIRED.
- Screenshots: NOT CAPTURED.
- Signing/builds: NOT RUN; owner credentials and build machines required.
- Store submission: NOT ATTEMPTED.
