# EcoCast Live-Audio UX — Interaction Specification

## Core Principle: Audience-First Entry

**Listeners ALWAYS enter as AUDIENCE.** Never auto-activate microphone on room entry.

---

## Listener Journey

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                        LISTENER STATE MACHINE                                │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ENTER ROOM                                                                  │
│       │                                                                      │
│       ▼                                                                      │
│  ┌─────────┐     TAP "CALL IN"      ┌──────────────┐   HOST APPROVES   ┌─────────┐
│  │ AUDIENCE│ ─────────────────────► │ PENDING      │ ─────────────────► │ SPEAKER │
│  │         │      Request sent      │ (spinner,    │   Role granted     │         │
│  │ • Listen│                        │  cancel btn) │                    │ • Mic on│
│  │ • Comment│                       └──────────────┘                    │ • Speak │
│  │ • React  │                              │                            │ • Leave │
│  │ • Gift   │                              │ HOST REJECTS                 │   stage │
│  │ • Share  │                              ▼                            └─────────┘
│  │ • View   │                       ┌──────────────┐
│  │   roster │                       │ REJECTED     │
│  └─────────┘                       │ (toast, back │
│       │                            │  to audience)│
│       │                            └──────────────┘
│       ▼
│  EXIT ROOM
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

### Listener Capabilities (Audience State)
| Action | Control | Behavior |
|--------|---------|----------|
| **Listen** | Automatic | Audio plays on entry |
| **Comment** | Chat input (bottom) | Real-time, no approval needed |
| **React** | Floating reaction button | Tap → emoji burst animation |
| **Gift** | Gift button (bottom bar) | Opens gift sheet → confirm → animate |
| **Share** | Share button | Native share sheet + QR code |
| **View Participants** | Participants button | Bottom sheet with roles |
| **Call In** | Prominent "Call In" button | Submits request → pending state |

### Listener Capabilities (Speaker State)
| Action | Control | Behavior |
|--------|---------|----------|
| **Speak** | Mic button (large, bottom center) | Toggle on/off, visual indicator |
| **Mute** | Same mic button | Red when muted, green when live |
| **Leave Stage** | "Leave Stage" button | Returns to audience, mic auto-off |

---

## Host Journey

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         HOST CONTROL HIERARCHY                               │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  HOST ROOM ──► BOTTOM CONTROL DOCK (always visible)                         │
│       │                                                                    │
│       ├─► SPEAKERS PANEL ──► Mute / Remove / Promote to Co-host            │
│       │                                                                    │
│       ├─► CALL-IN QUEUE ──► Approve / Reject / Invite                      │
│       │                                                                    │
│       ├─► INVITATIONS ──► Search users / Send invite / Cancel              │
│       │                                                                    │
│       ├─► MODERATION ──► Block / Report / Timeout / Delete comments        │
│       │                                                                    │
│       ├─► SETTINGS ──► Room title / Category / Recording / Privacy         │
│       │                                                                    │
│       └─► END LIVE ──► Confirm dialog → End for all                        │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

### Host Controls — Bottom Dock (Always Accessible)
```
┌─────────────────────────────────────────────────────────────────────────────┐
│  [Speakers]  [Call-Ins]  [Invite]  [Chat]  [Reactions]  [Gifts]  [More]    │
│     │           │          │        │         │         │        │         │
│     │           │          │        │         │         │        └─► Settings, Recording, End
│     │           │          │        │         │         └─► Gift animation overlay
│     │           │          │        │         └─► Floating reaction picker
│     │           │          │        └─► Comment overlay (slide up)
│     │           │          └─► Invite sheet (search + send)
│     │           └─► Queue list (Approve/Reject per request)
│     └─► Speaker grid (Mute/Remove/Promote per speaker)
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## Visual State Specifications

### Call In Button (Audience)
```dart
// Default state
Container(
  height: 48,
  padding: EdgeInsets.symmetric(horizontal: 24),
  decoration: BoxDecoration(
    gradient: LinearGradient(colors: [primary, primaryLight]),
    borderRadius: BorderRadius.circular(24),
    boxShadow: [elevation.fab],
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(PhosphorIcons.microphoneStage, color: onPrimary, size: 20),
      SizedBox(width: 8),
      Text('Call In', style: labelLarge.copyWith(color: onPrimary)),
    ],
  ),
)

