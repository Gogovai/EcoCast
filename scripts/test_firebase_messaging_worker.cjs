const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const source = fs.readFileSync(
  path.join(__dirname, '../flutter/web/firebase-messaging-sw.js'), 'utf8',
);

function worker({ display = Promise.resolve() } = {}) {
  const listeners = new Map();
  const opened = [];
  const displayed = [];
  let background;
  let firebaseClicks = 0;
  const self = {
    location: { origin: 'https://ecocast.example' },
    addEventListener(type, handler) {
      const handlers = listeners.get(type) || [];
      handlers.push(handler);
      listeners.set(type, handlers);
    },
    registration: {
      showNotification(title, options) {
        displayed.push({ title, options });
        return display;
      },
    },
  };
  vm.runInNewContext(source, {
    self,
    URL,
    clients: { openWindow: async (url) => { opened.push(url); } },
    importScripts() {},
    firebase: {
      initializeApp() {},
      messaging() {
        // Firebase installs its own notificationclick listener when its
        // messaging service is instantiated. Dispatch in registration order.
        self.addEventListener('notificationclick', () => { firebaseClicks++; });
        return { onBackgroundMessage(handler) { background = handler; } };
      },
    },
  });
  return {
    opened,
    displayed,
    get firebaseClicks() { return firebaseClicks; },
    background(payload) { return background(payload); },
    async click(data) {
      let stopped = false;
      let closed = false;
      const pending = [];
      const event = {
        notification: { data, close() { closed = true; } },
        stopImmediatePropagation() { stopped = true; },
        waitUntil(promise) { pending.push(promise); },
      };
      for (const handler of listeners.get('notificationclick')) {
        handler(event);
        if (stopped) break;
      }
      await Promise.all(pending);
      assert.equal(closed, true);
    },
  };
}

test('FCM auto-displayed notification routes original live data once', async () => {
  const sw = worker();
  await sw.click({ FCM_MSG: { data: { type: 'live_started', room_id: '42' } } });
  assert.deepEqual(sw.opened, ['/live-room/42']);
  assert.equal(sw.firebaseClicks, 0);
});

test('FCM auto-displayed episode notifications retain their destination', async () => {
  for (const type of ['new_episode', 'newepisode', 'episode_comment']) {
    const sw = worker();
    await sw.click({ FCM_MSG: { data: { type, podcastId: '17' } } });
    assert.deepEqual(sw.opened, ['/podcast/17']);
  }
});

test('data-only notification holds the worker alive until display completes', async () => {
  let finishDisplay;
  const display = new Promise((resolve) => { finishDisplay = resolve; });
  const sw = worker({ display });
  const pending = sw.background({
    data: { title: 'Live now', body: 'Join the room', type: 'live', room_id: '8' },
  });
  assert.equal(pending, display);
  assert.equal(sw.displayed.length, 1);
  assert.equal(sw.displayed[0].title, 'Live now');
  assert.equal(sw.displayed[0].options.body, 'Join the room');
  await sw.click(sw.displayed[0].options.data);
  assert.deepEqual(sw.opened, ['/live-room/8']);
  finishDisplay();
  await pending;
});

test('notification payloads are displayed only by FCM', () => {
  const sw = worker();
  sw.background({ notification: { title: 'Already displayed' }, data: {} });
  assert.equal(sw.displayed.length, 0);
});

test('click destinations stay on this origin, including FCM links', async () => {
  const destinations = [
    'https://other.example/podcast/3',
    '//other.example/live-room/2',
    'http://ecocast.example/podcast/3',
    'javascript:alert(1)',
    'https://ecocast.example:8443/podcast/3',
  ];
  for (const url of destinations) {
    const sw = worker();
    await sw.click({ FCM_MSG: { fcmOptions: { link: url } } });
    assert.deepEqual(sw.opened, ['/notifications'], url);
    assert.equal(sw.firebaseClicks, 0);
  }
});

test('local links preserve playback position without carrying a fragment', async () => {
  const sw = worker();
  await sw.click({ url: 'https://ecocast.example/episode/9?t=93#ignored' });
  assert.deepEqual(sw.opened, ['/episode/9?t=93']);
});

test('older FCM click_action links receive the same URL validation', async () => {
  const sw = worker();
  await sw.click({ FCM_MSG: { notification: { click_action: '/podcast/21' } } });
  assert.deepEqual(sw.opened, ['/podcast/21']);
});

test('notification categories and missing data have safe destinations', async () => {
  const cases = [
    [{ type: 'livestarted', id: '11' }, '/live-room/11'],
    [{ type: 'giftreceived' }, '/wallet'],
    [{ type: 'follow' }, '/profile'],
    [{ type: 'moderation' }, '/admin/moderation'],
    [{ type: 'new_episode' }, '/notifications'],
    [undefined, '/notifications'],
  ];
  for (const [data, expected] of cases) {
    const sw = worker();
    await sw.click(data);
    assert.deepEqual(sw.opened, [expected]);
  }
});
