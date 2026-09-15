# LIVE ROOM UI — Implementation Plan

## Reference Analysis

The reference image shows a mobile live-audio room with this visual hierarchy:

1. **Top header**: Small host avatar (left) + truncated host name + red "Follow" pill | Overlapping listener avatars with "10+" badge + "12" count + chevron-down + X close (right)
2. **Sub-header row**: "Daily Ranking" pill (left) | "Gift 0/1" indicator (right)
3. **Host stage**: Large centered circular host avatar (~100px) with ring border | host name below | "Host" label
4. **Participant grid**: 4×2 grid of participants, each with avatar + name + blue mic-mute badge + gift count
5. **Chat feed**: Left-aligned unified activity stream (messages, joins, host announcements, likes)
6. **Bottom bar**: Text input "Type..." with emoji button | People icon | Music/reaction icon | Gift icon | Send/arrow icon

## Current State vs. Reference

| Element | Current | Reference | Gap |
|---------|---------|-----------|-----|
| Host info | Host avatar + name + HOST badge + mic + share + stats in header | Small avatar + truncated name + ♥ count + Follow button | **Major redesign** |
| Listener controls | Listener row with overlapping avatars in stage section | Overlapping avatars + "12" count + chevron + X in top-right | **Move & restructure** |
| Daily Ranking | Not present | "Daily Ranking" pill below header | **New widget** |
| Gift progress | Gift sheet only | "Gift 0/1" pill in sub-header | **New widget** |
| Host stage | NowSpeakingBanner + SpeakerStrip (horizontal) | Large centered avatar + name + Host label | **Redesign to centered layout** |
| Participant grid | Horizontal SpeakerStrip | 4-column grid with mic badges + gift counts | **New grid widget** |
| Chat feed | Left-aligned with avatar + name + text | Same pattern (already close) | **Minor adjustments** |
| Bottom composer | Text field + mic/raise-hand + gift | Text field + emoji + people + music + gift + send | **Restructure controls** |
| Reaction button | Floating heart on right side | Separate icon in bottom bar (music/reaction) | **Move into bottom row** |
| Close button | HudIconButton (top-left) | X button (top-right) | **Move to top-right** |
| Follow button | Not present | Red pill "+ Follow" | **New widget** |

---

## Files to Modify

### 1. `lib/features/live/widgets/live_room_hud.dart` — **MAJOR REWRITE**

The HUD is the largest change. Currently it contains:
- Top bar (close left, LIVE badge right)
- Header (host avatar + name + HOST badge + mic + listener count + controls)
- NowSpeakingBanner
- SpeakerStrip
- ListenersRow

**New structure (matching reference):**

```
Row [
  // LEFT: Host identity
  Column [
    Row [ small Avatar | Host name (truncated) | red Follow pill ]
    Row [ ♥ 11.2K ]
  ],
  // RIGHT: Listener controls  
  Row [
    Stack [ listener avatars (10+) | "12" count ],
    chevron-down,
    X close (large touch target)
  ]
]

Row [
  // LEFT: Daily Ranking pill
  GlassPill [ "🔥 Daily Ranking" ],
  Spacer,
  // RIGHT: Gift progress
  GlassPill [ gift_icon | "0/1" ]
]
```

**Specific changes:**
- Remove `NowSpeakingBanner`, `SpeakerStrip`, `ListenersRow` from HUD
- Add `_HostHeaderRow` — compact host avatar + name + Follow button
- Add `_ListenerControlRow` — overlapping avatars + count + chevron + close
- Add `_DailyRankingPill` — uses real ranking data or hides when unavailable
- Add `_GiftProgressPill` — reads from giftProvider
- Keep `LiveHostAvatar`, `SpeakingRing`, `MicActivityGlow` — reusable
- Keep `AnimatedCountText`, `formatCount`, `formatCompact` — reused
- Keep `NetworkQualityIndicator`, `NetworkQualityChip` — reused
- Keep `LiveStatsPanel` — toggle overlay
- Keep `RecIndicator` — recording state
- Close button: move to top-right with large touch target (48×48 minimum), SafeArea-aware
- Host mic control: move to bottom control row (not in header)

