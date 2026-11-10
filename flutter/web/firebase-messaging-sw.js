// Firebase Cloud Messaging service worker for EcoCast web push notifications.
// See: https://firebase.google.com/docs/cloud-messaging/js/receive

importScripts('https://www.gstatic.com/firebasejs/10.12.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.12.0/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyCQ014ZUWsZmTRlT-RSNUNXqzUabjiRCN4',
  authDomain: 'proj-2d6d7.firebaseapp.com',
  projectId: 'proj-2d6d7',
  storageBucket: 'proj-2d6d7.firebasestorage.app',
  messagingSenderId: '570651933059',
  appId: '1:570651933059:web:4b4abbf582582710239eb6',
  measurementId: 'G-L5TV13T36M',
});

const messaging = firebase.messaging();

// Flutter Web currently uses hash routing (#/route). A normal pathname
// silently opens the app shell instead of the requested notification screen.
// Never navigate to a URL supplied by a remote push outside this origin.
function safeAppUrl(destination) {
  const fallback = new URL('/#/notifications', self.location.origin).href;
  if (typeof destination !== 'string' || !destination.trim()) return fallback;

  try {
    const target = new URL(destination, self.location.origin);
    if (target.origin !== self.location.origin ||
        !['http:', 'https:'].includes(target.protocol)) {
      return fallback;
    }

    // Ignore any supplied query on the hosting pathname: the Flutter route
    // belongs in the hash, not in the Vercel rewrite path.
    const route = target.hash.startsWith('#/')
        ? target.hash.slice(1)
        : target.pathname + target.search;
    if (!route.startsWith('/') || route.startsWith('//') ||
        route.includes('\\')) {
      return fallback;
    }
    return new URL('/#' + route, self.location.origin).href;
  } catch (_) {
    return fallback;
  }
}

// Keep notification destinations aligned with the Flutter router.
function notificationUrl(data = {}) {
  if (data.url) return safeAppUrl(data.url);

  const type = String(data.type || '').toLowerCase();
  if (type === 'live' || type === 'live_started') {
    const roomId = data.room_id || data.roomId;
    if (roomId) return safeAppUrl('/live-room/' + encodeURIComponent(roomId));
  }

  if (type === 'newepisode' || type === 'new_episode') {
    const podcastId = data.podcast_id || data.podcastId;
    if (podcastId) return safeAppUrl('/podcast/' + encodeURIComponent(podcastId));
  }

  return safeAppUrl('/notifications');
}

messaging.onBackgroundMessage((payload) => {
  const title = payload.notification?.title || 'EcoCast';
  const body = payload.notification?.body || '';
  const url = notificationUrl(payload.data || {});

  self.registration.showNotification(title, {
    body,
    icon: '/icons/Icon-192.png',
    badge: '/favicon.png',
    data: { url },
  });
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  // Validate again in case a notification was created by an older SW.
  const url = safeAppUrl(event.notification.data?.url);
  event.waitUntil(clients.openWindow(url));
});
