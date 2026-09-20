# Podbean Live 2025 — Full System Analysis

## Table of Contents
1. [Executive Summary](#1-executive-summary)
2. [App Architecture](#2-app-architecture)
3. [Backend & Database](#3-backend--database)
4. [Live Room Lifecycle](#4-live-room-lifecycle)
5. [Mobile UI/UX Layout](#5-mobile-uiux-layout)
6. [Role System & State Machine](#6-role-system--state-machine)
7. [Call-In Flow (Strict)](#7-call-in-flow-strict)
8. [Chat System](#8-chat-system)
9. [Reactions & Virtual Gifting](#9-reactions--virtual-gifting)
10. [Host Controls](#10-host-controls)
11. [Volume Moderation](#11-volume-moderation)
12. [Live Admins](#12-live-admins)
13. [Recording & Repurposing](#13-recording--repurposing)
14. [Fan Club](#14-fan-club)
15. [Monetization](#15-monetization)
16. [Theme & Visual Design](#16-theme--visual-design)
17. [Icons & Navigation](#17-icons--navigation)
18. [Community Section (2025)](#18-community-section-2025)
19. [Database Schema (Estimated)](#19-database-schema-estimated)
20. [API & Real-Time Events](#20-api--real-time-events)
21. [Security Model](#21-security-model)
22. [Multi-User Test Scenarios](#22-multi-user-test-scenarios)
23. [Full App Navigation Structure](#23-full-app-navigation-structure)
24. [Home / For You Tab](#24-home--for-you-tab)
25. [Discover Tab](#25-discover-tab)
26. [Library Tab](#26-library-tab)
27. [Mini Player](#27-mini-player)
28. [Full Player Screen](#28-full-player-screen)
29. [Profile Page](#29-profile-page)
30. [Settings Page](#30-settings-page)
31. [Notifications Page](#31-notifications-page)
32. [Creator Dashboard](#32-creator-dashboard)
33. [Creator Analytics](#33-creator-analytics-page)
34. [Podcast / Episode Upload Flow](#34-podcast--episode-upload-flow)
35. [Wallet & Monetization](#35-wallet--monetization)
36. [Fan Club (Detailed)](#36-fan-club-detailed)
37. [Community Section (2025)](#37-community-section-2025)
38. [Complete Screen Inventory](#38-complete-screen-inventory-60-screens)
39. [EcoCast vs Podbean Gap Analysis](#39-ecocast-vs-podbean--feature-gap-analysis)
40. [Design System Summary](#40-design-system-summary-audiomack-inspired-applied-to-ecocast)
41. [Authentication Screens (Detailed)](#41-authentication-screens-detailed)
42. [Input Box / Form Field Design System](#42-input-box--form-field-design-system)
43. [Form Validation Patterns](#43-form-validation-patterns)
44. [Auth Flow Complete Sequence](#44-auth-flow-complete-sequence)
45. [Brand Icons — Complete Reference](#45-brand-icons--complete-reference)
46. [Bible Control — Live Room Feature](#46-bible-control--live-room-feature-ecocast-custom)
47. [Input Box Design — Complete Specification](#47-input-box-design--complete-specification-podbean-style)

---

## 1. Executive Summary

Podbean Live is a **live audio streaming platform** embedded in the Podbean podcast app. It enables real-time voice conversations between hosts, co-hosts, guests, and listeners. Launched in 2019, it evolved from basic streaming into a full social audio platform with call-in, virtual gifting, fan clubs, and community features.

**Key Numbers (2025):**
- Up to **8 speakers** simultaneously on stage (host + 7 callers)
- **200 listeners** max (free tier), expandable via points
- **2-hour** session limit (free tier), expandable
- **Virtual gifts** convert to real revenue (PodPoints → cash)
- **Fan Club** for recurring subscriber revenue
- **Community section** on Live page (new 2025)

**Tech Stack (inferred):**
- Backend: Ruby on Rails (main web), custom API servers
- Database: MySQL (primary), Redis (caching/presence)
- Audio: Custom WebRTC/SFU infrastructure
- CDN: Amazon CloudFront + Cloudflare
- Auth: Custom + Apple Sign-in
- Mobile: Native iOS (Swift) + Android (Kotlin)
- Real-time: WebSocket for chat, custom protocol for audio

---

## 2. App Architecture

### 2.1 Platform Structure

```
Podbean App (iOS / Android)
├── Podcast Player (core)
│   ├── Episode browsing / playback
│   ├── Downloads / offline
│   ├── Playlists
│   └── Audiobook support
├── Live Streaming (Podbean Live)
│   ├── Live Room (active session)
│   ├── Live Discovery (browse rooms)
│   ├── Community section (2025)
│   └── Fan Club
├── Recording
│   ├── Audio recorder
│   ├── Remote group recording
│   └── Post-production (edit/split/merge)
├── Profile / Settings
└── Ambient Relaxation (2025)
```

### 2.2 Navigation Structure (Mobile)

**Bottom Tab Bar (5 tabs):**
1. **Home** — Podcast feed, recommendations
2. **Discover** — Search, categories, trending
3. **Live** (center, prominent) — Active rooms, community
4. **Library** — Downloads, playlists, history
5. **Profile** — Settings, account, Fan Club

**Live Tab Sub-Structure:**
- **Live Now** — Currently active rooms (card grid)
- **Scheduled** — Upcoming shows
- **Community** (new 2025) — Posts, updates, discussions
- **Following** — Rooms from followed creators

### 2.3 Live Room Entry Points

1. **Direct tap** on a live room card from discovery
2. **Push notification** when a followed creator goes live
3. **Deep link** (shared URL)
4. **Schedule reminder** → tap to join when show starts
5. **Unlisted mode** — private room, link-only access

---

## 3. Backend & Database

### 3.1 Backend Stack

| Component | Technology |
|---|---|
| Primary Backend | Ruby on Rails |
| Database | MySQL (primary), Redis (cache/presence) |
| Audio Transport | Custom WebRTC SFU (Selective Forwarding Unit) |
| Chat | WebSocket server (custom) |
| CDN | Amazon CloudFront, Cloudflare |
| Storage | Amazon S3 (audio files, images) |
| Auth | Custom JWT + Apple/Google OAuth |
| Analytics | Custom + Matomo |
| Email | Amazon SES |
| Payments | PayPal (internal currency: PodPoints) |

### 3.2 Database Tables (Estimated from Behavior)

#### Core User Tables
```sql
users
├── id (PK, UUID)
├── email
├── display_name
├── avatar_url
├── password_hash
├── created_at
├── updated_at
└── is_premium (bool)

user_follows
├── follower_id (FK → users)
├── following_id (FK → users)
└── created_at
```

#### Live Room Tables
```sql
live_rooms
├── id (PK, UUID)
├── public_id (int, sequential)
├── host_user_id (FK → users)
├── title (varchar 200)
├── description (text)
├── category (varchar 50)
├── cover_image_url (text)
├── background_image_url (text)
├── greeting_message (text)
├── status (enum: scheduled, live, ended)
├── is_public (bool)
├── is_unlisted (bool)
├── is_locked (bool) -- invite only
├── call_in_enabled (bool, default true)
├── max_speakers (int, default 8)
├── chat_mode (enum: normal, slow, followers_only, muted)
├── slow_mode_interval (int, seconds)
├── gifts_enabled (bool, default true)
├── recording_enabled (bool, default true)
├── started_at (timestamp)
├── ended_at (timestamp)
├── duration_seconds (int)
├── listener_count (int, current)
├── peak_listener_count (int)
├── total_messages (int)
├── total_reactions (int)
├── total_gifts (int)
├── pinned_message_id (FK → live_messages)
├── background_music_url (text)
└── theme_id (FK → live_themes)
```

#### Participant Tables
```sql
live_room_members
├── id (PK, UUID)
├── room_id (FK → live_rooms)
├── user_id (FK → users)
├── role (enum: host, co_host, speaker, listener, moderator, admin)
├── is_muted (bool, default false)
├── volume_level (float, default 1.0)
├── joined_at (timestamp)
├── left_at (timestamp, nullable)
└── UNIQUE(room_id, user_id)

live_speaker_requests
├── id (PK, UUID)
├── room_id (FK → live_rooms)
├── user_id (FK → users)
├── status (enum: pending, approved, rejected, cancelled)
├── requested_at (timestamp)
├── resolved_at (timestamp, nullable)
├── resolved_by (FK → users, nullable)
└── UNIQUE(room_id, user_id, status) WHERE status = 'pending'
```

#### Chat Tables
```sql
live_messages
├── id (PK, UUID)
├── room_id (FK → live_rooms)
├── user_id (FK → users)
├── message (text, max 2000 chars)
├── message_type (enum: text, system, gift, superchat)
├── is_pinned (bool, default false)
├── is_superchat (bool, default false)
├── superchat_amount (int, nullable)
├── reply_to_id (FK → live_messages, nullable)
├── created_at (timestamp)
├── deleted_at (timestamp, nullable)
└── INDEX(room_id, created_at)

live_room_bans
├── id (PK, UUID)
├── room_id (FK → live_rooms)
├── user_id (FK → users)
├── reason (enum: muted, blocked)
├── banned_by (FK → users)
├── created_at (timestamp)
├── expires_at (timestamp, nullable)
└── UNIQUE(room_id, user_id) WHERE reason = 'blocked'
```

#### Monetization Tables
```sql
gift_transactions
├── id (PK, UUID)
├── room_id (FK → live_rooms)
├── sender_id (FK → users)
├── recipient_id (FK → users) -- host or speaker
├── gift_type (varchar 50)
├── gift_value (int, in PodPoints)
├── message (text, nullable)
├── created_at (timestamp)
└── INDEX(room_id, created_at)

superchat_transactions
├── id (PK, UUID)
├── room_id (FK → live_rooms)
├── user_id (FK → users)
├── message_id (FK → live_messages)
├── amount (int, in PodPoints)
├── created_at (timestamp)
└── INDEX(room_id, created_at)

fan_club_memberships
├── id (PK, UUID)
├── host_user_id (FK → users)
├── member_user_id (FK → users)
├── tier (enum: basic, premium)
├── joined_at (timestamp)
├── expires_at (timestamp, nullable)
├── is_active (bool, default true)
└── UNIQUE(host_user_id, member_user_id)
```

#### Analytics Tables
```sql
live_room_analytics
├── id (PK, UUID)
├── room_id (FK → live_rooms)
├── peak_listeners (int)
├── total_listeners (int)
├── total_messages (int)
├── total_reactions (int)
├── total_gifts (int)
├── total_gift_value (int)
├── average_listen_time_seconds (int)
├── total_call_ins (int)
├── created_at (timestamp)
└── updated_at (timestamp)

live_room_events
├── id (PK, UUID)
├── room_id (FK → live_rooms)
├── user_id (FK → users, nullable)
├── event_type (enum: join, leave, call_in, call_connect, call_disconnect, mute, unmute, block, gift, superchat, reaction)
├── metadata (JSONB)
├── created_at (timestamp)
└── INDEX(room_id, created_at)
```

#### Admin & Moderation Tables
```sql
live_room_admins
├── id (PK, UUID)
├── room_id (FK → live_rooms)
├── user_id (FK → users)
├── permissions (JSONB) -- {can_mute, can_block, can_manage_chat}
├── added_by (FK → users)
├── created_at (timestamp)
└── UNIQUE(room_id, user_id)

live_room_themes
├── id (PK, UUID)
├── name (varchar 100)
├── background_image_url (text)
├── color_scheme (JSONB)
├── is_default (bool)
└── created_by (FK → users, nullable)
```

---

## 4. Live Room Lifecycle

### 4.1 Room Creation Flow

```
Creator taps "Go Live" icon (top-right of Live tab)
    │
    ▼
Go Live Setup Sheet
├── Title (required, max 200 chars)
├── Category (required, select from list)
├── Description (optional)
├── Cover Image (optional, 1400×1400 min)
├── Visibility toggle
│   ├── Public (default) — shown in discovery
│   ├── Unlisted — link-only access
│   └── Private — invite-only
├── Call-in toggle (on/off)
├── Gift toggle (on/off)
├── Schedule option
│   ├── Start Now (default)
│   └── Schedule for later (date/time picker)
└── "Create" button
    │
    ▼
Room Created (status: scheduled)
    │
    ▼
[If Start Now]
    │
    ▼
Enter Live Room (host view)
├── Room shows "Off Air" banner
├── Host sees:
│   ├── Cover art + title
│   ├── "Start" button (big red)
│   ├── Empty speaker slots (1 host + up to 7 guest slots)
│   ├── Chat area (empty)
│   ├── Listener count: 0
│   └── Settings gear
├── Host taps "Start"
│   ├── Status changes to "On Air"
│   ├── Recording starts automatically
│   ├── Room appears in public discovery
│   └── Followers get push notification
└── Session is now live
```

### 4.2 Room States

```
┌─────────────┐
│  Scheduled   │─── Creator edits/deletes ──→ Cancelled
└──────┬──────┘
       │ Creator taps "Start"
       ▼
┌─────────────┐
│  Off Air     │─── Host enters room, prepares
└──────┬──────┘
       │ Host taps "Start" (On Air)
       ▼
┌─────────────┐
│    Live      │←─── Active session
└──────┬──────┘
       │ Host taps "End" or 2-hour limit
       ▼
┌─────────────┐
│   Ended      │─── Recording saved, analytics finalized
└─────────────┘
```

### 4.3 Host Entry Flow

```
Host enters room
    │
    ▼
1. Create member row (role: host)
2. Connect audio (publish + subscribe)
3. Start heartbeat timer (30s interval)
4. Start recording (if enabled)
5. Begin monitoring speaker requests
6. Begin monitoring chat
    │
    ▼
Room is "Off Air"
    │
    ▼
Host taps "Start" button
    │
    ▼
1. Update room status → "live"
2. Update started_at timestamp
3. Broadcast "room_started" event
4. Push notifications sent to followers
5. Room appears in discovery
```

### 4.4 Listener Entry Flow

```
Listener taps room card
    │
    ▼
1. Create member row (role: listener)
2. Connect audio (subscribe only, no publish)
3. Increment listener_count
4. Send presence event (join)
5. Load greeting message
6. Load pinned message (if any)
    │
    ▼
Listener sees room:
├── Cover art / background image
├── Speaker avatars (top section)
├── Chat feed (main area)
├── Bottom toolbar
│   ├── Gift button
│   ├── Call-in button (if enabled)
│   ├── Chat input
│   └── Share button
└── Listener count (top-right)
```

### 4.5 Exit Flow

```
Listener exits (back button or swipe)
    │
    ▼
1. Disconnect audio
2. Decrement listener_count
3. Send presence event (leave)
4. Cancel any pending speaker request
5. Set LeftAt timestamp
    │
    ▼
Host exits
    │
    ▼
Bottom sheet:
├── "Leave Room" (room stays live)
│   └── Transfer host to co-host (if available)
│       └── If no co-host: end room
└── "End Room" (ends for everyone)
    ├── Confirm dialog
    ├── Stop recording
    ├── Upload recording (if hosted podcast)
    ├── Update room status → "ended"
    ├── Finalize analytics
    └── Broadcast "room_ended" event
```

---

## 5. Mobile UI/UX Layout

### 5.1 Live Room Screen (Mobile)

```
┌──────────────────────────────────────┐
│ ← Back          Room Title    ⚙️ 🔴  │  ← Top bar: back, title, settings, live indicator
├──────────────────────────────────────┤
│                                      │
│     ┌────┐  ┌────┐  ┌────┐          │
│     │Host│  │Spk1│  │Spk2│          │  ← Speaker slots (circular avatars)
│     │ 🎤 │  │ 🎤 │  │ 🎤 │          │     Host always first, then guests
│     └────┘  └────┘  └────┘          │     Speaking indicator: glowing ring
│                                      │
│     ┌────┐  ┌────┐  ┌────┐          │  ← Empty slots shown as "+"
│     │ +  │  │ +  │  │ +  │          │     Max 8 total (host + 7)
│     └────┘  └────┘  └────┘          │
│                                      │
├──────────────────────────────────────┤
│  👥 128 listeners   🔴 LIVE 01:23:45│  ← Stats bar: listeners, live badge, duration
├──────────────────────────────────────┤
│                                      │
│  [Chat messages scroll here]         │  ← Chat feed (main area, ~60% of screen)
│                                      │
│  User1: Hello everyone!             │
│  User2: Great show today            │
│  ★ SuperChat: $5 — "Love this!"    │  ← Superchat highlighted in color
│  User3: Can I call in?              │
│  🎁 User4 sent Coffee to Host       │  ← Gift notification
│                                      │
├──────────────────────────────────────┤
│ 🎁  │  📞  │ Type message... │  📤  │  ← Bottom toolbar
│ Gift │ Call │ Chat input     │ Send │
└──────────────────────────────────────┘
```

### 5.2 Speaker Slot Details

```
Speaker Avatar (on stage):
┌─────────────┐
│  ┌────────┐ │
│  │ Avatar │ │  ← Circular, 64px diameter
│  │  Photo │ │
│  └────────┘ │
│  Host Name   │  ← Display name below
│  🎤 speaking │  ← Mic icon + status text
└─────────────┘

Speaking Indicator:
- Green glowing ring around avatar when actively speaking
- Audio waveform animation
- "speaking" text label

Muted Speaker:
- Red mic icon with slash
- "muted" text label

Empty Slot:
┌─────────────┐
│  ┌────────┐ │
│  │   +    │ │  ← "+" icon in circle
│  └────────┘ │
│  Open Slot   │  ← "Open Slot" or "Invite"
└─────────────┘
```

### 5.3 Bottom Toolbar (Audience)

```
┌──────────────────────────────────────┐
│  🎁    │    📞    │  [________]  │  📤  │
│ Gift   │ Call-in  │  Type msg   │ Send │
│        │          │             │      │
│ Tappable│ Tappable │ Text input  │ Send │
│ opens   │ opens    │             │ icon │
│ gift    │ call-in  │             │      │
│ sheet   │ flow     │             │      │
└──────────────────────────────────────┘

Additional (overflow menu):
• Share room
• Report room
• Mute/Unmute (self)
• Settings (audio output)
```

### 5.4 Host Toolbar (Host View)

```
┌──────────────────────────────────────┐
│  🔇    │   🎙️   │  [________]  │  📤  │
│ End    │  Mic   │  Type msg   │ Send │
│ Live   │  Mute  │             │      │
│        │        │             │      │
│ Opens  │ Toggle │ Text input  │ Send │
│ end    │ local  │             │ icon │
│ sheet  │ mic    │             │      │
└──────────────────────────────────────┘

Host has additional controls:
• Settings gear (room settings)
• Admin management
• Volume mixer
```

### 5.5 Call-In Request UI

```
When listener taps "Call-in" button:
    │
    ▼
Bottom sheet slides up:
┌──────────────────────────────────────┐
│         Request to Speak             │
│                                      │
│  ┌────────┐                          │
│  │ Avatar │  Your Name               │
│  └────────┘                          │
│                                      │
│  "Requesting to call in..."          │
│                                      │
│  [ Cancel Request ]                  │
│                                      │
└──────────────────────────────────────┘

If call-in is disabled:
┌──────────────────────────────────────┐
│  "Call-in is turned off right now"   │
│                                      │
│  [ OK ]                              │
└──────────────────────────────────────┘
```

### 5.6 Speaker Request Queue (Host View)

```
When listeners request to speak:
    │
    ▼
Notification banner appears:
┌──────────────────────────────────────┐
│  📞 New call-in request              │
│  User123 wants to join the stage     │
│  [ Accept ]  [ Decline ]             │
└──────────────────────────────────────┘

Or in the speaker queue panel:
┌──────────────────────────────────────┐
│  Call-in Requests (3)                │
│                                      │
│  ┌────────┐ User123     [ Accept ]  │
│  │ Avatar │               [ Decline ]│
│  └────────┘                          │
│                                      │
│  ┌────────┐ User456     [ Accept ]  │
│  │ Avatar │               [ Decline ]│
│  └────────┘                          │
│                                      │
│  ┌────────┐ User789     [ Accept ]  │
│  │ Avatar │               [ Decline ]│
│  └────────┘                          │
└──────────────────────────────────────┘
```

### 5.7 Gift Sheet

```
When listener taps "Gift" button:
    │
    ▼
Bottom sheet:
┌──────────────────────────────────────┐
│  Send a Gift                        │
│                                      │
│  ┌──────┐ ┌──────┐ ┌──────┐        │
│  │ ☕   │ │ 🌹   │ │ 🎤   │        │  ← Gift grid
│  │Coffee│ │Flower│ │Mic   │        │
│  │ 10pt │ │ 20pt │ │ 50pt │        │
│  └──────┘ └──────┘ └──────┘        │
│                                      │
│  ┌──────┐ ┌──────┐ ┌──────┐        │
│  │ 🎉   │ │ 💎   │ │ 👑   │        │
│  │Party │ │Diamond│ │Crown │        │
│  │100pt │ │500pt │ │1000pt│        │
│  └──────┘ └──────┘ └──────┘        │
│                                      │
│  Your balance: 2,450 PodPoints       │
│                                      │
│  [ Send Gift ]                       │
└──────────────────────────────────────┘
```

---

## 6. Role System & State Machine

### 6.1 Roles

| Role | Permissions |
|---|---|
| **Host** | Full control. Can mute/remove anyone, end room, manage settings, manage admins |
| **Co-host** | Can approve/reject speaker requests, mute listeners, manage chat. Cannot end room |
| **Speaker** | On stage, mic active. Can speak, be muted by host/co-host |
| **Moderator** | Can delete messages, mute users in chat. Cannot manage stage |
| **Admin** | Can mute/block users, manage chat. Cannot manage stage. Up to 10 per room |
| **Listener** | Can chat, send gifts, request to speak. Cannot mute anyone |

### 6.2 State Machine — Participant States

```
                    ┌──────────────────┐
                    │   Not in Room    │
                    └────────┬─────────┘
                             │ join_live_room()
                             ▼
                    ┌──────────────────┐
                    │    Listener      │
                    │ (can chat, gift) │
                    └────────┬─────────┘
                             │
              ┌──────────────┼──────────────┐
              │              │              │
              ▼              ▼              ▼
    ┌─────────────┐  ┌─────────────┐  ┌─────────────┐
    │  request_   │  │ invite_     │  │ set_member_ │
    │  to_speak() │  │ speaker()   │  │ role()      │
    │             │  │ (host only) │  │ (host only) │
    └──────┬──────┘  └──────┬──────┘  └──────┬──────┘
           │                │                │
           ▼                │                │
    ┌─────────────┐         │                │
    │   Pending   │         │                │
    │ (waiting)   │         │                │
    └──────┬──────┘         │                │
           │                │                │
     ┌─────┼─────┐          │                │
     │     │     │          │                │
     ▼     ▼     ▼          ▼                ▼
  ┌──────┐ ┌──────┐ ┌──────────────────────────┐
  │Approve│ │Reject│ │        Speaker           │
  │      │ │      │ │ (on stage, mic active)   │
  └──┬───┘ └──┬───┘ └────────────┬─────────────┘
     │        │                   │
     │        ▼                   │
     │  ┌─────────────┐          │
     │  │  Rejected   │          │
     │  │ (can retry) │          │
     │  └─────────────┘          │
     │                           │
     └───────────┬───────────────┘
                 │
    ┌────────────┼────────────┐
    │            │            │
    ▼            ▼            ▼
┌────────┐ ┌────────┐ ┌────────────┐
│  Leave │ │ Remove │ │  Demote    │
│ Stage  │ │(host)  │ │(host)      │
└───┬────┘ └───┬────┘ └────┬───────┘
    │          │            │
    └──────────┴────────────┘
                 │
                 ▼
         ┌──────────────┐
         │   Listener   │
         └──────────────┘
```

### 6.3 State Transitions (Strict Rules)

| From | To | Trigger | Guard |
|---|---|---|---|
| Listener | Pending | `request_to_speak()` | `call_in_enabled == true` AND user not banned AND no existing pending request |
| Listener | Speaker | `invite_speaker()` | Host/co-host action only |
| Listener | Speaker | `set_member_role('speaker')` | Host action only |
| Pending | Speaker | `approve_speaker_request()` | Host/co-host action, stage has room |
| Pending | Rejected | `reject_speaker_request()` | Host/co-host action |
| Pending | Listener | `cancel_speaker_request()` | User self-cancel |
| Rejected | Pending | `request_to_speak()` | Same guards as Listener→Pending |
| Speaker | Listener | `leave_stage()` | User self-leave |
| Speaker | Listener | `set_member_role('listener')` | Host action |
| Speaker | Listener | `remove_speaker()` | Host action |
| Any | Banned | `block_user()` | Host/admin action |
| Banned | Listener | `unblock_user()` | Host action |

### 6.4 Critical Rules

1. **No auto-request on entry**: When a listener joins, they do NOT automatically request to speak. The call-in button is opt-in.
2. **No mic access until speaker**: A user's microphone is ONLY enabled when their state is `speaker`. The token `canPublish` flag is false for all other states.
3. **One request at a time**: A user can only have one pending request. If rejected, they must wait or retry.
4. **Stage capacity**: Max 8 speakers (including host). Requests are blocked when full.
5. **Host can always speak**: Host always has `canPublish = true`, even when muted (they can unmute).

---

## 7. Call-In Flow (Strict)

### 7.1 Listener Requesting to Speak

```
Step 1: Listener taps "Call-in" button (📞)
    │
    ▼
Step 2: Check call_in_enabled on room
    ├── If disabled → Show "Call-in is turned off right now" → End
    └── If enabled → Continue
    │
    ▼
Step 3: Check user's current state
    ├── If already pending → Show "Request already pending"
    ├── If already speaker → Show "You are already on stage"
    ├── If banned → Show "You are muted in this room"
    └── If listener → Continue
    │
    ▼
Step 4: Check stage capacity
    ├── If full (8 speakers) → Show "Stage is full, try again later"
    └── If room → Continue
    │
    ▼
Step 5: Call `request_to_speak(room_id)` RPC
    │
    ├── Creates row in live_speaker_requests (status: pending)
    ├── Emits optimistic state: Pending
    └── Notifies host/co-hosts of new request
    │
    ▼
Step 6: Listener sees "Requesting to speak..." UI
    ├── Cancel button visible
    └── Waiting for host action
```

### 7.2 Host Approving Request

```
Step 1: Host sees notification / speaker queue
    │
    ▼
Step 2: Host taps "Accept" on request
    │
    ▼
Step 3: Call `approve_speaker_request(room_id, request_id)` RPC
    │
    ├── Updates live_speaker_requests.status → 'approved'
    ├── Updates live_room_members.role → 'speaker'
    └── Notifies the requesting user
    │
    ▼
Step 4: Listener receives approval event
    │
    ├── State transitions: Pending → Speaker
    ├── Client calls `setPublishEnabled(true)`
    │   └── Re-mints LiveKit token with canPublish: true
    ├── Client reconnects to LiveKit room
    ├── Microphone permission requested (if not granted)
    └── Mic track published
    │
    ▼
Step 5: Speaker appears in stage slot
    ├── Avatar shown in speaker grid
    ├── "Speaking" indicator when mic active
    └── Can now speak to all listeners
```

### 7.3 Host Rejecting Request

```
Step 1: Host taps "Decline" on request
    │
    ▼
Step 2: Call `reject_speaker_request(room_id, request_id)` RPC
    │
    ├── Updates live_speaker_requests.status → 'rejected'
    └── Notifies the requesting user
    │
    ▼
Step 3: Listener receives rejection event
    │
    ├── State transitions: Pending → Rejected
    ├── UI shows "Request declined" with "Try again" button
    └── Mic remains disabled
```

### 7.4 Speaker Leaving Stage

```
Step 1: Speaker taps "Hang up" / "Leave stage" button
    │
    ▼
Step 2: Call `leave_stage(room_id)` RPC
    │
    ├── Updates live_room_members.role → 'listener'
    └── Disconnects mic (canPublish: false)
    │
    ▼
Step 3: Speaker returns to listener state
    ├── Mic track unpublished
    ├── Token re-minted with canPublish: false
    └── Avatar removed from speaker grid
```

### 7.5 Host Removing Speaker

```
Step 1: Host taps speaker avatar → "Disconnect" / "Remove"
    │
    ▼
Step 2: Call `set_member_role(room_id, user_id, 'listener')` RPC
    │
    ├── Updates role
    └── Notifies the speaker
    │
    ▼
Step 3: Speaker is removed from stage
    ├── Mic track unpublished
    ├── Token re-minted with canPublish: false
    └── Returns to listener view
```

---

## 8. Chat System

### 8.1 Chat Modes

| Mode | Who Can Send | Description |
|---|---|---|
| **Normal** | Everyone | No restrictions |
| **Slow** | Everyone (with cooldown) | 10-second cooldown between messages |
| **Followers Only** | Followers of host | Only users following the host can send |
| **Subscribers Only** | Fan Club members | Only Fan Club members can send |
| **Muted** | Nobody (except host/mods) | Chat is disabled |

### 8.2 Message Types

| Type | Display | Description |
|---|---|---|
| **Text** | Standard message | Regular chat message |
| **System** | Centered, gray | Join/leave notifications, role changes |
| **Gift** | Animated, colorful | Gift send notifications |
| **Superchat** | Highlighted, colored border | Paid message that stands out |

### 8.3 Chat Message Flow

```
User types message → Taps send
    │
    ▼
1. Client validates:
   ├── Message not empty
   ├── Message ≤ 2000 chars
   └── User not banned
    │
    ▼
2. Client creates optimistic local message
   ├── ID: "local-{timestamp}"
   ├── Shown immediately in feed
   └── Status: "sending"
    │
    ▼
3. Client calls `send_live_message(room_id, message)` RPC
    │
    ├── Server validates:
    │   ├── User is authenticated
    │   ├── User is member of room
    │   ├── User is not banned
    │   ├── Chat mode allows this user
    │   ├── Slow mode cooldown respected
    │   └── Message length valid
    │
    ├── Server inserts into live_messages
    │
    └── Returns message ID
    │
    ▼
4. Realtime INSERT event fires
    │
    ▼
5. Client receives event
   ├── Matches to optimistic message (by author + text)
   ├── Replaces local message with real message
   └── Status: "sent"
```

### 8.4 Chat Moderation

| Action | Who | Effect |
|---|---|---|
| Delete message | Host, Admin, Moderator | Soft delete (deleted_at set), message removed from feed |
| Pin message | Host, Co-host | Message pinned to top, shown to all new joiners |
| Mute user | Host, Admin | User cannot send messages (live_room_bans row) |
| Block user | Host | User removed from room + cannot rejoin |
| Slow mode | Host, Co-host | 10-second cooldown on all messages |
| Followers only | Host, Co-host | Only followers can chat |

---

## 9. Reactions & Virtual Gifting

### 9.1 Reactions

Simple emoji reactions that float up the screen:

| Reaction | Emoji | Animation |
|---|---|---|
| Like | 👍 | Floats up, fades |
| Love | ❤️ | Floats up with heart pulse |
| Laugh | 😂 | Floats up with shake |
| Wow | 😮 | Floats up with zoom |
| Clap | 👏 | Floats up with bounce |

**Rate limit**: Max 5 reactions per second per user.

### 9.2 Virtual Gifts

| Gift | Cost (PodPoints) | Animation |
|---|---|---|
| Coffee | 10 | Coffee cup animation |
| Flower | 20 | Flower bloom animation |
| Mic | 50 | Microphone spin |
| Party | 100 | Confetti explosion |
| Diamond | 500 | Diamond sparkle |
| Crown | 1000 | Crown drop on recipient |

**Gift Flow:**
```
Listener taps Gift icon → Gift sheet opens
    │
    ▼
1. Select gift type
2. Enter quantity (optional)
3. Tap "Send"
    │
    ▼
4. Client calls `send_gift(room_id, gift_type, recipient_id)`
    │
    ├── Server validates:
    │   ├── User has sufficient PodPoints
    │   ├── Recipient is on stage (host or speaker)
    │   └── Room allows gifts
    │
    ├── Deducts PodPoints from sender
    ├── Credits PodPoints to recipient (minus platform fee)
    ├── Creates gift_transactions row
    └── Broadcasts gift event
    │
    ▼
5. All clients see:
   ├── Animated gift in chat feed
   ├── "User sent Coffee to Host" notification
   └── Gift counter increments on recipient
```

---

## 10. Host Controls

### 10.1 Room Settings (⚙️)

| Setting | Toggle | Description |
|---|---|---|
| Call-in | On/Off | Enable/disable listener call-in |
| Gifts | On/Off | Enable/disable virtual gifting |
| Chat Mode | Select | Normal / Slow / Followers Only / Muted |
| Room Lock | Toggle | New listeners must be approved |
| Recording | Toggle | Auto-record the session |
| Background Music | Upload | Custom background music |

### 10.2 Speaker Management

| Action | Target | Effect |
|---|---|---|
| Mute | Any speaker | Mutes their mic (they can unmute themselves) |
| Force Mute | Any speaker | Mutes their mic (they cannot unmute) |
| Disconnect | Any speaker | Removes from stage, returns to listener |
| Invite as Speaker | Any listener | Directly promotes to speaker |
| Volume Control | Any speaker | Adjusts their volume (0-100%) |

### 10.3 Audience Management

| Action | Target | Effect |
|---|---|---|
| Mute in Chat | Any listener | Prevents sending messages |
| Block | Any listener | Removes from room + prevents rejoining |
| Make Moderator | Any listener | Grants chat moderation permissions |
| Make Co-host | Any speaker | Grants speaker management permissions |
| Make Admin | Any listener | Grants limited moderation (up to 10 admins) |

---

## 11. Volume Moderation

### 11.1 Host Volume Controls (v9.6.1+)

Hosts can independently control each speaker's volume:

```
Volume Mixer Panel:
┌──────────────────────────────────────┐
│  Volume Control                      │
│                                      │
│  Host Name          🔊 ────────○── │  ← Slider 0-100%
│                                      │
│  Speaker 1          🔊 ────○───── │  ← Independent slider
│                                      │
│  Speaker 2          🔊 ──────○─── │  ← Independent slider
│                                      │
│  Speaker 3          🔊 ──○─────── │  ← Independent slider
└──────────────────────────────────────┘
```

- Volume adjustments are **local only** (each listener adjusts independently)
- Host's volume adjustments affect what listeners hear from each speaker
- Mute/unmute is a toggle alongside each slider
- Volume persists for the session

---

## 12. Live Admins

### 12.1 Admin Role

- Host can assign up to **10 admins** per room
- Admins can: mute users in chat, delete messages, block users
- Admins CANNOT: manage stage, change room settings, end room
- Admins are shown with an "Admin" badge

### 12.2 Admin Assignment Flow

```
Host taps listener → "Make Admin"
    │
    ▼
1. Check admin count < 10
2. Update role in live_room_members
3. Broadcast role change event
4. Admin badge appears on user's messages
```

---

## 13. Recording & Repurposing

### 13.1 Auto-Recording

- Recording starts automatically when host goes "On Air"
- Stored in cloud (Podbean servers) + locally on host device
- 2-hour maximum duration (free tier)
- 5-minute warning before time limit

### 13.2 Post-Live Publishing

```
Session ends
    │
    ▼
1. Recording saved to cloud
2. Host receives notification
3. Host can:
   ├── Publish as podcast episode (one-tap)
   ├── Edit recording (trim, add intro/outro)
   ├── Add chapter markers
   └── Discard recording
```

---

## 14. Fan Club

### 14.1 Structure

- Host creates Fan Club (activates in settings)
- Fans pay to join (monthly subscription in PodPoints)
- Tiers: Basic, Premium (host defines pricing)

### 14.2 Fan Club Benefits

| Benefit | Description |
|---|---|
| Priority Call-in | Fans get priority in speaker queue |
| Member Badge | Special badge on username in chat |
| Special Emojis | Exclusive emoji reactions |
| Entry Effect | Custom animation when entering room |
| Exclusive Chat | Subscriber-only chat mode |
| Early Access | Notification before public shows |

---

## 15. Monetization

### 15.1 Revenue Streams

| Stream | Description |
|---|---|
| Virtual Gifts | Listeners buy PodPoints, send gifts to host/speakers |
| Superchat | Paid highlighted messages in chat |
| Fan Club | Monthly subscription for exclusive access |
| Podcast Subscriptions | Premium podcast content |
| Ad Marketplace | Dynamic ad insertion in episodes |

### 15.2 PodPoints Economy

- 100 PodPoints = $1.00 USD (approximate)
- Host receives ~70% of gift value (platform takes 30%)
- PodPoints can be cashed out via PayPal
- Top hosts earn $400-$1900+ per month from livestreams

---

## 16. Theme & Visual Design

### 16.1 Color Palette

| Element | Color | Hex |
|---|---|---|
| Background (dark) | Near black | #1A1A2E |
| Surface | Dark gray | #16213E |
| Primary accent | Podbean green | #1DB954 |
| Secondary accent | Gold/yellow | #FFD700 |
| Text primary | White | #FFFFFF |
| Text secondary | Light gray | #A0A0A0 |
| Text muted | Gray | #707070 |
| Live indicator | Red | #FF4444 |
| Superchat | Gold | #FFD700 |
| Gift highlight | Pink | #FF69B4 |
| Divider | Dark gray | #2A2A3E |

### 16.2 Typography

- **Headers**: System bold (SF Pro Bold / Roboto Bold)
- **Body**: System regular (SF Pro Regular / Roboto Regular)
- **Chat messages**: 14-15px
- **Usernames**: 13px, bold
- **Timestamps**: 11px, muted
- **Labels**: 12px, medium weight

### 16.3 Spacing

- Screen margin: 16px
- Card padding: 12px
- Avatar size (speakers): 64px
- Avatar size (chat): 32px
- Chat item height: ~48px
- Bottom toolbar height: 56px
- Top bar height: 56px

### 16.4 No Glassmorphism

Podbean uses **solid flat colors** throughout:
- Solid backgrounds (#1A1A2E)
- No blur effects
- No transparency overlays
- No gradient backgrounds in the live room
- Simple shadows for depth (very subtle)

### 16.5 No Light Mode in Live Room

The live room is **always dark**. This is intentional for:
- Better visibility of speaker avatars
- Reduced eye strain during long sessions
- Professional broadcast aesthetic
- Battery savings on OLED screens

---

## 17. Icons & Navigation

### 17.1 Bottom Navigation

| Tab | Icon (active) | Icon (inactive) | Label |
|---|---|---|---|
| Home | Filled house | Outline house | Home |
| Discover | Filled compass | Outline compass | Discover |
| Live | Filled radio/broadcast | Outline radio/broadcast | Live |
| Library | Filled folder | Outline folder | Library |
| Profile | Filled person | Outline person | Me |

### 17.2 Live Room Icons

| Element | Icon | Size |
|---|---|---|
| Call-in button | Phone handset | 24px |
| Gift button | Gift box | 24px |
| Share button | Arrow share | 24px |
| Chat send | Paper plane | 24px |
| Mic (active) | Microphone | 24px |
| Mic (muted) | Microphone with slash | 24px |
| End call | Phone down (red) | 24px |
| Settings | Gear | 24px |
| Back | Arrow left | 24px |
| More | Three dots | 24px |
| Volume | Speaker waves | 20px |
| Pin | Pin | 16px |
| Block | Shield with X | 20px |
| Admin badge | Shield with check | 16px |

### 17.3 Icons Are Proper Icons

- NO emoji used as icons
- NO emoji-as-icon anywhere in the UI
- All icons are proper SVG/PNG icon assets
- Consistent 24px size for toolbar icons
- Consistent 20px size for inline icons
- Consistent 16px size for badges

---

## 18. Community Section (2025)

### 18.1 New Feature

The Community section lives within the Live tab and provides:
- **Posts** from creators (text, images)
- **Comments/replies** on posts
- **Live status indicators** on posts
- **Discovery** — browse active communities
- **Engagement** — like, comment, share

### 18.2 Purpose

- Pre-show engagement (creators post topics, listeners discuss)
- Post-show follow-up (recaps, highlights)
- Community building between live sessions
- Discovery — new listeners find active communities

---

## 19. Database Schema (Estimated)

See Section 3.2 for full table definitions. Key design principles:

1. **UUID primary keys** for all entities
2. **Soft deletes** for messages (deleted_at)
3. **Event sourcing** for room events (live_room_events)
4. **Optimistic updates** with realtime reconciliation
5. **Denormalized counters** for performance (listener_count, total_messages)
6. **JSONB columns** for flexible metadata
7. **Unique constraints** for business rules (one pending request per user per room)

---

## 20. API & Real-Time Events

### 20.1 RPC Functions

| Function | Parameters | Purpose |
|---|---|---|
| `start_live_room` | title, category, description, cover | Create + start room |
| `end_live_room` | room_id | End room, finalize analytics |
| `heartbeat_live_room` | room_id | Host keep-alive (30s) |
| `join_live_room` | room_id | Listener joins |
| `leave_live_room` | room_id | Listener leaves |
| `request_to_speak` | room_id | Listener requests stage |
| `cancel_speaker_request` | room_id | Withdraw request |
| `leave_stage` | room_id | Speaker leaves stage |
| `approve_speaker_request` | room_id, request_id | Host approves |
| `reject_speaker_request` | room_id, request_id | Host rejects |
| `invite_speaker` | room_id, user_id | Host invites directly |
| `set_member_role` | room_id, user_id, role | Change member role |
| `send_live_message` | room_id, message, type | Send chat message |
| `send_live_reaction` | room_id, reaction_type | Send reaction |
| `send_gift` | room_id, gift_type, recipient_id | Send virtual gift |
| `block_user` | room_id, user_id | Block from room |
| `mute_user` | room_id, user_id | Mute in chat |

### 20.2 Real-Time Channels

| Channel | Table | Events | Purpose |
|---|---|---|---|
| `live-room-status:{id}` | live_rooms | UPDATE | Room status changes |
| `live-room-members:{id}` | live_room_members | INSERT, UPDATE, DELETE | Member join/leave/role change |
| `live-speaker-requests:{id}` | live_speaker_requests | INSERT, UPDATE, DELETE | Speaker request queue |
| `live-messages:{id}` | live_messages | INSERT, UPDATE | Chat messages |
| `live-reactions:{id}` | live_room_reactions | INSERT | Reactions |
| `live-gifts:{id}` | gift_transactions | INSERT | Gift events |
| `live-presence:{id}` | (presence system) | JOIN, LEAVE | Online status |

---

## 21. Security Model

### 21.1 Row Level Security

| Table | Policy |
|---|---|
| live_rooms | Public read, owner write |
| live_room_members | Members read own room, host/co-host write |
| live_messages | Members read own room, author delete own, host/admin delete any |
| live_speaker_requests | Requester read own, host/co-host read/write all |
| gift_transactions | Sender read own, recipient read own, host read room |
| live_room_bans | Host/admin read/write own room |

### 21.2 Authentication

- JWT tokens for API access
- LiveKit tokens for audio (short-lived, role-based)
- `canPublish` flag on LiveKit token controls mic access
- Token re-minted on role change

### 21.3 Rate Limiting

| Action | Limit |
|---|---|
| Messages | 1 per second (normal), 1 per 10 seconds (slow mode) |
| Reactions | 5 per second |
| Speaker requests | 1 active request at a time |
| Gifts | 10 per minute |
| Room creation | 1 per user at a time |

---

## 22. Multi-User Test Scenarios

### 22.1 Basic Flow Test

```
Users: Host (H), Listener1 (L1), Listener2 (L2)

1. H creates room → Room status: live
2. L1 joins → L1 sees room, chat works
3. L2 joins → L2 sees room, listener count: 2
4. L1 sends chat message → L2 and H see it
5. L2 sends chat message → L1 and H see it
6. H sends chat message → L1 and L2 see it
```

### 22.2 Call-In Flow Test

```
Users: Host (H), Listener1 (L1), Listener2 (L2)

1. H creates room
2. L1 joins
3. L1 taps "Call-in" → Request appears for H
4. H approves → L1's mic activates, appears on stage
5. L1 speaks → H and L2 hear L1
6. L1 taps "Hang up" → L1 returns to listener
7. L2 taps "Call-in" → Request appears for H
8. H declines → L2 sees "Request declined"
9. L2 taps "Call-in" again → New request
10. H approves → L2 on stage
```

### 22.3 Moderation Test

```
Users: Host (H), Admin (A), Listener1 (L1)

1. H creates room
2. H makes A an admin
3. L1 sends inappropriate message
4. A deletes message → Message removed from feed
5. L1 sends another inappropriate message
6. A mutes L1 → L1 cannot send messages
7. L1 tries to send → "You are muted" error
8. H unmutes L1 → L1 can send again
9. L1 continues spamming
10. H blocks L1 → L1 removed from room, cannot rejoin
```

### 22.4 Gift Flow Test

```
Users: Host (H), Listener1 (L1)

1. H creates room with gifts enabled
2. L1 joins
3. L1 taps Gift → Gift sheet opens
4. L1 selects "Coffee" (10 PodPoints)
5. L1 taps "Send"
6. All users see: "🎁 L1 sent Coffee to H"
7. Gift counter on H increments
8. H's PodPoints balance increases (minus platform fee)
```

### 22.5 Concurrent Speakers Test

```
Users: Host (H), L1-L7 (7 listeners)

1. H creates room
2. L1-L7 all join
3. L1 calls in → H approves → L1 on stage
4. L2 calls in → H approves → L2 on stage
5. Continue until 8 speakers (H + 7)
6. L8 joins → tries to call in → "Stage is full"
7. L1 leaves stage → slot opens
8. L8 calls in → H approves → L8 on stage
```

### 22.6 Edge Cases

| Scenario | Expected Behavior |
|---|---|
| Host loses connection | 30s heartbeat timeout → room ends if no co-host |
| Listener app crashes | Presence timeout → removed from room |
| Double-tap call-in | Only one request created (idempotent) |
| Approve then immediately remove | Speaker briefly appears then removed |
| Chat while disconnected | Messages queued, sent on reconnect |
| Gift with insufficient balance | Error: "Insufficient PodPoints" |
| Join ended room | Error: "This room has ended" |
| Request to speak when not member | Auto-join first, then request |

---

## Appendix: Version History (Key Features)

| Version | Date | Feature |
|---|---|---|
| 6.1.11 | Dec 2024 | Enhanced live room layout and UI |
| 6.1.12 | Jan 2025 | Optimized livestream chat UI |
| 6.1.13 | Feb 2025 | +2 call-in seats (total 8), Community section |
| 6.1.14 | Mar 2025 | Community section on Live page |
| 6.2.0 | May 2025 | Mark feature for recordings |
| 6.2.1 | Jun 2025 | Host volume control for speakers |
| 6.3.0 | Jul 2025 | Volume control in group recording, podcast settings |
| 9.6.1 | Jul 2025 | Host volume adjustment during livestream |
| 9.6.3 | Jul 2025 | Bug fixes |
| 9.6.4 | Sep 2025 | Optimizations |
| 9.6.5 | Sep 2025 | Optimizations |
| 9.6.6 | Oct 2025 | Bug fixes |

**Note:** Podbean announced in March 2026 that they would sunset the livestream feature by June 2026, focusing instead on AI tools. This makes EcoCast's replication of the Podbean Live model even more valuable as the reference platform is being discontinued.

---

## 23. Full App Navigation Structure

### Bottom Tab Bar (5 tabs)

| Tab | Icon | Label | Primary Function |
|---|---|---|---|
| **Home** | House | "Home" | For You feed, recommendations, trending, live rooms |
| **Discover** | Compass/Magnifier | "Discover" | Search, categories, trending, audiobooks |
| **Library** | Book/Stack | "Library" | Followed podcasts, playlists, downloads, queue |
| **Live** | Radio/Broadcast | "Live" | Active live rooms, community posts, live discovery |
| **Profile** | Person | "Profile" | User profile, settings, creator tools, wallet |

### Profile Tab Sub-Navigation
The Profile tab contains a sub-menu (not bottom nav) with:
- My Profile (public view)
- My Wallet (coins, earnings, withdrawals)
- Settings
- Creator Dashboard (if creator)
- Notifications (badge count)

---

## 24. Home / "For You" Tab

### Layout
```
┌─────────────────────────────────┐
│  [Profile Icon]  ECOCAST  [🔔]  │  ← Top bar
├─────────────────────────────────┤
│  ┌───────────────────────────┐  │
│  │  LIVE NOW (horizontal)    │  │  ← Horizontal scroll of active live rooms
│  │  [🔴 Room1] [🔴 Room2]   │  │     Each: 120×120px card with live badge
│  └───────────────────────────┘  │
│                                 │
│  CONTINUE LISTENING             │  ← Section header (UPPERCASE)
│  ┌──────┐ ┌──────┐ ┌──────┐   │  ← Horizontal scroll
│  │Ep 12 │ │Ep 8  │ │Ep 3  │   │     Each: 100×100px cover + title + progress bar
│  │██░░░░│ │███░░░│ │░░░░░░│   │
│  └──────┘ └──────┘ └──────┘   │
│                                 │
│  RECOMMENDED FOR YOU            │
│  ┌──────┐ ┌──────┐ ┌──────┐   │  ← Horizontal scroll
│  │Show 1│ │Show 2│ │Show 3│   │     Each: 120×120px cover + title + author
│  └──────┘ └──────┘ └──────┘   │
│                                 │
│  TRENDING NOW                   │
│  ┌──────┐ ┌──────┐ ┌──────┐   │
│  │Show 4│ │Show 5│ │Show 6│   │
│  └──────┘ └──────┘ └──────┘   │
│                                 │
│  NEW EPISODES                   │
│  [Episode card] ──────────── ↗  │  ← Vertical list
│  [Episode card] ──────────── ↗  │     Each: 56px cover + title + podcast name + time
│  [Episode card] ──────────── ↗  │
└─────────────────────────────────┘
```

### Section Types
1. **Live Now** — Horizontal scroll, max 6 rooms, 120×120px cards with pulsing 🔴 badge, host avatar, listener count
2. **Continue Listening** — Horizontal scroll, 100×100px cover art, episode title, progress bar (amber line)
3. **Recommended For You** — Horizontal scroll, 120×120px cover, podcast title, creator name
4. **Trending Now** — Horizontal scroll, same card style as Recommended
5. **New Episodes** — Vertical list, 56×56px thumbnail, episode title, podcast name, time ago, 3-dot menu
6. **Audiobooks** (if enabled) — Horizontal scroll, book covers

### Behavior
- Sections are personalized based on listening history
- Each horizontal section has a "See All" link → full grid view
- Pull-to-refresh on entire page
- Mini player visible at bottom when episode is playing
- Infinite vertical scroll (load more sections)

### Data Source
- Personalized via recommendation algorithm
- "For You" is default landing tab
- No category filter on home — categories are in Discover tab

---

## 25. Discover Tab

### Layout
```
┌─────────────────────────────────┐
│  🔍 Search podcasts...          │  ← Pill search bar (28px radius, #282828 bg)
├─────────────────────────────────┤
│  [All] [Podcasts] [Episodes]    │  ← Filter chips (horizontal scroll)
│  [Live] [Audiobooks]            │
├─────────────────────────────────┤
│                                 │
│  CATEGORIES                     │  ← UPPERCASE section header
│  [🎯] [📚] [🎭] [💼] [🏋️]    │  ← Horizontal scroll of category icons
│  True Crime  Tech  Comedy ...   │     60×60px circular icon + label
│                                 │
│  TOP CHARTS                     │
│  1. [Cover] Show Name ★ 4.8     │  ← Numbered list, 48×48px cover
│  2. [Cover] Show Name ★ 4.7     │
│  3. [Cover] Show Name ★ 4.6     │
│                                 │
│  FEATURED COLLECTIONS           │
│  ┌────────────┐ ┌────────────┐ │  ← Horizontal scroll, large cards
│  │ "Best of   │ │ "True Crime│ │     200×120px with gradient overlay
│  │  2025"     │ │  Binge"    │ │
│  └────────────┘ └────────────┘ │
│                                 │
│  TRENDING SEARCHES              │
│  [podcast name] [podcast name]  │  ← Tag cloud, tappable
│  [podcast name] [podcast name]  │
│                                 │
│  EXPLORE BY TOPIC               │
│  [Business] [Health] [Music]    │  ← Horizontal scroll of topic pills
│  [Science] [History] [Sports]   │
└─────────────────────────────────┘
```

### Search Behavior
- Tap search bar → full-screen search overlay
- Recent searches (max 10, stored locally)
- Auto-suggest as you type (debounced 300ms)
- Search by: podcast name, episode name, author name
- Results tabs: All | Podcasts | Episodes | Live | People

### Categories (Standard Podbean Categories)
Arts, Business, Comedy, Education, Fiction, Government, Health & Fitness, History, Kids & Family, Leisure, Music, News, Religion & Spirituality, Science, Society & Culture, Sports, Technology, True Crime, TV & Film

### Filter Chips
- All (default)
- Podcasts
- Episodes
- Live (active live rooms)
- Audiobooks
- People (creators/podcasters)

---

## 26. Library Tab

### Layout
```
┌─────────────────────────────────┐
│  LIBRARY                   [⚙️] │  ← Title + settings icon
├─────────────────────────────────┤
│  [Following] [Playlists]        │  ← Tab switcher
│  [Downloads] [Queue]            │
├─────────────────────────────────┤
│                                 │
│  (Following tab - default)      │
│  🔍 Search your library...      │  ← Pill search bar
│  Sort: [Recently Updated ▼]     │  ← Sort dropdown
│                                 │
│  [Cover] Podcast Name           │  ← Vertical list
│  Latest: Episode Title    2h ago │     56×56px cover + podcast name
│  ████████░░░░ 65%               │     + latest episode + progress
│                                 │
│  [Cover] Podcast Name           │
│  Latest: Episode Title    1d ago │
│  Not started                    │
│                                 │
│  (Playlists tab)                │
│  + Create Playlist              │  ← Button to create new
│  [🎵] My Playlist         12 ep │  ← Playlist cards
│  [🎵] Workout Mix          8 ep │
│                                 │
│  (Downloads tab)                │
│  [Downloaded episode]     ✓     │  ← List with checkboxes
│  [Downloaded episode]     ✓     │     Swipe to delete
│  Storage: 450MB / 2GB           │  ← Storage indicator
│                                 │
│  (Queue tab)                    │
│  1. [Cover] Current episode ▶   │  ← Drag to reorder
│  2. [Cover] Next episode        │
│  3. [Cover] After that          │
└─────────────────────────────────┘
```

### Following Sub-Tab
- List of all followed podcasts
- Sort options: Recently Updated, Alphabetical, Most Listened
- Each item: 56×56px cover, podcast name, latest episode title, time since update, progress bar
- Long press → options (Unfollow, Move to Folder, Auto-download)
- Batch mode: Select multiple → Batch Download / Batch Delete / Batch Add to Playlist

### Playlists Sub-Tab
- Create new playlist (name + optional cover)
- Each playlist: cover (or stacked covers), name, episode count
- Drag-and-drop reorder within playlist

### Downloads Sub-Tab
- All downloaded episodes
- Storage used indicator
- Auto-delete played toggle (in settings)
- Swipe to delete individual items

### Queue Sub-Tab
- Current playing + upcoming
- Drag-and-drop reorder
- Swipe to remove from queue

### Folder Management (2025+)
- "Manage Folder" feature on Library page
- Organize followed podcasts into folders
- Folders appear as expandable groups in Following tab

---

## 27. Mini Player

### Design Spec
```
┌─────────────────────────────────┐
│ [40×40  ] Title of Episode      │
│ [Cover  ] Podcast Name     ▶ ⏭ │  ← Play/Pause + Next
│ [  Art  ] ────────██░░░░─────── │  ← Progress line (2px amber)
└─────────────────────────────────┘
Height: 56px
Background: #1E1E1E
Cover: 40×40px, 4px radius
Progress: 2px amber (#F5A623) line at bottom
Play button: 24px, amber when playing
Next button: 20px, white
Title: 14px, white, maxLines: 1
Subtitle: 12px, #A0A0A0, maxLines: 1
```

### Behavior
- Tap anywhere on mini player → expand to full player
- Swipe down → dismiss (return to previous screen)
- Always visible when audio is playing
- Progress line updates in real-time
- Play/pause button toggles playback state

---

## 28. Full Player Screen

### Layout
```
┌─────────────────────────────────┐
│         ⌄ (drag down)           │  ← Dismiss handle
│                                 │
│      ┌─────────────────┐        │
│      │                 │        │
│      │   280×280px     │        │  ← Large cover art
│      │   Album Art     │        │     12px radius, subtle shadow
│      │                 │        │
│      └─────────────────┘        │
│                                 │
│      Episode Title Here         │  ← 18px, white, bold
│      Podcast Name               │  ← 14px, #A0A0A0
│      Creator Name               │  ← 12px, #707070
│                                 │
│  ────────██░░░░░░░░░───────     │  ← Progress bar (4px height)
│  12:34              45:67       │     Current / Total time
│                                 │
│  ⏪15    ▶/⏸    30⏩            │  ← Rewind 15s, Play/Pause, Forward 30s
│                                 │
│  🔀    🔁    ⏱️    📶           │  ← Shuffle, Repeat, Sleep, Speed
│  Speed: 1.0x                    │
│                                 │
│  [🎵] [⬇️] [📤] [⋯]           │  ← Playlist, Download, Share, More
│                                 │
│  UP NEXT                        │
│  1. [Cover] Next episode   3:42 │  ← Up next queue
│  2. [Cover] Another ep     28:15│
└─────────────────────────────────┘
```

### Player Controls
| Control | Function |
|---|---|
| ⏪15 | Rewind 15 seconds (configurable: 10/15/30) |
| ▶/⏸ | Play/Pause toggle |
| 30⏩ | Forward 30 seconds (configurable: 10/15/30) |
| 🔀 | Shuffle toggle (for playlists) |
| 🔁 | Repeat mode (off / one / all) |
| ⏱️ | Sleep timer (15m/30m/45m/60m/90m/end of episode) |
| 📶 | Playback speed (0.5x/0.75x/1.0x/1.25x/1.5x/2.0x/Intelligent Speed) |
| Intelligent Speed | Removes silences without distortion (Podbean proprietary) |
| Volume Boost | Normalizes volume for quiet podcasts |

### Additional Player Features
- **Auto-play next**: Toggle in settings, plays next episode in queue/playlist
- **Chromecast/AirPlay**: Cast button when device detected
- **Bluetooth**: Auto-resume on Bluetooth connect
- **CarPlay/Android Auto**: Simplified large-button UI
- **Chapter markers**: If episode has chapters, show chapter list
- **Bookmarks**: Save position at any point, view all bookmarks
- **Mark feature** (2025): Highlight key points or errors in recordings

---

## 29. Profile Page

### Own Profile Layout
```
┌─────────────────────────────────┐
│  [⚙️ Settings]     [✏️ Edit]    │
│                                 │
│      [80×80 Avatar]             │  ← Circular avatar
│      Username                   │  ← 22px, white, bold
│      @handle                    │  ← 14px, #A0A0A0
│      Bio text here...           │  ← 14px, #707070
│                                 │
│  [Following] [Followers]        │  ← Tap to view lists
│    128          1.2K            │
│                                 │
│  [✏️ Edit Profile]              │  ← Amber button, full width
│                                 │
│  ─────────────────────────────  │
│  [My Podcasts] [Playlists]      │  ← Tab switcher
│  [Liked] [History]              │
│  ─────────────────────────────  │
│                                 │
│  (My Podcasts tab)              │
│  [Cover] My Podcast Name        │  ← Created podcasts
│  12 episodes • 1.2K plays       │
│                                 │
│  (Liked tab)                    │
│  [Cover] Liked Episode          │  ← Liked/bookmarked episodes
│  Podcast Name • 45 min          │
│                                 │
│  (History tab)                  │
│  [Cover] Recently Played        │  ← Play history
│  Played 2 hours ago             │
└─────────────────────────────────┘
```

### Public Profile (Other Users)
```
┌─────────────────────────────────┐
│  [← Back]          [📤 Share]   │
│                                 │
│      [80×80 Avatar]             │
│      Display Name               │
│      @handle                    │
│      Bio text...                │
│                                 │
│  [Following] [Followers]        │
│    128          1.2K            │
│                                 │
│  [+ Follow] or [Following ✓]    │  ← Toggle button
│                                 │
│  ─────────────────────────────  │
│  [Podcasts] [Playlists]         │
│  ─────────────────────────────  │
│                                 │
│  Their podcasts and playlists   │
└─────────────────────────────────┘
```

### Profile Stats
- Following count (tappable → following list)
- Followers count (tappable → followers list)
- Total plays (aggregate of all episodes)
- Member since date

---

## 30. Settings Page

### Layout
```
┌─────────────────────────────────┐
│  [← Back]      SETTINGS         │
├─────────────────────────────────┤
│                                 │
│  ACCOUNT                        │
│  [👤] Edit Profile              │
│  [🔑] Change Password           │
│  [🔗] Connected Accounts        │
│  [🗑️] Delete Account            │
│                                 │
│  PLAYBACK                       │
│  [⏩] Skip Intervals            │  ← Forward/Back seconds
│  [🔄] Auto-play Next            │  ← Toggle
│  [🎯] Intelligent Speed         │  ← Toggle
│  [🔊] Volume Boost              │  ← Toggle
│  [🌙] Sleep Timer Default       │
│                                 │
│  DOWNLOADS                      │
│  [📥] Auto Download New Eps     │  ← Per-podcast toggle
│  [🔢] Auto Downloads to Keep    │  ← 1/3/5/10/All
│  [🗑️] Auto Delete Played        │  ← Toggle
│  [📶] Cellular Downloads        │  ← Toggle (warns about data)
│  [💾] Storage Location           │  ← Internal / SD Card
│                                 │
│  NOTIFICATIONS                  │
│  [🔔] New Episodes              │  ← Toggle
│  [💬] New Comments              │  ← Toggle
│  [🎯] Recommendations           │  ← Toggle
│  [🔴] Live Show Alerts          │  ← Toggle
│                                 │
│  PLAYBACK DEFAULTS              │
│  [📶] Default Speed             │  ← 0.5x - 2.0x
│  [⏸️] Default Volume             │
│  [🔀] Default Shuffle           │  ← Toggle
│                                 │
│  APPEARANCE                     │
│  [🎨] Theme (Dark/Light/System) │
│  [🔤] Font Size                 │
│                                 │
│  ABOUT                          │
│  [ℹ️] Version 9.8.2             │
│  [📋] Terms of Service          │
│  [🔒] Privacy Policy            │
│  [💬] Contact Support           │
│  [⭐] Rate the App              │
└─────────────────────────────────┘
```

### Settings Sections Detail
1. **Account**: Edit profile, change password, connected accounts (Google/Apple/Facebook), delete account (with confirmation)
2. **Playback**: Skip intervals (10/15/30s), auto-play next, intelligent speed, volume boost, sleep timer default
3. **Downloads**: Auto-download new episodes (per-podcast), auto-downloads to keep limit, auto-delete played, cellular data controls, storage location
4. **Notifications**: New episodes, comments, recommendations, live show alerts — each independently toggleable
5. **Playback Defaults**: Default speed, volume, shuffle
6. **Appearance**: Dark/light/system theme, font size
7. **About**: Version, terms, privacy, support, rate app

---

## 31. Notifications Page

### Layout
```
┌─────────────────────────────────┐
│  [← Back]    NOTIFICATIONS      │
├─────────────────────────────────┤
│  [All] [Mentions] [Gifts]       │  ← Filter tabs
│                                 │
│  TODAY                          │
│  🔴 [Avatar] Host Name is       │  ← Live notification
│     live now! "Episode Title"   │     Timestamp: 2m ago
│     [Join Now]                  │
│                                 │
│  [Avatar] New episode from      │  ← New episode notification
│     Podcast Name                │     Timestamp: 1h ago
│     "Episode Title"             │
│     [Play] [Download]           │
│                                 │
│  YESTERDAY                      │
│  [Avatar] @user liked your      │  ← Social notification
│     comment                     │     Timestamp: 1d ago
│                                 │
│  [Avatar] @user started         │  ← Follow notification
│     following you               │
│     [Follow Back]               │
│                                 │
│  EARLIER                        │
│  [Gift] @user sent you a        │  ← Gift notification
│     Rose 🌹                     │
│  [Avatar] New comment on        │  ← Comment notification
│     "Episode Title"             │
└─────────────────────────────────┘
```

### Notification Types
| Type | Icon | Action |
|---|---|---|
| New episode | 🎧 | Tap → episode detail / Play / Download |
| Live now | 🔴 | Tap → join live room |
| New follower | 👤 | Tap → view profile / Follow back |
| Comment | 💬 | Tap → view comment |
| Like | ❤️ | Tap → view content |
| Gift received | 🎁 | Tap → view gift details |
| Mention | @ | Tap → view context |
| System | ℹ️ | Tap → view details |

### Behavior
- Grouped by date (Today, Yesterday, Earlier, This Week, Older)
- Badge count on Profile tab icon
- Pull-to-refresh
- Mark all as read (in settings or overflow menu)
- Swipe to dismiss individual notifications
- Real-time updates via WebSocket

---

## 32. Creator Dashboard

### Entry Point
Profile tab → "Creator Dashboard" (only visible if user is a creator)

### Dashboard Layout
```
┌─────────────────────────────────┐
│  CREATOR DASHBOARD              │
├─────────────────────────────────┤
│                                 │
│  OVERVIEW CARDS                 │
│  ┌──────┐ ┌──────┐ ┌──────┐   │  ← 3 metrics cards, horizontal scroll
│  │Total │ │Total │ │Latest│   │
│  │Plays │ │Fans  │ │Ep    │   │
│  │12.4K │ │856   │ │2.1K  │   │
│  └──────┘ └──────┘ └──────┘   │
│                                 │
│  QUICK ACTIONS                  │
│  [🎤 Record] [📤 Upload]       │  ← Action buttons
│  [📊 Analytics] [🔴 Go Live]   │
│                                 │
│  MY PODCASTS                    │
│  [Cover] Podcast Name           │  ← List of created podcasts
│  12 episodes • Published        │
│  [Edit] [Analytics]            │
│                                 │
│  DRAFTS                         │
│  [Draft] Episode Title          │  ← Unpublished drafts
│  Last edited: 2 days ago        │
│  [Continue Editing]             │
│                                 │
│  RECENT EPISODES                │
│  [Episode] Title       2.1K    │  ← Recent episodes with stats
│  Published Sep 10       ▶️      │
│  [Edit] [Stats] [Share]        │
│                                 │
│  EARNINGS SUMMARY               │
│  This Month: $124.50            │  ← Wallet earnings
│  Total: $2,450.00               │
│  [View Wallet →]                │
└─────────────────────────────────┘
```

### Quick Actions
| Action | Function |
|---|---|
| Record | Opens in-app recording studio |
| Upload | Opens episode upload flow |
| Analytics | Opens creator analytics page |
| Go Live | Opens live stream creation flow |

---

## 33. Creator Analytics Page

### Layout
```
┌─────────────────────────────────┐
│  [← Back]     ANALYTICS         │
├─────────────────────────────────┤
│  [Overview] [Episodes] [Fans]   │  ← Tab switcher
│                                 │
│  (Overview tab)                 │
│  Date Range: [Last 30 Days ▼]   │
│                                 │
│  ┌─────────────────────────┐    │
│  │  Downloads Chart         │    │  ← Line/area chart
│  │  ████████░░██████░░      │    │     Amber line on dark bg
│  │  ███░░░░████████████░    │    │
│  └─────────────────────────┘    │
│                                 │
│  Downloads    12,450   ↑ 12%    │  ← Metric cards
│  Listeners     3,200   ↑ 8%    │
│  New Followers    156   ↑ 22%   │
│  Interactions    890   ↑ 5%    │
│                                 │
│  TOP EPISODES                   │
│  1. Episode Title    2,100      │  ← Ranked list
│  2. Episode Title    1,850      │
│  3. Episode Title    1,200      │
│                                 │
│  AUDIENCE INSIGHTS              │
│  ┌─────────────────────────┐    │
│  │ Geographic: US 45%      │    │  ← Pie/donut charts
│  │           UK 12%        │    │
│  │           CA 8%         │    │
│  └─────────────────────────┘    │
│  ┌─────────────────────────┐    │
│  │ Platforms: iOS 62%      │    │
│  │           Android 38%   │    │
│  └─────────────────────────┘    │
│  ┌─────────────────────────┐    │
│  │ Most Active: Tue 3pm    │    │  ← Heatmap or bar chart
│  │            Wed 8am      │    │
│  └─────────────────────────┘    │
│                                 │
│  ENGAGEMENT (Intel)             │
│  Avg. consumption: 78%          │  ← How much of episodes heard
│  Skip points: 12:34, 25:00     │  ← Where listeners skip/pause
│  Retention: 65% week-over-week  │
│                                 │
│  (Episodes tab)                 │
│  Compare performance:           │
│  Latest vs avg of last 10/50    │
│  [Episode list with bar charts] │
│                                 │
│  (Fans tab)                     │
│  Top supporters                 │
│  Fan club members               │
│  Engagement scores              │
└─────────────────────────────────┘
```

### Analytics Metrics
| Metric | Description |
|---|---|
| Downloads | Every time episode file is accessed (download + stream) |
| Listeners | Unique daily listeners, summed across period |
| New Followers | Net new followers per day |
| Interactions | Likes + comments received |
| Engagement Intel | Avg consumption time, skip/pause moments, retention |
| Geographic | Listener locations (country/city) |
| Platforms | iOS vs Android vs Web |
| Most Active Times | Days and hours with most downloads |
| Download Sources | Apple Podcasts, Spotify, Podbean app, browser, etc. |
| Performance Comparison | Latest episode vs avg of last 10/50 episodes |

---

## 34. Podcast / Episode Upload Flow

### Podcast Creation
```
Step 1: Podcast Details
  - Title (required)
  - Description (required)
  - Category (required, dropdown)
  - Cover Art (required, 3000×3000px recommended)
  - Language
  - Explicit content toggle
  - Website URL

Step 2: Settings
  - Visibility: Public / Private / Premium
  - Comments: Enable/Disable
  - RSS Feed: Auto-generate / Custom

Step 3: Review & Publish
  - Preview how podcast will appear
  - Submit to directories toggle
  - Publish
```

### Episode Upload
```
Step 1: Select Podcast (if multiple)
  - Choose which podcast to add episode to

Step 2: Upload Audio
  - Choose File / Record New
  - Supported: MP3, M4A, WAV, AAC, OGG
  - Max file size: 200MB (free) / Unlimited (premium)

Step 3: Episode Details
  - Title (required)
  - Description / Show Notes (required)
  - Episode Number (optional)
  - Season Number (optional)
  - Episode Art (optional, inherits podcast art)
  - Episode Type: Full / Trailer / Bonus
  - Explicit content toggle

Step 4: Advanced Options
  - Schedule publish date/time
  - Premium-only toggle (set price)
  - AD insertion points
  - Chapter markers
  - Transcript upload

Step 5: Publish / Schedule / Save Draft
  - Publish Now
  - Schedule for later
  - Save as Draft
```

### Recording Studio (In-App)
```
┌─────────────────────────────────┐
│  [← Back]   RECORDING STUDIO    │
├─────────────────────────────────┤
│                                 │
│      [Large waveform display]   │  ← Real-time waveform
│      00:12:34                   │     Recording time
│                                 │
│  [🎵 Add Music] [🔊 Add Effect] │  ← Background music/SFX
│                                 │
│  [⏪]  [⏺ Record]  [⏹ Stop]   │  ← Transport controls
│                                 │
│  [✂️ Edit] [🔀 Split] [📎 Merge]│  ← Post-production
│  [📤 Export]                     │
│                                 │
│  RECORDED SEGMENTS              │
│  1. Segment 1    05:23    ▶️    │  ← List of recordings
│  2. Segment 2    08:45    ▶️    │     Tap to play/edit
│  3. Intro        00:15    ▶️    │     Drag to reorder
│                                 │
│  [📤 Upload as Episode]         │  ← Publish button
└─────────────────────────────────┘
```

### Recording Features
- One-tap recording
- Background music library
- Sound effects library
- Intelligent silence removal
- Split, merge, cut, trim
- Add intro/outro
- Cloud backup of recordings
- Remote group recording (invite guests)
- Real-time chat during recording
- AI audio optimization
- AI content generator (text-to-podcast)
- Add Mark feature for highlighting key moments
- Reorder saved recordings

---

## 35. Wallet & Monetization

### Wallet Page
```
┌─────────────────────────────────┐
│  [← Back]       WALLET          │
├─────────────────────────────────┤
│                                 │
│  BALANCE                        │
│  ┌─────────────────────────┐    │
│  │  🫘 1,250 Golden Beans   │    │  ← Current balance
│  │  ≈ $178.57 USD           │    │     Approximate USD value
│  └─────────────────────────┘    │
│                                 │
│  [Buy Beans]  [Cash Out]        │  ← Primary actions
│                                 │
│  EARNINGS BREAKDOWN             │
│  This Month     $124.50         │
│  Last Month     $98.20          │
│  Total Earned   $2,450.00       │
│                                 │
│  PodPoints: 8,750 pts           │  ← Host earnings
│  ($125.00 USD equivalent)       │     100 pts = $1.00
│  [Cash Out to PayPal →]         │     Min payout: $20
│                                 │
│  TRANSACTIONS                   │
│  [Gift from @user]  +50 🫘 2h   │  ← Transaction history
│  [Fan Club join]   +200 🫘 1d   │
│  [Bean purchase]  +350 🫘 3d    │
│  [Cash out]       -500 🫘 1w    │
└─────────────────────────────────┘
```

### Golden Beans (Virtual Currency)
| Package | Price | Beans | Value |
|---|---|---|---|
| Small | $0.99 | 7 beans | ~$0.14/bean |
| Medium | $4.99 | 35 beans | ~$0.14/bean |
| Large | $9.99 | 70 beans | ~$0.14/bean |
| XL | $19.99 | 140 beans | ~$0.14/bean |
| XXL | $49.99 | 350 beans | ~$0.14/bean |
| Mega | $99.99 | 700 beans | ~$0.14/bean |

### Host Earnings
- 7 Golden Beans = 50 PodPoints
- 100 PodPoints = $1.00 USD
- Minimum cash out: $20
- Payout via PayPal on 10th of following month

### Premium Subscription (Listener)
| Plan | Price | Benefits |
|---|---|---|
| Premium Monthly | $2.99/mo | Remove ads, customize homepage, unlimited playlists, priority support |
| Premium Yearly | $19.99/yr | Same as monthly (save ~44%) |
| Premium+ Monthly | $4.99/mo | All Premium + unlimited ambient sounds |
| Premium+ Yearly | $29.99/yr | Same as Premium+ monthly (save ~50%) |

### Monetization Methods for Creators
1. **Virtual Gifts**: Fans send Golden Beans during live streams
2. **Fan Club**: Recurring monthly subscription from fans
3. **Premium Content**: Paid podcast episodes/series
4. **Ads Marketplace**: Dynamic ad insertion
5. **Apple Podcasts Subscriptions**: Integrated with Apple's subscription platform
6. **Patron Program**: Recurring fan funding (like Patreon, built into Podbean)

### Withdrawal Methods
- PayPal (primary)
- Bank transfer (select regions)
- Mobile money (select regions — Paystack integration)

---

## 36. Fan Club (Detailed)

### What It Is
An exclusive community of devoted followers. Hosts create posts and share exclusive content. Fans pay a one-time or recurring fee to join.

### Host Setup
```
Profile → Live → Achievement → Fan Club → Activate
```

### Fan Club Tiers
- Available to Level 2+ hosts (based on engagement score)
- Host sets the price
- One-time payment or recurring

### Member Privileges
| Privilege | Description |
|---|---|
| Unique Member Label | Special badge next to name in live room |
| Special Emojis | Exclusive gifts for Fan Club only |
| Entry Visual Effect | Custom animation when entering live room |
| Priority Call-In | Higher priority in call-in queue |
| Boosted Engagement | Faster engagement score growth |
| Community Posts | Access to exclusive Fan Club posts |

### Joining Fan Club
1. During livestream: Tap host profile → Fan Club → Join Now
2. During livestream: Tap Gift icon → Fan Club → Send → Join Now
3. During livestream: Tap Join button on live chat → Join Now
4. From host's profile: View Fan Club section → Join

---

## 37. Community Section (2025)

### Location
Live tab → Community section (scrollable feed)

### What It Is
A social feed within the Live tab where hosts and listeners can post text updates, share moments, and interact. Similar to a microblog integrated with the live experience.

### Post Types
| Type | Content |
|---|---|
| Text post | Plain text, max 500 characters |
| Episode link | Share an episode with preview |
| Live announcement | Upcoming live show promo |
| Image post | Photo/image with text caption |
| Poll | Simple yes/no or multiple choice |

### Interaction
- Like / Love / Fire reactions
- Reply to post (threaded comments)
- Share post (internal + external)
- Report post

### Moderation
- Host can delete any comment on their posts
- Host can pin a post to top
- Users can report posts
- Platform moderation for policy violations

---

## 38. Complete Screen Inventory (60+ screens)

### A. Authentication (6 screens)
1. Splash / Loading
2. Onboarding (3 pages)
3. Login (email/password + OAuth)
4. Register / Create Account
5. Forgot Password
6. OAuth Callback

### B. Main Navigation (5 tabs)
7. Home / For You
8. Discover
9. Library
10. Live
11. Profile

### C. Home Feature (3 screens)
12. Home Page (main feed)
13. Hero Carousel Detail
14. Section "See All" Grid

### D. Discover Feature (4 screens)
15. Discover Page (categories + charts)
16. Search Overlay (full-screen)
17. Search Results (tabbed)
18. Category Detail (filtered view)

### E. Library Feature (4 screens)
19. Library Page (tabs: Following/Playlists/Downloads/Queue)
20. Playlist Detail
21. Playlist Create/Edit
22. Batch Manage

### F. Player Feature (2 screens)
23. Mini Player (overlay)
24. Full Player Screen

### G. Podcast Feature (2 screens)
25. Podcast Detail Page
26. Episode Detail Page

### H. Live Feature (10+ screens)
27. Live Discovery Page (live rooms list)
28. Live Room Screen (main experience)
29. Live Room Settings (create/edit room)
30. Sound Check Sheet
31. Mic Device Selector
32. Gift Sheet (send gifts)
33. Gift Animation Overlay
34. Share Sheet
35. Invite Sheet
36. Live Recording Editor

### I. Profile Feature (3 screens)
37. My Profile Page
38. Public Profile Page
39. Edit Profile Page

### J. Notifications (1 screen)
40. Notifications Page

### K. Settings (5 screens)
41. Settings Main Page
42. Blocked Users Page
43. Security Page
44. Data Management Page
45. App Lock Screen (PIN)

### L. Creator Feature (10+ screens)
46. Creator Dashboard
47. Creator Registration
48. Creator Verification
49. Creator Analytics
50. Creator Comments Management
51. Creator Followers List
52. Podcast Upload / Edit
53. Episode Upload / Edit
54. Recording Studio
55. Cover Art Creator
56. Live Recording Editor
57. Withdrawal Page

### M. Wallet Feature (3 screens)
58. Wallet Page
59. Buy Beans Sheet
60. Cash Out Sheet

### N. Admin Feature (6 screens)
61. Admin Hub
62. Admin Dashboard
63. Admin Users
64. Admin Moderation
65. Admin Financials
66. Admin Broadcast

### O. Misc (3 screens)
67. Listening Stats Page
68. Embeddable Player Page
69. Creator Profile Screen (public)

**Total: ~69 screens**

---

## 39. EcoCast vs Podbean — Feature Gap Analysis

### What EcoCast Already Has (matches or exceeds Podbean)
| Feature | EcoCast Status | Notes |
|---|---|---|
| Auth (email + OAuth) | ✅ Built | Google, Apple, Email |
| Home Feed | ✅ Built | Hero carousel, recommendations |
| Discover/Search | ✅ Built | Categories, trending, filters |
| Library | ✅ Built | Following, playlists, downloads, queue |
| Mini Player | ✅ Built | Audiomack-style |
| Full Player | ✅ Built | Speed, sleep timer, skip |
| Live Rooms | ✅ Built | Full stage system, call-in, chat |
| Gift System | ✅ Built | Virtual gifts, beans/coins |
| Profile | ✅ Built | Public/private, stats |
| Settings | ✅ Built | Full settings suite |
| Notifications | ✅ Built | Real-time via WebSocket |
| Creator Studio | ✅ Built | Upload, analytics, verification |
| Wallet | ✅ Built | Coins, earnings, withdrawal |
| Recording Studio | ✅ Built | Record, edit, export |
| Admin Dashboard | ✅ Built | Users, moderation, financials |
| Fan Club | ✅ Built | Membership, exclusive content |
| Community Posts | ✅ Built | Text, image, polls |
| Podcast Hosting | ✅ Built | Full podcast management |
| RSS Distribution | ✅ Built | Auto-distribute to directories |
| Premium Subscriptions | ✅ Built | Paid content, Apple integration |
| Ambient Relaxation | ✅ Built | (Sound library present) |

### What Podbean Has That EcoCast Needs to Verify/Complete
| Feature | Status | Priority |
|---|---|---|
| Folder management in Library | Unknown | Medium |
| Batch manage episodes | Unknown | Medium |
| Auto-download to Keep limit | Unknown | Medium |
| Chromecast/AirPlay support | Unknown | Low |
| CarPlay/Android Auto | Unknown | Low |
| Siri/Alexa integration | N/A (mobile only) | N/A |
| HLS video streaming | Unknown | Low |
| AI Podcast Creator | Unknown | Low |
| Remote group recording | Unknown | Medium |
| Intelligent Speed (silence removal) | Unknown | High |
| Volume Boost (normalization) | Unknown | High |
| Mark feature for recordings | Unknown | Medium |
| Reorder recordings | Unknown | Low |
| Bookmark episodes | Unknown | Medium |
| Custom podcast website | N/A (web only) | N/A |
| Dynamic Ad Insertion | Unknown | Medium |
| Ads Marketplace | Unknown | Low |
| Patron Program | Unknown | Low |

---

## 40. Design System Summary (Audiomack-Inspired, Applied to EcoCast)

### Color Palette
| Token | Value | Usage |
|---|---|---|
| `background` | `#121212` | Page background |
| `surface` | `#1E1E1E` | Cards, sheets, mini player |
| `surfaceVariant` | `#282828` | Input fields, chips, secondary surfaces |
| `accent` | `#F5A623` | CTAs, active states, progress bars |
| `divider` | `#2A2A2A` | Borders, separators |
| `textPrimary` | `#FFFFFF` | Headings, primary text |
| `textSecondary` | `#A0A0A0` | Subtitles, descriptions |
| `textTertiary` | `#707070` | Hints, captions, disabled |

### Typography
| Style | Size | Weight | Usage |
|---|---|---|---|
| H1 | 28px | w700 | Screen titles |
| H2 | 22px | w700 | Section headers, profile name |
| H3 | 18px | w600 | Card titles, episode titles |
| Body | 16px | w400 | Primary content text |
| Caption | 14px | w400 | Subtitles, metadata |
| Small | 12px | w400 | Timestamps, hints |
| Button | 16px | w600 | Button text, UPPERCASE for section headers |

### Spacing (4px base unit)
| Token | Value |
|---|---|
| `xxs` | 2px |
| `xs` | 4px |
| `sm` | 8px |
| `md` | 12px |
| `lg` | 16px |
| `xl` | 20px |
| `xxl` | 24px |
| `xxxl` | 32px |

### Border Radius
| Token | Value | Usage |
|---|---|---|
| `xs` | 4px | Avatars, badges |
| `s` | 8px | Cards, images |
| `m` | 12px | Sheets, dialogs |
| `l` | 16px | Modals |
| `pill` | 26px | Buttons, search bars, chips |

### Component Specs
| Component | Height | Radius | BG |
|---|---|---|---|
| Bottom Nav | 56px | 0 | `#121212` |
| Mini Player | 56px | 0 | `#1E1E1E` |
| Auth Button | 52px | 26px | `#F5A623` (primary) / `#282828` (secondary) |
| Search Bar | 44px | 26px | `#282828` |
| Category Chip | 36px | 18px | `#282828` / `#F5A0A623` |
| Card | Auto | 8px | `#1E1E1E` |
| Avatar (small) | 32px | 16px | — |
| Avatar (medium) | 40px | 20px | — |
| Avatar (large) | 80px | 40px | — |

---

## 41. Authentication Screens (Detailed)

### 41.1 First Launch / Welcome Screen (Mobile App)

```
┌─────────────────────────────────┐
│                                 │
│                                 │
│      [Podbean Logo / Icon]      │  ← Centered, large (120×120px)
│                                 │
│   "A world of podcasts,         │
│    free on Podbean"             │  ← Tagline, 16px, #A0A0A0
│                                 │
│                                 │
│  ┌───────────────────────────┐  │
│  │  Sign Up for Free         │  │  ← Primary CTA: 52px, #F5A623, pill
│  └───────────────────────────┘  │     Black text on amber
│                                 │
│  ┌───────────────────────────┐  │
│  │ G Continue with Google    │  │  ← Secondary: 52px, #282828, pill
│  └───────────────────────────┘  │     White text, Google logo left
│                                 │
│  ┌───────────────────────────┐  │
│  │  Continue with Apple      │  │  ← Secondary: 52px, #282828, pill
│  └───────────────────────────┘  │     White text, Apple logo left
│                                 │
│  ──────── or ────────           │  ← Divider with "or" text
│                                 │
│         Log In                  │  ← Text link: 14px, #F5A623
│                                 │
│         Skip                    │  ← Text link: 14px, #707070
│                                 │
└─────────────────────────────────┘

- Background: #121212
- No decorative images (Audiomack-style clean)
- Skip takes user to home as anonymous (no history saved)
```

### 41.2 Login Screen

```
┌─────────────────────────────────┐
│                                 │
│  [← Back]          [Sign Up]    │  ← Top bar: back arrow + sign up link
│                                 │
│      [Podbean Logo]             │  ← 80×80px, centered
│                                 │
│   "Sign in to Your Account"     │  ← 22px, white, bold, centered
│                                 │
│  ┌───────────────────────────┐  │
│  │ G Continue with Google    │  │  ← 52px, #282828, pill, white text
│  └───────────────────────────┘  │     Google logo left-aligned
│                                 │
│  ┌───────────────────────────┐  │
│  │  Continue with Apple      │  │  ← 52px, #000000, pill, white text
│  └───────────────────────────┘  │     Apple logo left-aligned
│                                 │
│  ──────── or ────────           │  ← Thin divider (#2A2A2A) + "or" label
│                                 │
│  ┌───────────────────────────┐  │
│  │ Email Address             │  │  ← Input: 48px height, #282828 bg
│  └───────────────────────────┘  │     12px radius, 16px text
│                                 │     Label floats up on focus (#F5A623)
│  ┌───────────────────────────┐  │
│  │ Password            👁️   │  │  ← Same style + eye toggle icon
│  └───────────────────────────┘  │     Right-aligned visibility toggle
│                                 │
│         Forgot Password?        │  ← Text link: 14px, #F5A623, right-aligned
│                                 │
│  ┌───────────────────────────┐  │
│  │         Log In            │  │  ← Primary CTA: 52px, #F5A623, pill
│  └───────────────────────────┘  │     Black text, full width
│                                 │
│  Don't have an account? Sign Up │  ← 14px, #707070 + #F5A623 link
│                                 │
└─────────────────────────────────┘
```

### 41.3 Sign Up Screen

```
┌─────────────────────────────────┐
│                                 │
│  [← Back]           [Log In]    │  ← Top bar
│                                 │
│      [Podbean Logo]             │  ← 80×80px, centered
│                                 │
│   "Create Your Account"         │  ← 22px, white, bold, centered
│                                 │
│  ┌───────────────────────────┐  │
│  │ G Continue with Google    │  │  ← 52px, #282828, pill
│  └───────────────────────────┘  │
│                                 │
│  ┌───────────────────────────┐  │
│  │  Continue with Apple      │  │  ← 52px, #000000, pill
│  └───────────────────────────┘  │
│                                 │
│  ──────── or ────────           │
│                                 │
│  ┌───────────────────────────┐  │
│  │ Display Name              │  │  ← Input: 48px, #282828, pill
│  └───────────────────────────┘  │     Helper: "Name shown to others"
│                                 │     12px, #707070 below field
│  ┌───────────────────────────┐  │
│  │ Email Address             │  │
│  └───────────────────────────┘  │
│                                 │
│  ┌───────────────────────────┐  │
│  │ Password            👁️   │  │  ← With visibility toggle
│  └───────────────────────────┘  │
│                                 │
│  ┌───────────────────────────┐  │
│  │ Confirm Password    👁️   │  │  ← With visibility toggle
│  └───────────────────────────┘  │
│                                 │
│  ☑ I agree to the Terms of      │  ← Checkbox + legal text
│    Use and Privacy Policy       │     12px, #707070
│                                 │
│  ┌───────────────────────────┐  │
│  │     Create Account        │  │  ← Primary CTA: 52px, #F5A623, pill
│  └───────────────────────────┘  │
│                                 │
│  Already have an account? Log In│  ← 14px, #707070 + #F5A623 link
│                                 │
└─────────────────────────────────┘
```

### 41.4 Forgot Password Screen

```
┌─────────────────────────────────┐
│                                 │
│  [← Back]                       │
│                                 │
│      [Podbean Logo]             │  ← 60×60px, centered
│                                 │
│     "Reset Password"            │  ← 22px, white, bold, centered
│                                 │
│  "Enter the email address       │  ← 14px, #A0A0A0, centered
│   associated with your account  │     2-line helper text
│   and we'll send you a link     │
│   to reset your password."      │
│                                 │
│  ┌───────────────────────────┐  │
│  │ Email Address             │  │  ← Single input: 48px, #282828, pill
│  └───────────────────────────┘  │
│                                 │
│  ┌───────────────────────────┐  │
│  │      Send Reset Link      │  │  ← Primary CTA: 52px, #F5A623, pill
│  └───────────────────────────┘  │
│                                 │
│  Remember your password? Log In │  ← 14px, #707070 + #F5A623 link
│                                 │
└─────────────────────────────────┘

Success state:
  "Check your email! We've sent a password
   reset link to ****@email.com"
  [Resend Email] button (#282828 secondary)
```

### 41.5 Reset Password Screen (Deep Link from Email)

```
┌─────────────────────────────────┐
│                                 │
│  [← Back]                       │
│                                 │
│     "Set New Password"          │  ← 22px, white, bold
│                                 │
│  ┌───────────────────────────┐  │
│  │ New Password         👁️  │  │  ← Input with visibility toggle
│  └───────────────────────────┘  │
│                                 │
│  ┌───────────────────────────┐  │
│  │ Confirm Password    👁️   │  │  ← Input with visibility toggle
│  └───────────────────────────┘  │
│                                 │
│  Password requirements:         │  ← Helper text
│  ✓ At least 8 characters        │     Green check when met
│  ✓ Contains a number            │     #707070 default, #4CAF50 when valid
│  ✓ Contains uppercase letter    │
│                                 │
│  ┌───────────────────────────┐  │
│  │     Reset Password        │  │  ← Primary CTA: 52px, #F5A623, pill
│  └───────────────────────────┘  │
│                                 │
└─────────────────────────────────┘
```

### 41.6 Email Verification Screen

```
┌─────────────────────────────────┐
│                                 │
│  [← Back]                       │
│                                 │
│      [📧 Envelope Icon]         │  ← 60×60px, amber, centered
│                                 │
│   "Verify Your Email"           │  ← 22px, white, bold
│                                 │
│  "We've sent a 6-digit code     │  ← 14px, #A0A0A0, centered
│   to ****@email.com"            │
│                                 │
│  ┌───┐ ┌───┐ ┌───┐ ┌───┐ ┌───┐ ┌───┐ │  ← 6 individual digit boxes
│  │ 2 │ │ 5 │ │   │ │   │ │   │ │   │ │     48×48px each, #282828 bg
│  └───┘ └───┘ └───┘ └───┘ └───┘ └───┘ │     8px radius, 24px text
│                                 │     Auto-advance on fill
│  Didn't receive the code?       │  ← 14px, #707070
│  Resend Code (45s)              │  ← Countdown, then #F5A623 link
│                                 │
│  ┌───────────────────────────┐  │
│  │        Verify             │  │  ← Primary CTA: 52px, #F5A623, pill
│  └───────────────────────────┘  │
│                                 │
└─────────────────────────────────┘
```

### 41.7 OAuth Callback / Loading Screen

```
┌─────────────────────────────────┐
│                                 │
│                                 │
│      [Podbean Logo]             │
│                                 │
│      [Circular Spinner]         │  ← Amber spinner, 40px
│      "Signing you in..."        │  ← 14px, #A0A0A0
│                                 │
│                                 │
└─────────────────────────────────┘

Error state:
  "Something went wrong"
  [Try Again] button (#F5A623)
  [Go Back] link (#707070)
```

---

## 42. Input Box / Form Field Design System

### 42.1 Standard Text Input

```
Default State:
┌───────────────────────────────┐
│ Label (floating)              │  ← 12px, #707070 (or #F5A623 when focused)
│ ┌───────────────────────────┐ │
│ │ Placeholder text          │ │  ← 16px, #707070
│ └───────────────────────────┘ │
└───────────────────────────────┘
Height: 48px
Background: #282828
Border radius: 12px (standard) or 26px (pill variant)
Border: None (default), 1px #F5A623 (focused), 1px #E53935 (error)
Padding: 16px horizontal
Text: 16px, #FFFFFF

Focused State:
- Border: 1px solid #F5A623
- Label: floats up, 12px, #F5A623
- Cursor: amber (#F5A623)

Error State:
- Border: 1px solid #E53935
- Label: 12px, #E53935
- Error message: 12px, #E53935, below field

Filled State:
- Label: floated up, 12px, #707070
- Value: 16px, #FFFFFF

Disabled State:
- Background: #1E1E1E
- Text: #707070
- No interaction
```

### 42.2 Password Input

```
Same as Standard Text Input +:
- Right-aligned eye icon (👁️) for visibility toggle
- Icon: 20px, #707070 (hidden) / #FFFFFF (visible)
- Toggle shows/hides password text
- No autocomplete attributes
```

### 42.3 Search Input (Pill Variant)

```
┌───────────────────────────────┐
│ 🔍  Search...                 │
└───────────────────────────────┘
Height: 44px
Background: #282828
Border radius: 26px (full pill)
Border: None
Padding: 12px horizontal, 0 vertical
Icon: 20px, #707070, left-aligned
Text: 16px, #707070 (placeholder) / #FFFFFF (value)
No floating label — inline placeholder only
```

### 42.4 Text Area (Multi-line)

```
┌───────────────────────────────┐
│ Enter your message...         │
│                               │  ← Expandable, min 3 lines
│                               │
│                       0/500   │  ← Character counter, bottom-right
└───────────────────────────────┘
Min height: 100px
Max height: 200px (then scroll)
Background: #282828
Border radius: 12px
Padding: 16px
Counter: 12px, #707070 (normal) / #E53935 (over limit)
Auto-resize on input
```

### 42.5 Dropdown / Select Input

```
┌───────────────────────────────┐
│ Category                      │  ← Label, 12px, #707070
│ ┌───────────────────────────┐ │
│ │ Select a category     ▼  │ │  ← 48px, #282828, 12px radius
│ └───────────────────────────┘ │     Right-aligned chevron icon
└───────────────────────────────┘

Expanded state:
┌───────────────────────────────┐
│ Select a category         ▼   │
├───────────────────────────────┤
│ ▸ True Crime                   │  ← Selected: #F5A623 text + checkmark
│   Technology                   │  ← Unselected: #FFFFFF text
│   Comedy                       │  ← Hover/focus: #282828 bg highlight
│   Business                     │
│   Health & Fitness             │
└───────────────────────────────┘
Dropdown bg: #1E1E1E
Dropdown border: 1px #2A2A2A
Item height: 48px
Item padding: 16px
Scroll: max 5 visible, then scroll
```

### 42.6 Toggle / Switch

```
OFF State:
┌───────────────────────────────┐
│ Setting Label            [○─] │  ← 14px label + toggle
└───────────────────────────────┘
Toggle: 48×28px
Track: #3A3A3A (OFF) / #F5A623 (ON)
Thumb: 24×24px, #FFFFFF, circular
Thumb position: 2px from edge

ON State:
┌───────────────────────────────┐
│ Setting Label            [─●] │
└───────────────────────────────┘
```

### 42.7 Checkbox

```
Unchecked:
  ┌───┐
  │   │   ← 20×20px, #282828 bg, 4px radius, 1px #707070 border
  └───┘

Checked:
  ┌───┐
  │ ✓ │   ← #F5A623 bg, white checkmark icon
  └───┘

Disabled:
  ┌───┐
  │   │   ← #1E1E1E bg, #3A3A3A border
  └───┘
```

### 42.8 Radio Button

```
Unselected:
  ┌───┐
  │   │   ← 20×20px, transparent bg, 2px #707070 border, circular
  └───┘

Selected:
  ┌───┐
  │ ● │   ← 2px #707070 border + 10×10px #F5A623 inner circle
  └───┘
```

### 42.9 Slider / Range

```
┌───────────────────────────────┐
│ ●──────────────○───────────   │  ← Track: 4px height
└───────────────────────────────┘
Track: #3A3A3A (unfilled) / #F5A623 (filled)
Thumb: 20×20px, #FFFFFF, circular, 2px shadow
Labels: min/max values, 12px, #707070
Value display: above thumb, 12px, #FFFFFF
```

### 42.10 Date/Time Picker

```
┌───────────────────────────────┐
│ Select Date               📅  │  ← Input + calendar icon
└───────────────────────────────┘

Expanded (bottom sheet):
┌───────────────────────────────┐
│  ◄  September 2026  ►         │  ← Month/year header
│  Mo Tu We Th Fr Sa Su         │  ← Day names
│   1  2  3  4  5  6  7         │
│   8  9 10 11 12 13 14         │  ← Day grid
│  15 16 17●18 19 20 21         │     Selected: #F5A623 circle
│  22 23 24 25 26 27 28         │     Today: #282828 outline
│  29 30                        │
│                               │
│  [Cancel]        [Confirm]    │  ← Bottom actions
└───────────────────────────────┘
Sheet bg: #1E1E1E
Text: #FFFFFF
Selected day: #F5A623 bg, black text
Today: outlined circle, #707070
```

### 42.11 Bottom Sheet Selector (Generic)

```
┌───────────────────────────────┐
│  ─── (drag handle)            │  ← 40×4px, #3A3A3A, centered
│                               │
│  Select Option                │  ← 18px, white, bold
│                               │
│  ┌─────────────────────────┐  │
│  │ ✓ Option 1              │  │  ← Selected: #F5A623 check + text
│  ├─────────────────────────┤  │
│  │   Option 2              │  │  ← Unselected: #FFFFFF text
│  ├─────────────────────────┤  │
│  │   Option 3              │  │  ← Divider: 1px #2A2A2A between items
│  ├─────────────────────────┤  │
│  │   Option 4              │  │  ← Item height: 56px
│  └─────────────────────────┘  │     Padding: 16px
│                               │
└───────────────────────────────┘
Sheet bg: #1E1E1E
Drag handle: centered, 40×4px, #3A3A3A
```

### 42.12 Alert / Dialog

```
┌───────────────────────────────┐
│                               │
│  Dialog Title                 │  ← 18px, white, bold, centered
│                               │
│  Dialog message body text     │  ← 14px, #A0A0A0, centered
│  goes here with up to 2       │
│  lines of description.        │
│                               │
│  ┌─────────┐  ┌─────────┐    │
│  │ Cancel   │  │ Confirm │    │  ← Two buttons side by side
│  └─────────┘  └─────────┘    │     Cancel: #282828 bg, white text
│                               │     Confirm: #F5A623 bg, black text
│                               │     Both: 40px height, 12px radius
└───────────────────────────────┘
Dialog bg: #1E1E1E
Overlay: rgba(0,0,0,0.6)
Radius: 16px
Max width: 320px

Single button variant:
┌───────────────────────────────┐
│  Dialog Title                 │
│  Dialog body text...          │
│                               │
│       [ OK ]                  │  ← Single centered button
│                               │     52px, #F5A623, pill
└───────────────────────────────┘
```

### 42.13 Toast / Snackbar

```
┌───────────────────────────────┐
│ ✅  Episode saved successfully │  ← 48px height, #1E1E1E bg
└───────────────────────────────┘
Position: bottom, above mini player
Duration: 3 seconds auto-dismiss
Icon: 20px, left, colored by type
  ✅ Success: #4CAF50
  ⚠️ Warning: #FFC107
  ❌ Error: #E53935
  ℹ️ Info: #2196F3
Text: 14px, #FFFFFF
Action (optional): "UNDO" text button, #F5A623
Radius: 8px
Shadow: subtle elevation
```

### 42.14 Loading States

```
Skeleton Loading:
┌───────────────────────────────┐
│ [████████████]                │  ← Shimmer animation
│ [██████]                      │     #282828 base, #3A3A3A shimmer
│ [████████████████]            │     1.5s infinite animation
└───────────────────────────────┘

Inline Spinner:
  [Spinner] Loading...          ← 16px amber spinner + text

Full Page:
      [Spinner]                 ← Centered, 40px amber
```

---

## 43. Form Validation Patterns

### 43.1 Real-Time Validation
- Validate on blur (when field loses focus)
- Show error immediately if invalid
- Clear error when user starts typing again
- Don't validate empty required fields until first submit attempt

### 43.2 Error Display
```
┌───────────────────────────────┐
│ Email Address                 │  ← Label turns #E53935
│ ┌───────────────────────────┐ │
│ │ invalid@email             │ │  ← Border turns #E53935
│ └───────────────────────────┘ │
│ Please enter a valid email    │  ← 12px, #E53935, below field
└───────────────────────────────┘
```

### 43.3 Success Display
```
┌───────────────────────────────┐
│ Email Address                 │  ← Label stays #707070
│ ┌───────────────────────────┐ │
│ │ valid@email.com    ✓     │ │  ← Green checkmark, right-aligned
│ └───────────────────────────┘ │
└───────────────────────────────┘
```

### 43.4 Validation Rules (Standard)
| Field | Rules |
|---|---|
| Email | Required, valid email format |
| Password | Required, min 8 chars, at least 1 number, at least 1 uppercase |
| Display Name | Required, 2-30 chars, no special chars except underscore |
| Confirm Password | Must match password |
| Bio | Max 500 chars |
| Episode Title | Required, max 200 chars |
| Description | Required, max 4000 chars |
| Search | Min 2 chars for auto-suggest |

### 43.5 Character Counters
```
┌───────────────────────────────┐
│ Bio                           │
│ ┌───────────────────────────┐ │
│ │ Tell us about yourself... │ │
│ └───────────────────────────┘ │
│ 247/500                       │  ← Right-aligned, 12px
│                               │     #707070 if under 80%
│                               │     #FFC107 if 80-95%
│                               │     #E53935 if over limit
└───────────────────────────────┘
```

---

## 44. Auth Flow Complete Sequence

### New User Flow
```
1. App Launch → Splash (2s) → Onboarding (3 pages, swipeable)
2. Onboarding → Welcome Screen
3. Welcome → "Sign Up for Free" → Sign Up Form
4. Sign Up Form → Submit → Email Verification (6-digit code)
5. Email Verification → Verify → Profile Setup (name, avatar, interests)
6. Profile Setup → Home Feed
```

### Existing User Flow
```
1. App Launch → Splash (2s) → Login Screen
2. Login → Email/Password → Success → Home Feed
   OR
2. Login → Google/Apple OAuth → Callback → Home Feed
```

### Password Reset Flow
```
1. Login → "Forgot Password?" → Forgot Password Screen
2. Enter email → Submit → "Check your email" confirmation
3. Click email link → Reset Password Screen
4. Enter new password + confirm → Submit → "Password updated"
5. Auto-redirect to Login → Login with new password
```

### Email Change Flow
```
1. Settings → Account → Change Email
2. Verify identity (enter current password or OAuth)
3. Enter new email → Submit → 6-digit verification code sent
4. Enter code → Submit → "Email changed successfully"
```

---

## 45. Brand Icons — Complete Reference

### 45.1 Authentication Brand Icons

#### Google Logo
```
Used on: Login, Sign Up, Welcome Screen
Button style: 52px height, #282828 bg, 26px pill radius
Icon position: Left-aligned, 20px from left edge
Icon size: 24×24px (full color)
Label: "Continue with Google" — 16px, #FFFFFF, w500
Full button width with padding: ~280px

Official Google "G" logo colors:
  #4285F4 (blue)
  #EA4335 (red)
  #FBBC05 (yellow)
  #34A853 (green)

Do NOT recreate — use official SVG from:
https://developers.google.com/identity/branding-guidelines

SVG viewBox: 0 0 24 24
Shape: "G" monogram (not full wordmark)
```

#### Apple Logo
```
Used on: Login, Sign Up, Welcome Screen
Button style: 52px height, #000000 bg, 26px pill radius
Icon position: Left-aligned, 20px from left edge
Icon size: 20×24px (monochrome white)
Label: "Continue with Apple" — 16px, #FFFFFF, w500

Official Apple logo:
  Color: #FFFFFF (white on dark bg)
  Shape: Bitten apple silhouette
  Use SF Symbols "apple.logo" on iOS or official SVG

SVG viewBox: 0 0 24 24
```

#### SSO Icon (Enterprise)
```
Used on: Login screen (optional link)
Button style: Text link below Login button
Label: "Use single sign-on (SSO) instead" — 14px, #707070
Icon: None (text only)
```

### 45.2 Share Sheet Brand Icons

#### Share Sheet Layout (Bottom Sheet)
```
┌───────────────────────────────┐
│  ─── (drag handle)            │
│                               │
│  Share to                     │  ← 18px, white, bold
│                               │
│  ┌─────┐ ┌─────┐ ┌─────┐    │  ← Row 1: Social apps
│  │ 🟢  │ │ 🔵  │ │ ⬛  │    │     Each: 56×56px icon circle
│  │WhatsApp│ │Facebook│ │X/Twitter│  │     + 10px label below
│  └─────┘ └─────┘ └─────┘    │     Icon bg: app brand color
│  ┌─────┐ ┌─────┐ ┌─────┐    │
│  │ 📷  │ │ ✈️  │ │ 📱  │    │  ← Row 2: More apps
│  │Instagram│ │Telegram│ │SMS   │    │
│  └─────┘ └─────┘ └─────┘    │
│  ┌─────┐ ┌─────┐ ┌─────┐    │
│  │ 📧  │ │ 🔗  │ │ •••  │    │  ← Row 3: Utility
│  │Email │ │Copy  │ │More  │    │
│  └─────┘ └─────┘ └─────┘    │
│                               │
│  [Cancel]                     │  ← 14px, #F5A623, centered
└───────────────────────────────┘
```

#### Individual Brand Icons — Specs

| Platform | Icon Color | Shape | SVG Source |
|---|---|---|---|
| **WhatsApp** | `#25D366` bg, white phone | Circle, 56×56px | Official WhatsApp brand kit |
| **Facebook** | `#1877F2` bg, white "f" | Circle, 56×56px | `facebook.com/brand` |
| **X (Twitter)** | `#000000` bg, white "X" | Circle, 56×56px | `about.twitter.com/brand` |
| **Instagram** | Gradient `#F58529→#DD2A7B→#8134AF→#515BD4` bg, white camera | Circle, 56×56px | `instagram-brand.com` |
| **Telegram** | `#26A5E4` bg, white paper plane | Circle, 56×56px | `telegram.org/brand` |
| **SMS/Message** | `#4CAF50` bg, white chat bubble | Circle, 56×56px | System icon |
| **Email** | `#707070` bg, white envelope | Circle, 56×56px | System icon |
| **Copy Link** | `#282828` bg, white link chain | Circle, 56×56px | System icon |
| **More** | `#282828` bg, white ellipsis (•••) | Circle, 56×56px | System share sheet |

#### Icon Size Hierarchy
```
Share sheet icon (in circle): 28×28px
Circle diameter: 56×56px
Circle bg: Platform brand color
Label below: 10px, #A0A0A0, centered
Spacing between icons: 16px horizontal
Spacing between rows: 20px vertical
```

### 45.3 Social Profile Icons (Creator Profile)

#### Profile Edit — Social Links Section
```
┌───────────────────────────────┐
│ Social Media Links            │
│                               │
│ ┌─────┐ Facebook  [Connect]  │
│ │ 🔵  │                     │  ← Each: 40×40px icon circle
│ └─────┘                     │     + platform name + connect/connected
│ ┌─────┐ Twitter/X  [Connect] │
│ │ ⬛  │                     │
│ └─────┘                     │
│ ┌─────┐ Instagram  [Connect] │
│ │ 📷  │                     │
│ └─────┘                     │
│ ┌─────┐ YouTube    [Connect] │
│ │ 🔴  │                     │
│ └─────┘                     │
│ ┌─────┐ LinkedIn   [Connect] │
│ │ 🔷  │                     │
│ └─────┘                     │
│ ┌─────┘ TikTok     [Connect] │
│ │ ♪  │                     │
│ └─────┘                     │
└───────────────────────────────┘
```

#### Social Profile Icon Specs

| Platform | Icon Color | BG | Circle |
|---|---|---|---|
| **Facebook** | `#1877F2` | `#1E1E1E` | 40×40px, 20px radius |
| **X (Twitter)** | `#000000` or `#FFFFFF` | `#1E1E1E` | 40×40px, 20px radius |
| **Instagram** | Gradient | `#1E1E1E` | 40×40px, 20px radius |
| **YouTube** | `#FF0000` | `#1E1E1E` | 40×40px, 20px radius |
| **LinkedIn** | `#0A66C2` | `#1E1E1E` | 40×40px, 20px radius |
| **TikTok** | `#000000` (white outline) | `#1E1E1E` | 40×40px, 20px radius |

### 45.4 Platform Distribution Icons (Dashboard)

#### Supported Platforms for Auto-Share

| Platform | Icon | Color |
|---|---|---|
| **Facebook** | Official "f" logo | `#1877F2` |
| **X (Twitter)** | Official "X" logo | `#000000` |
| **LinkedIn** | Official "in" logo | `#0A66C2` |
| **WordPress** | Official "W" logo | `#21759B` |
| **Spotify** | Official 3-wave logo | `#1DB954` |
| **Tumblr** | Official "t" logo | `#36465D` |
| **Google Podcasts** | Official dots logo | `#4285F4` |
| **Apple Podcasts** | Official waves logo | `#9933CC` |

### 45.5 In-Room Share Icons (Live Room)

#### Share Sheet (from Live Room)
```
┌───────────────────────────────┐
│  Share This Live Show         │
│                               │
│  ┌─────┐ ┌─────┐ ┌─────┐    │
│  │Copy │ │WhatsApp│ │Facebook│ │
│  │Link │ │      │ │      │    │
│  └─────┘ └─────┘ └─────┘    │
│  ┌─────┐ ┌─────┐ ┌─────┐    │
│  │X/   │ │Telegram│ │More │  │
│  │Twitter│ │      │ │     │    │
│  └─────┘ └─────┘ └─────┘    │
│                               │
│  [QR Code] [Invite Link]     │  ← Additional share methods
│                               │
│  [Cancel]                     │
└───────────────────────────────┘
```

### 45.6 QR Code Sharing

```
┌───────────────────────────────┐
│  Scan to listen               │
│                               │
│      ┌──────────────┐         │
│      │ ▄▄▄▄▄▄▄▄▄▄▄▄ │         │  ← QR code: 160×160px
│      │ █ █▄▀ █▄█ █  │         │     White bg, black modules
│      │ █▄█ █▀▄ █▄█▄█│        │     Centered
│      │ ▀▀▀▀▀▀▀▀▀▀▀▀ │         │
│      └──────────────┘         │
│                               │
│  [Download QR] [Share QR]     │  ← Action buttons
│                               │
│  [Done]                       │
└───────────────────────────────┘
```

### 45.7 Icon Specifications Summary

#### Size System
| Context | Icon Size | Circle/BG Size |
|---|---|---|
| Auth button logo | 24×24px | 52px button height |
| Share sheet icon | 28×28px | 56×56px circle |
| Profile social icon | 20×20px | 40×40px circle |
| In-app toolbar icon | 24×24px | None |
| Bottom nav icon | 24×24px | None |
| Mini player icon | 20×20px | None |
| Card action icon | 20×20px | 32×32px touch target |
| Badge icon | 12×12px | 16×16px circle |

#### Color Rules
| Context | Background | Icon Color |
|---|---|---|
| Auth button (Google) | `#282828` | Full color (4-color G) |
| Auth button (Apple) | `#000000` | `#FFFFFF` (white) |
| Share sheet circle | Platform brand color | `#FFFFFF` (white) |
| Profile social circle | `#1E1E1E` | Platform brand color |
| System icon (copy, share) | `#282828` | `#FFFFFF` |
| Disabled icon | `#1E1E1E` | `#3A3A3A` |

#### Touch Targets
| Context | Minimum Touch | Visual Size |
|---|---|---|
| Auth button | 52×52px | Full width × 52px |
| Share icon | 56×56px | 56×56px circle |
| Profile social | 40×40px | 40×40px circle |
| Toolbar action | 44×44px | 24×24px icon |
| Bottom nav item | 48×48px | 24×24px icon |

### 45.8 Brand Icon Implementation Notes

#### Do's
- Use official SVGs from brand guidelines (not recreations)
- Maintain minimum clear space around icons (4px)
- Use exact brand colors (don't tint/shade)
- Keep aspect ratio locked
- Use vector assets (SVG) for all sizes
- Test on both light and dark backgrounds

#### Don'ts
- Don't combine brand icons with custom shapes
- Don't animate brand logos (static only)
- Don't use brand colors for non-brand UI elements
- Don't scale below 12px (icon becomes illegible)
- Don't add shadows/depth to flat brand icons

#### SVG Asset Paths (Recommended)
```
assets/brands/
├── google_logo.svg          # 24×24, 4-color G
├── apple_logo.svg           # 20×24, white
├── whatsapp_logo.svg        # 28×28, white on #25D366
├── facebook_logo.svg        # 28×28, white on #1877F2
├── twitter_x_logo.svg       # 28×28, white on #000000
├── instagram_logo.svg       # 28×28, white on gradient
├── telegram_logo.svg        # 28×28, white on #26A5E4
├── sms_icon.svg             # 28×28, white on #4CAF50
├── email_icon.svg           # 28×28, white on #707070
├── copy_link_icon.svg       # 28×28, white on #282828
├── linkedin_logo.svg        # 20×20, #0A66C2
├── youtube_logo.svg         # 20×20, #FF0000
├── tiktok_logo.svg          # 20×20, black with white outline
├── spotify_logo.svg         # 20×20, #1DB954
├── wordpress_logo.svg       # 20×20, #21759B
└── podbean_logo.svg         # 80×80, full color (splash/branding)
```

---

## 46. Bible Control — Live Room Feature (EcoCast Custom)

### 46.1 Overview

A Bible control panel accessible to hosts/co-hosts during live streams. Allows the host to look up scriptures, switch between 5 Bible versions, and display verses on-screen for the audience to read in real-time.

**Supported Versions:**
| Version | Slug | Full Name |
|---|---|---|
| KJV | `kjv` | King James Version |
| NKJV | `nkjv` | New King James Version |
| NIV | `niv` | New International Version |
| NASB | `nasb` | New American Standard Bible |
| NLT | `nlt` | New Living Translation |

**API:** Midvash Bible API — `https://api.midvash.com`
- Free forever, no API key, no auth, no rate limits
- CORS enabled, edge-cached via Cloudflare
- Supports all 5 requested versions

### 46.2 API Endpoints Used

```
Base URL: https://api.midvash.com

GET /v1/{version}/{book}/{chapter}/{verse}
  → Single verse: /v1/kjv/john/3/16
  → Verse range:  /v1/kjv/john/3/16-18

GET /v1/{version}/{book}/{chapter}
  → Full chapter: /v1/kjv/genesis/1

GET /v1/books
  → List all 66 Bible books

GET /v1/versions/{slug}
  → Version metadata

GET /v1/parse?q=John 3:16-18
  → Parse free-text reference

GET /v1/passages?refs=john 3:16,psalms 23&version=kjv
  → Batch: up to 50 references in one call

GET /v1/votd?version=kjv&language=en
  → Verse of the day
```

### 46.3 Host Control Panel — Bible Tab

#### Entry Point
Live room → Host toolbar → 📖 Bible icon → Opens Bible control bottom sheet

#### Bible Control Sheet Layout
```
┌───────────────────────────────┐
│  ─── (drag handle)            │
│                               │
│  Bible            [KJV ▼]    │  ← Title + version selector
│                               │
│  ┌───────────────────────────┐│
│  │ 🔍 Search reference...    ││  ← Pill search bar
│  └───────────────────────────┘│     e.g. "John 3:16" or "Psalm 23"
│                               │
│  QUICK ACCESS                 │  ← UPPERCASE section header
│  ┌─────┐ ┌─────┐ ┌─────┐    │
│  │Gen  │ │Psalms│ │John │    │  ← Horizontal scroll, popular books
│  │ 1:1 │ │ 23   │ │ 3:16│    │     Each: 60×60px card
│  └─────┘ └─────┘ └─────┘    │     Book name + chapter:verse
│  ┌─────┐ ┌─────┐ ┌─────┐    │
│  │Prov │ │Isaiah│ │Romans│   │
│  │ 3:5 │ │40:31│ │ 8:28│    │
│  └─────┘ └─────┘ └─────┘    │
│                               │
│  RECENT SCRIPTURES            │  ← Last 5 looked up
│  ┌─────────────────────────┐  │
│  │ John 3:16 (KJV)         │  │  ← Tappable list items
│  │ "For God so loved..."   │  │     Each: 48px height
│  ├─────────────────────────┤  │     Preview text, 2 lines max
│  │ Psalm 23:1-3 (NIV)     │  │
│  │ "The Lord is my..."     │  │
│  └─────────────────────────┘  │
│                               │
│  ──────── OR ────────         │
│                               │
│  BOOK → CHAPTER → VERSE       │  ← Step-by-step picker
│  [Genesis ▼] [1 ▼] [1-31 ▼]  │     Three dropdowns
│                               │
│  [Display on Screen]          │  ← Primary CTA: 48px, #F5A623
│                               │
└───────────────────────────────┘
```

### 46.4 Version Selector

#### Dropdown Options
```
┌───────────────────────┐
│ KJV  King James       │  ← Selected: #F5A623 checkmark
│ NKJV New King James   │
│ NIV  New Intl Version │  ← Each: 48px height
│ NASB American Standard│     Full name + abbreviation
│ NLT  Living Translation│    Tap to switch version
└───────────────────────┘
```

#### Version Badge (on displayed scripture)
```
┌───────────────────────┐
│  KJV                  │  ← Small badge: 12px, #282828 bg
└───────────────────────┘     8px radius, positioned top-right
```

### 46.5 Scripture Display — Audience View

#### On-Screen Overlay (pinned by host)
```
┌─────────────────────────────────┐
│                                 │
│  ┌───────────────────────────┐  │
│  │                           │  │
│  │  "For God so loved the    │  │  ← Scripture text: 18px, white
│  │   world that he gave his  │  │     Line height: 1.6
│  │   one and only Son, that  │  │     Max 8 lines, then scroll
│  │   whoever believes in him │  │
│  │   shall not perish but    │  │
│  │   have eternal life."     │  │
│  │                           │  │
│  │  — John 3:16  KJV         │  │  ← Reference: 14px, #F5A623
│  │                           │  │
│  └───────────────────────────┘  │
│                                 │
└─────────────────────────────────┘

Overlay specs:
  Background: #1E1E1E, 90% opacity
  Border: 1px #2A2A2A
  Border radius: 12px
  Padding: 20px
  Max width: 85% of screen
  Position: Top-center (below header, above stage)
  Shadow: 0 4px 20px rgba(0,0,0,0.5)
  Animation: Fade in 300ms
  Auto-dismiss: Never (host must remove manually)
  Drag: Not draggable (fixed position)
```

#### Host View — With Controls
```
┌─────────────────────────────────┐
│                                 │
│  ┌───────────────────────────┐  │
│  │                           │  │
│  │  "For God so loved the    │  │
│  │   world that he gave his  │  │
│  │   one and only Son..."    │  │
│  │                           │  │
│  │  — John 3:16  KJV         │  │
│  │                           │  │
│  │  [🔄 Switch] [✏️ Edit]    │  │  ← Host-only controls
│  │  [❌ Remove] [📋 Copy]    │  │     Inside overlay, bottom
│  │                           │  │
│  └───────────────────────────┘  │
│                                 │
└─────────────────────────────────┘
```

### 46.6 Scripture Picker — Step by Step

#### Book Picker
```
┌───────────────────────────────┐
│  Select Book                  │
│                               │
│  OLD TESTAMENT                │
│  Genesis          Exodus      │  ← 2-column grid
│  Leviticus        Numbers     │     Each: tappable text
│  Deuteronomy      Joshua      │     Selected: #F5A623 text
│  Judges           Ruth        │
│  1 Samuel         2 Samuel    │
│  ...                          │
│                               │
│  NEW TESTAMENT                │
│  Matthew          Mark        │
│  Luke             John        │
│  Acts             Romans      │
│  ...                          │
│                               │
│  [Search books...]            │  ← Quick filter
└───────────────────────────────┘
```

#### Chapter Picker (after book selected)
```
┌───────────────────────────────┐
│  John — Select Chapter        │
│                               │
│  1   2   3   4   5   6       │  ← Number grid, 4 columns
│  7   8   9   10  11  12      │     Each: 48×48px
│  13  14  15  16  17  18      │     Selected: #F5A623 bg
│  19  20  21                  │     Max chapter shown per book
│                               │
└───────────────────────────────┘
```

#### Verse Picker (after chapter selected)
```
┌───────────────────────────────┐
│  John 3 — Select Verse        │
│                               │
│  1   2   3   4   5   6       │  ← Number grid
│  7   8   9   10  11  12      │     Multi-select enabled
│  13  14  15  16  17  18      │     Tap range: 16 then 18
│  19  20  21                  │     = "16-18" range
│                               │
│  Selected: 16-18              │  ← Shows range
│  [Display John 3:16-18]       │  ← CTA updates with selection
└───────────────────────────────┘
```

### 46.7 Free-Text Search (Reference Parser)

```
┌───────────────────────────────┐
│  🔍 Type a reference...       │
│                               │
│  As you type:                 │
│  "John 3"     → Shows chapters│
│  "John 3:16"  → Shows verse   │
│  "John 3:16-18" → Shows range │
│  "Psalm 23"   → Shows chapter │
│  "Romans 8:28" → Shows verse  │
│                               │
│  Autocomplete suggestions:    │
│  ┌─────────────────────────┐  │
│  │ John 3:16               │  │  ← Match highlight
│  │ John 3:16-18            │  │
│  │ John 3:16-17            │  │
│  └─────────────────────────┘  │
│                               │
│  Uses /v1/parse?q=... endpoint│
└───────────────────────────────┘
```

### 46.8 Audience Interaction

#### Audience View Options
| Option | Description |
|---|---|
| **Pinned Overlay** | Host pins scripture on screen, all audience sees it |
| **Chat Highlight** | Scripture appears highlighted in chat (gold border) |
| **Both** | Overlay + chat highlight simultaneously |

#### Audience Controls
- Audience can tap the overlay to dismiss it for themselves
- Audience can tap "Read in Bible" to open full chapter
- No audience member can change the displayed version

### 46.9 Multi-Version Display

#### Side-by-Side (Optional — host toggle)
```
┌─────────────────────────────────┐
│  ┌──────────────┐┌─────────────┐│
│  │ KJV          ││ NIV         ││  ← Two columns
│  │              ││             ││
│  │ "For God so  ││ "For God    ││     Same verse,
│  │ loved the    ││ so loved    ││     two versions
│  │ world..."    ││ the world..."││
│  │              ││             ││
│  └──────────────┘└─────────────┘│
└─────────────────────────────────┘
```

#### Version Comparison (before display)
```
┌───────────────────────────────┐
│  John 3:16                    │
│                               │
│  KJV:  "For God so loved the  │
│         world that he gave    │
│         his only begotten     │
│         Son..."               │
│                               │
│  NKJV: "For God so loved the  │
│         world that He gave    │
│         His only begotten     │
│         Son..."               │
│                               │
│  NIV:  "For God so loved the  │
│         world that he gave    │
│         his one and only      │
│         Son..."               │
│                               │
│  NASB: "For God so loved the  │
│         world, that He gave   │
│         His only begotten     │
│         Son..."               │
│                               │
│  NLT:  "For this is how God  │
│         loved the world: he   │
│         gave his one and only │
│         Son..."               │
│                               │
│  [Display KJV] [Display NIV]  │  ← Pick version to display
└───────────────────────────────┘
```

### 46.10 Database Schema — Bible Feature

```sql
-- No new tables needed. Bible data comes from API, display state is in-memory.

-- Optional: Cache recently used scriptures per room
CREATE TABLE IF NOT EXISTS bible_scripture_cache (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id UUID NOT NULL REFERENCES live_audio_rooms(id) ON DELETE CASCADE,
  host_id UUID NOT NULL REFERENCES profiles(id),
  book TEXT NOT NULL,           -- 'john', 'genesis', 'psalms'
  chapter INT NOT NULL,
  verse_start INT NOT NULL,
  verse_end INT,                -- NULL for single verse
  version TEXT NOT NULL DEFAULT 'kjv',  -- 'kjv','nkjv','niv','nasb','nlt'
  scripture_text TEXT NOT NULL,
  reference_display TEXT NOT NULL, -- 'John 3:16-18'
  display_count INT DEFAULT 1,
  last_displayed_at TIMESTAMPTZ DEFAULT now(),
  created_at TIMESTAMPTZ DEFAULT now()
);

-- Index for quick room lookups
CREATE INDEX idx_bible_cache_room ON bible_scripture_cache(room_id, last_displayed_at DESC);

-- RLS: Only room host/co-host can insert, anyone in room can read
ALTER TABLE bible_scripture_cache ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Room members can read bible cache"
  ON bible_scripture_cache FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM live_room_members m
      WHERE m.room_id = bible_scripture_cache.room_id
      AND m.user_id = auth.uid()
    )
  );

CREATE POLICY "Host can insert bible cache"
  ON bible_scripture_cache FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM live_room_members m
      WHERE m.room_id = bible_scripture_cache.room_id
      AND m.user_id = auth.uid()
      AND m.role IN ('host', 'co_host')
    )
  );
```

### 46.11 Real-Time Event — Scripture Display

```json
// When host displays a scripture, broadcast via LiveKit data channel:
{
  "type": "scripture_display",
  "payload": {
    "room_id": "uuid",
    "host_id": "uuid",
    "book": "john",
    "chapter": 3,
    "verse_start": 16,
    "verse_end": null,
    "version": "kjv",
    "text": "For God so loved the world that he gave his one and only Son, that whoever believes in him shall not perish but have eternal life.",
    "reference": "John 3:16",
    "action": "show"  // "show" | "update" | "remove"
  }
}

// When host removes scripture:
{
  "type": "scripture_display",
  "payload": {
    "room_id": "uuid",
    "action": "remove"
  }
}
```

### 46.12 Flutter Implementation Outline

```dart
// lib/features/live/widgets/bible_control_sheet.dart

class BibleControlSheet extends ConsumerStatefulWidget {
  // Bottom sheet for host to look up and display scriptures
}

// lib/features/live/widgets/scripture_overlay.dart

class ScriptureOverlay extends StatelessWidget {
  // On-screen overlay showing the displayed scripture
  // Audience sees this, host has additional controls
}

// lib/features/live/bible_data.dart

class BibleVerse {
  final String book;
  final int chapter;
  final int verseStart;
  final int? verseEnd;
  final String version;
  final String text;
  final String reference;
}

class BibleBook {
  final String name;
  final String slug;
  final int chapters;
  final String testament; // 'old' | 'new'
}

// lib/repositories/bible_repository.dart

class BibleRepository {
  static const _baseUrl = 'https://api.midvash.com';
  
  Future<BibleVerse> getVerse(String version, String book, int chapter, int verse);
  Future<List<BibleVerse>> getVerseRange(String version, String book, int chapter, int start, int end);
  Future<List<BibleBook>> getBooks();
  Future<BibleVerse?> parseReference(String query, String version);
}
```

### 46.13 UI Component Specs

#### Quick Access Card
```
Size: 60×60px
Background: #282828
Border radius: 8px
Padding: 8px
Book name: 12px, #A0A0A0 (top)
Reference: 14px, #FFFFFF, bold (bottom)
Tap: Fills search bar with reference
```

#### Recent Scripture Item
```
Height: 48px (auto-expands to 72px if 2-line preview)
Background: transparent (separator: 1px #2A2A2A)
Padding: 12px horizontal
Reference: 14px, #F5A623, bold (top)
Preview: 12px, #A0A0A0, maxLines: 2 (bottom)
Version badge: 10px, #282828 bg, #707070 text (right-aligned)
Tap: Opens scripture detail / displays on screen
```

#### Scripture Display Card (on-screen overlay)
```
Max width: 85% of screen width
Background: #1E1E1E, 90% opacity
Border: 1px #2A2A2A
Border radius: 12px
Padding: 20px
Shadow: 0 4px 20px rgba(0,0,0,0.5)

Scripture text: 18px, #FFFFFF, w400
  Line height: 1.6
  Max lines: 8 (then scroll)
  Letter spacing: 0.3

Reference: 14px, #F5A623, w600
  Position: Bottom-right of card
  Format: "— John 3:16  KJV"

Host controls: 14px, #A0A0A0 icons
  Position: Bottom of card, left-aligned
  Spacing: 12px between icons
```

#### Version Selector Dropdown
```
Height: 48px
Background: #1E1E1E
Border: 1px #2A2A2A
Border radius: 8px
Selected text: 14px, #F5A623, bold
Unselected text: 14px, #FFFFFF
Checkmark: 16px, #F5A623, right-aligned
```

### 46.14 Offline Caching Strategy

- Cache last 20 viewed scriptures in Hive/SharedPreferences
- Cache book list permanently (rarely changes)
- Cache recently accessed chapters (last 5) for instant re-display
- Show "Offline — cached version displayed" banner if API unavailable
- Queue scripture display events if offline, send when reconnected

---

## 47. Input Box Design — Complete Specification (Podbean-Style)

### 47.1 Core Input Properties

#### Standard Text Input
```
Height:           48px (fixed, single-line)
                  44px (search variant)
Min-width:        0 (flex: 1 within parent)
Max-width:        100% of container
Padding:          14px horizontal, 0 vertical (centered text)
                  16px horizontal (with left icon)
Border width:     1px (default state)
                  2px (focused state)
Border radius:    12px (standard input)
                  26px (search bar / pill variant)
                  8px (compact / inline variant)
Border color:     #3A3A3A (default)
                  #F5A623 (focused)
                  #E53935 (error)
                  #4CAF50 (success)
Background:       #282828 (default)
                  #1E1E1E (disabled)
Font size:        16px (body text)
                  14px (compact variant)
Font weight:      400 (regular)
Font color:       #FFFFFF (enabled)
                  #707070 (placeholder)
                  #3A3A3A (disabled)
Line height:      1.0 (single-line, vertically centered)
Letter spacing:   0 (default)
```

#### Multiline Text Area
```
Min height:       100px (3 lines)
Max height:       200px (6 lines, then scroll)
Padding:          14px horizontal, 12px vertical
Border radius:    12px
Line height:      20px (for readable multiline text)
Text align:       top-left
Auto-resize:      Yes (grows with content up to max)
Character count:  12px, bottom-right, #707070
```

### 47.2 Border Behavior — State Transitions

#### Border Width Transitions
```
Default → Focused:    1px → 2px (100ms ease-in-out)
Focused → Default:    2px → 1px (100ms ease-in-out)
Default → Error:      1px → 2px (100ms ease-in-out)
Error → Default:      2px → 1px (100ms ease-in-out)
Any → Disabled:       Instant (no transition)

Transition property:  border-color, border-width, box-shadow
Transition duration:  100ms
Transition timing:    ease-in-out
```

#### Border Color Transitions
```
Default:    #3A3A3A → #F5A623 on focus (100ms ease-in-out)
Focused:    #F5A623 → #3A3A35 on blur (100ms ease-in-out)
Error:      #E53935 → #3A3A3A when cleared (100ms ease-in-out)
Success:    #4CAF50 → #3A3A3A after 2s auto-revert (300ms ease-in-out)
```

#### Box Shadow (Focus Ring)
```
Default:    none
Focused:    0 0 0 3px rgba(245, 166, 35, 0.15)   // Amber glow, 3px spread
Error:      0 0 0 3px rgba(229, 57, 53, 0.15)     // Red glow
Success:    0 0 0 3px rgba(76, 175, 80, 0.15)      // Green glow

Shadow timing:  100ms ease-in-out
Shadow property: box-shadow
```

### 47.3 All Input States — Visual Reference

```
STATE 1: DEFAULT (Empty)
┌─────────────────────────────────┐
│ ┌─────────────────────────────┐ │
│ │ Email Address               │ │  Border: 1px #3A3A3A
│ └─────────────────────────────┘ │  BG: #282828
└─────────────────────────────────┘  Text: #707070 (placeholder)
                                     Shadow: none

STATE 2: DEFAULT (Has Value)
┌─────────────────────────────────┐
│ ┌─────────────────────────────┐ │
│ │ john@example.com            │ │  Border: 1px #3A3A3A
│ └─────────────────────────────┘ │  BG: #282828
└─────────────────────────────────┘  Text: #FFFFFF (value)
                                     Shadow: none

STATE 3: FOCUSED (Empty)
┌─────────────────────────────────┐
│ ┌═════════════════════════════┐ │
│ │                             │ │  Border: 2px #F5A623
│ └═════════════════════════════┘ │  BG: #282828
└─────────────────────────────────┘  Text: #FFFFFF (cursor)
                                     Shadow: 0 0 0 3px rgba(245,166,35,0.15)
                                     Label: floats up, 12px, #F5A623

STATE 4: FOCUSED (Has Value)
┌─────────────────────────────────┐
│ ┌═════════════════════════════┐ │
│ │ john@example.com            │ │  Border: 2px #F5A623
│ └═════════════════════════════┘ │  BG: #282828
└─────────────────────────────────┘  Text: #FFFFFF
                                     Shadow: 0 0 0 3px rgba(245,166,35,0.15)

STATE 5: ERROR
┌─────────────────────────────────┐
│ Email Address                   │  Label: #E53935
│ ┌─────────────────────────────┐ │
│ │ invalid@email               │ │  Border: 2px #E53935
│ └─────────────────────────────┘ │  BG: #282828
│ Please enter a valid email      │  Error: 12px, #E53935
└─────────────────────────────────┘  Shadow: 0 0 0 3px rgba(229,57,53,0.15)

STATE 6: SUCCESS
┌─────────────────────────────────┐
│ ┌─────────────────────────────┐ │
│ │ valid@email.com        ✓   │ │  Border: 2px #4CAF50
│ └─────────────────────────────┘ │  BG: #282828
└─────────────────────────────────┘  Checkmark: 16px, #4CAF50
                                     Shadow: 0 0 0 3px rgba(76,175,80,0.15)
                                     Auto-reverts to default after 2s

STATE 7: DISABLED
┌─────────────────────────────────┐
│ ┌─────────────────────────────┐ │
│ │ Not editable                │ │  Border: 1px #2A2A2A
│ └─────────────────────────────┘ │  BG: #1E1E1E
└─────────────────────────────────┘  Text: #3A3A3A
                                     No cursor, no interaction
                                     Opacity: 0.6 on container

STATE 8: READONLY
┌─────────────────────────────────┐
│ ┌─────────────────────────────┐ │
│ │ Read-only value             │ │  Border: 1px #3A3A3A
│ └─────────────────────────────┘ │  BG: #282828
└─────────────────────────────────┘  Text: #FFFFFF
                                     Cursor: default (not text)
                                     No focus ring on tap

STATE 9: LOADING
┌─────────────────────────────────┐
│ ┌─────────────────────────────┐ │
│ │ [████████░░]                │ │  Border: 1px #3A3A3A
│ └─────────────────────────────┘ │  BG: #282828
└─────────────────────────────────┘  Skeleton shimmer animation
                                     1.5s infinite, #3A3A3A → #4A4A4A
```

### 47.4 Floating Label Behavior

```
IDLE STATE (empty field):
  Label position: Inside field, vertically centered
  Label size: 16px
  Label color: #707070
  Label transform: none

FOCUSED STATE:
  Label position: Above field, 8px from top
  Label size: 12px
  Label color: #F5A623 (focused) / #E53935 (error)
  Label transform: translateY(-24px) scale(0.75)
  Animation: 100ms ease-in-out

HAS VALUE STATE:
  Label position: Above field (stays floated)
  Label size: 12px
  Label color: #707070
  Label transform: translateY(-24px) scale(0.75)

ERROR STATE:
  Label position: Above field
  Label size: 12px
  Label color: #E53935

FLOAT ANIMATION:
  Duration: 100ms
  Timing: ease-in-out
  Property: transform, color, font-size
```

### 47.5 Placeholder Text Behavior

```
DEFAULT:     "Email Address" — 16px, #707070
FOCUSED:     "Email Address" — 16px, #707070 (fades slightly)
HAS VALUE:   Hidden (replaced by value text)
ERROR:       Hidden (replaced by error text)
DISABLED:    "Not editable" — 16px, #3A3A3A
```

### 47.6 Cursor Behavior

```
DEFAULT:     Text cursor (I-beam) on hover
FOCUSED:     Blinking caret, color: #F5A623
             Blink rate: 1s (standard)
             Caret width: 2px
DISABLED:    Not-allowed cursor (🚫)
READONLY:    Default cursor (not text)
```

### 47.7 Input Padding & Spacing

```
Standard Input:
  Horizontal padding:    14px (both sides)
  With left icon:        14px left of icon, 14px right
  With right icon:       14px left, 14px right of icon
  With both icons:       14px → icon → 8px → text → 8px → icon → 14px

Search Bar (Pill):
  Horizontal padding:    16px (both sides)
  With search icon:      16px left of icon, 16px right
  Icon to text gap:      8px

Text Area:
  Horizontal padding:    14px
  Vertical padding:      12px
  Line spacing:          8px between lines

Compact/Inline Input:
  Horizontal padding:    10px
  Vertical padding:      8px
```

### 47.8 Icon Behavior in Inputs

```
LEFT ICON (prefix):
  Size: 20×20px
  Color: #707070 (default) / #F5A623 (focused) / #3A3A3A (disabled)
  Position: 14px from left edge, vertically centered
  Gap to text: 8px
  Touch target: 24×24px (extends beyond visual)

RIGHT ICON (suffix):
  Size: 20×20px
  Color: #707070 (default) / #F5A623 (focused) / #3A3A3A (disabled)
  Position: 14px from right edge, vertically centered
  Gap from text: 8px
  Touch target: 24×24px

PASSWORD TOGGLE (eye icon):
  Size: 20×20px
  Default icon: 👁️ (eye with slash) — #707070
  Active icon: 👁️ (eye open) — #FFFFFF
  Position: 14px from right edge
  Animation: Fade transition 150ms

CLEAR BUTTON (×):
  Size: 16×16px
  Color: #707070 (default) / #FFFFFF (hover)
  Background: #3A3A3A (on hover), 16px radius
  Position: 8px from right icon or 14px from right edge
  Visibility: Only when field has value
  Animation: Fade in 100ms, fade out 100ms

SEARCH ICON (🔍):
  Size: 20×20px
  Color: #707070
  Position: 14px from left edge
  Always visible (not toggleable)
```

### 47.9 Keyboard & Interaction Behavior

```
TAP ON INPUT:
  → Focus ring appears (2px border + 3px shadow)
  → Cursor appears (blinking caret)
  → Keyboard slides up (300ms ease-out)
  → Page scrolls to keep input visible (if needed)

TAP OUTSIDE INPUT:
  → Blur event fires
  → Focus ring disappears (100ms ease-in-out)
  → Border reverts to 1px #3A3A3A
  → Keyboard slides down (250ms ease-in)
  → Validation runs on blur (if not yet validated)

TAB KEY (accessibility):
  → Moves focus to next input
  → Shift+Tab moves focus to previous input
  → Focus order follows visual layout (top→bottom, left→right)

ENTER KEY:
  → Submits form (if single-line input in form)
  → Inserts newline (if multiline textarea)
  → Triggers search (if search input)

ESCAPE KEY:
  → Clears focus
  → Dismisses keyboard
  → Closes autocomplete dropdown
```

### 47.10 Autocomplete / Suggestions Dropdown

```
TRIGGER:        After 2+ characters typed, 300ms debounce
POSITION:       Directly below input, full width
MAX HEIGHT:     200px (scrollable)
BG:             #1E1E1E
BORDER:         1px #2A2A2A
BORDER RADIUS:  0 0 12px 12px (connects to input)
SHADOW:         0 4px 12px rgba(0,0,0,0.3)

ITEM:
  Height:       44px
  Padding:      14px horizontal
  BG:           transparent (default)
                #282828 (hover)
  Text:         16px, #FFFFFF
  MATCH HIGHLIGHT: 16px, #F5A623, bold (matched portion)
  DIVIDER:      1px #2A2A2A between items (not after last)
  ICON:         Optional left icon (20px, #707070)
  CHEVRON:      Optional right chevron (16px, #707070)

NO RESULTS:
  Height:       44px
  Text:         "No results found" — 14px, #707070, centered
  ICON:         Optional search icon

ANIMATION:
  Open:         Slide down 150ms ease-out
  Close:        Slide up 100ms ease-in
  Item hover:   Background 50ms ease-in-out
```

### 47.11 Character Counter

```
POSITION:       Bottom-right of input, below field
SIZE:           12px
COLOR:          #707070 (under 80%)
                #FFC107 (80-95%)
                #E53935 (over limit / at limit)
ANIMATION:      Color change 100ms ease-in-out
FORMAT:         "127/500" or "127 / 500"

BEHAVIOR:
  - Counter appears when field is focused OR has value
  - Counter hides when field is blurred AND empty
  - At limit: input stops accepting characters
  - Over limit: border turns red, counter turns red
  - Soft limit (advisory): text turns amber, input still works
  - Hard limit (enforced): input blocks at max
```

### 47.12 Helper Text / Description

```
POSITION:       Below input, above error message
SIZE:           12px
COLOR:          #707070
ANIMATION:      Fade in 100ms when field focused
                Fade out 100ms when error appears (replaced by error)

EXAMPLES:
  "Must be at least 8 characters"
  "We'll never share your email"
  "Optional — leave blank to skip"
```

### 47.13 Error Message

```
POSITION:       Below input (replaces helper text)
SIZE:           12px
COLOR:          #E53935
ICON:           ⚠️ (optional, 12px, left-aligned)
ANIMATION:      Slide down 100ms ease-out
                Fade in 100ms

BEHAVIOR:
  - Appears on blur (first validation) OR on submit
  - Stays visible until user starts typing again
  - Clear on next keystroke (real-time revalidation)
  - Multiple errors stack vertically (rare, max 2)
```

### 47.14 Success Indicator

```
POSITION:       Right side of input (inside field)
SIZE:           16×16px
ICON:           ✓ (checkmark, green)
COLOR:          #4CAF50
ANIMATION:      Scale in 150ms ease-out (0.8 → 1.0)
                Fade in 100ms

BEHAVIOR:
  - Appears after valid input confirmed
  - Auto-hides after 2-3 seconds (reverts to default border)
  - Does NOT appear for empty optional fields
  - Does NOT appear during typing (only after blur/submit)
```

### 47.15 Password Field Specifics

```
TOGGLE BUTTON:
  Position:       Right side, 14px from edge
  Size:           20×20px
  Default icon:   👁️‍🗨️ (eye-off) — #707070
  Active icon:    👁️ (eye-on) — #FFFFFF
  Animation:      Crossfade 150ms
  Touch target:   44×44px (generous for tap)

STRENGTH INDICATOR (optional):
  Position:       Below input
  Layout:         4-segment bar (each 4px height, full width)
  Segments:
    1: #E53935 (weak — <4 chars)
    2: #FFC107 (fair — 4+ chars)
    3: #FFC107 (good — 8+ chars + number)
    4: #4CAF50 (strong — 8+ chars + number + uppercase + special)
  Label:          Below bar, 12px, matches segment color
  Animation:      Segment fill 200ms ease-out

REQUIREMENTS LIST:
  Position:       Below strength indicator
  Item:           12px, #707070 (unmet) / #4CAF50 (met)
  Checkmark:      ✓ (12px, green, appears when met)
  Items:
    - At least 8 characters
    - Contains a number
    - Contains an uppercase letter
    - Contains a special character
```

### 47.16 Dropdown / Select Input

```
TRIGGER BUTTON:
  Height:         48px
  BG:             #282828
  Border:         1px #3A3A3A (default)
                  2px #F5A623 (focused/open)
  Border radius:  12px
  Text:           16px, #FFFFFF (selected) / #707070 (placeholder)
  Chevron:        16px, #707070, right-aligned, 14px from edge
  Chevron anim:   Rotate 180° in 150ms when opened

DROPDOWN MENU:
  Position:       Below trigger, full width
  Max height:     240px (scrollable)
  BG:             #1E1E1E
  Border:         1px #2A2A2A
  Border radius:  12px
  Shadow:         0 8px 24px rgba(0,0,0,0.4)
  Padding:        4px 0 (vertical)

OPTION:
  Height:         48px
  Padding:        14px horizontal
  Text:           16px, #FFFFFF
  Selected:       #F5A623 text + ✓ icon (right-aligned)
  Hover:          #282828 background
  Active:         #3A3A3A background (while pressed)
  Divider:        1px #2A2A2A between options (not after last)

ANIMATION:
  Open:           Scale from 0.95 → 1.0 + fade in 150ms ease-out
  Close:          Scale from 1.0 → 0.95 + fade out 100ms ease-in
```

### 47.17 Toggle / Switch

```
CONTAINER:
  Width:          52px
  Height:         30px
  Border radius:  15px (full pill)
  BG:             #3A3A3A (OFF) / #F5A623 (ON)
  Transition:     background-color 200ms ease-in-out

THUMB:
  Width:          26px
  Height:         26px
  Border radius:  13px (full circle)
  BG:             #FFFFFF
  Position:       2px from edge (OFF: left, ON: right)
  Shadow:         0 2px 4px rgba(0,0,0,0.3)
  Transition:     transform 200ms ease-in-out

LABEL:
  Position:       Left of toggle
  Size:           14px, #FFFFFF

ANIMATION:
  OFF → ON:       Thumb slides right 22px, bg fades to amber (200ms)
  ON → OFF:       Thumb slides left 22px, bg fades to gray (200ms)
  Easing:         cubic-bezier(0.4, 0.0, 0.2, 1)
```

### 47.18 Checkbox

```
SIZE:             20×20px
BORDER RADIUS:    4px
BORDER:           2px #707070 (unchecked)
                  2px #F5A623 (checked)
BG:               transparent (unchecked)
                  #F5A623 (checked)
CHECKMARK:        White ✓ (12px), centered, only when checked

ANIMATION:
  Check:          Scale 0 → 1.1 → 1.0 (150ms ease-out)
                  BG fade to amber (100ms)
  Uncheck:        Scale 1.0 → 0.9 → 1.0 (100ms)
                  BG fade to transparent (100ms)

INDETERMINATE:
  Icon:           — (horizontal line, white)
  BG:             #F5A623
```

### 47.19 Radio Button

```
OUTER:
  Size:           20×20px
  Border radius:  10px (full circle)
  Border:         2px #707070 (unselected)
                  2px #F5A623 (selected)

INNER:
  Size:           10×10px
  Border radius:  5px (full circle)
  BG:             #F5A623 (selected)
                  transparent (unselected)

ANIMATION:
  Select:         Inner scales 0 → 1.1 → 1.0 (150ms ease-out)
                  Border color 100ms ease-in-out
  Deselect:       Inner scales 1.0 → 0 (100ms)
```

### 47.20 Slider / Range

```
TRACK:
  Height:         4px
  BG:             #3A3A3A (unfilled)
                  #F5A623 (filled)
  Border radius:  2px

THUMB:
  Size:           24×24px
  Border radius:  12px (full circle)
  BG:             #FFFFFF
  Border:         2px #F5A623
  Shadow:         0 2px 6px rgba(0,0,0,0.3)
  Position:       Centered on track value

INTERACTION:
  - Thumb enlarges to 28×28px while dragging
  - Track fills left-to-right in amber
  - Value label appears above thumb while dragging
  - Snap to step (if step defined)

ANIMATION:
  Thumb press:    Scale 1.0 → 1.17 (24→28px) 100ms ease-out
  Thumb release:  Scale 1.17 → 1.0 100ms ease-in
  Value label:    Fade in 100ms, fade out 200ms
```

### 47.21 Date/Time Picker

```
TRIGGER:
  Same as standard input + calendar icon (right, #707070)

BOTTOM SHEET:
  BG:             #1E1E1E
  Border radius:  16px 16px 0 0 (top only)
  Drag handle:    40×4px, #3A3A3A, centered, 8px from top
  Max height:     70% of screen

CALENDAR GRID:
  Header:         Month/year + nav arrows (◄ ►)
  Day names:      12px, #707070, uppercase (Mo Tu We...)
  Day cells:      40×40px, centered numbers
  Today:          Outlined circle, #707070
  Selected:       #F5A623 bg, black text, 20px radius
  Disabled:       #3A3A3A text, no tap
  Range:          #F5A623 bg at 30% opacity between dates

ANIMATION:
  Sheet open:     Slide up 250ms ease-out
  Sheet close:    Slide down 200ms ease-in
  Month change:   Slide left/right 200ms
```

### 47.22 Alert / Dialog Input

```
MODAL:
  BG:             #1E1E1E
  Border radius:  16px
  Shadow:         0 8px 32px rgba(0,0,0,0.5)
  Max width:      320px
  Padding:        24px
  Overlay:        rgba(0,0,0,0.6)

INPUT INSIDE MODAL:
  Same as standard input but:
  - Full width of modal (minus padding)
  - Auto-focus on open
  - Enter key = confirm action
  - Escape key = cancel action

BUTTONS:
  Layout:         Side by side (Cancel left, Confirm right)
  Height:         40px
  Radius:         8px
  Cancel:         #282828 bg, #FFFFFF text
  Confirm:        #F5A623 bg, #000000 text
  Destructive:    #E53935 bg, #FFFFFF text
```

### 47.23 Form Layout Patterns

#### Stacked Form (Full Width)
```
┌───────────────────────────────┐
│ Label                         │  ← 12px, #707070
│ ┌───────────────────────────┐ │
│ │ Input                     │ │  ← Full width
│ └───────────────────────────┘ │
│ Helper/Error text             │
│                               │
│ Label                         │
│ ┌───────────────────────────┐ │
│ │ Input                     │ │
│ └───────────────────────────┘ │
│ Helper/Error text             │
└───────────────────────────────┘
Gap between fields: 20px
```

#### Inline Form (Side by Side)
```
┌───────────────────────────────┐
│ ┌─────────┐ ┌───────────────┐│
│ │ First   │ │ Last          ││  ← Two inputs, equal width
│ │ Name    │ │ Name          ││
│ └─────────┘ └───────────────┘│
│                               │
│ ┌───────────────────────────┐ │
│ │ Email (full width)        │ │
│ └───────────────────────────┘ │
└───────────────────────────────┘
Gap between columns: 12px
```

#### Grouped Inputs (Connected)
```
┌───────────────────────────────┐
│ ┌───────────────────────────┐ │
│ │ First Name                │ │  ← No gap between fields
│ ├───────────────────────────┤ │     Shared border
│ │ Last Name                 │ │     Radius only on top/bottom
│ ├───────────────────────────┤ │
│ │ Email                     │ │
│ └───────────────────────────┘ │
└───────────────────────────────┘
Divider: 1px #3A3A3A between fields
Border radius: 12px top, 12px bottom, 0 middle
```

### 47.24 Accessibility Requirements

```
FOCUS INDICATOR:
  - Minimum 2px visible focus ring
  - High contrast against dark bg
  - Must be visible to keyboard users
  - Color: #F5A623 (amber) for all interactive elements

SCREEN READER:
  - Label associated with input via `id`/`for`
  - Error announced via `aria-describedby`
  - Required fields marked with `aria-required="true"`
  - Invalid fields marked with `aria-invalid="true"`

KEYBOARD:
  - Tab order follows visual layout
  - All inputs reachable via keyboard
  - Escape dismisses dropdowns/modals
  - Enter submits forms (or triggers action)

COLOR CONTRAST:
  - Placeholder text: #707070 on #282828 → 4.6:1 ratio ✓
  - Value text: #FFFFFF on #282828 → 11.3:1 ratio ✓
  - Error text: #E53935 on #1E1E1E → 4.8:1 ratio ✓
  - Disabled text: #3A3A3A on #282828 → 1.8:1 (intentionally low)
```
