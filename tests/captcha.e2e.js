// Protección contra robots: con la clave puesta, cada petición de acceso lleva un permiso nuevo; sin clave, nada cambia.
// Ejecutar: node tests/captcha.e2e.js   (requiere Playwright). Cloudflare y Supabase están simulados: no se toca el servidor.
const {chromium}=require('playwright');const fs=require('fs'),path=require('path'),http=require('http');
const ROOT=path.resolve(__dirname,'..');let CLAVE='clave-de-prueba';
const srv=http.createServer((q,r)=>{const f=path.join(ROOT,decodeURIComponent(q.url.split('?')[0]).replace(/^\/+/,'')||'index.html');if(!f.startsWith(ROOT)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.statusCode=404;return r.end()}
 r.setHeader('content-type',{'.html':'text/html','.js':'text/javascript','.css':'text/css'}[path.extname(f)]||'application/octet-stream');let b=fs.readFileSync(f);if(f.endsWith('index.html'))b=b.toString().replace(/const CAPKEY='[^']*'/,"const CAPKEY='"+CLAVE+"'");r.end(b)});
let fail=0;const ok=(c,m)=>{console.log((c?'✓ ':'✗ ')+m);if(!c)fail++};
async function abrir(b,base,{rechaza=false,bloqueado=false}={}){const ctx=await b.newContext(),log=[];let cf=0;
 await ctx.route(/challenges\.cloudflare\.com/,r=>{cf++;return bloqueado?r.abort():r.fulfill({contentType:'text/javascript',body:"window.turnstile={n:0,render(d,o){const i=++this.n;setTimeout(()=>o.callback('permiso-'+i),20);return i},remove(){}}"})});
 await ctx.route(/fkmcyl\.com/,r=>r.abort());
 await ctx.route(/supabase\.co/,r=>{const q=r.request(),H={'access-control-allow-origin':'*','access-control-allow-headers':'*','access-control-allow-methods':'*'};if(q.method()==='OPTIONS')return r.fulfill({status:200,headers:H});
  const p=new URL(q.url()).pathname,d=q.postDataJSON()||{};if(p.startsWith('/auth/'))log.push({p,t:(d.gotrue_meta_security||{}).captcha_token});
  const J=(s,o)=>r.fulfill({status:s,contentType:'application/json',headers:H,body:JSON.stringify(o)});
  if(rechaza)return J(400,{code:400,error_code:'captcha_failed',msg:'captcha protection: request disallowed (no captcha_token found)'});
  if(p.endsWith('/token'))return J(400,{code:400,error_code:'invalid_credentials',msg:'Invalid login credentials'});return J(200,{id:'1',email:'a@correo.es'})});
 const pg=await ctx.newPage();await pg.goto(base+'/index.html?sb=1',{waitUntil:'domcontentloaded'});await pg.waitForSelector('#af');
 const toast=()=>pg.evaluate(()=>document.getElementById('toast').textContent);
 const espera=async n=>{for(let i=0;i<60&&log.length<n;i++)await pg.waitForTimeout(50);await pg.waitForTimeout(100)};
 return {ctx,pg,log,toast,espera,cf:()=>cf}}
const entrar=async pg=>{await pg.fill('#af input[type=email]','a@correo.es');await pg.fill('#af input[type=password]','Prueba12345');await pg.click('#af button.btn')};
(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port,b=await chromium.launch();
try{let o=await abrir(b,base);
 await entrar(o.pg);await o.espera(1);ok(o.log[0]&&/token$/.test(o.log[0].p)&&o.log[0].t==='permiso-1','Entrar lleva permiso');ok(/incorrectos/.test(await o.toast()),'Contraseña mala: mismo aviso de siempre');
 await o.pg.click('[data-auth="olvido"]');await o.pg.fill('#af input[type=email]','a@correo.es');await o.pg.click('#af button.btn');await o.espera(2);ok(o.log[1]&&/recover$/.test(o.log[1].p)&&o.log[1].t==='permiso-2','Recuperar contraseña lleva permiso');
 await o.pg.evaluate(()=>{const e=document.querySelector('[data-auth="reg"]');e&&e.click()});await o.pg.waitForTimeout(100);
 const pw=o.pg.locator('#af input[type=password]');await o.pg.fill('#af input[type=email]','nuevo@correo.es');await pw.nth(0).fill('Prueba12345');await pw.nth(1).fill('Prueba12345');for(const c of await o.pg.locator('#af input[type=checkbox]').all())await c.check();await o.pg.click('#af button.btn');await o.espera(3);
 ok(o.log[2]&&/signup$/.test(o.log[2].p)&&o.log[2].t==='permiso-3','Solicitar alta lleva permiso');
 await o.pg.click('[data-sbresend]');await o.espera(4);ok(o.log[3]&&/resend$/.test(o.log[3].p)&&o.log[3].t==='permiso-4','Reenviar email lleva permiso');
 ok(await o.pg.evaluate(()=>!document.getElementById('captcha')),'La comprobación se retira de la pantalla al terminar');await o.ctx.close();
 o=await abrir(b,base,{rechaza:true,bloqueado:true});await entrar(o.pg);await o.espera(1);ok(/robot/.test(await o.toast()),'Si el servidor rechaza a un robot, el aviso lo explica');
 ok(await o.pg.evaluate(()=>!JSON.parse(localStorage.getItem('aka_lk')||'{"n":0}').n),'Ese rechazo no cuenta como contraseña fallada');await o.ctx.close();
 CLAVE='';o=await abrir(b,base);await entrar(o.pg);await o.espera(1);ok(o.log.length===1&&o.log[0].t===undefined&&o.cf()===0,'Sin clave: la app funciona como antes y no llama a Cloudflare');await o.ctx.close();
}catch(e){ok(false,'Error en la prueba: '+e.message)}
await b.close();srv.close();console.log(fail?`\n${fail} prueba(s) fallan`:'\nTodo correcto');process.exit(fail?1:0)})();
