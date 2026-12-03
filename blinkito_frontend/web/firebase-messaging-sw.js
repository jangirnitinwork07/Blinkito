// Firebase Cloud Messaging service worker for Blinkito Web.
// Must live at the site root (/firebase-messaging-sw.js); Flutter copies web/ into build/web.
// Keep firebase-*-compat versions in sync with https://firebase.google.com/support/release-notes/js
// Notification tap -> open (or focus) the order tracking page.
// Registered BEFORE the Firebase scripts so it runs ahead of the SDK's own click handler
// (which does nothing when no link is configured) and then stops it from running.
self.addEventListener('notificationclick', (event) => {
  const data = (event.notification && event.notification.data) || {};
  const fcmData = data.FCM_MSG ? (data.FCM_MSG.data || {}) : data;
  const orderId = fcmData.order_id;
  if (!orderId) return; // let the Firebase SDK handle anything else
  event.stopImmediatePropagation();
  event.notification.close();
  const url = new URL(`/order/${orderId}`, self.location.origin).href;
  event.waitUntil((async () => {
    const clientList = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const client of clientList) {
      if (client.url.startsWith(self.location.origin) && 'focus' in client) {
        await client.focus();
        if ('navigate' in client) return client.navigate(url);
        return;
      }
    }
    return clients.openWindow(url);
  })());
});

importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

// Same values as DefaultFirebaseOptions.web in lib/firebase_options.dart.
// (These are public client identifiers, not secrets.)
firebase.initializeApp({
  apiKey: 'AIzaSyBnWnQaUHb9lo4DsXHH8ZsHZpBmJCXxOSQ',
  appId: '1:502894198163:web:09ad9c8587050c1c4b7c66',
  messagingSenderId: '502894198163',
  projectId: 'blinkito-app-2026',
  authDomain: 'blinkito-app-2026.firebaseapp.com',
  storageBucket: 'blinkito-app-2026.firebasestorage.app',
});

const messaging = firebase.messaging();

// Background messages (tab closed / not focused).
// Messages with a `notification` block are shown automatically by the Firebase SDK,
// so we only draw one ourselves for data-only messages (avoids duplicate notifications).
messaging.onBackgroundMessage((payload) => {
  if (payload.notification) return;
  const data = payload.data || {};
  const title = data.title || 'Blinkito';
  return self.registration.showNotification(title, {
    body: data.body || '',
    icon: '/icons/Icon-192.png',
    badge: '/icons/Icon-maskable-192.png',
    tag: data.order_id ? `order_${data.order_id}` : undefined,
    data,
  });
});
