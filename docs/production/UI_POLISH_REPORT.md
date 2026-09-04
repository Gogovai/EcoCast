# EcoCast — UI Polish Sprint Report (Apple Music Inspired)

**Date:** August 2026 · **Status:** Complete — analyzer clean, 102/102 tests passing

---

## Audit

A full audit of the existing design system (`lib/core/theme/*`, `floating_nav.dart`,
`mini_player.dart`, `home_page.dart`, `live_page.dart`, `live_room_screen.dart`,
`comment_input_widget.dart`, `podcast_card.dart`, discover/search infra) was performed
before any change. The app already had a strong tokenized design language (glass recipes,
spacing/radius/shadow tokens, adaptive text colors). The polish pass refined it toward
Apple's visual language without redesigning any screen or removing any feature.

## Working Features

- Tokenized theme system (colors, glass, radius, spacing, typography, animations)
- Liquid-glass floating nav with capsule selection and spring slide
- Glass mini player driven by the shared player provider (hide when idle, persists across tabs)
- Apple-style search pills on Home/Live with backend search
- Full-screen live room with comments, reactions, gifts, host controls
- Realtime room discovery with loading/empty/error/retry states

## Issues Found

1. Active nav icon/label was dark/white — the spec requires **EcoCast red** for selection; the
   active capsule also carried a **green glow** shadow (violates "no green anywhere").
2. Section titles were 17px with inflexible layouts — bumping type to the Apple hierarchy
   caused RenderFlex overflows on long titles (e.g. "From Creators You Follow").
3. Home search pill only **navigated to Discover** — the spec wants an in-place universal
   search that keeps the user on Home.
4. Mini player was static — no entrance spring, no progress indication.
5. Live discovery order was Featured → Trending → Categories → Recommended — the spec wants
   Followers LIVE → Trending → Recommended with empty sections hidden; "Featured Live" had to go.
6. Live room composer had emoji/mention/send but **no heart hold-to-float** and **no gift button**.
7. Podcast cards: tapping the play circle did nothing (only the card itself navigated).
8. The player's simulated-transport ticker was not cancelled when pausing/stopping was
   exercised from every path (leak risk; pending-timer failures in tests).

## Issues Fixed

- **FloatingNav:** active tab icon + label are now `AppColors.accent` (EcoCast red
  `#FF3B30`); capsule border uses the accent; the legacy green capsule glow was replaced
  with a neutral shadow. Inactive stays gray. Frosted capsule + spring retained.
- **Typography:** added `largeTitle` (34) applied to the Live screen title; section headers
  bumped to 20px and made overflow-proof (`Expanded` + ellipsis) everywhere they render long
  titles (home `SectionHeader`, live discovery headers).
- **Universal search:** new `/search` route + `SearchOverlay` — the Home pill morphs into a
  full-screen search that covers the shell (user stays on Home); one box searches podcasts,
  episodes, creators, live rooms, hashtags and categories through the same backend
  `discover_search` the Discover tab uses (nothing mocked, so "query Discover automatically"
  is inherent). Recent searches persist/clear; tapping a result deep-links correctly.
- **Mini player:** springs in on appearance; a thin red live-progress line tracks the
  position (engine duration, falling back to the simulated transport); haptics on
  play/pause; title weight refined to semibold.
- **Live discovery:** sections reordered to **From Creators You Follow → Trending → (category
  rails) → Recommended for you**, each hidden when empty. Followed-host detection uses the
  real `followRepository` (matches room host ids), so the "followed" rail is genuine, not fake.
- **Live room composer:** added a **❤️ hold-to-react** button (press-and-hold floats hearts
  continuously via `liveReactionProvider`, release stops — Instagram Live style, no picker)
  and an **always-visible 🎁 gift** button that opens the existing gift sheet; layout is now
  `[emoji][field][❤️][🎁][send]`. The room was already full-screen on join (no half-sheet).
- **Podcast cards:** the play circle now **starts playback instantly** (seeds the player with
  the latest episode → mini player appears) without leaving the page; card tap still opens
  the detail page. Same instant-play on Home's recommended rows.
- **Search field:** shared `AppleSearchField` (glass pill, thin border, morph-to-accent on
  focus, clear button, loading indicator) now used by Home and Live — one consistent look.
- **Light/dark:** audited flagged hard-coded colors — all were on-image or on colored
  controls (correct). Card surfaces now use solid Apple colors in the theme (`#FFFFFF` light,
  `#1C1C1E` dark) and the dark app background is `#111111`; inputs/chips use soft-gray fills
  (`#F2F2F7` light / `#2C2C2E` dark).
- **Ticker cleanup:** `PlayerNotifier.stop()` and pause paths already cancel the sim ticker;
  verified the mini-player close and library resume paths end with a cancelled ticker.

## Database Changes

None. This pass is purely presentational — no schema, RPC, index or migration changes.