// Pending state (after tap)
Container(
  height: 48,
  padding: EdgeInsets.symmetric(horizontal: 24),
  decoration: BoxDecoration(
    color: surfaceSubtle,
    borderRadius: BorderRadius.circular(24),
    border: Border.all(color: border),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      SizedBox(width: 12),
      Text('Request Sent', style: labelLarge),
      SizedBox(width: 8),
      TextButton(
        onPressed: () => cancelCallIn(),
        child: Text('Cancel', style: labelMedium.copyWith(color: error)),
      ),
    ],
  ),
)
```

### Speaker Mic Button (Speaker/Host)
```dart
// Mic ON (live)
FloatingActionButton.large(
  backgroundColor: liveRed,
  foregroundColor: Colors.white,
  shape: CircleBorder(),
  elevation: 4,
  onPressed: () => toggleMic(false),
  child: Icon(PhosphorIcons.microphoneFill, size: 28),
  // Pulse animation while live
)

// Mic OFF (muted)
FloatingActionButton.large(
  backgroundColor: surfaceElevated,
  foregroundColor: textSecondary,
  shape: CircleBorder(side: BorderSide(color: border, width: 2)),
  elevation: 0,
  onPressed: () => toggleMic(true),
  child: Icon(PhosphorIcons.microphoneSlash, size: 28),
)
```

### Host Speaker Card (in Speakers Panel)
```dart
Card(
  child: ListTile(
    leading: Stack(
      children: [
        Avatar(photoUrl: speaker.avatar, size: 40),
        if (speaker.isMuted)
          Positioned.fill(
            child: Container(
              color: Colors.black54,
              child: Center(child: Icon(PhosphorIcons.microphoneSlash, color: Colors.white)),
            ),
          ),
        if (speaker.isSpeaking)
          Positioned(
            bottom: 0, right: 0,
            child: Container(
              padding: EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: success,
                shape: BoxShape.circle,
              ),
              child: Icon(PhosphorIcons.waveform, size: 8, color: Colors.white),
            ),
          ),
      ],
    ),
    title: Text(speaker.name, style: titleSmall),
    subtitle: Text(speaker.roleLabel, style: captionMedium),
    trailing: PopupMenuButton(
      itemBuilder: (_) => [
        if (!speaker.isMuted) PopupMenuItem(
          value: 'mute',
          child: Row(children: [Icon(PhosphorIcons.microphoneSlash), Text('Mute')]),
        ),
        if (speaker.isMuted) PopupMenuItem(
          value: 'unmute',
          child: Row(children: [Icon(PhosphorIcons.microphone), Text('Unmute')]),
        ),
        PopupMenuItem(
          value: 'remove',
          child: Row(children: [Icon(PhosphorIcons.userX, color: error), Text('Remove', style: TextStyle(color: error))]),
        ),
        if (speaker.canPromote) PopupMenuItem(
          value: 'cohost',
          child: Row(children: [Icon(PhosphorIcons.userGear), Text('Make Co-host')]),
        ),
      ],
    ),
  ),
)
```

### Call-In Queue Item (Host View)
```dart
Card(
  child: ListTile(
    leading: Avatar(photoUrl: requester.avatar, size: 40),
    title: Text(requester.name, style: titleSmall),
    subtitle: Text('Waiting ${formatDuration(waitTime)}', style: captionMedium),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(PhosphorIcons.check, color: success),
          onPressed: () => approveCallIn(requester.id),
          tooltip: 'Approve',
        ),
        IconButton(
          icon: Icon(PhosphorIcons.x, color: error),
          onPressed: () => rejectCallIn(requester.id),
          tooltip: 'Reject',
        ),
      ],
    ),
  ),
)
```

---

## Navigation & Information Architecture

### Live Room Screen Layout (Mobile)
```
┌─────────────────────────────────────────────────────────────────────────────┐
│  Status Bar                                                                  │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                           COVER ARTWORK                                 │ │
│  │  ┌──────────────────────────────────────────────────────────────────┐  │ │
│  │  │  LIVE ●  │  Room Title                          [⋮] Host Menu   │  │ │
│  │  │  42 listeners  •  Tech Talk  •  Host: @creator                 │  │ │
│  │  └──────────────────────────────────────────────────────────────────┘  │ │
│  │                                                                         │ │
│  │  ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐          │ │
│  │  │ SPEAKER │ │ SPEAKER │ │ SPEAKER │ │ SPEAKER │ │ + ADD   │          │ │
│  │  │  AVATAR │ │  AVATAR │ │  AVATAR │ │  AVATAR │ │ SPEAKER │          │ │
│  │  └─────────┘ └─────────┘ └─────────┘ └─────────┘ └─────────┘          │ │
│  └────────────────────────────────────────────────────────────────────────┘ │
│                                                                              │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │  CHAT MESSAGES (scrollable, auto-scroll to bottom)                     │ │
│  │  ┌──────────────────────────────────────────────────────────────────┐  │ │
│  │  │ @user: Great point!                                              │  │ │
│  │  │ @host: Thanks! 👏                                                │  │ │
│  │  └──────────────────────────────────────────────────────────────────┘  │ │
│  └────────────────────────────────────────────────────────────────────────┘ │
│                                                                              │
├─────────────────────────────────────────────────────────────────────────────┤
│  BOTTOM CONTROL BAR (Audience)          BOTTOM CONTROL BAR (Speaker)       │
│  ┌─────────────────────────────────┐   ┌─────────────────────────────────┐ │
│  │ 💬  🎁  ❤️  🔥  👏  📤  [Call In]│   │ 💬  🎁  ❤️  🔥  👏  📤  [🎤]    │ │
│  └─────────────────────────────────┘   └─────────────────────────────────┘ │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## Accessibility Requirements