### 2. `lib/features/live/live_room_screen.dart` — **MODIFY BODY LAYOUT**

The current layout is:
```
Column [
  LiveRoomHud (top),
  Expanded [ Stack [ CommentOverlay, StatsPanel, FloatingReactions ] ],
  Stack [ CommentInput, ReactionFAB ],
]
```

**New layout (matching reference):**
```
Column [
  LiveRoomHud (compact header + ranking/gift row),
  Expanded [ 
    // Host Stage — large centered avatar
    _HostStageSection,
    // Participant Grid — 4-column grid
    _ParticipantGrid,
    // Chat Feed
    Expanded [ LiveCommentOverlay ],
  ],
  // Bottom area: Comment input + controls
  Stack [ CommentInputWidget, ReactionFAB ],
]
```

**Specific changes:**
- Restructure `_LiveRoomBody.build()` to use the new vertical layout
- Add `_HostStageSection` widget (host avatar + name + Host label, centered)
- Add `_ParticipantGrid` widget (4-column Wrap or GridView)
- Keep `FloatingReactionsLayer` overlay
- Keep `LiveStatsPanel` as toggle overlay
- Ensure keyboard behavior is correct (resizeToAvoidBottomInset: false already set)

### 3. `lib/features/live/comments/comment_input_widget.dart` — **MODIFY CONTROLS ROW**

Current order: Text field → Send (inline) → Mic/RaiseHand → Gift

**New order (matching reference):**
```
Row [
  TextField ("Type...") with inline Send button (iMessage-style),
  Emoji button,
  People button (opens participants),
  Music/Reaction button (opens reaction tray or is the reaction FAB),
  Gift button,
]
```

Wait — the reference shows these controls OUTSIDE the text input, as separate circular icons beside it. Let me re-examine.

Reference bottom bar:
```
[ "Type..." text field              🙂 ] [👥] [🎵] [🎁] [➤]
```

The text field is in a pill, then there are 4 separate circular icon buttons to the right.

**Specific changes:**
- Move mic/raise-hand out of the comment input row (they belong in a separate control area or are handled differently)
- Add emoji button (opens emoji picker or serves as decoration)
- Add people button (toggles participant list or opens a sheet)
- Add music/reaction button (replaces the floating reaction FAB — now inline)
- Keep gift button
- Keep send button inside text field (iMessage-style)
- The reaction FAB should move into this row or become the music button

### 4. `lib/features/live/comments/comment_widgets.dart` — **MINOR ADJUSTMENTS**

The comment bubbles are already well-aligned. Changes:
- Ensure presence messages (joins) match reference style (avatar + "Name joined" in muted text)
- Ensure host messages show Host badge clearly
- Ensure "liked the LIVE" messages show with heart icon
- The current `_PresenceMessage` and `_GiftBubble` are close to the reference

### 5. `lib/features/live/widgets/reaction_fab.dart` — **RELOCATE**

Currently a floating heart button on the right side. In the reference, reactions are in the bottom control bar (the music/reaction icon). 

Options:
- Option A: Remove floating FAB, integrate into comment input row as the "music" icon
- Option B: Keep floating but reposition to sit above the bottom controls (as current, but adjust positioning)

**Decision**: Keep the floating reaction FAB but adjust its position to sit beside the bottom control row, matching the reference where it appears as a separate right-side element. The music icon in the bottom bar can open a reaction tray.

### 6. New Widget: `lib/features/live/widgets/live_host_stage.dart`

The centered host stage is a new widget. Structure:
```dart
class LiveHostStageSection extends StatelessWidget {
  // Large centered host avatar with ring
  // Host name (truncated)
  // "Host" role label
  // Uses real Creator data from LiveRoom.host
}
```

