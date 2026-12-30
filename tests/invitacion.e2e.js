// Invitación por WhatsApp: el administrador la envía con el enlace y quien lo abre crea su cuenta con el código ya puesto.
// Ejecutar: node tests/invitacion.e2e.js   (requiere Playwright). Supabase está simulado: no se toca el servidor ni se envía nada.
const {chromium}=require('playwright');const fs=require('fs'),path=require('path'),os=require('os'),http=require('http');
const ROOT=path.resolve(__dirname,'..');
const srv=http.createServer((q,r)=>{const f=path.join(ROOT,decodeURIComponent(q.url.split('?')[0]).replace(/^\/+/,'')||'index.html');if(!f.startsWith(ROOT)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.statusCode=404;return r.end()}
 r.setHeader('content-type',{'.html':'text/html','.js':'text/javascript','.css':'text/css','.png':'image/png','.jpg':'image/jpeg','.woff2':'font/woff2'}[path.extname(f)]||'application/octet-stream');r.end(fs.readFileSync(f))});
let fail=0;const ok=(c,m)=>{console.log((c?'✓ ':'✗ ')+m);if(!c)fail++};
const UID='11111111-1111-1111-1111-111111111111',COD='AB12CD34EF';
async function abrir(b,url,{sesion=false,rol='dep',aprobado=true,meta={},ancho=390,clave=false}={}){
 const ctx=await b.newContext({viewport:{width:ancho,height:844},deviceScaleFactor:2,isMobile:ancho<600,hasTouch:true,locale:'es-ES'});
 const user={id:UID,aud:'authenticated',role:'authenticated',email:'prueba@correo.es',user_metadata:{pw_ok:true,...meta},app_metadata:{}},log=[];let apr=aprobado;
 const ses={access_token:'x.y.z',refresh_token:'r',expires_at:Math.floor(Date.now()/1000)+3600*24,expires_in:3600*24,token_type:'bearer',user};
 if(sesion)await ctx.addInitScript(s=>localStorage.setItem('sb-rxsreuvovnxpoeckoacn-auth-token',JSON.stringify(s)),ses);
 await ctx.route(/fkmcyl\.com/,r=>r.abort());
 await ctx.route(/supabase\.co/,r=>{const q=r.request(),p=new URL(q.url()).pathname,m=q.method(),H={'access-control-allow-origin':'*','access-control-allow-headers':'*','access-control-allow-methods':'*'};
  if(m==='OPTIONS')return r.fulfill({status:200,headers:H});let d=null;try{d=q.postDataJSON()}catch(e){}log.push({m,p,d});
  const J=(o,s=200)=>r.fulfill({status:s,contentType:'application/json',body:JSON.stringify(o),headers:H}),one=/object/.test(q.headers()['accept']||'');
  if(p.endsWith('/signup'))return J({id:UID,email:'x@correo.es'});if(p.endsWith('/token'))return J(ses);if(p.startsWith('/auth/v1/user'))return J(user);if(p.startsWith('/auth/'))return J({});
  if(p.endsWith('/rpc/crear_invitacion'))return J(COD);
  if(p.endsWith('/rpc/canjear_invitacion')){const v=d.codigo===COD;if(v)apr=true;return J(v)}
  if(p.includes('/rpc/'))return J(null);
  if(p.endsWith('/perfiles')){const o={id:UID,rol,aprobado:apr,nombre:'Prueba',email:'prueba@correo.es',ficha:{}};return J(one?o:[o])}
  if(p.endsWith('/modalidades'))return J([{id:1,nombre:'Kickboxing'}]);
  if(p.endsWith('/socios')&&m==='POST')return J({id:9},201);
  return J(one?null:[])});
 const pg=await ctx.newPage(),errs=[];pg.on('pageerror',e=>errs.push(e.message));await pg.goto(url,{waitUntil:'domcontentloaded'});await pg.waitForTimeout(1800);
 await pg.evaluate(()=>{const x=document.querySelector('[data-biook="0"]');x&&x.click();document.getElementById('lockov')?.remove()});return {ctx,pg,log,errs}}
