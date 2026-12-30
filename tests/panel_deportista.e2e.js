// Deportistas y familias: menú de 4 botones, Inicio con la próxima clase, Reservar por semana y Mi cuenta.
// Ejecutar: node tests/panel_deportista.e2e.js   (requiere Playwright). Supabase está simulado: no se toca el servidor.
// Con SHOT=carpeta guarda capturas de cada pantalla.
const {chromium}=require('playwright');const fs=require('fs'),path=require('path'),http=require('http');
const ROOT=path.resolve(__dirname,'..');
const srv=http.createServer((q,r)=>{const f=path.join(ROOT,decodeURIComponent(q.url.split('?')[0]).replace(/^\/+/,'')||'index.html');if(!f.startsWith(ROOT)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.statusCode=404;return r.end()}
 const t={'.html':'text/html','.js':'text/javascript','.css':'text/css','.png':'image/png','.jpg':'image/jpeg','.woff2':'font/woff2','.webmanifest':'application/manifest+json'}[path.extname(f)]||'application/octet-stream';r.setHeader('content-type',t);r.end(fs.readFileSync(f))});
let fail=0;const ok=(c,m)=>{console.log((c?'✓ ':'✗ ')+m);if(!c)fail++};
const UID='11111111-1111-1111-1111-111111111111';
const SOC=[[5,'Ana','Pérez','11111111H'],[6,'Bruno','Gil','22222222J'],[7,'Carla','Ruiz','33333333P'],[8,'David','Sanz','44444444A'],[9,'Elena','Mora','55555555K']];
const SM=[{socio_id:5,modalidad_id:1,principal:true},{socio_id:6,modalidad_id:1,principal:true},{socio_id:6,modalidad_id:2,principal:false},{socio_id:7,modalidad_id:2,principal:true},{socio_id:8,modalidad_id:3,principal:true},{socio_id:9,modalidad_id:1,principal:true}];
const NOW=new Date('2027-01-13T10:00:00+01:00'); // miércoles, 10:00 en Ávila

