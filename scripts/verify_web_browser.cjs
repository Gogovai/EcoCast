const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const os = require('node:os');
const { chromium } = require('playwright');

// Serve flutter/build/web with SPA fallback, then run this script.
// Remote writes are blocked: this harness never creates accounts or recordings.
const base = new URL(process.env.ECOCAST_BROWSER_BASE_URL || 'http://127.0.0.1:8765');
assert(['127.0.0.1', 'localhost', '[::1]'].includes(base.hostname), 'Use a local release server');
const out = path.resolve(process.env.ECOCAST_BROWSER_ARTIFACT_DIR || path.join(os.tmpdir(), 'ecocast-browser-audit'));
const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'ecocast-browser-profile-'));
fs.mkdirSync(out, {recursive:true});
const report = {pages:[], failures:[], runtime:[], blockedWrites:[]};

(async () => {
  const proxy = process.env.HTTPS_PROXY || process.env.HTTP_PROXY;
  const browserArgs = ['--no-sandbox', '--disable-dev-shm-usage', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'];
  // Trust only the proxy CA supplied to this environment. This pins its
  // public key without turning off certificate checking for other chains.
  if (process.env.NODE_EXTRA_CA_CERTS) {
    const cert = new crypto.X509Certificate(fs.readFileSync(process.env.NODE_EXTRA_CA_CERTS));
    const pin = crypto.createHash('sha256')
      .update(cert.publicKey.export({type:'spki',format:'der'})).digest('base64');
    browserArgs.push(`--ignore-certificate-errors-spki-list=${pin}`);
  }
  const context = await chromium.launchPersistentContext(profile, {
    ...(process.env.ECOCAST_CHROMIUM_PATH ? {executablePath:process.env.ECOCAST_CHROMIUM_PATH} : {}),
    headless:true,
    args:browserArgs,
    ...(proxy ? {proxy:{server:proxy,bypass:'127.0.0.1,localhost'}} : {}),
    viewport:{width:1280,height:900},
  });
  await context.route('**/*', async route => {
    const req = route.request();
    if (!['GET','HEAD','OPTIONS'].includes(req.method()) && new URL(req.url()).origin !== base.origin) {
      report.blockedWrites.push({url:req.url(),method:req.method()});
      return route.abort('blockedbyclient');
    }
    return route.continue();
  });
  const page = await context.newPage();
  page.on('pageerror', error => report.runtime.push({kind:'pageerror',message:error.message,stack:error.stack}));
  page.on('console', msg => {
    if (['error','warning'].includes(msg.type())) report.runtime.push({kind:msg.type(),message:msg.text()});
  });
  page.on('requestfailed', req => report.failures.push({url:req.url(),error:req.failure()?.errorText}));
  page.on('response', res => {
    if (res.status() >= 400) report.failures.push({url:res.url(),status:res.status()});
  });
  async function ready(expected) {
    await page.waitForFunction(() => document.querySelector('flt-semantics-placeholder') || document.querySelector('flt-semantics[role]'), undefined, {timeout:30000});
    const toggle = page.locator('flt-semantics-placeholder');
    if (await toggle.count()) await toggle.evaluate(el=>el.click());
    await page.waitForFunction(text=>document.body.innerText.includes(text),expected,{timeout:30000});
  }
  async function open(route,expected) {
    const response=await page.goto(new URL(route, base).href,{waitUntil:'load',timeout:60000});
    await ready(expected);
    report.pages.push({phase:'direct '+route,url:page.url(),status:response.status(),body:(await page.locator('body').innerText()).slice(0,1000)});
  }
  async function record(phase,expected,file) {
    await page.waitForFunction(text=>document.body.innerText.includes(text),expected,{timeout:10000});
    report.pages.push({phase,url:page.url(),body:(await page.locator('body').innerText()).slice(0,1000)});
    // Flutter has off-screen font-measurement nodes; capture the visible
    // viewport rather than their synthetic full-page bounds.
    if(file) await page.screenshot({path:path.join(out,file),fullPage:false});
  }
  try {
    await open('/login','Welcome back');
    await page.mouse.click(46,50);
    await record('direct /login Back','WELCOME TO ECOCAST','login-back-fixed.png');

    await open('/register','Create');
    await page.mouse.click(46,50);
    await record('direct /register Back','WELCOME TO ECOCAST','register-back-fixed.png');

    await open('/forgot-password','Reset Password');
    await page.getByText('Remember your password? Log In',{exact:true}).click();
    await record('direct forgot-password footer','Welcome back','forgot-footer-fixed.png');

    await open('/forgot-password','Reset Password');
    await page.mouse.click(28,28);
    await record('direct forgot-password header','Welcome back');

    await open('/email-verification','Verify');
    await page.mouse.click(40,36);
    await record('direct verification Back','Create','verification-back-fixed.png');

    await open('/welcome','WELCOME TO ECOCAST');
    await page.getByRole('button',{name:/^log in$/i}).click();
    await record('welcome → login','Welcome back');
    await page.getByRole('button',{name:/^log in$/i}).click();
    await record('empty login rejected locally','Enter a valid email and password','login-validation.png');
    await page.mouse.click(46,50);
    await record('pushed login Back preserves welcome','WELCOME TO ECOCAST');

    await page.goto(new URL('/welcome', base).href,{waitUntil:'load'});
    await page.evaluate(()=>localStorage.removeItem('flutter.ecocast.onboarding_complete'));
    await open('/', 'A world of podcasts');
    await page.getByText('Skip',{exact:true}).click();
    await record('first launch onboarding → sign in','Welcome back','onboarding-skip.png');
    await open('/', 'WELCOME TO ECOCAST');
    for (const route of ['/podcast/32','/podcast/not-a-number','/episode/0','/audiobooks/18','/post/missing','/library','/live-room/42','/live-recording/42','/admin/moderation','/does-not-exist']) {
      await open(route, 'WELCOME TO ECOCAST');
      await page.reload({waitUntil:'load'});
      await ready('WELCOME TO ECOCAST');
      report.pages.push({phase:'guarded route refresh '+route,url:page.url()});
    }

    await page.setViewportSize({width:390,height:844});
    await open('/welcome','WELCOME TO ECOCAST');
    assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1), 'Mobile page overflows horizontally');
    await page.screenshot({path:path.join(out,'welcome-mobile.png'),fullPage:false});
    await page.getByRole('button',{name:/^log in$/i}).click();
    await record('mobile welcome → login','Welcome back','login-mobile.png');
  } finally {
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify(report,null,2));
    await context.close();
    fs.rmSync(profile, {recursive:true, force:true});
  }
  assert.equal(report.runtime.filter(item => item.kind === 'pageerror').length, 0, 'Uncaught browser errors');
  console.log(`${report.pages.length} browser checkpoints passed; artifacts: ${out}`);
})().catch(e=>{console.error(e);process.exitCode=1;});