| Requirement | Implementation |
|-------------|----------------|
| **Touch Targets** | Minimum 44×44dp (iOS) / 48×48dp (Android) for all interactive elements |
| **Screen Readers** | Semantic labels for all buttons: "Call In, button", "Mute microphone, button" |
| **Live Regions** | Chat messages announced via `aria-live="polite"` |
| **Color Contrast** | All text meets WCAG AA (4.5:1) on dark backgrounds |
| **Focus Order** | Logical tab order: header → speakers → chat → bottom controls |
| **Reduced Motion** | Respect `MediaQuery.disableAnimations` — disable pulse/animation |
| **Haptic Feedback** | Light tap on button press, success on Call In approval |

---

## Error & Edge Cases

| Scenario | Handling |
|----------|----------|
| **Network loss during live** | Show reconnecting banner, auto-reconnect, preserve role |
| **Host ends room** | Toast "Host ended the room" → auto-navigate to Live tab |
| **Call In timeout** | Auto-reject after 60s, show "Request expired" toast |
| **Mic permission denied** | Inline permission request → if denied, show settings deep link |
| **Speaker disconnected** | Auto-mute, show "Reconnecting..." badge, re-add on return |
| **Max speakers reached** | Disable "Call In" button, show "Room full" state |

---

## Animation & Motion Specs

| Interaction | Duration | Easing | Details |
|-------------|----------|--------|---------|
| Call In → Pending | 150ms | easeOut | Button morphs to pending state |
| Pending → Speaker | 300ms | spring | Speaker card slides in from bottom |
| Host Approve | 200ms | easeOut | Queue item fades, speaker appears |
| Reaction burst | 800ms | easeOut | Particles explode from tap point |
| Gift animation | 2000ms | custom | Gift rises, bursts, shows sender |
| Mic toggle | 100ms | easeOut | Color + icon swap, haptic |
| Chat slide up | 250ms | gentle | Bottom sheet from bottom |
| Room entry | 400ms | gentle | Cover fade + content slide up |

---

## Data Model References

### LiveRoom
```dart
class LiveRoom {
  final int id;
  final String title;
  final String category;
  final Creator host;
  final int listeners;
  final String coverUrl;
  final bool isRecording;
  final RoomStatus status; // live, ended, scheduled
}
```

### RoomMember
```dart
class RoomMember {
  final int userId;
  final String name;
  final String avatar;
  final RoomRole role; // host, cohost, moderator, speaker, audience
  final bool isMuted;
  final bool isSpeaking;
  final DateTime joinedAt;
}
```

### CallInRequest
```dart
class CallInRequest {
  final int id;
  final int roomId;
  final RoomMember requester;
  final DateTime requestedAt;
  final RequestStatus status; // pending, approved, rejected, expired
}
```

---

## Implementation Checklist

- [ ] Audience enters muted, no mic permission requested
- [ ] Call In button prominent in bottom bar (audience only)
- [ ] Pending state shows spinner + cancel option
- [ ] Host sees Call-In queue in bottom dock
- [ ] Host approve/reject with single tap
- [ ] Speaker gets mic toggle button (large, bottom center)
- [ ] Visual speaking indicator (green ring on avatar)
- [ ] Host can mute/remove/promote speakers
- [ ] Host can invite specific users
- [ ] Moderation tools accessible from host dock
- [ ] Recording toggle in host settings
- [ ] End Live requires confirmation dialog
- [ ] All states have loading/error/empty variants
- [ ] Reduced motion respected
- [ ] Screen reader labels on all controls
- [ ] Touch targets ≥ 48×48dp

---

## Anti-Patterns (DO NOT DO)

❌ **Auto-request microphone on room entry**  
❌ **Mix "Call In" with "Enable Mic" — they are separate actions**  
❌ **Show host controls to audience**  
❌ **Allow audience to unmute themselves**  
❌ **Skip confirmation for "End Live"**  
❌ **Use emoji as UI icons (use Phosphor Icons)**  
❌ **Hardcode colors — use DesignTokens.semantic**  
❌ **Use arbitrary spacing — use DesignTokens.spacing**  
❌ **Invent new component variants — use ComponentTokens**