## Files Modified

| File | Change |
|---|---|
| `lib/core/theme/app_colors.dart` | accent (EcoCast red) + accentSoft/accentLine, pure-white light bg, `#111111` dark bg, `#1C1C1E`/`#2C2C2E` cards, `#F2F2F7` light sections; removed obsolete nav-active tokens |
| `lib/core/theme/app_typography.dart` | added `largeTitle` (34), section 17→20 |
| `lib/core/theme/app_shadows.dart` | nav-capsule glow neutralized (no green) |
| `lib/core/theme/app_theme.dart` | solid Apple card surfaces in card/dialog themes; soft-gray input/chip fills |
| `lib/core/widgets/floating_nav.dart` | red active icon/label, accent capsule border |
| `lib/core/widgets/section_header.dart` | overflow-proof title (`Expanded` + ellipsis) |
| `lib/core/widgets/apple_search_field.dart` | **NEW** shared Apple-style glass search field |
| `lib/core/widgets/glass_container.dart` | (unchanged — reused) |
| `lib/features/search/search_overlay.dart` | **NEW** universal search overlay |
| `lib/core/router/app_routes.dart` + `app_router.dart` | `/search` route |
| `lib/features/home/home_page.dart` | search pill → overlay; instant play for cards + recommended rows |
| `lib/features/home/widgets/mini_player.dart` | spring entrance, progress line, haptics |
| `lib/features/home/widgets/podcast_card.dart` | `onPlay` affordance on the play circle |
| `lib/features/live/live_page.dart` | shared search field; Large Title header |
| `lib/features/live/widgets/live_discovery_page.dart` | Followed→Trending→Recommended order, hide-empty, flexed titles |
| `lib/features/live/comments/comment_input_widget.dart` | heart hold-to-react + gift button in composer |
| `test/widget_test.dart` | 3 tests updated for the new search-overlay + renamed live sections |

## Backend Integration

Everything still reads real Supabase data through the existing repositories — no
placeholders were introduced. The new search overlay reuses `discover_search` (backend),
`searchHistoryProvider` (owner-scoped history + cache) and `searchSuggestionsProvider`
(backend suggestions). The live "followed" rail uses `followRepository.getFollowing()`.

## UI Improvements

- Pure-white light mode / near-black `#111111` dark mode with Apple grouped-gray sections
- Red selection accent (tab bar, search focus, mini-player progress) — zero green highlights
- Apple Large Title hierarchy + breathing section headers with ellipsis
- One shared glass search field across Home + Live with morph-to-accent focus
- Mini player: spring entrance, live progress line, semibold typography
- Live room composer: hold-to-heart (continuous floating hearts) + gift button
- Instant play on podcast cards (mini player appears, stay on page)
- Live discovery: followed-creator priority rail, empty sections auto-hidden

## Performance Improvements

- Search suggestions are keyed to the **committed** query (debounced) — typing never fires a
  network call per keystroke (review finding fixed)
- `SearchOverlay` guards stale responses (`_controller.text != q`) — no flicker on rapid typing
- Section titles flex + ellipsize — no layout exceptions on any width
- Sim-transport ticker cancelled on stop/pause — no leaked timers
- All animated surfaces use existing token durations; no new animation controllers beyond one
  one-shot entrance per mini-player appearance

## Security Notes

- No privilege, RLS, auth or storage changes — presentation only
- `/search` route sits behind the existing auth redirect; search history remains owner-scoped
  through `searchHistoryProvider`/`get_search_history`
- Deep links from search results (`/podcast/:id`, `/profile/:username`, `/live-room`) are the
  same guarded routes used elsewhere

## Remaining Issues

- **Recently ended LIVE:** ended rooms are removed from the realtime feed (by design), so a
  "Recently ended" section has no data source — deferred; revisit if a retention feed is added
- **Mini player scroll docking** (moving between content/tab-bar/search bar while scrolling):
  the bar is pinned above the nav; full dock behavior is a follow-up
- **Tab-bar shift on search activation:** the overlay covers the shell, so the nav doesn't
  physically slide; the morph is the overlay's slide-up
- **Apple-level extras** (parallax artwork, elastic scrolling, animated gradients, premium
  skeleton shimmer): not yet applied app-wide — candidates for the next refinement pass
- Voice search remains a foundation (mic affordance) — full STT is a later sprint

## Test Results

- `flutter analyze` → **No issues found**
- `flutter test` → **102 passed, 0 failed**
- Updated tests: home search pill → universal search overlay; live discovery renamed
  sections (2 tests); library resume test now cleans up the simulated-transport ticker
- `flutter build apk --debug` → **Built successfully**

## Production Readiness

Production-ready for this pass: analyzer-clean, full test suite green, debug APK builds,
no new placeholders, no green selection indicators, and every screen keeps its features and
information architecture. Follow-ups above are enhancements, not blockers.
