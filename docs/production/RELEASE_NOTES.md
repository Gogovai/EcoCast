# EcoCast — Release Notes

> **STATUS: HISTORICAL SNAPSHOT (August 5, 2026, `1.0.0-rc.1`).**
> These release notes describe the codebase as of August 5 and are kept for
> the record. Substantial work has landed since (payments, Paystack, push,
> OAuth, environment separation — see `README.md` in this directory).

**Version:** 1.0.0-rc.1 (production candidate)
**Date:** August 5, 2026

---

## Overview

EcoCast is a podcast + live audio platform: discover and play podcasts,
follow creators, join live rooms with comments/reactions/gifts, and — for
verified creators — publish podcasts, host live rooms, and earn from the
creator economy.

This release candidate is the result of a full production-hardening pass:
every placeholder, mock repository, fake API, dead button, and "coming soon"
toast that could be made real has been replaced with a Supabase-backed
implementation.

---

## What's New in 1.0.0-rc.1

### Live
- **Go Live** now creates a real room (persisted via RLS to `live_audio_rooms`)
  and drops you into host mode with the full control panel.
- **Room cards open the live room** — audience HUD (speakers, listeners,
  telemetry), live comments with replies, emoji reactions, gift animations,
  and the statistics panel. Previously they showed an "Opening…" toast.
- Dead legacy room-card code removed from the Live tab.

### Account
- **Delete Account** — self-service deletion now works through a secure
  `SECURITY DEFINER` RPC (`delete_account`), with cascading cleanup of all
  user data. Previously it crashed on an unsupported SDK call.
- Email verification state is handled in the register flow; listeners are
  created by default and creator onboarding happens later from Settings.

### Player
- **Shuffle** and **Repeat** (off / all / one) are now functional transport
  controls instead of dead buttons.
- Position is saved without inflating play counters (`savePosition`), and
  resume position is restored per episode ("Continue Listening").
- Fixed a name collision that broke compilation of the repeat button.

### Creator tooling
- Upload Podcast / Episode use the real OS file picker (`file_selector`) —
  cover art, banner art, and audio files are picked from disk, not fake paths.
- Studio quick-action tiles navigate to their real destinations; analytics
  range selector is honored; charts no longer crash on empty data.

### Placeholders removed
- Withdrawal page (was a bare `Text`) → full wallet-backed page.
- Gift combo bundles implemented; connectivity ping now queries a real table.

---

## Integration Notes

- Requires Supabase project credentials (`--dart-define SUPABASE_URL`,
  `SUPABASE_ANON_KEY`) and the migration set in `flutter/supabase/migrations/`.
- Google/Apple sign-in require enabling OAuth providers in the Supabase
  dashboard and registering the Apple URL scheme `io.ecocast.app`.
- Android release APK builds at 57.7 MB; web build succeeds.

---

## Known Issues

See **REMAINING_ISSUES_REPORT.md** for the full list. Headline items:

- Audio playback is simulated (no audio engine/background playback yet).
- Creator verification document upload, playlists, comment reporting, push
  notifications, and payments are not yet backend-backed.
- Live discovery feed is curated demo content (rooms still open for real).
- iOS build requires macOS.

---

## Validation

- `flutter analyze` — 0 issues
- `flutter test` — 20/20 passing
- `flutter build apk --release` — success (57.7 MB)
- `flutter build web` — success