- Avatar size: ~100px diameter with SpeakingRing
- Centered horizontally
- Name below in AppTypography.cardTitle weight w700
- "Host" label below name in AppTypography.micro with eco tint

### 7. New Widget: `lib/features/live/widgets/live_participant_grid.dart`

The participant grid replaces the horizontal SpeakerStrip. Structure:
```dart
class LiveParticipantGrid extends StatelessWidget {
  // 4-column grid of participants
  // Each: circular avatar (60px) + name (truncated) + mic badge + gift count
  // Uses real LiveSpeaker data from telemetry
}
```

- 4 columns, 2 rows max (8 visible)
- Each cell: Column [ Avatar (60px) | Name (truncated, 11px) | Row [ mic badge | "0" ] ]
- Mic badge: small blue circle with mic-off icon when muted
- Gift count: small dot + number
- Scrollable if more than 8 participants

### 8. New Widget: `lib/features/live/widgets/daily_ranking_pill.dart`

```dart
class DailyRankingPill extends StatelessWidget {
  // Glass pill with "🔥 Daily Ranking" text
  // Uses real ranking data from backend if available
  // Hides when no ranking data (does not fabricate data)
}
```

### 9. New Widget: `lib/features/live/widgets/gift_progress_pill.dart`

```dart
class GiftProgressPill extends ConsumerWidget {
  // Glass pill with gift icon + "0/1" text
  // Reads from giftProvider for real gift progress
}
```

---

## Detailed Widget Specifications

### Header Layout (matching reference exactly)

```dart
// Top row
Row(
  children: [
    // LEFT: Host identity block
    Row(
      children: [
        // Small host avatar (36px)
        Avatar(photoId: host.avatar, size: 36),
        SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Host name (truncated)
            Text(host.name, maxLines: 1, overflow: TextOverflow.ellipsis, 
                 style: caption/bold/white),
            // Follower/like count
            Row(children: [
              Icon(Icons.favorite, size: 10, color: coral),
              SizedBox(width: 2),
              Text(formatCompact(reactionCount), style: micro/white70),
            ]),
          ],
        ),
        SizedBox(width: 8),
        // Red Follow pill
        Container(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: coral,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text("+ Follow", style: body/bold/white),
        ),
      ],
    ),
    Spacer(),
    // RIGHT: Listener controls
    Row(
      children: [
        // Overlapping listener avatars + count
        Stack(children: [avatars..., count pill]),
        SizedBox(width: 8),
        // Chevron down
        HudIconButton(icon: Icons.keyboard_arrow_down_rounded, ...),
        SizedBox(width: 8),
        // Close button (large touch target)
        GestureDetector(
          onTap: onExitRequest,
          child: Container(
            width: 48, height: 48,
            alignment: Alignment.center,
            child: Icon(Icons.close_rounded, size: 22, color: white),
          ),
        ),
      ],
    ),
  ],
)
```

### Sub-header Row

```dart
Row(
  children: [
    // Daily Ranking pill
    GlassContainer(
      child: Row(children: [
        Text("🔥"), // or fire icon
        SizedBox(width: 4),
        Text("Daily Ranking", style: meta/bold/white),
      ]),
    ),
    Spacer(),
    // Gift progress pill
    GlassContainer(
      child: Row(children: [
        Icon(Icons.card_giftcard, size: 14, color: amber),
        SizedBox(width: 4),
        Text("0/1", style: meta/bold/white70),
      ]),
    ),
  ],
)
```

### Host Stage Section

```dart
Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    // Large centered avatar with ring
    SpeakingRing(
      size: 100,
      speaking: hostSpeaking,
      child: Container(
        width: 100, height: 100,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(shape: BoxShape.circle),
        child: Avatar(photoId: host.avatar, size: 100),
      ),
    ),
    SizedBox(height: 8),
    // Host name (truncated)
    Text(host.name, maxLines: 1, overflow: TextOverflow.ellipsis,
         style: cardTitle/bold/white),
    SizedBox(height: 2),
    // "Host" role label
    Container(
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: eco.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: eco.withValues(alpha: 0.4)),
      ),
      child: Text("Host", style: micro/bold/ecoLight),
    ),
  ],
)
```

