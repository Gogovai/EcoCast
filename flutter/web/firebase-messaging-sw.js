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

// Handle background messages.
messaging.onBackgroundMessage((payload) => {
  const title = payload.notification?.title || 'EcoCast';
  const body = payload.notification?.body || '';
  const url = payload.data?.url || '/live';

  self.registration.showNotification(title, {
    body,
    icon: '/icons/Icon-192.png',
    badge: '/favicon.png',
    data: { url },
  });
});

// Open the app when a notification is clicked.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const url = event.notification.data?.url || '/';
  event.waitUntil(clients.openWindow(url));
});
