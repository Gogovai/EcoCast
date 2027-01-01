# EcoCast Web — Final Browser Verification

**Canonical site:** https://ecocast.vercel.app  
**Purpose:** Run this after the latest repair branch is built and deployed to a preview. Use two separate browser profiles (or two browsers) and test accounts. Do not use real payment credentials or real-money transactions.

## 1. Launch, authentication and logout

1. Open the site in a clean browser profile.
2. Confirm the splash/loading screen completes and the welcome screen appears without a blank page or stuck spinner.
3. Sign in with a test listener account. Confirm the app opens the correct authenticated home screen.
4. Sign out. Confirm the app returns to the welcome screen and protected routes no longer open from browser Back.
5. Sign in with a creator test account. Open Creator Studio and the profile page.
6. Confirm profile name, avatar, creator statistics and navigation load without placeholder/mock content or console errors.
7. Repeat at the end of the test: sign out and confirm the session is cleared.

## 2. Two-browser live-room test

- **Browser A:** creator account.
- **Browser B:** listener account.

1. In Browser A, open Creator Studio → Go Live, complete the room setup and start the room.
2. In Browser B, open Discover, find the live room and join.
3. The listener must join muted without requesting microphone permission. If a microphone prompt appears before requesting the stage, record it as unexpected.
4. Confirm both browsers show the correct host/listener state, participant count, avatars and room information.
5. In Browser B, post a text comment. Confirm it appears in both browsers.
6. Send a reaction. Confirm the reaction bubble appears, remains stable and does not blink or duplicate.
7. In Browser B, request to speak. In Browser A, approve the request. Only after approval should Browser B request microphone permission.
8. Confirm the listener becomes a speaker, can mute/unmute, and both participants hear each other without echo or duplicate audio.
9. In Browser A, invite a listener to the stage if the host invite control is available. Confirm the invitation is visible and the listener can accept or decline.
10. Resize the browser to 320px, 390px, tablet width and desktop width. Check chat, stage controls, comments, reaction bubbles, avatars and action buttons for overflow or overlap.

## 3. Super Chat test — test wallet only

**Prerequisite:** Browser B must use a test account with at least 50 coins already credited. Do not purchase coins or use Paystack/Mobile Money for this test.

1. In Browser B, open the Super Chat action in the live chat header. On narrow screens it may appear as an icon with a tooltip.
2. Select the 50-coin option, enter a short message and send it.
3. Confirm the pinned Super Chat banner appears in both browsers with the correct sender, message and amount.
4. Confirm the banner updates without refreshing the room.
5. Using the test wallet ledger, verify the listener debit, creator credit and platform share. Do not use real user wallets.

## 4. Background music and live recording

1. In Browser A, open the room's background-music controls and select a supported test track.
2. Start playback. Confirm Browser A and Browser B hear the music.
3. Test pause, resume, stop and volume controls. Confirm music stops when the room ends.
4. Start live recording explicitly using the recording control. Confirm the UI shows recording only after the server confirms it has started.
5. Keep both participants speaking while music is playing. Confirm the recording captures host audio, approved speaker audio and background music.
6. End the room using the normal End Room control. Confirm LiveKit stops, music cleanup completes and the room no longer shows as recording or playing music.
7. Open the creator's recordings. Confirm the new recording appears as a **draft**, can be previewed, and is not automatically published.
8. Publish only after reviewing the draft. Confirm it becomes available as the intended standalone episode or podcast episode.

## 5. MP3 episode upload and playback

1. In Creator Studio, start a normal episode upload using a valid MP3 test file.
2. Complete title, description, artwork and other required metadata.
3. Confirm the file is accepted as MP3 and does not show “file type unsupported”.
4. Wait for upload and processing to finish. Confirm progress reaches completion without duplicate uploads.
5. Confirm the episode appears on the creator page and Discover where appropriate.
6. Open it, play, pause, seek and close the player. Confirm the mini-player and full player behave correctly.

## 6. Episode advertising lookup

If a test ad placement is configured:

1. Open the episode associated with that placement.
2. Confirm the ad loads or the player gracefully shows no ad.
3. Confirm the browser does not receive a 400 from /rest/v1/ad_placements.
4. Confirm any ad impression uses the episode UUID, not its numeric public ID. A stale or missing public episode ID must fail gracefully without a PostgREST error.

## 7. Discover, profile and responsive UI

1. Check creator cards and profile avatars in Discover. Confirm images remain circular, correctly sized for their card type, and do not stretch.
2. Check missing-avatar fallback initials/placeholders.
3. Open a creator profile. Confirm avatar, cover, follower/following counts, podcast count, standalone episode count, plays and likes are sensible.
4. Confirm a published standalone episode contributes to the creator's profile statistics.
5. Check spacing, text truncation, loading states, empty states and touch targets at 320px, 390px, 768px and 1280px.
6. Confirm no clipped buttons, overlapping labels, horizontal overflow or inaccessible controls.

## 8. Final room and session cleanup

1. End the live room and confirm both browsers return to a safe screen.
2. Confirm no microphone or background audio continues after leaving.
3. Confirm no stale live, recording or music-playing status remains.
4. Sign out from both browsers. Confirm protected pages redirect to the welcome/login flow.

## Pass criteria

- No Flutter/web console exceptions or PostgREST 4xx/5xx errors during the test.
- No layout overflow at the tested widths.
- Listener microphone permission is requested only after stage approval.
- Comments, reactions, stage requests/invites and Super Chat update in both browsers.
- Recording contains the expected voices and background music, saves privately as a draft, and requires an explicit publish action.
- MP3 uploads, appears in the app and plays.
- Profile statistics include published standalone episodes.
- Room audio, recording and music all stop cleanly when the room ends.

**Credentials intentionally deferred:** Paystack, Mobile Money provider credentials and Play Store signing/publishing credentials. This script must not require them.
