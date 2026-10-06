# Repositories

Data-access layer for EcoCast. Each repository encapsulates Supabase queries for a specific domain.

## Core Repositories
- `authentication_repository.dart` — Auth, sessions, user profiles
- `podcast_repository.dart` — Podcasts, episodes, categories, search
- `live_repository.dart` — Live rooms, discovery, realtime
- `creator_repository.dart` — Creator profiles, verification, analytics
- `creator_profile_repository.dart` — Public creator profiles
- `creator_analytics_repository.dart` — Creator dashboard analytics

## Moderation & Compliance (Launch-Blocking)
- `dmca_repository.dart` — DMCA notice/counter-notice workflow (§6.2)
- `content_report_repository.dart` — Listener content reporting (§4.3)
- `creator_application_repository.dart` — Creator signup review queue (§4.2, §4.3)
- `moderation_repository.dart` — Content moderation queue with auto-screening (§4.3)
- `legal_repository.dart` — Legal documents & acceptance tracking (§6.3)
- `royalty_repository.dart` — SoundExchange/ASCAP/BMI reporting (§6.1)

## Other Repositories
- `community_repository.dart` — Community posts, comments
- `follow_repository.dart` — Follow/unfollow, followers
- `gift_repository.dart` — Virtual gifts, transactions
- `notification_repository.dart` — Push/in-app notifications
- `offline_cache_repository.dart` — Hive offline sync
- `payment_repository.dart` — Purchases, subscriptions
- `playlist_repository.dart` — User playlists
- `settings_repository.dart` — User preferences
- `studio_repository.dart` — Recording studio, uploads
- `verification_repository.dart` — Creator verification
- `wallet_repository.dart` — Coins, earnings, withdrawals
- `ad_repository.dart` — Ad marketplace
- `fan_club_repository.dart` — Fan clubs, patron programs
- `super_chat_repository.dart` — Super chat messages
- `patron_repository.dart` — Patron subscriptions
- `admin_repository.dart` — Admin dashboard data
- `live_host_repository.dart` — Host controls, speaker management
- `episode_upload_repository.dart` — Episode upload pipeline
- `podcast_upload_repository.dart` — Podcast upload pipeline
- `podcast_upload_repository.dart` — Podcast upload pipeline
- `authentication_repository.dart` — Auth, sessions
- `live_repository.dart` — Live rooms
- `creator_repository.dart` — Creator profiles