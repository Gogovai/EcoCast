'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { test } = require('node:test');
const root = path.join(__dirname, '..');
const bridge = fs.readFileSync(path.join(root, 'flutter/web/share_route_bootstrap.js'), 'utf8');
const worker = fs.readFileSync(path.join(root, 'flutter/web/firebase-messaging-sw.js'), 'utf8');

function loadShareRoute(url) {
  const current = new URL(url);
  const calls = [];
  const win = {
    addEventListener() {},
    location: { pathname: current.pathname, search: current.search, hash: current.hash },
    history: { state: { test: true }, replaceState: (...args) => calls.push(args) },
  };
  vm.runInNewContext(bridge, { window: win });
  return calls.length ? calls[0][2] : null;
}

function loadWorker() {
  let background;
  let click;
  let shown;
  let opened;
  const messaging = { onBackgroundMessage: fn => background = fn };
  const context = {
    URL, importScripts() {},
    firebase: { initializeApp() {}, messaging: () => messaging },
    self: {
      location: { origin: 'https://ecocast.vercel.app' },
      registration: { showNotification: (_title, options) => shown = options },
      addEventListener: (name, handler) => { if (name === 'notificationclick') click = handler; },
    },
    clients: { openWindow: url => { opened = url; return Promise.resolve(); } },
  };
  vm.runInNewContext(worker, context);
  return {
    notify(data) { background({notification: {title: 'Test'},data}); return shown.data.url; },
    click(url) { click({notification: {data:{url},close(){}},waitUntil(){}});return opened; },
  };
}

test('canonical share links restore Flutter hash navigation before startup', () => {
  for(const type of ['podcast','episode','profile','live-room','playlist','post','audiobooks']) {
    assert.equal(loadShareRoute(`https://ecocast.vercel.app/${type}/123`), `/#/${type}/123`);
  }
  assert.equal(loadShareRoute('https://ecocast.vercel.app/audiobook/5'), '/#/audiobooks/5');
  assert.equal(loadShareRoute('https://ecocast.vercel.app/episode/123?t=93'), '/#/episode/123?t=93');
});

test('existing hash, irrelevant paths and invalid identifiers are unchanged', () => {
  assert.equal(loadShareRoute('https://ecocast.vercel.app/#/home'), null);
  assert.equal(loadShareRoute('https://ecocast.vercel.app/auth/callback?code=xyz'), null);
  assert.equal(loadShareRoute('https://ecocast.vercel.app/episode/../../settings'), null);
  assert.equal(loadShareRoute('https://ecocast.vercel.app/profile/a%2Fb'), null);
});

test('push notifications open safe hash routes', () => {
  const sw = loadWorker();
  assert.equal(sw.notify({type:'live_started',room_id:'4'}), 'https://ecocast.vercel.app/#/live-room/4');
  assert.equal(sw.notify({type:'new_episode',podcast_id:'8'}), 'https://ecocast.vercel.app/#/podcast/8');
  assert.equal(sw.notify({}), 'https://ecocast.vercel.app/#/notifications');
  assert.equal(sw.click('https://ecocast.vercel.app/live-room/4'), 'https://ecocast.vercel.app/#/live-room/4');
});

test('push redirects to external destinations are rejected', () => {
  const sw=loadWorker();
  for (const url of ['https://evil.example/steal', '//evil.example/', 'javascript:alert(1)']) {
    assert.equal(sw.notify({url}), 'https://ecocast.vercel.app/#/notifications');
  }
});
