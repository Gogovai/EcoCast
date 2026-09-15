const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const DEPLOY_URL = 'https://ecocast.vercel.app';
const PROFILE_A = path.join(__dirname, 'chrome_profile_a');
const PROFILE_B = path.join(__dirname, 'chrome_profile_b');

(async () => {
  // Clean profiles
  try { fs.rmSync(PROFILE_A, { recursive: true }); } catch {}
  try { fs.rmSync(PROFILE_B, { recursive: true }); } catch {}

  console.log('=== ECOCAST AUDIO DIAGNOSTIC ===\n');

  const contextA = await chromium.launchPersistentContext(PROFILE_A, {
    headless: false,
    channel: 'chrome',
    viewport: { width: 1440, height: 900 },
    args: ['--no-sandbox', '--disable-blink-features=AutomationControlled', '--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream'],
    permissions: ['microphone', 'camera'],
    ignoreHTTPSErrors: true,
  });
  const pageA = await contextA.newPage();

  const contextB = await chromium.launchPersistentContext(PROFILE_B, {
    headless: false,
    channel: 'chrome',
    viewport: { width: 1440, height: 900 },
    args: ['--no-sandbox', '--disable-blink-features=AutomationControlled', '--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream'],
    permissions: ['microphone', 'camera'],
    ignoreHTTPSErrors: true,
  });
  const pageB = await contextB.newPage();

  // Capture logs
  const creatorLogs = [];
  const listenerLogs = [];
  pageA.on('console', msg => {
    const t = msg.text();
    creatorLogs.push(t);
    if (t.includes('live_voice') || t.includes('error') || t.includes('Error') || t.includes('room')) {
      console.log(`  [CREATOR] ${t}`);
    }
  });
  pageB.on('console', msg => {
    const t = msg.text();
    listenerLogs.push(t);
    if (t.includes('live_voice') || t.includes('error') || t.includes('Error') || t.includes('room') || t.includes('audio') || t.includes('playback')) {
      console.log(`  [LISTENER] ${t}`);
    }
  });
  pageA.on('pageerror', err => console.log(`  [CREATOR ERROR] ${err.message}`));
  pageB.on('pageerror', err => console.log(`  [LISTENER ERROR] ${err.message}`));

  await Promise.all([
    pageA.goto(DEPLOY_URL, { waitUntil: 'networkidle', timeout: 30000 }),
    pageB.goto(DEPLOY_URL, { waitUntil: 'networkidle', timeout: 30000 }),
  ]);
  console.log('Both windows loaded.\n');
  console.log('ACTIONS REQUIRED:');
  console.log('  1. Sign in with Account A in left window (Creator)');
  console.log('  2. Sign in with Account B in right window (Listener)');
  console.log('  3. Press any key here when done\n');

  // Wait for user input (non-blocking)
  process.stdin.setRawMode?.(true);
  process.stdin.resume();
  await new Promise(r => process.stdin.once('data', r));

  // Auto-navigate both to Live tab
  await pageA.goto(DEPLOY_URL + '/#/live', { waitUntil: 'networkidle', timeout: 15000 });
  await pageB.goto(DEPLOY_URL + '/#/live', { waitUntil: 'networkidle', timeout: 15000 });
  await pageA.waitForTimeout(3000);
  await pageB.waitForTimeout(3000);
  await pageA.screenshot({ path: path.join(__dirname, 'diag_creator_live.png') });
  await pageB.screenshot({ path: path.join(__dirname, 'diag_listener_live.png') });

  console.log('Both on Live tab. Click Go Live in Creator window.');
  console.log('Press any key when creator room is live...\n');
  await new Promise(r => process.stdin.once('data', r));

  await pageA.waitForTimeout(3000);
  await pageA.screenshot({ path: path.join(__dirname, 'diag_creator_room.png') });

  console.log('Now click the room card in Listener window to join.');
  console.log('Press any key when listener has joined...\n');
  await new Promise(r => process.stdin.once('data', r));

  await pageA.waitForTimeout(5000);
  await pageB.waitForTimeout(5000);
  await pageA.screenshot({ path: path.join(__dirname, 'diag_final_creator.png') });
  await pageB.screenshot({ path: path.join(__dirname, 'diag_final_listener.png') });

  // Diagnostic checks
  console.log('\n' + '='.repeat(60));
  console.log('DIAGNOSTIC RESULTS');
  console.log('='.repeat(60));

  const creatorText = await pageA.evaluate(() => document.body.innerText);
  const listenerText = await pageB.evaluate(() => document.body.innerText);

  console.log('\n--- Creator page text ---');
  console.log(creatorText.substring(0, 800));

  console.log('\n--- Listener page text ---');
  console.log(listenerText.substring(0, 800));

  // Check key UI elements on listener
  const hasAudioUnlock = await pageB.locator('text=Tap to enable audio').isVisible().catch(() => false);
  const hasWaiting = await pageB.locator('text=Waiting for the host').isVisible().catch(() => false);
  const hasError = await pageB.locator('text=audio could not be received').isVisible().catch(() => false);
  const hasNotAvailable = await pageB.locator('text=audio is not currently available').isVisible().catch(() => false);

  console.log('\n--- Listener UI state ---');
  console.log(`  "Tap to enable audio" visible: ${hasAudioUnlock}`);
  console.log(`  "Waiting for host's audio" visible: ${hasWaiting}`);
  console.log(`  "audio could not be received" visible: ${hasError}`);
  console.log(`  "audio is not currently available" visible: ${hasNotAvailable}`);

  // Filter relevant console logs
  console.log('\n--- Creator relevant logs ---');
  creatorLogs.filter(l => l.includes('live_voice')).forEach(l => console.log(`  ${l}`));

  console.log('\n--- Listener relevant logs ---');
  listenerLogs.filter(l => l.includes('live_voice') || l.includes('audio') || l.includes('playback')).forEach(l => console.log(`  ${l}`));

  console.log('\n--- All creator error logs ---');
  creatorLogs.filter(l => l.toLowerCase().includes('error')).forEach(l => console.log(`  ${l}`));

  console.log('\n--- All listener error logs ---');
  listenerLogs.filter(l => l.toLowerCase().includes('error')).forEach(l => console.log(`  ${l}`));

  console.log('\nPress any key to close browsers...');
  await new Promise(r => process.stdin.once('data', r));
  await contextA.close();
  await contextB.close();
  console.log('Done.');
})();
