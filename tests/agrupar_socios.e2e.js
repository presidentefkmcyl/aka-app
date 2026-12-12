// Prueba: en Socios › Buscar deportistas, con «Todas las clases» la lista sale agrupada por clase
// (secciones plegables con contador) y la búsqueda, el filtro por clase y el de familias siguen funcionando.
// Ejecutar: node tests/agrupar_socios.e2e.js   (requiere Playwright: npm i -D playwright)
const {chromium}=require('playwright');const fs=require('fs'),path=require('path'),http=require('http');
const ROOT=path.resolve(__dirname,'..');
const srv=http.createServer((q,r)=>{const f=path.join(ROOT,decodeURIComponent(q.url.split('?')[0]).replace(/^\/+/,'')||'index.html');if(!f.startsWith(ROOT)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.statusCode=404;return r.end()}
 const t={'.html':'text/html','.js':'text/javascript','.css':'text/css','.png':'image/png','.jpg':'image/jpeg','.woff2':'font/woff2','.webmanifest':'application/manifest+json'}[path.extname(f)]||'application/octet-stream';r.setHeader('content-type',t);r.end(fs.readFileSync(f))});
let fail=0;const ok=(c,m)=>{console.log((c?'✓ ':'✗ ')+m);if(!c)fail++};
const UID='11111111-1111-1111-1111-111111111111';
const SOC=[[5,'Ana','Pérez','11111111H'],[6,'Bruno','Gil','22222222J'],[7,'Carla','Ruiz','33333333P'],[8,'David','Sanz','44444444A'],[9,'Elena','Mora','55555555K']];
const SM=[{socio_id:5,modalidad_id:1,principal:true},{socio_id:6,modalidad_id:1,principal:true},{socio_id:6,modalidad_id:2,principal:false},{socio_id:7,modalidad_id:2,principal:true},{socio_id:8,modalidad_id:3,principal:true},{socio_id:9,modalidad_id:1,principal:true}];
const NOW=new Date('2027-01-13T10:00:00+01:00'); // miércoles, 10:00 en Ávila

async function abrir(b,base,rol){
 const ctx=await b.newContext({viewport:{width:390,height:844},isMobile:true,hasTouch:true,timezoneId:'Europe/Madrid',locale:'es-ES'});
 const user={id:UID,aud:'authenticated',role:'authenticated',email:'prueba@correo.es',user_metadata:{pw_ok:true},app_metadata:{}};
 const exp=Math.floor(NOW/1000)+3600*24*365;
 await ctx.addInitScript(([u,e])=>{localStorage.setItem('sb-rxsreuvovnxpoeckoacn-auth-token',JSON.stringify({access_token:'x.y.z',refresh_token:'r',expires_at:e,expires_in:3600,token_type:'bearer',user:u}))},[user,exp]);
 const log=[];
 await ctx.route(/fkmcyl\.com/,r=>r.abort());
 await ctx.route(/supabase\.co/,async r=>{const q=r.request(),u=new URL(q.url()),p=u.pathname,m=q.method();log.push(m+' '+p+(q.postData()?' '+q.postData().slice(0,200):''));
  const H={'access-control-allow-origin':'*','access-control-allow-headers':'*','access-control-allow-methods':'*'};
  const J=(o,s=200)=>r.fulfill({status:s,contentType:'application/json',body:JSON.stringify(o),headers:H});
  if(m==='OPTIONS')return r.fulfill({status:200,headers:H});
  if(p.startsWith('/auth/v1/user'))return J(user);
  if(p.startsWith('/auth/v1/'))return J({});
  if(p.startsWith('/storage/v1/object/fotos')||p.includes('/sign/'))return J([]);
  if(p.startsWith('/storage/v1/object/documentos'))return m==='POST'?J({Key:'documentos/x',Id:'1'}):r.fulfill({status:200,contentType:'application/pdf',body:'%PDF-1.4',headers:H});
  const one=/object/.test(q.headers()['accept']||'');
  if(p.endsWith('/perfiles')){const o={id:UID,rol,aprobado:true,nombre:'Prueba Real',email:'prueba@correo.es',foto_path:null,ficha:{n:'Prueba',dni:'1'}};return J(one?o:[o])}
  if(p.endsWith('/modalidades'))return J([{id:1,nombre:'Kickboxing'},{id:2,nombre:'Boxeo'},{id:3,nombre:'Selfdefense'}]);
  if(p.endsWith('/socios'))return J(SOC.map(([id,nombre,apellidos,dni])=>({id,user_id:null,nombre,apellidos,dni,domicilio:'',movil:'',email:'',baja:false,menor:false,sexo:'M',nacimiento:'1990-01-01',datos:{},pago_desde:'2026-12-01'})));
  if(p.endsWith('/socio_modalidad'))return J(SM);
  if(p.endsWith('/entrenador_modalidad'))return J(rol==='ent'?[{entrenador_id:UID,modalidad_id:1}]:[]);
  if(p.endsWith('/pagos'))return m==='GET'?J([{id:1,socio_id:5,mes:'2026-12-01',importe:35,metodo:'efectivo',marcado_por:UID},{id:2,socio_id:5,mes:'2027-01-01',importe:35,metodo:'efectivo',marcado_por:UID}]):J([]);
  if(p.endsWith('/clases'))return J([{id:1,dia:2,pos:0,hora_ini:'20:30',hora_fin:'21:30',nombre:'Kickboxing',color:'#ff3b3b',plazas:1,etiqueta:'',modalidades:[1],especial:false,borrada:false},{id:2,dia:2,pos:1,hora_ini:'11:30',hora_fin:'12:30',nombre:'Kickboxing mañana',color:'#33c9ff',plazas:20,etiqueta:'',modalidades:[1],especial:false,borrada:false}]);
  if(p.endsWith('/reservas'))return m==='GET'?J([{clase_id:2,fecha:'2027-01-13',socio_id:5}]):J([]);
  if(p.endsWith('/rpc/ocupacion'))return J([{clase_id:1,fecha:'2027-01-13',n:1},{clase_id:2,fecha:'2027-01-13',n:1}]);
  if(p.endsWith('/rpc/espera_info'))return J([]);
  if(p.includes('/rpc/'))return J(null);
  return J(one?null:[]);
 });
 const pg=await ctx.newPage();await pg.clock.install({time:NOW});const errs=[];pg.on('pageerror',e=>errs.push(e.message));
 await pg.goto(base+'/index.html?sb=1',{waitUntil:'domcontentloaded'});await pg.waitForTimeout(2500);
 await pg.evaluate(()=>{const b=document.querySelector('[data-biook="0"]');b&&b.click()});
 return {ctx,pg,log,errs};
}
const txt=pg=>pg.evaluate(()=>document.getElementById('view').innerText);
const clk=(pg,sel)=>pg.evaluate(s=>{const e=document.querySelector(s);if(e)e.click();return !!e},sel);


