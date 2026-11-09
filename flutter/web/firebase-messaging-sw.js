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
  // Firebase also installs a click listener. Owning this event prevents a
  // second tab/focus action and keeps every destination behind our URL check.
  event.stopImmediatePropagation();
  event.notification.close();
  const data = event.notification.data || {};
  // Automatically displayed FCM notifications retain the original message
  // under FCM_MSG; data-only notifications use our plain { url } payload.
  const message = data.FCM_MSG;
  const provided = data.url || message?.fcmOptions?.link ||
      message?.notification?.click_action;
  const path = provided
      ? safeNotificationPath(provided)
      : notificationUrl(message?.data || data);
  event.waitUntil(clients.openWindow(path));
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
  if (type === 'live' || type === 'live_started' || type === 'livestarted') {
    const roomId = data.room_id || data.roomId || data.id;
    if (roomId) return `/live-room/${encodeURIComponent(roomId)}`;
  }

  if (type === 'newepisode' || type === 'new_episode' ||
      type === 'episode_comment' || type === 'episodecomment') {
    const podcastId = data.podcast_id || data.podcastId || data.id;
    if (podcastId) return `/podcast/${encodeURIComponent(podcastId)}`;
  }

  if (type === 'gift_received' || type === 'giftreceived') return '/wallet';
  if (type === 'follow') return '/profile';
  if (type === 'moderation') return '/admin/moderation';

  return '/notifications';
}

// Handle background messages.
messaging.onBackgroundMessage((payload) => {
  // FCM itself displays notification payloads in background. Displaying
  // another would double-notify Chrome users; handle data-only messages here.
  if (payload.notification) return;
  const title = payload.data?.title || 'EcoCast';
  const body = payload.data?.body || '';
  const url = notificationUrl(payload.data || {});

  return self.registration.showNotification(title, {
    body,
    icon: '/icons/Icon-192.png',
    badge: '/favicon.png',
    data: { url },
  });
});