const wa=async pg=>new URL(await pg.getAttribute('[data-wainv]','href'));
const hoja=pg=>pg.evaluate(()=>document.getElementById('sheetBox').innerText);
(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port+'/index.html?sb=1',b=await chromium.launch();
try{
 for(const ancho of [390,1280]){
  const o=await abrir(b,base,{sesion:true,rol:'adm',ancho}),{pg}=o;await pg.locator('#tabs [data-aseg="socios"]').click();await pg.locator('#view .btn[data-aseg="alta"]').click();await pg.waitForTimeout(300);
  await pg.locator('[data-sbinv="dep"]').click();await pg.waitForSelector('[data-wainv]');const u=await wa(pg),t=u.searchParams.get('text');
  ok(u.host==='wa.me'&&u.pathname==='/'&&t.includes('https://presidentefkmcyl.github.io/aka-app/?inv='+COD),`Invitar deportista (${ancho}px): WhatsApp con el enlace y elección de contacto`);
  ok(await pg.evaluate(()=>[...document.querySelectorAll('#sheetBox *')].every(e=>{const r=e.getBoundingClientRect();return r.right<=innerWidth+1&&r.bottom<=innerHeight+1})),'La ventana cabe entera en la pantalla');
  ok(await pg.evaluate(()=>['rgb(255, 255, 255)','rgb(11, 122, 92)'].join()===(c=>[c.color,c.backgroundColor].join())(getComputedStyle(document.querySelector('[data-wainv]')))),'El botón de WhatsApp se lee bien (blanco sobre verde)');
  await pg.waitForTimeout(500);await pg.screenshot({path:path.join(os.tmpdir(),`aka_inv_${ancho}.png`)});
  await pg.evaluate(()=>{navigator.clipboard.writeText=t=>{window.copiado=t;return Promise.resolve()}});await pg.click('[data-invcopy]');
  ok(await pg.evaluate(()=>window.copiado)==='https://presidentefkmcyl.github.io/aka-app/?inv='+COD,'«Copiar enlace» copia el enlace');
  await pg.click('#sheetBox [data-close]');
  if(ancho===390){await pg.locator('[data-sbinv="ent"]').click();await pg.waitForTimeout(400);ok((await wa(pg)).searchParams.get('text').includes('entrenador/a'),'Invitar entrenador también sale por WhatsApp');await pg.click('#sheetBox [data-close]');
   await pg.evaluate(()=>document.querySelector('[data-alta="dep"]').click());await pg.fill('#al-n','Lucía');await pg.fill('#al-a','Pérez & Gil');await pg.fill('#al-mv','600 11 22 33');await pg.fill('#al-e','lucia@correo.es');await pg.fill('#al-f','1995-05-05');await pg.locator('.al-m').first().check();
   await pg.click('#altaf button.btn');await pg.waitForSelector('[data-wainv]',{timeout:5000});const v=await wa(pg),x=v.searchParams.get('text');
   ok(v.pathname==='/34600112233'&&x.includes('Lucía')&&x.includes('lucia@correo.es')&&!/simulado/.test(await hoja(pg)),'Alta con móvil: WhatsApp se abre directamente en su número')}
  ok(!o.errs.length,'Sin errores de JavaScript'+(o.errs.length?': '+o.errs.join(' | '):''));await o.ctx.close()}
 // Quien recibe la invitación
 let o=await abrir(b,base+'&inv='+COD.toLowerCase());let t=await o.pg.evaluate(()=>document.body.innerText);
 ok(t.includes(COD)&&/Crear mi cuenta/.test(t),'El enlace abre «Crear mi cuenta» con el código puesto');
 await o.pg.screenshot({path:path.join(os.tmpdir(),'aka_inv_abre.png')});
 await o.pg.fill('#af input[type=email]','x@correo.es');const pw=o.pg.locator('#af input[type=password]');await pw.nth(0).fill('Prueba12345');await pw.nth(1).fill('Prueba12345');await o.pg.click('#af button.btn');await o.pg.waitForTimeout(500);
 let s=o.log.find(l=>l.p.endsWith('/signup'));ok(s&&s.d.data&&s.d.data.inv===COD,'El código viaja con la cuenta');ok(!o.errs.length,'Sin errores al crear la cuenta');await o.ctx.close();
 const canje=l=>l.filter(x=>x.p.endsWith('/rpc/canjear_invitacion')).map(x=>x.d.codigo).join();
 o=await abrir(b,base,{sesion:true,aprobado:false,meta:{inv:COD}});ok(canje(o.log)===COD&&await o.pg.evaluate(()=>!document.getElementById('af')),'Correo confirmado en otro navegador: la invitación se aplica y entra');await o.ctx.close();
 o=await abrir(b,base+'&inv='+COD,{sesion:true});ok(canje(o.log)==='','Una cuenta ya aprobada que abre el enlace no lo gasta');await o.ctx.close();
 o=await abrir(b,base+'&inv=%3Cimg%20src%3Dx%3E');ok(await o.pg.evaluate(()=>!!document.querySelector('[data-auth="reg"]')&&!document.querySelector('img[src="x"]')),'Un enlace manipulado se ignora');await o.ctx.close();
}catch(e){ok(false,'Error en la prueba: '+e.message)}
await b.close();srv.close();console.log(fail?`\n${fail} prueba(s) fallan`:'\nTodo correcto');process.exit(fail?1:0)})();
