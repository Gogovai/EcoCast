# EcoCast — Performance Checklist

**Status legend:** ✅ verified in code · ⬜ to do · ⚠️ partial

---

## 1. Rendering & Rebuilds

| Item | Status | Notes |
|---|---|---|
| Tabs preserve state | ✅ | `StatefulShellRoute.indexedStack` — no rebuild on tab switch |
| No unnecessary `setState` | ✅ | Riverpod-driven state; `setState` confined to local UI toggles |
| Riverpod rebuild scope | ✅ | `ref.watch` granular; `autoDispose` for ephemeral futures |
| Hero animations scoped | ✅ | Player artwork hero; `RepaintBoundary` isolates rotating disc |
| Const/const constructors where possible | ✅ | App-wide |
| Avoid jank on list scroll | ✅ | `ListView.separated`, `GridView.builder` (lazy) |
| Animated widgets bounded | ⚠️ | Realtime-driven counters (listeners) rebuild on events — capped by telemetry cadence |

## 2. Data & Network

| Item | Status | Notes |
|---|---|---|
| Lazy loading / pagination | ⚠️ | Queries `.limit(50)`; no infinite scroll yet — add cursor pagination for feeds at scale |
| Image caching | ✅ | `AppNetworkImage` (cached network image path); sized queries (`w=496`) |
| Realtime channels cleaned up | ✅ | `controller.onCancel → removeChannel`; notifier `ref.onDispose` cancels subs |
| Batched queries | ✅ | `inFilter` for host/user lookups; single `get_creator_dashboard` RPC for dashboards |
| Debounced search | ⚠️ | Discover filters locally; add debounce + server `ilike` search at scale |
| Offline behavior | ⚠️ | `offline_cache_repository` exists + connectivity service; full offline playback pending |
| Data saver toggle | ✅ | Settings flag persisted |

## 3. Memory & Lifecycle

| Item | Status | Notes |
|---|---|---|
| Animation controllers disposed | ✅ | `dispose()` overrides (spin, pulse, live glow) |
| Stream subscriptions cancelled | ✅ | Provider `onDispose` + widget `dispose` |
| Controllers closed | ✅ | Mock repos close controllers on dispose |
| Large payloads bounded | ✅ | Feed lists capped; room feeds limited |
| No leaks on tab switch | ✅ | IndexedStack keeps tabs alive; streams only tick while listened |

## 4. Startup & Asset Size

| Item | Status | Notes |
|---|---|---|
| Startup path minimal | ✅ | Splash → auth redirect → shell |
| Lazy route loading | ⚠️ | All routes imported upfront in router; defer heavy screens (player libs) |
| Icon tree-shaking | ✅ | Release build: MaterialIcons 97.9% reduced, CupertinoIcons 98.6% |
| APK size (57.7 MB) | ⚠️ | Acceptable; can trim via `--split-per-abi` (ARM64-only for Play) |
| Web initial load | ⚠️ | Standard Flutter wasm dry-run OK; monitor gzip size |

## 5. Builds

| Item | Status | Notes |
|---|---|---|
| `flutter analyze` clean | ✅ | 0 issues |
| Tests pass | ✅ | 20/20 |
| Release APK | ✅ | 57.7 MB |
| Web | ✅ | builds |
| Split-per-ABI | ⬜ | Enable for Play to cut download size |

---

## Top 5 action items

1. Add cursor pagination to podcast/live feeds.
2. Split APK per ABI for Play delivery.
3. Debounce + server-side search for Discover.
4. Profile hot paths with DevTools (frames, shader jank) on device.
5. Re-verify telemetry stream cadence under load (realtime counters).
