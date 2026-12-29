// Desde cada pantalla de acceso y de alta se puede volver al inicio, y sin confirmar el correo no se entra.
// Ejecutar: node tests/volver_inicio.e2e.js   (requiere Playwright). Supabase está simulado: no se toca el servidor.
const {chromium}=require('playwright');const fs=require('fs'),path=require('path'),http=require('http');
const ROOT=path.resolve(__dirname,'..');
const srv=http.createServer((q,r)=>{const f=path.join(ROOT,decodeURIComponent(q.url.split('?')[0]).replace(/^\/+/,'')||'index.html');if(!f.startsWith(ROOT)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.statusCode=404;return r.end()}
 r.setHeader('content-type',{'.html':'text/html','.js':'text/javascript','.css':'text/css'}[path.extname(f)]||'application/octet-stream');r.end(fs.readFileSync(f))});
let fail=0;const ok=(c,m)=>{console.log((c?'✓ ':'✗ ')+m);if(!c)fail++};
const U={id:'11111111-1111-4111-8111-111111111111',aud:'authenticated',role:'authenticated',email:'nuevo@correo.es',email_confirmed_at:'2026-12-29T10:00:00Z',user_metadata:{},app_metadata:{}};
const b64=o=>Buffer.from(JSON.stringify(o)).toString('base64url'),EXP=Math.floor(Date.now()/1000)+3600;
const SES={access_token:b64({alg:'HS256',typ:'JWT'})+'.'+b64({sub:U.id,exp:EXP,role:'authenticated'})+'.x',token_type:'bearer',expires_in:3600,expires_at:EXP,refresh_token:'r',user:U};
async function abrir(b,base,{q='sb=1&alta=1',ref,sinConfirmar=false}={}){const ctx=await b.newContext({viewport:{width:390,height:844},serviceWorkers:'block'});
 await ctx.route(/fkmcyl\.com/,r=>r.abort());
 await ctx.route(/supabase\.co/,r=>{const q=r.request(),H={'access-control-allow-origin':'*','access-control-allow-headers':'*','access-control-allow-methods':'*'};if(q.method()==='OPTIONS')return r.fulfill({status:200,headers:H});
  const p=new URL(q.url()).pathname,J=(s,o)=>r.fulfill({status:s,contentType:'application/json',headers:H,body:JSON.stringify(o)});
  if(p.endsWith('/signup'))return J(200,{id:U.id,email:U.email});
  if(p.endsWith('/token')&&sinConfirmar)return J(400,{code:400,error_code:'email_not_confirmed',msg:'Email not confirmed'});
  if(p.endsWith('/token')||p.endsWith('/verify'))return J(200,SES);if(p.endsWith('/user'))return J(200,U);if(p.endsWith('/logout'))return r.fulfill({status:204,headers:H});
  const uno=/vnd\.pgrst\.object/.test(q.headers().accept||'');if(p.endsWith('/perfiles')){const o={id:U.id,email:U.email,nombre:'',rol:null,aprobado:false};return J(200,uno?o:[o])}
  return J(200,[])});
 const pg=await ctx.newPage();pg.errs=[];pg.on('pageerror',e=>pg.errs.push(e.message));await pg.goto(base+'/index.html?'+q,{waitUntil:'domcontentloaded',referer:ref});await pg.waitForSelector('#af');return {ctx,pg}}
const login=pg=>pg.waitForSelector('#af[data-next=app] #rem',{timeout:6000}).then(()=>true,()=>false);
const alta=async pg=>{await pg.fill('#af input[type=email]',U.email);const w=pg.locator('#af input[type=password]');await w.nth(0).fill('Prueba12345');await w.nth(1).fill('Prueba12345');await pg.click('#af button.btn');await pg.waitForSelector('[data-sbresend]',{timeout:6000})};
(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port,b=await chromium.launch();
try{let {ctx,pg}=await abrir(b,base);await pg.waitForSelector('text=Paso 1 de 3');
 ok(!await pg.locator('text=Volver a la web del club').count(),'Sin venir de la web no sale su enlace');
 await pg.click('text=‹ Volver al inicio');ok(await login(pg),'Solicitar alta: vuelve al inicio');
 for(const a of ['olvido','inv']){await pg.click(`[data-auth="${a}"]`);await pg.click('text=‹ Volver al inicio');ok(await login(pg),a+': vuelve al inicio')}
 await pg.click('[data-auth="reg"]');await alta(pg);ok(!await pg.locator('#bf').count(),'Tras registrarse pide confirmar el correo antes de seguir');
 await pg.click('text=‹ Volver al inicio');ok(await login(pg),'Confirmar email: vuelve al inicio');
 await pg.click('[data-auth="reg"]');await alta(pg);await pg.fill('#af input','12345678');await pg.click('#af button.btn');await pg.waitForSelector('#bf',{timeout:6000});ok(true,'Con el código se pasa a los datos');
 await pg.click('text=‹ Volver al inicio');await pg.waitForURL(u=>!/alta=1/.test(u.href),{timeout:8000});ok(/sb=1/.test(pg.url())&&await login(pg),'Tus datos: vuelve al inicio y no reabre el alta');
 ok(await pg.evaluate(()=>!Object.keys(localStorage).some(k=>/auth-token/.test(k))),'Al volver se cierra la sesión');
 ok(!pg.errs.length,'Sin errores de JavaScript '+pg.errs.join(' | '));await ctx.close();
 ({ctx,pg}=await abrir(b,base,{q:'sb=1',sinConfirmar:true}));await pg.fill('#af input[type=email]',U.email);await pg.fill('#af input[type=password]','Prueba12345');await pg.click('#af button.btn');await pg.waitForSelector('[data-sbresend]',{timeout:6000}).catch(()=>{});
 ok(await pg.locator('[data-sbresend]').count()===1&&!await pg.locator('#bf').count(),'Sin confirmar el correo no se entra');await ctx.close();
 for(const [ref,si] of [['https://www.avilakickboxing.es/',1],['https://avilakickboxing.com/',1],['https://avilakickboxing.com.malo.example/',0]]){({ctx,pg}=await abrir(b,base,{ref}));await pg.waitForSelector('text=Paso 1 de 3');const l=pg.locator('a:has-text("Volver a la web del club")');ok(await l.count()===si&&(!si||await l.getAttribute('href')===ref),(si?'Desde ':'No enlaza a ')+ref);await ctx.close()}
}catch(e){ok(false,'Error en la prueba: '+e.message)}
await b.close();srv.close();console.log(fail?`\n${fail} prueba(s) fallan`:'\nTodo correcto');process.exit(fail?1:0)})();
