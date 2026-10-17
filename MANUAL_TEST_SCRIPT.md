## ECOCAST LIVE AUDIO — TWO-BROWSER MANUAL TEST

### Prerequisites
- Open TWO browser windows (Chrome recommended)
- Window A = Creator (Browser A)
- Window B = Listener (Browser B)
- Use two DIFFERENT accounts
- Both browsers need microphone access

### Test URL
```
https://ecocast-99fcqsv4w-gogovisamuel622-9626s-projects.vercel.app
```

---

### STEP 1: Creator Setup (Browser A)

1. Open the URL above
2. Sign in with Account A (creator account)
3. Navigate to the **Live** tab
4. Click **Go Live**
5. Fill in room details (title, category)
6. Click **Start Live**
7. Browser will prompt for microphone permission — **ALLOW**
8. Confirm the room screen shows:
   - [ ] "Live" badge
   - [ ] Your avatar/host info
   - [ ] Mic icon is active (not muted)
   - [ ] Listener count shows 0

**Record:** Creator connected: [YES/NO]
**Record:** Microphone permission: [GRANTED/DENIED]
**Record:** Audio publication visible: [YES/NO]

---

### STEP 2: Listener Joins (Browser B)

1. Open the SAME URL in Browser B
2. Sign in with Account B (different account)
3. Navigate to the **Live** tab
4. You should see the creator's room in the discovery feed
5. Click on the room card to join
6. Browser will prompt for microphone permission — **ALLOW** (but mic should stay muted for listener)
7. Confirm the room screen shows:
   - [ ] Creator's info on stage
   - [ ] Your presence in the listener list
   - [ ] Chat/composer available

**Record:** Listener joined: [YES/NO]
**Record:** Remote audio track subscribed: [YES/NO]

---

### STEP 3: Audio Verification (CRITICAL)

1. In Browser A (Creator), speak into the microphone for 30 seconds
2. In Browser B (Listener), check if you can hear the creator's voice
3. Click the audio unlock button if the browser blocks autoplay
4. Try muting/unmuting the creator's mic
5. Verify the listener can hear changes

**Record:** Listener actually heard creator: [YES/NO]
**Record:** Mute/unmute works: [YES/NO]

---

### STEP 4: Approved Speaker Test

1. In Browser B (Listener), tap Request to Speak
2. Confirm Browser B shows the request as pending
3. In Browser A (Creator), approve the speaker request from the call-in queue
4. In Browser B, confirm the pending request clears and the listener is now on stage
5. If prompted, grant microphone permission in Browser B
6. In Browser A, verify you can hear Browser B's speaker

**Record:** Approved speaker heard: [YES/NO]
**Record:** Pending state cleared promptly on listener side: [YES/NO]

---

### STEP 5: Room Lifecycle

1. In Browser A (Creator), click End Live
2. Confirm the end dialog
3. In Browser B, verify the room closes gracefully
4. Verify the recording processing starts (if recording was active)
5. Check that the episode appears in the creator's profile

**Record:** Room ended gracefully: [YES/NO]
**Record:** Episode created: [YES/NO]

---

### Expected Results

| Check | Result |
|-------|--------|
| Creator connected | |
| Creator microphone permission | |
| Creator audio publication | |
| Creator speaking detected | |
| Listener joined | |
| Remote audio track subscribed | |
| Listener actually heard creator | |
| Approved speaker heard | |
| Room ended gracefully | |
| Episode created | |
