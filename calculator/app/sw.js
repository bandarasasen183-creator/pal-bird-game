/* Offline cache. Bump CACHE when any asset changes. */
var CACHE = 'fx8200-v1';

var ASSETS = [
  './',
  './index.html',
  './css/style.css',
  './manifest.webmanifest',
  './icon.svg',
  './js/exact.js',
  './js/scalar.js',
  './js/expr.js',
  './js/parser.js',
  './js/evaluate.js',
  './js/format.js',
  './js/render.js',
  './js/ui.js',
  './js/apps.js',
  './js/menus.js',
  './js/keypad.js',
  './js/main.js'
];

self.addEventListener('install', function (e) {
  e.waitUntil(caches.open(CACHE).then(function (c) { return c.addAll(ASSETS); })
    .then(function () { return self.skipWaiting(); }));
});

self.addEventListener('activate', function (e) {
  e.waitUntil(caches.keys().then(function (keys) {
    return Promise.all(keys.filter(function (k) { return k !== CACHE; })
      .map(function (k) { return caches.delete(k); }));
  }).then(function () { return self.clients.claim(); }));
});

self.addEventListener('fetch', function (e) {
  if (e.request.method !== 'GET') return;
  e.respondWith(
    caches.match(e.request).then(function (hit) {
      return hit || fetch(e.request).then(function (res) {
        var copy = res.clone();
        caches.open(CACHE).then(function (c) { c.put(e.request, copy); }).catch(function () { });
        return res;
      }).catch(function () { return caches.match('./index.html'); });
    })
  );
});
