// Cache only a generic offline fallback; never cache authenticated pages or API calls.
const CACHE='ambassador-hub-offline-v1';
const OFFLINE=new URL('offline.html',self.registration.scope).href;
self.addEventListener('install',event=>event.waitUntil(caches.open(CACHE).then(c=>c.add(OFFLINE))));
self.addEventListener('activate',event=>event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('ambassador-hub-offline-')&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',event=>{if(event.request.mode!=='navigate'||!event.request.url.startsWith(self.registration.scope))return;event.respondWith(fetch(event.request).catch(()=>caches.match(OFFLINE).then(r=>r||new Response('Offline. Reconnect to continue.',{headers:{'Content-Type':'text/plain'}}))));});