### Participant Grid

```dart
// 4-column grid, max 2 rows (8 visible)
Wrap(
  spacing: 12, runSpacing: 16,
  alignment: WrapAlignment.center,
  children: [
    for (final speaker in speakers.take(8))
      SizedBox(
        width: (screenWidth - 48) / 4, // 4 columns with padding
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Avatar with mic badge
            Stack(
              clipBehavior: Clip.none,
              children: [
                Avatar(photoId: speaker.avatar, size: 56),
                // Mic mute badge (bottom-right)
                if (!speaker.speaking)
                  Positioned(right: 0, bottom: 0,
                    child: MicMuteBadge()),
              ],
            ),
            SizedBox(height: 4),
            // Name (truncated)
            Text(speaker.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                 textAlign: TextAlign.center,
                 style: caption/bold/white),
            SizedBox(height: 2),
            // Gift count row
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 6, height: 6, 
                  decoration: BoxDecoration(shape: BoxShape.circle, color: sky)),
                SizedBox(width: 2),
                Text("0", style: micro/white60),
              ],
            ),
          ],
        ),
      ),
  ],
)
```

### Bottom Control Bar

**Decision**: Keep EcoCast's existing controls (Comment → Raise Hand → Mic → Gift) in the bottom row. The reaction button becomes an Instagram-style floating heart button on the right side.

```dart
// The bottom area is a Stack:
Stack(
  alignment: Alignment.bottomRight,
  children: [
    // Main control row: Comment field → Raise Hand → Mic → Gift
    CommentInputWidget(...),
    // Instagram-style floating reaction (right side, above the control row)
    Positioned(
      right: AppSpacing.xs,
      bottom: AppSpacing.s + AppSpacing.xxl,
      child: LiveReactionFloatingButton(...),
    ),
  ],
)
```

The `CommentInputWidget` keeps its current structure:
- Text field with inline send (iMessage-style)
- Raise hand button (viewers only)
- Mic toggle button (host/speakers only)
- Gift button

The `LiveReactionFloatingButton` remains as the floating Instagram-style heart reaction on the right side. It is NOT part of the bottom control row — it sits adjacent to it, matching the reference where reactions flow upward from the right edge.

---

## Responsive Design

### Mobile (< 600px)
- Follow the reference layout exactly
- 4-column participant grid
- Full-width chat feed

### Tablet (600-900px)
- Max-width container (480px centered)
- Same layout proportions
- Larger touch targets

### Desktop Web (> 900px)
- Centered container (420px max-width, matching the phone shell)
- Same visual hierarchy
- The room should NOT stretch across the entire monitor
- Dark backdrop behind the centered container

---

## Data Flow — No Fabrication

All data must come from real providers:

| Data | Source | Provider |
|------|--------|----------|
| Host avatar/name | `LiveRoom.host` (Creator) | Passed from route args |
| Follower/like count | `liveReactionProvider.total` | Already exists |
| Listener count | `liveRoomTelemetryProvider.stats.listeners` | Already exists |
| Listener avatars | `liveRoomTelemetryProvider.listeners` | Already exists |
| Participants/speakers | `liveRoomTelemetryProvider.stats.speakers` | Already exists |
| Mic state | `liveVoiceProvider.speaking` | Already exists |
| Chat messages | `liveCommentProvider` | Already exists |
| Gift progress | `giftProvider` | Already exists |
| Daily ranking | New: `liveRankingProvider` (or hide when unavailable) | Must not fabricate |
| Host speaking | `liveVoiceProvider.speaking` + `liveRoomTelemetryProvider.stats.hostSpeaking` | Already exists |

