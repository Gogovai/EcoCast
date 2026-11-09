// Firebase Cloud Messaging service worker for EcoCast web push notifications.
// See: https://firebase.google.com/docs/cloud-messaging/js/receive

// Register the click listener BEFORE Firebase imports so it is not replaced.
function safeNotificationPath(candidate) {
  try {
    const url = new URL(String(candidate || '/notifications'), self.location.origin);
    if (url.origin !== self.location.origin || !url.pathname.startsWith('/')) {
      return '/notifications';
    }
    return url.pathname + url.search;
  } catch (_) {
    return '/notifications';
  }
}

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const provided = event.notification.data?.url ||
      event.notification.data?.FCM_MSG?.fcmOptions?.link;
  event.waitUntil(clients.openWindow(safeNotificationPath(provided)));
});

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

// Keep notification destinations aligned with the Flutter router.
function notificationUrl(data = {}) {
  if (data.url) return safeNotificationPath(data.url);

  const type = String(data.type || '').toLowerCase();
  if (type === 'live' || type === 'live_started') {
    const roomId = data.room_id || data.roomId;
    if (roomId) return `/live-room/${encodeURIComponent(roomId)}`;
  }

  if (type === 'newepisode' || type === 'new_episode') {
    const podcastId = data.podcast_id || data.podcastId;
    if (podcastId) return `/podcast/${encodeURIComponent(podcastId)}`;
  }

  return '/notifications';
}

// Handle background messages.
messaging.onBackgroundMessage((payload) => {
  // FCM itself displays notification payloads in background. Displaying
  // another would double-notify Chrome users; handle data-only messages here.
  if (payload.notification) return;
  const title = payload.data?.title || 'EcoCast';
  const body = payload.notification?.body || '';
  const url = notificationUrl(payload.data || {});

  self.registration.showNotification(title, {
    body,
    icon: '/icons/Icon-192.png',
    badge: '/favicon.png',
    data: { url },
  });
});