const grupos=pg=>pg.evaluate(()=>[...document.querySelectorAll('#view details[data-ag]')].map(d=>({k:d.dataset.ag,t:d.querySelector('summary').innerText.replace(/\s+/g,' ').trim(),open:d.open,n:d.querySelectorAll('[data-socio]').length})));
(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port;const b=await chromium.launch();
try{
 const {ctx,pg,errs}=await abrir(b,base,'adm');
 await clk(pg,'#view [data-aseg="socios"]');await pg.waitForTimeout(400);
 let G=await grupos(pg);
 ok(G.length===3,'Con «Todas las clases» hay una sección por clase ('+G.map(g=>g.t).join(' | ')+')');
 ok(G.every(g=>!g.open),'Las secciones salen cerradas');
 const kb=G.find(g=>/Kickboxing/.test(g.t)),bx=G.find(g=>/Boxeo/.test(g.t)),sd=G.find(g=>/Selfdefense/.test(g.t));
 ok(kb&&/3 deportistas/.test(kb.t)&&bx&&/2 deportistas/.test(bx.t)&&sd&&/1 deportista$/.test(sd.t),'Cada sección muestra su contador (quien va a dos clases sale en ambas)');
 ok(/5 deportistas en todas las clases/.test(await txt(pg)),'El total sigue contando a cada deportista una vez');
 await clk(pg,'#view details[data-ag="'+bx.k+'"] summary');await pg.waitForTimeout(100);
 ok(await pg.evaluate(s=>document.querySelector(s).open,'#view details[data-ag="'+bx.k+'"]'),'Al tocar una clase se ven sus deportistas');
 await pg.evaluate(()=>render());await pg.waitForTimeout(100);
 ok((await grupos(pg)).find(g=>g.k===bx.k).open,'La sección abierta sigue abierta al volver a pintar la pantalla');
 await pg.fill('#aq','carla');await pg.waitForTimeout(700);
 ok(!(await grupos(pg)).length&&/Carla Ruiz/.test(await txt(pg))&&!/Ana Pérez/.test(await txt(pg)),'Al buscar por nombre sale la lista directa con el resultado');
 await pg.fill('#aq','44444444');await pg.waitForTimeout(700);
 ok(/David Sanz/.test(await txt(pg))&&/1 deportista en/.test(await txt(pg)),'La búsqueda por DNI sigue funcionando');
 await pg.fill('#aq','');await pg.waitForTimeout(700);
 ok((await grupos(pg)).length===3,'Al borrar la búsqueda vuelven las secciones');
 await pg.selectOption('#amod',{label:'Boxeo'});await pg.waitForTimeout(300);
 ok(!(await grupos(pg)).length&&/2 deportistas en Boxeo/.test(await txt(pg)),'Al elegir una clase sale su lista directa');
 await pg.selectOption('#amod','all');await pg.waitForTimeout(300);
 await clk(pg,'#view [data-famfil]');await pg.waitForTimeout(300);
 ok(!(await grupos(pg)).length&&/Viendo solo cuentas familiares/.test(await txt(pg)),'El filtro de familias sigue funcionando (lista directa)');
 await clk(pg,'#view [data-famfil]');await pg.waitForTimeout(300);
 await clk(pg,'#view details[data-ag="'+kb.k+'"] summary');await pg.waitForTimeout(100);
 await clk(pg,'#view details[data-ag="'+kb.k+'"] [data-socio]');await pg.waitForTimeout(400);
 ok(/Ana|Bruno|Elena/.test(await txt(pg))&&!(await grupos(pg)).length,'Tocar un deportista abre su ficha');
 ok(await pg.evaluate(()=>[...document.querySelectorAll('#view *')].every(e=>e.getBoundingClientRect().right<=innerWidth+1)),'Nada se sale de la pantalla');
 ok(!errs.length,'Sin errores de JavaScript'+(errs.length?': '+errs.join(' | '):''));await ctx.close();
}catch(e){ok(false,'Error en la prueba: '+e.message)}
await b.close();srv.close();console.log(fail?`\n${fail} pruebas fallan`:'\nTodo correcto');process.exit(fail?1:0)})();