### Daily Ranking — Implementation Strategy

If the backend has ranking data: display it. If not: show the pill as a placeholder that does NOT display fake numbers. The pill can show "Daily Ranking" text without a number, or be hidden entirely.

The spec says: "Do not use fake numbers. If ranking is not implemented yet, create the UI in a way that does not fabricate ranking data."

Strategy: Create the pill widget that reads from a ranking provider. If the provider returns null/empty, the pill is hidden. No hardcoded numbers.

---

## Keyboard Behavior

The current implementation already handles this correctly:
- `resizeToAvoidBottomInset: false` on the Scaffold
- The `CommentInputWidget` applies `MediaQuery.paddingOf(context).bottom` for safe area
- The keyboard pushes the entire body up via Flutter's viewInsets

Verify that the new bottom control bar maintains this behavior:
- The control bar must ride the keyboard upward
- Chat feed must remain visible above the keyboard
- Text input must never be obscured

---

## Acceptance Criteria Checklist

### Visual
- [ ] Host info in top-left: small avatar + truncated name + heart count + Follow button
- [ ] Listener controls in top-right: overlapping avatars + count + chevron + X
- [ ] Daily Ranking pill below header (left)
- [ ] Gift progress pill below header (right)
- [ ] Large centered host avatar with ring + name + Host label
- [ ] 4-column participant grid with avatars + names + mic badges + gift counts
- [ ] Left-aligned unified chat feed (messages, joins, host announcements, likes)
- [ ] Bottom control bar: text input + emoji + people + music + gift + send
- [ ] Reaction FAB positioned correctly (right side, above bottom controls)
- [ ] Dark room background (#15151A)
- [ ] Glass effects on pills and controls
- [ ] EcoCast design tokens (colors, typography, spacing, radius)

### Functional
- [ ] Close button triggers role-aware exit (leave for listener, sheet for host)
- [ ] Follow button calls real follow API
- [ ] Host avatar uses real profile image
- [ ] Participant grid uses real speaker data
- [ ] Mic badges reflect real LiveKit speaking state
- [ ] Chat feed uses real Supabase Realtime comments
- [ ] Gift button opens real gift sheet
- [ ] Reaction button sends real reactions
- [ ] Comment input sends through real backend
- [ ] Keyboard never covers input
- [ ] Responsive on mobile/tablet/desktop

### Backend Integration
- [ ] No fabricated data anywhere
- [ ] All state from Riverpod providers
- [ ] LiveKit audio state reflected in UI
- [ ] Supabase Realtime for comments, reactions, gifts
- [ ] End live room flow works (host only)

---

## Implementation Order

1. **Phase 1 — New widgets** (can be built independently)
   - `live_host_stage.dart` — centered host section
   - `live_participant_grid.dart` — 4-column grid
   - `daily_ranking_pill.dart` — ranking pill
   - `gift_progress_pill.dart` — gift progress

2. **Phase 2 — HUD rewrite** (depends on Phase 1)
   - Restructure `live_room_hud.dart` header layout
   - Add host identity + Follow button
   - Add listener controls + close button
   - Add ranking + gift pills row

3. **Phase 3 — Body layout** (depends on Phase 1 + 2)
   - Restructure `live_room_screen.dart` body
   - Wire in host stage + participant grid + chat feed
   - Adjust reaction FAB positioning

4. **Phase 4 — Bottom controls** (can be parallel with Phase 3)
   - Modify `comment_input_widget.dart` controls
   - Add emoji/people/music buttons
   - Adjust send button behavior

5. **Phase 5 — Polish & responsive**
   - Desktop centered container
   - Tablet layout adjustments
   - Touch target sizing
   - Keyboard behavior verification

6. **Phase 6 — Verification**
   - Deploy to web
   - Test creator flow (enter, mic, speak, comments, gifts, end)
   - Test listener flow (enter, hear, comment, react, raise hand)
   - Test responsive breakpoints
