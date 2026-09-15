const { chromium } = require('playwright');
const path = require('path');

const DEPLOY_URL = 'https://ecocast-99fcqsv4w-gogovisamuel622-9626s-projects.vercel.app';
const PROFILE_A = path.join(__dirname, 'chrome_profile_a');
const PROFILE_B = path.join(__dirname, 'chrome_profile_b');

(async () => {
  console.log('Opening two Chrome windows...');
  console.log('');

  // ── Window A: Creator ──
  const contextA = await chromium.launchPersistentContext(PROFILE_A, {
    headless: false,
    channel: 'chrome',
    viewport: { width: 1440, height: 900 },
    args: [
      '--no-sandbox',
      '--disable-blink-features=AutomationControlled',
      '--disable-features=IsolateOrigins,site-per-process'
    ],
    permissions: ['microphone', 'camera'],
    ignoreHTTPSErrors: true
  });
  const pageA = await contextA.newPage();
  await pageA.goto(DEPLOY_URL, { waitUntil: 'domcontentloaded', timeout: 30000 });
  console.log('[WINDOW A — CREATOR] Opened');
  console.log('  → Sign in with Account A (Creator)');

  // ── Window B: Listener ──
  const contextB = await chromium.launchPersistentContext(PROFILE_B, {
    headless: false,
    channel: 'chrome',
    viewport: { width: 1440, height: 900 },
    args: [
      '--no-sandbox',
      '--disable-blink-features=AutomationControlled',
      '--disable-features=IsolateOrigins,site-per-process'
    ],
    permissions: ['microphone', 'camera'],
    ignoreHTTPSErrors: true
  });
  const pageB = await contextB.newPage();
  await pageB.goto(DEPLOY_URL, { waitUntil: 'domcontentloaded', timeout: 30000 });
  console.log('[WINDOW B — LISTENER] Opened');
  console.log('  → Sign in with Account B (Listener)');
  console.log('');
  console.log('='.repeat(60));
  console.log('ACTIONS NEEDED:');
  console.log('  1. Sign in with Account A in Window A (left)');
  console.log('  2. Sign in with Account B in Window B (right)');
  console.log('  3. Come back here and press Enter to continue');
  console.log('='.repeat(60));

  // Wait for user to sign in
  await new Promise(resolve => {
    process.stdin.once('data', resolve);
  });

  // ── STEP 1: Creator creates live room ──
  console.log('\n=== STEP 1: CREATOR — Navigate to Live tab ===');
  try {
    // Click the Live tab or navigate
    const liveTab = await pageA.locator('text=Live').first();
    if (await liveTab.isVisible().catch(() => false)) {
      await liveTab.click();
      console.log('  Clicked Live tab');
    } else {
      await pageA.goto(DEPLOY_URL + '/#/live', { waitUntil: 'networkidle', timeout: 15000 });
      console.log('  Navigated to /live');
    }
    await pageA.waitForTimeout(3000);

    // Try to click "Go Live" button
    console.log('\n=== STEP 2: CREATOR — Click Go Live ===');
    const goLiveBtn = await pageA.locator('text=Go Live').first();
    if (await goLiveBtn.isVisible().catch(() => false)) {
      await goLiveBtn.click();
      console.log('  Clicked Go Live button');
      await pageA.waitForTimeout(2000);
    } else {
      console.log('  Go Live button not found — looking for alternatives...');
      // Try finding any live-related button
      const buttons = await pageA.locator('button, [role=button]').allTextContents();
      console.log('  Available buttons:', buttons.slice(0, 10));
    }

    // Take screenshot of current state
    await pageA.screenshot({ path: path.join(__dirname, 'screenshot_creator_state.png') });
    console.log('  Screenshot saved: screenshot_creator_state.png');

    // ── Check what's on screen ──
    const bodyText = await pageA.evaluate(() => document.body.innerText);
    console.log('\n  Creator screen text (first 500 chars):');
    console.log('  ' + bodyText.substring(0, 500).replace(/\n/g, '\n  '));

  } catch (e) {
    console.log(`  ERROR: ${e.message}`);
  }

  // ── Check Listener state ──
  console.log('\n=== LISTENER STATE ===');
  try {
    const bodyTextB = await pageB.evaluate(() => document.body.innerText);
    console.log('  Listener screen text (first 500 chars):');
    console.log('  ' + bodyTextB.substring(0, 500).replace(/\n/g, '\n  '));
    await pageB.screenshot({ path: path.join(__dirname, 'screenshot_listener_state.png') });
    console.log('  Screenshot saved: screenshot_listener_state.png');
  } catch (e) {
    console.log(`  ERROR: ${e.message}`);
  }

  // ── Wait for creator to start the room ──
  console.log('');
  console.log('='.repeat(60));
  console.log('NEXT STEPS:');
  console.log('  1. In Window A (Creator), fill in room details and Start Live');
  console.log('  2. When the room is live, come back here and press Enter');
  console.log('='.repeat(60));

  await new Promise(resolve => {
    process.stdin.once('data', resolve);
  });

  // ── STEP 3: Verify creator room state ──
  console.log('\n=== STEP 3: VERIFY CREATOR ROOM STATE ===');
  try {
    await pageA.waitForTimeout(2000);
    const creatorText = await pageA.evaluate(() => document.body.innerText);
    console.log('  Creator screen:');
    console.log('  ' + creatorText.substring(0, 800).replace(/\n/g, '\n  '));

    // Check for LiveKit connection indicators
    const hasLiveBadge = creatorText.includes('Live') || creatorText.includes('LIVE');
    const hasMicIcon = creatorText.includes('mic') || creatorText.includes('Mic') || creatorText.includes('🎤');
    const hasListenerCount = creatorText.includes('listener') || creatorText.includes('viewer') || creatorText.includes('participant');
    console.log(`  Live badge visible: ${hasLiveBadge}`);
    console.log(`  Mic controls visible: ${hasMicIcon}`);
    console.log(`  Listener count visible: ${hasListenerCount}`);

    await pageA.screenshot({ path: path.join(__dirname, 'screenshot_creator_live.png') });
    console.log('  Screenshot saved: screenshot_creator_live.png');
  } catch (e) {
    console.log(`  ERROR: ${e.message}`);
  }

  // ── STEP 4: Listener joins room ──
  console.log('\n=== STEP 4: LISTENER — Navigate to Live tab and join room ===');
  try {
    const liveTabB = await pageB.locator('text=Live').first();
    if (await liveTabB.isVisible().catch(() => false)) {
      await liveTabB.click();
      console.log('  Clicked Live tab');
    } else {
      await pageB.goto(DEPLOY_URL + '/#/live', { waitUntil: 'networkidle', timeout: 15000 });
      console.log('  Navigated to /live');
    }
    await pageB.waitForTimeout(5000);

    const listenerText = await pageB.evaluate(() => document.body.innerText);
    console.log('  Listener Live tab content:');
    console.log('  ' + listenerText.substring(0, 600).replace(/\n/g, '\n  '));

    // Look for creator's room card
    const roomCards = await pageB.locator('[class*="room"], [class*="Room"], [class*="card"], [class*="Card"], [class*="live"]').allTextContents();
    console.log('  Room-related elements:', roomCards.slice(0, 5));

    await pageB.screenshot({ path: path.join(__dirname, 'screenshot_listener_live_tab.png') });
    console.log('  Screenshot saved: screenshot_listener_live_tab.png');
  } catch (e) {
    console.log(`  ERROR: ${e.message}`);
  }

  // ── Wait for user to join ──
  console.log('');
  console.log('='.repeat(60));
  console.log('NEXT STEPS:');
  console.log('  1. In Window B (Listener), click the creator\'s room to join');
  console.log('  2. Allow microphone permission if prompted');
  console.log('  3. Come back here and press Enter to verify');
  console.log('='.repeat(60));

  await new Promise(resolve => {
    process.stdin.once('data', resolve);
  });

  // ── STEP 5: Verify both connected ──
  console.log('\n=== STEP 5: VERIFY BOTH BROWSERS CONNECTED ===');
  try {
    await pageA.waitForTimeout(2000);
    await pageB.waitForTimeout(2000);

    const creatorText = await pageA.evaluate(() => document.body.innerText);
    const listenerText = await pageB.evaluate(() => document.body.innerText);

    console.log('\n  Creator room state:');
    console.log('  ' + creatorText.substring(0, 600).replace(/\n/g, '\n  '));

    console.log('\n  Listener room state:');
    console.log('  ' + listenerText.substring(0, 600).replace(/\n/g, '\n  '));

    // Check for participant counts
    const creatorParticipantMatch = creatorText.match(/(\d+)\s*(participant|listener|viewer)/i);
    const listenerParticipantMatch = listenerText.match(/(\d+)\s*(participant|listener|viewer)/i);
    console.log(`\n  Creator sees participants: ${creatorParticipantMatch ? creatorParticipantMatch[0] : 'not found'}`);
    console.log(`  Listener sees participants: ${listenerParticipantMatch ? listenerParticipantMatch[0] : 'not found'}`);

    await pageA.screenshot({ path: path.join(__dirname, 'screenshot_creator_connected.png') });
    await pageB.screenshot({ path: path.join(__dirname, 'screenshot_listener_connected.png') });
    console.log('  Screenshots saved');
  } catch (e) {
    console.log(`  ERROR: ${e.message}`);
  }

  // ── STEP 6: Audio verification ──
  console.log('');
  console.log('='.repeat(60));
  console.log('AUDIO VERIFICATION (Manual):');
  console.log('  1. In Window A, speak into your microphone for 30 seconds');
  console.log('  2. In Window B, can you hear the creator\'s voice?');
  console.log('  3. In Window B, click the audio unlock button if needed');
  console.log('='.repeat(60));

  console.log('\nPress Enter to finalize test and collect results...');
  await new Promise(resolve => {
    process.stdin.once('data', resolve);
  });

  // ── Final screenshots ──
  await pageA.screenshot({ path: path.join(__dirname, 'screenshot_final_creator.png') });
  await pageB.screenshot({ path: path.join(__dirname, 'screenshot_final_listener.png') });

  const finalCreatorText = await pageA.evaluate(() => document.body.innerText);
  const finalListenerText = await pageB.evaluate(() => document.body.innerText);

  console.log('\n' + '='.repeat(60));
  console.log('FINAL CREATOR STATE:');
  console.log(finalCreatorText.substring(0, 1000));
  console.log('\n' + '='.repeat(60));
  console.log('FINAL LISTENER STATE:');
  console.log(finalListenerText.substring(0, 1000));
  console.log('='.repeat(60));

  console.log('\nTest complete. Screenshots saved in project root.');
  console.log('Press Enter to close both browsers...');
  await new Promise(resolve => {
    process.stdin.once('data', resolve);
  });

  await contextA.close();
  await contextB.close();
  console.log('Browsers closed.');
})();
