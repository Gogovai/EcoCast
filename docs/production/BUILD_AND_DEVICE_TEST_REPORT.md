# EcoCast build and device test results — 2026-11-07

**Commit audited:** `7999c3e633412b2692ec1b9c75d72089a00dec7d` (`audit/full-ecocast-20261106`)
**Host:** Windows 11 Pro 23H2, x64
**Record kept:** every command, environment, and exit code; nothing was piped through a
filtering tool that could mask a failure.

## 1. Environment

| Tool | Version/state | Evidence |
| --- | --- | --- |
| Flutter | 3.47.6 stable (framework 5fc346839b) | `flutter --version` |
| Dart | 3.13.5 | `flutter --version` |
| Android SDK | 37.0.0 (`D:\Dev\Android\SDK`), platform android-37, build-tools 37.0.0, licences accepted | `flutter doctor -v` |
| JDK | Temurin 21.0.12.1 at `D:\Dev\Java\jdk-21` | `java -version`; **note: `bin/jlink.exe` is absent** (trimmed JDK) |
| Chrome | 156.0.8078.80 | `flutter doctor -v` |
| Visual Studio | Community 2026 18.11.3 (Windows 10 SDK 10.0.26100.0) | `flutter doctor -v` |
| Node.js / npm | v24.15.0 / present | `node --version` |
| Supabase CLI | present | `command -v supabase` |
| Deno | **MISSING** | `command -v deno` → edge function unit tests not runnable locally |
| adb | `D:\Dev\Android\SDK\platform-tools` but not on `PATH` | filesystem check |
| Xcode / CocoaPods | absent (Windows host) | n/a |
| Devices | Windows, Chrome, Edge only — **no Android/iOS device or emulator** | `flutter doctor -v` device list |

## 2. Builds executed

| Target | Command | Result | Notes |
| --- | --- | --- | --- |
| Web (release, `--no-tree-shake-icons`) | `flutter build web --release --no-tree-shake-icons` | **PASS** | `√ Built build\web` in 46.6 s; `build/web` directory created |
| Android debug APK | `flutter build apk --debug` | **BLOCKED** | Gradle `:app_links:compileDebugJavaWithJavac` → `jlink executable D:\Dev\Java\jdk-21\bin\jlink.exe does not exist` (trimmed JDK). No source issue. |
| Windows release | `flutter build windows --release` | **BLOCKED** | `Building with plugins requires symlink support.` Developer Mode disabled. |
| iOS | — | **NOT RUN** | No macOS/Xcode on this host |

## 3. Debug log highlights

- Android: FAILURE exit 1 with the `jlink` error above; 3m 25s.
- Web: BUILD SUCCESS, 46.6 s.
- Windows: exit 1, symlink/Dev-Mode message.

## 4. What is and is not established

- **Established:** the web release build compiles and produces `build/web`.
- **Not established:** any signed APK, iOS binary, Mach-O Windows app, or on-device
  behaviour; Android/Windows/iOS builds are fully blocked by the toolchain/host policy,
  not by this application's source.
- **Remediation stated in full:** install a complete Temurin JDK 21 (with `jlink.exe`) and
  point Flutter at it via `flutter config --jdk-dir`; enable Developer Mode on Windows or
  build on a symlink-enabled image.

## 5. Output locations (not production runs)

Web artifacts: `flutter/build/web/` (release). Android: no APK produced. Windows: no
`runner/Release` produced. All artifacts produced by the commands above are local scratch,
not store artifacts.
