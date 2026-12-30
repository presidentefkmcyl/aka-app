// Panel del administrador: menú propio, Inicio, Cobros por mes, Más y vista de ordenador.
// Ejecutar: node tests/panel_admin.e2e.js   (requiere Playwright). Supabase está simulado: no se toca el servidor.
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

async function abrir(b,base,rol,W=390,H=844){
 const ctx=await b.newContext({viewport:{width:W,height:H},deviceScaleFactor:process.env.SHOT?2:1,isMobile:W<700,hasTouch:W<700,timezoneId:'Europe/Madrid',locale:'es-ES'});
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
  if(p.endsWith('/perfiles')&&u.searchParams.get('aprobado')==='eq.false')return J([{id:'22222222-2222-2222-2222-222222222222',email:'nueva@correo.es',rol:'dep',aprobado:false,creado:'2027-01-12T10:00:00Z'}]);
  if(p.endsWith('/solicitudes')&&m==='GET')return J([{user_id:'22222222-2222-2222-2222-222222222222',datos:{n:'Irene',a:'Vega',mod:'Boxeo'},creado:'2027-01-12T10:00:00Z'}]);
  if(p.endsWith('/perfiles')){const o={id:UID,rol,aprobado:true,nombre:'Prueba Real',email:'prueba@correo.es',foto_path:null,ficha:{n:'Prueba',dni:'1'}};return J(one?o:[o])}
  if(p.endsWith('/modalidades'))return J([{id:1,nombre:'Kickboxing'},{id:2,nombre:'Boxeo'},{id:3,nombre:'Selfdefense'}]);
  if(p.endsWith('/socios'))return J(SOC.map(([id,nombre,apellidos,dni])=>({id,user_id:null,nombre,apellidos,dni,domicilio:'',movil:'',email:'',baja:false,menor:false,sexo:'M',nacimiento:'1990-01-01',datos:{},pago_desde:'2026-12-01'})));
  if(p.endsWith('/socio_modalidad'))return J(SM);
  if(p.endsWith('/entrenador_modalidad'))return J(rol==='ent'?[{entrenador_id:UID,modalidad_id:1}]:[]);
  if(p.endsWith('/pagos'))return m==='GET'?J([{id:1,socio_id:5,mes:'2026-12-01',importe:35,metodo:'efectivo',marcado_por:UID},{id:2,socio_id:5,mes:'2027-01-01',importe:33,metodo:'efectivo',marcado_por:UID}]):J([]);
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



const menu=pg=>pg.evaluate(()=>[...document.querySelectorAll('#tabs button')].filter(b=>b.offsetParent).map(b=>b.innerText.trim()));
const activo=pg=>pg.evaluate(()=>[...document.querySelectorAll('#tabs button.on')].filter(b=>b.offsetParent).map(b=>b.innerText.trim()).join());
const cabe=pg=>pg.evaluate(()=>[...document.querySelectorAll('#view *')].every(e=>e.getBoundingClientRect().right<=innerWidth+1));
const shot=async(pg,n)=>{if(!process.env.SHOT)return;await pg.evaluate(()=>{const l=document.getElementById('lockov');if(l)l.style.display='none';document.getElementById('toast').classList.remove('on')});await pg.waitForTimeout(150);await pg.screenshot({path:path.join(process.env.SHOT,n+'.png')})};
(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port;const b=await chromium.launch();
const movil=async()=>{
 const {ctx,pg,log,errs}=await abrir(b,base,'adm');const ir=async s=>{await clk(pg,s);await pg.waitForTimeout(300)};let t=await txt(pg);
 ok((await menu(pg)).join()==='Inicio,Socios,Cobros,Timer,Avisos,Más','Móvil: menú de 6 botones ('+(await menu(pg)).join()+')');
 ok(/Panel del club/i.test(t)&&/Alta por aprobar/.test(t)&&/Cuotas de enero sin pagar/.test(t)&&/135 € pendientes · 4 socios deben meses anteriores/.test(t),'Inicio: altas y cuotas pendientes');
 ok(t.indexOf('11:30')<t.indexOf('20:30')&&/1 de 20 apuntados/.test(t),'Inicio: clases de hoy por orden de hora');await shot(pg,'m_inicio');
 await ir('#view [data-hoy="2-1"]');t=await txt(pg);ok(/Pasar lista/i.test(t)&&/11:30/.test(t),'«Pasar lista» abre la clase de hoy');
 await ir('#tabs [data-aseg="home"]');await ir('#view [data-aseg="alta"]');t=await txt(pg);ok(/Irene Vega/.test(t)&&await activo(pg)==='Socios','«Altas por aprobar» lleva a la solicitud');await shot(pg,'m_altas');
 await ir('#tabs [data-aseg="socios"]');await shot(pg,'m_socios');ok(await cabe(pg)&&await activo(pg)==='Socios','Socios: nada se sale de la pantalla');
 await ir('#tabs [data-aseg="pagos"]');t=await txt(pg);ok(/Pendientes · 4/.test(t)&&/Pagadas · 1/.test(t)&&/33 €/.test(t)&&!/Ana Pérez/.test(t),'Cobros: sale primero quien no ha pagado, y lo cobrado es el importe real');await shot(pg,'m_cobros');
 await ir('#view [data-mpay]');ok(log.some(l=>/^POST \/rest\/v1\/pagos .*"socio_id":6,"mes":"2027-01-01"/.test(l)),'Marcar pago registra el mes elegido');
 await pg.selectOption('#cobk',{label:'Diciembre 2026'});await pg.waitForTimeout(300);await ir('#view [data-mpay]');ok(log.some(l=>/^POST \/rest\/v1\/pagos .*"socio_id":6,"mes":"2026-12-01"/.test(l)),'Al cambiar de mes, el pago va a ese mes');
 await ir('#view [data-pf="ok"]');t=await txt(pg);ok(/Ana Pérez/.test(t)&&/cobró/.test(t)&&await pg.locator('[data-unpay]').count()===1,'Pagadas: quién cobró y «Deshacer»');
 await pg.fill('#cq','zzz');await pg.waitForTimeout(600);ok(/Nadie con esa búsqueda/.test(await txt(pg)),'Buscador de cobros');
 await ir('#tabs [data-aseg="mas"]');await shot(pg,'m_mas');ok(await activo(pg)==='Más'&&await cabe(pg),'Más: marcado en el menú');
 const L=await pg.evaluate(()=>[...document.querySelectorAll('#view .li')].map(b=>[b.dataset.aseg?'aseg':'go',b.dataset.aseg||b.dataset.go]));ok(L.length===10,'Más: 10 apartados');
 for(const [k,v] of L){await ir('#tabs [data-aseg="mas"]');await ir(`#view [data-${k}="${v}"]`);const x=await txt(pg);ok(x.length>40&&await activo(pg)==='Más'&&await cabe(pg),'Más › '+v)}
 await ir('#tabs [data-aseg="home"]');await pg.selectOption('#asr','dep');await pg.waitForTimeout(300);ok((await menu(pg)).includes('Reservar'),'Ver como deportista: cambia el menú');
 await ir('#view [data-as="adm"]');ok((await menu(pg)).includes('Cobros'),'Y se puede volver a administrador');
 await ir('#tabs [data-aseg="pagos"]');await pg.goBack();await pg.waitForTimeout(400);ok(await activo(pg)==='Inicio','El botón Atrás del móvil vuelve al apartado anterior');
 ok(!errs.length,'Móvil: sin errores'+errs.join(' | '));await ctx.close()};
const pc=async()=>{
 const {ctx,pg,errs}=await abrir(b,base,'adm',1366,768);const ir=async s=>{await clk(pg,s);await pg.waitForTimeout(300)};const M=await menu(pg);
 ok(M.length===15&&!M.includes('Más'),'Ordenador: todos los apartados en el menú lateral ('+M.length+')');ok(await pg.evaluate(()=>[...document.querySelectorAll('#tabs button')].filter(b=>b.offsetParent).every(b=>b.scrollWidth<=b.clientWidth+1)),'Ordenador: ningún texto se corta en el menú');await shot(pg,'pc_inicio');
 for(const s of ['socios','pagos']){await ir(`#tabs [data-aseg="${s}"]`);ok(await pg.evaluate(()=>document.querySelector('#view .tabla').getBoundingClientRect().width>950)&&await cabe(pg),'Ordenador: tabla a todo el ancho en '+s);await shot(pg,'pc_'+s)}
 let dl=pg.waitForEvent('download');await clk(pg,'[data-exp^="cobros"][data-exp$="xlsx"]');ok(/^Cobros_.*2027\.xlsx$/.test((await dl).suggestedFilename()),'Descargar los cobros del mes en Excel');
 for(const s of ['mod','stats','coach']){await ir(`#tabs [data-aseg="${s}"]`);ok(await cabe(pg),'Ordenador: '+s);await shot(pg,'pc_'+s)}
 ok(!errs.length,'Ordenador: sin errores'+errs.join(' | '));await ctx.close()};
const r=await Promise.allSettled([movil(),pc()]);r.forEach(x=>{if(x.status==='rejected')ok(false,'Error en la prueba: '+x.reason.message)});
await b.close();srv.close();console.log(fail?`\n${fail} pruebas fallan`:'\nTodo correcto');process.exit(fail?1:0)})();
