# EcoCast Build and Device Test Report

**Audit date:** 2026-11-07
**Repository:** https://github.com/Gogovai/EcoCast
**Audit worktree:** `D:\Projects\EcoCast-audit-wt`
**Audit branch:** `audit/ecocast-complete-20261106`
**Baseline commit:** `7999c3e633412b2692ec1b9c75d72089a00dec7d` (`origin/master`)

## 1. Environment

| Item | Result |
|---|---|
| Host OS | Windows 11 Pro 64-bit, 23H2, build 22631.6199 |
| Flutter | 3.47.6 stable, framework `5fc346839b`, engine `692136cb65` |
| Dart | 3.13.5 |
| Git | 2.55.0.windows.3 |
| Node / npm | 24.15.0 / 11.12.1 |
| Supabase CLI | 2.117.0 |
| Deno | 2.9.6 (invoked through `npx`) |
| Java | Temurin OpenJDK 21.0.12.1 LTS |
| Android SDK | 37.0.0, build-tools 37.0.0, licenses accepted |
| Android emulator | Emulator binary 36.6.11.0 installed; no AVD configured |
| Chrome / Edge | Chrome 156.0.8078.80 / Edge 156.0.4314.58 |
| Visual Studio | Community 2026 18.11.3, Windows SDK 10.0.26100.0 |
| Xcode / CocoaPods | Not available (Windows host) |
| Docker | Not available |

`flutter doctor -v` reported no top-level issues, but it does not verify that the configured JDK contains `jlink.exe`. That omission is the cause of the Android build failure below.

## 2. Build Results

| Target | Command | Result | Duration | Evidence |
|---|---|---|---|---|
| Web (default release) | `flutter build web --release` | **FAIL** | 430.9 s compile | Icon tree-shaking error at `lib/core/theme/icon_tokens.dart:149` |
| Web (project CI command) | `flutter build web --release --no-tree-shake-icons` | **PASS** | 416.6 s (final audit-worktree run) | `build/web/main.dart.js`, 5,839,102 bytes |
| Android debug | `flutter build apk --debug` | **FAIL (environment)** | 175.9 s | `JdkImageTransform` cannot find `D:\Dev\Java\jdk-21\bin\jlink.exe` |
| Android release | `flutter build apk --release` | **NOT RUN** | - | Same missing-`jlink` blocker; running it would repeat the debug failure |
| Windows desktop release | `flutter build windows --release` | **FAIL (environment)** | - | `Building with plugins requires symlink support. Please enable Developer Mode.` |
| iOS simulator | `flutter build ios --simulator --debug --no-codesign` | **NOT RUN** | - | Requires macOS/Xcode |
| macOS | n/a | **NOT RUN** | - | Requires macOS |

### 2.1 Web: default command failure

The default release command fails because `IconTokens` resolves icons through `_PhosphorIconBuilder.call`, which constructs `IconData` at runtime:

`lib/core/theme/icon_tokens.dart:148-158`

Flutter's web icon tree-shaker rejects non-constant `IconData` instances. The project already accounts for this: `.github/workflows/ci.yml:64` and `.github/workflows/firebase-deploy.yml:33` use `--no-tree-shake-icons`, and `flutter/build.sh` does the same. The flag-based build passed.

This is a known limitation of the current icon abstraction, not a new regression. A future cleanup can replace the runtime builder with `phosphor_flutter`'s const icon data or keep the documented CI flag.

### 2.2 Android: environment failure

```
Execution failed for task ':app_links:compileDebugJavaWithJavac'.
> Could not resolve all files for configuration ':app_links:androidJdkImage'.
   > Failed to transform core-for-system-modules.jar ...
      > jlink executable D:\Dev\Java\jdk-21\bin\jlink.exe does not exist.
```

The configured `JAVA_HOME` is `D:\Dev\Java\jdk-21`, but that installation does not contain the JDK `jlink` tool required by Gradle's `JdkImageTransform`. `java -version` works because the runtime is present; the build toolchain is incomplete.

Required remediation:

1. Install a full JDK 21 distribution that includes `bin\jlink.exe` (for example Temurin 21 JDK, not a JRE-only package).
2. Point Flutter at it: `flutter config --jdk-dir="C:\path\to\jdk-21"`.
3. Verify `C:\path\to\jdk-21\bin\jlink.exe` exists.
4. Re-run `flutter build apk --debug` and `flutter build apk --release`.

### 2.3 Windows: environment failure

Flutter's Windows plugin build requires symlink support. Developer Mode is disabled on this host. Enabling Developer Mode (`start ms-settings:developers`) is a system-level change and was not performed without approval. Windows runtime testing is therefore blocked.

## 3. Devices and Runtime Testing

`flutter devices` reported:

- Windows desktop (`windows-x64`)
- Chrome (`chrome`)
- Edge (`edge`)

`flutter emulators` reported no available AVDs. No physical Android device was connected.

Runtime/manual testing results:

| Area | Status | Reason |
|---|---|---|
| Android app launch and navigation | **NOT RUN** | APK build blocked; no emulator/device |
| Windows desktop launch | **NOT RUN** | Windows build blocked by Developer Mode requirement |
| Chrome release smoke | **PARTIAL** | Local release bundle loaded and reached `#/onboarding`; no Supabase config was supplied, and the app logged `Bad state: Supabase is not configured` |
| Edge manual smoke test | **NOT RUN** | Chrome smoke only; no configured staging account or backend |
| Microphone/camera permissions | **BLOCKED** | No device/emulator; LiveKit credentials unavailable |
| Background audio and playback | **BLOCKED** | No device; media assets and sandbox accounts not supplied |
| Deep links (cold/warm start) | **BLOCKED** | Requires installed build and device; Android `assetlinks.json` is absent from the repository and iOS associated-domains entitlements are missing |
| Push notifications | **BLOCKED** | Requires FCM/APNs credentials and a device |
| Payment sandbox flows | **BLOCKED** | Requires Stripe/Paystack sandbox credentials and test customers |

Static analysis and widget/unit tests were executed instead; see `END_TO_END_TEST_RESULTS.md`.

Static configuration review found Android `autoVerify` declarations for seven
`ecocast.vercel.app` path prefixes, but no repository `assetlinks.json`. Android
verification needs the deployed association file and the release signing
certificate SHA-256. Both iOS entitlements contain only push-notification
settings; no associated-domains entitlement or site association file was found.
The deployment domain and release identifiers were not verified, so no claim is
made about live-domain configuration.

### 3.1 Chrome release smoke

The release build was served locally and opened in Chrome. The page title was
`EcoCast`, Flutter web elements initialized, and the route reached
`#/onboarding`. The build used demo mode because no Supabase URL/key or staging
account was supplied. Runtime logs included
`Bad state: Supabase is not configured` during Firebase-service initialization.
This confirms bundle startup and initial routing only; no authenticated,
backend-dependent or full user journey was validated. No real-device testing
was performed.

## 4. Logs

- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\flutter_build_web_audit.log`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\flutter_build_web_noshake.log`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\flutter_build_apk_debug.log`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\flutter_build_windows.log`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\flutter_doctor.log`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\flutter_test_coverage.log`

## 5. Build Verdict

- Web release is buildable and CI-compatible using the repository's documented `--no-tree-shake-icons` flag. Local Chrome startup reached onboarding in demo mode, but staging-backed runtime behavior remains unverified.
- Android build is **BLOCKED by an incomplete local JDK**, not by application code.
- Windows build is **BLOCKED by Developer Mode/symlink policy**.
- iOS/macOS and all physical-device E2E testing are **NOT RUN**.
