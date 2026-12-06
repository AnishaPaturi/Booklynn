/* Booklynn Firebase Cloud Messaging Service Worker for Web Push Notifications.
 * Populate firebaseConfig below (or replace with your Firebase project's web snippet)
 * when deploying Web push notifications.
 */
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

if (self.booklynnFirebaseConfig && self.booklynnFirebaseConfig.projectId) {
  firebase.initializeApp(self.booklynnFirebaseConfig);
  const messaging = firebase.messaging();
  messaging.onBackgroundMessage((payload) => {
    const title = payload?.notification?.title || payload?.data?.title || 'Booklynn';
    const body = payload?.notification?.body || payload?.data?.body || '';
    const actionRoute = payload?.data?.actionRoute || '/notifications';
    self.registration.showNotification(title, {
      body,
      icon: '/icons/Icon-192.png',
      data: { actionRoute },
    });
  });
}

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const route = event.notification?.data?.actionRoute || '/notifications';
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((windowClients) => {
      for (const client of windowClients) {
        if ('focus' in client) {
          client.focus();
          client.navigate?.(route);
          return;
        }
      }
      if (clients.openWindow) {
        return clients.openWindow(route);
      }
    })
  );
});
