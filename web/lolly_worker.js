const scope = self.registration.scope;
const cacheName = 'lolly-offline-v1:' + scope;
const home = new URL('index.html', scope).href;

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(cacheName).then((cache) => cache.add(home))
    .then(() => self.skipWaiting()));
});

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET' || !request.url.startsWith(scope)) return;
  const url = new URL(request.url);
  const appResource = /\.(?:js|wasm|mjs|bin|json|ttf|otf|woff2?|frag|txt|png)$/.test(url.pathname);
  if (request.mode !== 'navigate' && !appResource) return;
  event.respondWith((async () => {
    const cache = await caches.open(cacheName);
    try {
      const response = await fetch(request);
      if (response.ok && response.type === 'basic') {
        const key = request.mode === 'navigate' ? home : request;
        try { await cache.put(key, response.clone()); } catch (_) { /* Storage may be full. */ }
      }
      return response;
    } catch (error) {
      const fallback = await cache.match(request.mode === 'navigate' ? home : request);
      return fallback ?? Response.error();
    }
  })());
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil((async () => {
    const tabs = await self.clients.matchAll({type: 'window', includeUncontrolled: true});
    const tab = tabs.find((client) => client.url.startsWith(scope));
    if (tab) await tab.focus();
    else await self.clients.openWindow(scope);
  })());
});
