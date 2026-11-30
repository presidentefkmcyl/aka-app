// Service worker de la app AKA: funciona sin conexión con la última versión descargada.
// Solo guarda en caché los archivos de la propia app (página, iconos, imágenes y fuentes), nunca datos de usuarios.
const CACHE='aka-v17';
const ESTATICOS=['./','./index.html','./manifest.webmanifest','./img/icon-192.png','./img/icon-512.png','./img/shark.png','./img/aka-word.png'];
const esEstatico=u=>u.pathname.endsWith('/')||/\/(index\.html|manifest\.webmanifest)$/.test(u.pathname)||/\/(img|fonts|js)\/[^/]+\.(png|jpe?g|webp|svg|woff2|css|js)$/.test(u.pathname);
self.addEventListener('install',e=>{e.waitUntil(caches.open(CACHE).then(c=>c.addAll(ESTATICOS)).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{const r=e.request,u=new URL(r.url);
 if(r.method!=='GET'||u.origin!==location.origin||u.search||!esEstatico(u))return; // API, consultas y archivos privados: nunca a caché
 e.respondWith(fetch(r).then(res=>{const cc=res.headers.get('Cache-Control')||'';if(res.ok&&res.type==='basic'&&!/no-store|private/.test(cc)){const cp=res.clone();caches.open(CACHE).then(c=>c.put(r,cp))}return res})
  .catch(()=>caches.match(r).then(m=>m||(r.mode==='navigate'?caches.match('./index.html'):Response.error()))))});
// Al cerrar sesión la app pide borrar la caché
self.addEventListener('message',e=>{if(e.data==='logout')e.waitUntil(caches.keys().then(ks=>Promise.all(ks.map(k=>caches.delete(k)))))});
