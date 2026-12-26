import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { readFileSync } from 'node:fs';

const source = readFileSync(new URL('../flutter/web/home_shortcut.js', import.meta.url), 'utf8');
function phone(mode = 'browser', ready = false) {
  let downloaded;
  const events = {};
  const addEventListener = (name, fn) => events[name] = fn;
  const storage = new Map([['ecocast.homeShortcutReminder', String(Date.now() + 60000)]]);
  const buttons = [{setAttribute() {}}, {}, {}];
  let panel, timer;
  const document = {
    visibilityState: 'visible', addEventListener, documentElement: {dataset: {}},
    head: {append() {}}, body: {append(node) {panel = node;}},
    createElement: () => ({
      click() { downloaded = this.href; }, setAttribute() {}, querySelectorAll: () => buttons,
      querySelector: () => ({hidden: true, querySelector: () => ({})}),
      remove() { if (this === panel) panel = undefined; },
    }),
  };
  vm.runInNewContext(source, {
    fetch: async () => ({ok:ready, headers: {get:k => k==='Content-Length' ? '42000000' : 'application/vnd.android.package-archive'}}),
    navigator: {userAgent: 'Android'}, matchMedia: q => ({matches: q.includes(mode)}),
    localStorage: {setItem: (k,v) => storage.set(k,v), getItem: k => storage.get(k), removeItem: k => storage.delete(k)},
    document, window: {addEventListener, setTimeout(fn) {timer = fn;}, clearTimeout() {}},
  });
  return {events, buttons, downloaded:()=>downloaded, visible: () => Boolean(panel), timeout: () => timer()};
}

test('Android enters Discover, navigates away and returns without losing the install offer', () => {
  const p = phone();
  assert.equal(p.visible(), false);
  p.events['ecocast-show-shortcut']();
  assert.ok(p.visible());
  p.events['ecocast-hide-shortcut']();
  assert.equal(p.visible(), false);
  p.events['ecocast-show-shortcut']();
  assert.ok(p.visible());
  p.timeout();
  p.events['ecocast-show-shortcut']();
  assert.equal(p.visible(), false);
});

test('a late Chrome install offer is actionable after the initial timeout', async () => {
  const p = phone();
  p.events['ecocast-show-shortcut']();
  p.timeout();
  let prompts = 0;
  p.events.beforeinstallprompt({preventDefault() {}, async prompt() {prompts++; return {outcome:'accepted'};}});
  assert.ok(p.visible());
  await p.buttons[0].onclick();
  assert.equal(prompts, 1);
  assert.equal(p.visible(), false);
  p.events['ecocast-hide-shortcut']();
  p.events['ecocast-show-shortcut']();
  assert.equal(p.visible(), false);
});

test('installed Android windows do not offer installation', () => {
  for (const mode of ['minimal-ui','standalone']) {
    assert.equal(phone(mode).events['ecocast-show-shortcut'], undefined);
  }
});

test('a signed release is downloaded from the fixed first-party path only on a tap', async () => {
  const p = phone('browser', true);
  p.events['ecocast-show-shortcut']();
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(p.downloaded(), undefined);
  await p.buttons[0].onclick();
  assert.equal(p.downloaded(), '/downloads/EcoCast.apk');
  assert.equal(p.visible(), false);
});
