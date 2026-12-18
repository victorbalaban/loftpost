// Loftpost Custom Service Worker (Offline App Shell + Standard Web Push)

const CACHE_NAME = 'loftpost-shell-v4';

const APP_SHELL_ASSETS = [
  './',
  './index.html',
  './manifest.json',
  './favicon.svg',
  './favicon.png',
  './vendor/h3-js.umd.js',
  './flutter_bootstrap.js',
  './icons/Icon-192.png',
  './icons/Icon-512.png',
  './icons/Icon-maskable-192.png',
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) =>
      Promise.allSettled(APP_SHELL_ASSETS.map((url) => cache.add(url))),
    ),
  );
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(
        keys
          .filter((key) => key !== CACHE_NAME)
          .map((key) => caches.delete(key)),
      ),
    ),
  );
  self.clients.claim();
});

self.addEventListener('fetch', (event) => {
  const { request } = event;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);

  // Never intercept cross-origin API calls (Supabase, OpenStreetMap tiles, Open-Meteo)
  if (url.origin !== self.location.origin) return;

  // Network-first for HTML navigation so PWA updates propagate cleanly
  if (request.mode === 'navigate') {
    event.respondWith(
      fetch(request)
        .then((response) => {
          if (response.ok) {
            const copy = response.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
          }
          return response;
        })
        .catch(() => caches.match('./index.html')),
    );
    return;
  }

  // Stale-while-revalidate for same-origin static PWA assets
  event.respondWith(
    caches.match(request).then((cached) => {
      const networkFetch = fetch(request)
        .then((response) => {
          if (response && response.ok && response.type === 'basic') {
            const copy = response.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
          }
          return response;
        })
        .catch(() => cached);

      return cached || networkFetch;
    }),
  );
});

// Standard Web Push listener (content-free notifications; server never sees plaintext)
self.addEventListener('push', (event) => {
  let title = 'Loftpost';
  let body = 'Your pigeon has landed!';
  let targetUrl = './#/messages';
  let targetRoute = '/messages';
  let tag = 'pigeon-landing';

  if (event.data) {
    try {
      const payload = event.data.json();
      if (payload.title) title = payload.title;
      if (payload.body) body = payload.body;
      if (typeof payload.url === 'string' && payload.url.startsWith('./#/')) {
        targetUrl = payload.url;
      }
      if (typeof payload.route === 'string' && payload.route.startsWith('/')) {
        targetRoute = payload.route;
      }
      if (payload.tag) tag = payload.tag;
    } catch (_) {
      const text = event.data.text();
      if (text) body = text;
    }
  }

  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then((clientsList) => {
        const hasVisibleClient = clientsList.some(
          (client) => client.visibilityState === 'visible',
        );
        if (hasVisibleClient) {
          return undefined;
        }

        return self.registration.showNotification(title, {
          body,
          icon: './icons/Icon-192.png',
          badge: './icons/Icon-192.png',
          tag,
          renotify: true,
          data: { url: targetUrl, route: targetRoute },
        });
      }),
  );
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = event.notification.data || {};
  const rawUrl = typeof data.url === 'string' ? data.url : '';
  const targetUrl = rawUrl.startsWith('./#/') ? rawUrl : './#/messages';
  const rawRoute = typeof data.route === 'string' ? data.route : '';
  const targetRoute = rawRoute.startsWith('/') ? rawRoute : '/messages';

  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then(async (clientsList) => {
        for (const client of clientsList) {
          if ('focus' in client) {
            await client.focus();
            client.postMessage({
              type: 'LOFTPOST_NAVIGATE',
              route: targetRoute,
            });
            return client;
          }
        }
        if (self.clients.openWindow) {
          return self.clients.openWindow(targetUrl);
        }
        return undefined;
      }),
  );
});