async function abrir(b,base,rol,{W=390,H=844,now=NOW,sin=0}={}){const fam=rol==='tut';
 const ctx=await b.newContext({viewport:{width:W,height:H},deviceScaleFactor:process.env.SHOT?2:1,isMobile:W<700,hasTouch:W<700,timezoneId:'Europe/Madrid',locale:'es-ES'});
 const user={id:UID,aud:'authenticated',role:'authenticated',email:'prueba@correo.es',user_metadata:{pw_ok:true},app_metadata:{}};
 const exp=Math.floor(now/1000)+3600*24*365;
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
  if(p.endsWith('/perfiles')&&u.searchParams.get('aprobado')==='eq.false')return J([{id:'22222222-2222-2222-2222-222222222222',email:'nueva@correo.es',rol:'dep',aprobado:false,creado:'2027-01-12T10:00:00Z'}]);
  if(p.endsWith('/solicitudes')&&m==='GET')return J([{user_id:'22222222-2222-2222-2222-222222222222',datos:{n:'Irene',a:'Vega',mod:'Boxeo'},creado:'2027-01-12T10:00:00Z'}]);
  if(p.endsWith('/perfiles')){const o={id:UID,rol,aprobado:true,nombre:fam?'Marta Pérez':'Prueba Real',email:'prueba@correo.es',foto_path:null,ficha:{n:'Prueba',dni:'1'}};return J(one?o:[o])}
  if(p.endsWith('/modalidades'))return J([{id:1,nombre:'Kickboxing'},{id:2,nombre:'Boxeo'},{id:3,nombre:'Selfdefense'}]);
  if(p.endsWith('/socios'))return J((fam?SOC.slice(0,2):SOC.slice(0,1)).map(([id,nombre,apellidos,dni])=>({id,user_id:fam?null:UID,tutor_id:fam?UID:null,tutor_nombre:fam?'Marta Pérez':null,nombre,apellidos,dni:fam?null:dni,domicilio:'C/ Real 1',movil:'600000000',email:'prueba@correo.es',baja:false,menor:fam,sexo:'M',nacimiento:fam?'2015-01-01':'1990-01-01',datos:{},pago_desde:'2026-12-01'})));
  if(p.endsWith('/socio_modalidad'))return J([{socio_id:5,modalidad_id:1,principal:true},{socio_id:5,modalidad_id:2,principal:false},{socio_id:6,modalidad_id:2,principal:true}]);
  if(p.endsWith('/entrenador_modalidad'))return J(rol==='ent'?[{entrenador_id:UID,modalidad_id:1}]:[]);
  if(p.endsWith('/pagos'))return m==='GET'?J(['2026-12-01',...(sin?[]:['2027-01-01'])].flatMap((mes,i)=>[5,6].map(s=>({id:i*10+s,socio_id:s,mes,importe:35,metodo:'efectivo',marcado_por:UID})))):J([]);
  if(p.endsWith('/avisos'))return m==='GET'?J([{id:1,tipo:'club',titulo:'Cambio de horario el viernes',cuerpo:'Texto',creado:'2027-01-12T18:00:00Z',leido:false}]):J([]);
  if(p.endsWith('/clases'))return J([[1,0,'20:30','21:30','Kickboxing',20,1],[2,2,'11:30','12:30','Kickboxing mañana',20,1],[3,2,'20:30','21:30','Kickboxing',20,1],[4,3,'19:30','20:30','Boxeo',20,2],[5,4,'20:30','21:30','Kickboxing',2,1],[6,4,'21:30','22:30','Selfdefense',20,3]].map(([id,dia,hora_ini,hora_fin,nombre,plazas,mo])=>({id,dia,pos:[3,6].includes(id)?1:0,hora_ini,hora_fin,nombre,color:'#ff3b3b',plazas,etiqueta:'',modalidades:[mo],especial:false,borrada:false})));
  if(p.endsWith('/reservas'))return m==='GET'?J([{clase_id:2,fecha:'2027-01-13',socio_id:5},{clase_id:3,fecha:'2027-01-13',socio_id:5}]):J([]);
  if(p.endsWith('/rpc/ocupacion'))return J([{clase_id:2,fecha:'2027-01-13',n:9},{clase_id:3,fecha:'2027-01-13',n:14},{clase_id:4,fecha:'2027-01-14',n:6},{clase_id:5,fecha:'2027-01-15',n:2}]);
  if(p.endsWith('/rpc/espera_info'))return J([]);
  if(p.includes('/rpc/'))return J(null);
  return J(one?null:[]);
 });
 const pg=await ctx.newPage();await pg.clock.install({time:now});const errs=[];pg.on('pageerror',e=>errs.push(e.message));
 await pg.goto(base+'/index.html?sb=1',{waitUntil:'domcontentloaded'});await pg.waitForTimeout(2500);
 await pg.evaluate(()=>{const b=document.querySelector('[data-biook="0"]');b&&b.click()});
 return {ctx,pg,log,errs};
}
const txt=pg=>pg.evaluate(()=>document.getElementById('view').innerText);
const clk=(pg,sel)=>pg.evaluate(s=>{const e=document.querySelector(s);if(e)e.click();return !!e},sel);




