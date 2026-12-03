// Service worker de la app AKA: funciona sin conexión con la última versión descargada.
// Solo guarda en caché los archivos de la propia app (página, iconos, imágenes y fuentes), nunca datos de usuarios.
const CACHE='aka-v47';
const ESTATICOS=['./','./index.html','./manifest.webmanifest','./img/icon-192.png','./img/icon-512.png','./img/shark.png','./img/aka-word.png'];
const esEstatico=u=>u.pathname.endsWith('/')||/\/(index\.html|manifest\.webmanifest)$/.test(u.pathname)||/\/(img|fonts|js)\/[^/]+\.(png|jpe?g|webp|svg|woff2|css|js)$/.test(u.pathname);
self.addEventListener('install',e=>{e.waitUntil(caches.open(CACHE).then(c=>c.addAll(ESTATICOS)).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{const r=e.request,u=new URL(r.url);
 if(r.method!=='GET'||u.origin!==location.origin||u.search||!esEstatico(u))return; // API, consultas y archivos privados: nunca a caché
 const pg=r.mode==='navigate'||/\/(index\.html)?$/.test(u.pathname)||u.pathname.endsWith('sw.js');
 const red=(pg?fetch(u.href,{cache:'no-cache',credentials:'same-origin'}):fetch(r)).then(res=>{const cc=res.headers.get('Cache-Control')||'';if(res.ok&&res.type==='basic'&&!/no-store|private/.test(cc)){const cp=res.clone();caches.open(CACHE).then(c=>c.put(r,cp))}return res});
 // La página siempre se pide a la red (así llegan las versiones nuevas). Imágenes, fuentes y librerías salen al momento de la caché y se renuevan por detrás.
 if(pg)return e.respondWith(red.catch(()=>caches.match(r).then(m=>m||caches.match('./index.html'))));
 e.respondWith(caches.match(r).then(m=>{if(m){e.waitUntil(red.catch(()=>{}));return m}return red.catch(()=>Response.error())}))});
// Al cerrar sesión la app pide borrar la caché
self.addEventListener('message',e=>{if(e.data==='logout')e.waitUntil(caches.keys().then(ks=>Promise.all(ks.map(k=>caches.delete(k)))))});
// Avisos del club: notificación en el móvil con el logo AKA (los manda la función «push» de Supabase)
self.addEventListener('push',e=>{let d={};try{d=e.data?e.data.json():{}}catch(x){d={t:'Club AKA',b:e.data?e.data.text():''}}
 const t=d.t||'Avisos del club AKA',o={body:d.b||'',icon:'img/icon-192.png',badge:'img/badge.png',tag:'aka-'+(d.id||Date.now()),renotify:true,lang:'es',data:{url:'./?avisos=1'},vibrate:d.tipo==='clase'?[200,100,200]:[120]};
 e.waitUntil(Promise.all([self.registration.showNotification(t,o),self.clients.matchAll({type:'window'}).then(cs=>cs.forEach(c=>c.postMessage({aviso:1})))]))});
self.addEventListener('notificationclick',e=>{e.notification.close();const url=new URL((e.notification.data&&e.notification.data.url)||'./',self.registration.scope).href;
 e.waitUntil(self.clients.matchAll({type:'window',includeUncontrolled:true}).then(cs=>{const c=cs.find(x=>x.url.startsWith(self.registration.scope));if(c){c.postMessage({aviso:1,abrir:1});return c.focus()}return self.clients.openWindow(url)}))});