const menu=pg=>pg.evaluate(()=>[...document.querySelectorAll('#tabs button')].filter(b=>b.offsetParent).map(b=>b.innerText.trim()));
const activo=pg=>pg.evaluate(()=>[...document.querySelectorAll('#tabs button.on')].filter(b=>b.offsetParent).map(b=>b.innerText.trim()).join());
const cabe=pg=>pg.evaluate(()=>[...document.querySelectorAll('#view *')].every(e=>e.getBoundingClientRect().right<=innerWidth+1||e.closest('[style*="overflow-x"]')));
const shot=async(pg,n)=>{if(!process.env.SHOT)return;await pg.evaluate(()=>{document.getElementById('sheet').classList.remove('on');document.getElementById('toast').style.display='none'});await pg.waitForTimeout(350);await pg.screenshot({path:path.join(process.env.SHOT,n+'.png')})};
const irA=pg=>async s=>{const x=await clk(pg,s);await pg.waitForTimeout(300);return x};
(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port;const b=await chromium.launch();
const dep=async()=>{const {ctx,pg,log,errs}=await abrir(b,base,'dep');const ir=irA(pg);let t=await txt(pg);
 ok((await menu(pg)).join()==='Inicio,Reservar,Timer Box,Avisos,Mi cuenta','Menú de 5 botones ('+(await menu(pg)).join()+')');
 ok(await pg.evaluate(()=>[...document.querySelectorAll('#tabs [data-go="social"]')].some(b=>b.dataset.n==='1')),'El menú avisa de los avisos sin leer');
 ok(/Hola, Ana/i.test(t)&&/Próxima clase/.test(t)&&/Hoy de 11:30 a 12:30/.test(t)&&/ya no se puede cancelar/.test(t)&&!/Cancelar reserva/.test(t),'Inicio: próxima clase; a menos de 2 horas no se cancela');
 ok(/9 de 20 plazas/.test(t)&&/Mañana · 6 de 20/.test(t)&&/Viernes · completa/.test(t)&&/Lista de espera/.test(t)&&!/Selfdefense/.test(t),'Inicio: su semana con plazas y lista de espera');
 ok(/Enero 2027/.test(t)&&/PAGADO/.test(t)&&/Te falta 1 cosa/i.test(t)&&await cabe(pg),'Inicio: cuota y lo que falta');ok(await pg.locator('#view .back').count()===0,'Las pantallas del menú no llevan «Volver»');await shot(pg,'m_inicio');
 if(process.env.SHOT){for(const c of ['ta','tb','tc','r','hc','tg']){await pg.evaluate(c=>{const h=document.documentElement;h.dataset.k=h.className;if(!['hc','tg'].includes(c))h.classList.remove('td');if(c!=='r')h.classList.add(c)},c);await shot(pg,'tema_'+c);await pg.evaluate(()=>{const h=document.documentElement;h.className=h.dataset.k})}}
 await ir('#view [data-book="2027-1-14|3-0"]');ok(log.some(l=>/^POST \/rest\/v1\/reservas .*"clase_id":4,"fecha":"2027-01-14","socio_id":5/.test(l)),'Reservar desde Inicio llega al servidor con su día');
 await ir('#view [data-apd="2027-1-14|3-0"]');t=await txt(pg);ok(/Apuntados/i.test(t)&&/Jueves 14 · 19:30 · Boxeo/i.test(t),'Ver apuntados abre la clase correcta');
 await ir('#view .back');ok(await activo(pg)==='Inicio','Volver regresa a Inicio');
 await ir('#tabs [data-go="reservar"]');t=await txt(pg);await shot(pg,'m_reservar');
 ok(/Miércoles, 13 de enero/i.test(t)&&/Jueves, 14/i.test(t)&&!/Lunes, 11/i.test(t)&&await pg.locator('.wk button:not([disabled])').count()===3,'Reservar: solo los días que quedan con clase');
 await ir('#view [data-book="2027-1-13|2-1"]');ok(log.some(l=>/^DELETE \/rest\/v1\/reservas/.test(l)),'Cancelar desde Reservar');
 await ir('#view [data-rmes]');await ir('[data-cal="2027-1-20"]');t=await txt(pg);await shot(pg,'m_mes');ok(/Miércoles, 20 de enero/i.test(t)&&/Abre dom\. 17/.test(t),'Ver el mes: la semana que viene aún no se puede reservar');
 await ir('#tabs [data-go="reservar"]');ok(await pg.locator('.wk').count()===1,'Al volver a Reservar sale la semana');
 await ir('#view [data-go="eventos"]');ok(/Eventos del club/i.test(await txt(pg))&&await pg.locator('.back').count()===1,'Eventos con su botón Volver');
 await ir('#tabs [data-go="perfil"]');await shot(pg,'m_cuenta');const L=await pg.evaluate(()=>[...document.querySelectorAll('#view .todo')].map(e=>e.dataset.go?['go',e.dataset.go]:['sub',e.dataset.sub]));ok(L.length===9,'Mi cuenta: 9 apartados ('+L.length+')');
 for(const [k,v] of L){await ir('#tabs [data-go="perfil"]');await ir(`#view [data-${k}="${v}"]`);t=await txt(pg);ok(t.length>40&&await activo(pg)==='Mi cuenta'&&await pg.locator('#view .back').count()===1&&await cabe(pg),'Mi cuenta › '+v);await shot(pg,'m_c_'+v)}
 await ir('#tabs [data-go="perfil"]');await ir('#view [data-sub="clases"]');await ir('#view [data-disc]');ok(/Horario/i.test(await txt(pg)),'Mis clases abre el horario de la clase');
 ok(!errs.length,'Deportista: sin errores'+errs.join(' | '));await ctx.close()};
const fam=async()=>{const {ctx,pg,errs}=await abrir(b,base,'tut');const ir=irA(pg);let t=await txt(pg);await shot(pg,'m_familia');
 ok(/Hola, Marta/i.test(t)&&/Próxima clase de Ana/.test(t)&&/Cuota de Ana/i.test(t)&&/\+ Añadir/.test(t),'Familia: saluda al tutor y muestra al menor elegido');
 await ir('#view [data-fsel]:not([data-fsel="'+await pg.evaluate(()=>document.querySelector('#view [data-fsel]').dataset.fsel)+'"])');t=await txt(pg);ok(/Cuota de Bruno/i.test(t)&&/Sin reservas/i.test(t)&&/Boxeo/.test(t)&&!/Kickboxing/.test(t),'Familia: al cambiar de hijo cambian clases y cuota');
 ok(!errs.length&&await cabe(pg),'Familia: sin errores'+errs.join(' | '));await ctx.close()};
const deuda=async()=>{const {ctx,pg,log,errs}=await abrir(b,base,'dep',{sin:1});await pg.waitForTimeout(500);await shot(pg,'m_deuda');const t=await txt(pg);
 ok(t.search(/Mi cuota/i)<t.search(/Próxima clase/)&&/Hasta que pagues/.test(t),'Con la cuota sin pagar, sale lo primero');const hay=await clk(pg,'#view [data-book="2027-1-14|3-0"]');await pg.waitForTimeout(300);ok(hay&&!log.some(l=>/^POST \/rest\/v1\/reservas/.test(l)),'Y no puede reservar');ok(!errs.length,'Deuda: sin errores');await ctx.close()};
const dom=async()=>{const {ctx,pg,errs}=await abrir(b,base,'dep',{now:new Date('2027-01-17T10:00:00+01:00')});let t=await txt(pg);ok(/Semana que viene/i.test(t)&&/Mañana/.test(t),'Domingo: ya sale la semana siguiente');await irA(pg)('#tabs [data-go="reservar"]');t=await txt(pg);ok(/Lunes, 18 de enero/i.test(t)&&await pg.locator('#view [data-book]:not([disabled])').count()>=4,'Domingo: se puede reservar la semana siguiente');ok(!errs.length,'Domingo: sin errores');await ctx.close()};
const pc=async()=>{const {ctx,pg,errs}=await abrir(b,base,'dep',{W:1366,H:768});const ir=irA(pg);ok((await menu(pg)).length===5&&/Últimos avisos/i.test(await txt(pg)),'Ordenador: menú lateral y últimos avisos');await shot(pg,'pc_inicio');
 for(const s of ['reservar','social','perfil']){await ir(`#tabs [data-go="${s}"]`);ok(await cabe(pg),'Ordenador: '+s);await shot(pg,'pc_'+s)}ok(!errs.length,'Ordenador: sin errores'+errs.join(' | '));await ctx.close()};
const r=await Promise.allSettled([dep(),fam(),deuda(),dom(),pc()]);r.forEach(x=>{if(x.status==='rejected')ok(false,'Error en la prueba: '+x.reason.message)});
await b.close();srv.close();console.log(fail?`\n${fail} pruebas fallan`:'\nTodo correcto');process.exit(fail?1:0)})();
