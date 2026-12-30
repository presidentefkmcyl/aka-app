// Entrenadores: menú propio, Inicio con las clases, Pasar lista, Alumnos y Mi cuenta (móvil y ordenador).
// Ejecutar: node tests/panel_entrenador.e2e.js   (requiere Playwright). Supabase está simulado: no se toca el servidor.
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

async function abrir(b,base,rol,{W=390,H=844,now=NOW}={}){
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
  if(p.endsWith('/perfiles')){const o={id:UID,rol,aprobado:true,nombre:'Marta Arribas',email:'prueba@correo.es',foto_path:null,ficha:{n:'Marta',a:'Arribas',f:'1990-01-01',mv:'600111222',e:'marta@correo.es'}};return J(one?o:[o])}
  if(p.endsWith('/modalidades'))return J([{id:1,nombre:'Kickboxing'},{id:2,nombre:'Boxeo'},{id:3,nombre:'Selfdefense'}]);
  if(p.endsWith('/socios'))return J(SOC.map(([id,nombre,apellidos,dni])=>({id,user_id:null,tutor_id:null,tutor_nombre:id===6?'Rosa Gil':null,nombre,apellidos,dni,domicilio:'C/ Real 1',movil:'611222'+id+id+id,email:nombre.toLowerCase()+'@correo.es',baja:false,menor:id===6,sexo:'M',nacimiento:id===6?'2015-01-01':'1990-01-01',datos:{},pago_desde:'2026-12-01'})));
  if(p.endsWith('/socio_modalidad'))return J(SM);
  if(p.endsWith('/entrenador_modalidad'))return J([{entrenador_id:UID,modalidad_id:1},{entrenador_id:UID,modalidad_id:2}]);
  if(p.endsWith('/pagos'))return m==='GET'?J([[5,'2026-12-01'],[5,'2027-01-01'],[6,'2026-12-01'],[7,'2026-12-01'],[7,'2027-01-01'],[8,'2027-01-01']].map(([socio_id,mes],id)=>({id,socio_id,mes,importe:35,metodo:'efectivo',marcado_por:UID}))):J([]);
  if(p.endsWith('/eventos'))return m==='GET'?J([{id:1,tipo:'examen',nombre:'Examen de grado',fecha:'2027-01-30',hora:'10:00',precio:0,plazas:30,modalidades:[1],activo:true,creado_por:UID}]):J([]);
  if(p.endsWith('/cancelaciones'))return J([]);
  if(p.endsWith('/avisos'))return m==='GET'?J([{id:1,tipo:'club',titulo:'Cambio de horario el viernes',cuerpo:'Texto',creado:'2027-01-12T18:00:00Z',leido:false}]):J([]);
  if(p.endsWith('/clases'))return J([[1,0,'20:30','21:30','Kickboxing',20,1],[2,2,'11:30','12:30','Kickboxing mañana',20,1],[3,2,'20:30','21:30','Kickboxing',20,1],[4,3,'19:30','20:30','Boxeo',20,2],[5,4,'20:30','21:30','Kickboxing',2,1],[6,4,'21:30','22:30','Selfdefense',20,3]].map(([id,dia,hora_ini,hora_fin,nombre,plazas,mo])=>({id,dia,pos:[3,6].includes(id)?1:0,hora_ini,hora_fin,nombre,color:'#ff3b3b',plazas,etiqueta:'',modalidades:[mo],especial:false,borrada:false})));
  if(p.endsWith('/reservas'))return m==='GET'?J([{clase_id:2,fecha:'2027-01-13',socio_id:5},{clase_id:2,fecha:'2027-01-13',socio_id:6},{clase_id:4,fecha:'2027-01-14',socio_id:7}]):J([]);
  if(p.endsWith('/rpc/ocupacion'))return J([{clase_id:2,fecha:'2027-01-13',n:2},{clase_id:3,fecha:'2027-01-13',n:14},{clase_id:4,fecha:'2027-01-14',n:6},{clase_id:5,fecha:'2027-01-15',n:2}]);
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
const shot=async(pg,n)=>{if(!process.env.SHOT)return;await pg.evaluate(()=>{document.getElementById('sheet').classList.remove('on');const l=document.getElementById('lockov');if(l)l.style.display='none';document.getElementById('toast').style.display='none'});await pg.waitForTimeout(350);await pg.screenshot({path:path.join(process.env.SHOT,n+'.png')})};
const irA=pg=>async s=>{const x=await clk(pg,s);await pg.waitForTimeout(300);return x};
(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port;const b=await chromium.launch();
const movil=async()=>{const {ctx,pg,log,errs}=await abrir(b,base,'ent');const ir=irA(pg);let t=await txt(pg);
 ok((await menu(pg)).join()==='Inicio,Alumnos,Timer Box,Avisos,Mi cuenta','Menú de 5 botones ('+(await menu(pg)).join()+')');
 ok(/Hola, Marta/i.test(t)&&/Miércoles, 13 de enero/i.test(t)&&/Próxima clase/.test(t)&&/Hoy de 11:30 a 12:30 · 2 apuntados/.test(t),'Inicio: próxima clase con sus apuntados');
 ok(/2 de 20 apuntados/.test(t)&&/Mañana · 6 de 20/.test(t)&&/Viernes · 2 de 2/.test(t)&&!/Selfdefense/.test(t)&&!/Lunes/.test(t),'Inicio: clases de hoy y de la semana, solo las suyas');
 ok(/Examen de grado/.test(t)&&/0 inscritos/.test(t)&&/Falta: DNI y tallas/.test(t)&&await cabe(pg)&&await pg.locator('#view .back').count()===0,'Inicio: sus eventos y lo que falta del perfil');await shot(pg,'m_inicio');
 if(process.env.SHOT){for(const c of ['ta','tb','tc','r','hc','tg']){await pg.evaluate(c=>{const h=document.documentElement;h.dataset.k=h.className;if(!['hc','tg'].includes(c))h.classList.remove('td');if(c!=='r')h.classList.add(c)},c);await shot(pg,'tema_'+c);await pg.evaluate(()=>{const h=document.documentElement;h.className=h.dataset.k})}}
 // Pasar lista
 await ir('#view .prox [data-apd]');t=await txt(pg);ok(/Pasar lista/i.test(t)&&/Kickboxing mañana · hoy, 11:30/.test(t)&&/0 de 2 han venido/.test(t)&&/Se guarda solo/.test(t)&&!/Guardar asistencia/.test(t)&&await pg.locator('#addq').count()===0&&await activo(pg)==='Inicio','Pasar lista abre la próxima clase');
 await ir('#view [data-pres="0"]');t=await txt(pg);await shot(pg,'m_lista');ok(/1 de 2 ha venido/.test(t)&&log.some(l=>/^POST \/rest\/v1\/asistencia.*"clase_id":2,"fecha":"2027-01-13","socio_id":5,"presente":true/.test(l)),'Tocar la foto guarda la asistencia al momento');
 await ir('#view [data-pres="0"]');ok(/0 de 2 han venido/.test(await txt(pg))&&log.some(l=>/asistencia.*"presente":false/.test(l)),'Tocarla otra vez la quita');
 await ir('#view [data-addopen]');ok(await pg.evaluate(()=>document.activeElement.id)==='addq','«Añadir» abre el buscador');await shot(pg,'m_lista_add');
 await ir('#view [data-addp]');t=await txt(pg);ok(/1 de 3 ha venido/.test(t)&&log.some(l=>/asistencia.*"socio_id":9,"presente":true/.test(l)),'Añadir a quien viene sin reserva');
 await ir('#view [data-pres="2"]');ok(await pg.locator('#view [data-pquit]').count()===1,'A quien se añadió se le puede quitar');
 ok(await cabe(pg)&&await pg.locator('#view details [data-exp]').count()===2,'Descargar la lista en Excel y PDF');
 await ir('#view [data-ccl]');ok(await pg.evaluate(()=>/¿Cancelar la clase\?/.test(document.getElementById('sheet').innerText)),'Cancelar la clase pide confirmación');await ir('#sheet [data-close]');
 await ir('#view .back');ok(/Hola, Marta/i.test(await txt(pg)),'Volver regresa a Inicio');
 // Mes
 await ir('#view [data-go="reservar"]');await ir('[data-cal="2027-1-20"]');t=await txt(pg);await shot(pg,'m_mes');ok(/Miércoles, 20 de enero/i.test(t)&&/Ver lista/.test(t)&&await activo(pg)==='Inicio','Ver el mes');
 await ir('[data-cal="2027-1-11"]');t=await txt(pg);ok(/Lunes, 11/i.test(t)&&/Pasar lista/.test(t),'Ver el mes: se puede pasar lista de un día anterior');await ir('#view [data-apd]');await ir('#view .back');ok(/Lunes, 11/i.test(await txt(pg)),'Volver de la lista deja el mismo día');
 // Alumnos
 await ir('#tabs [data-go="alumnos"]');t=await txt(pg);await shot(pg,'m_alumnos');ok(/Todos · 4/.test(t)&&/Sin pagar · 2/.test(t)&&/Ana Pérez/.test(t)&&!/David Sanz/.test(t)&&/Pagada/.test(t)&&await cabe(pg)&&await pg.locator('#view .back').count()===0,'Alumnos: solo los de sus clases, con su cuota');
 await ir('#view [data-af="pend"]');t=await txt(pg);ok(/Bruno Gil/.test(t)&&/Elena Mora/.test(t)&&!/Ana Pérez/.test(t),'Filtro «Sin pagar»');
 await ir('#view [data-af="'+await pg.evaluate(()=>[...document.querySelectorAll('#view [data-af]')].find(b=>b.innerText==='Boxeo').dataset.af)+'"]');t=await txt(pg);ok(/Carla Ruiz/.test(t)&&/Bruno Gil/.test(t)&&!/Elena Mora/.test(t),'Filtro por clase');
 await ir('#view [data-af="all"]');await pg.fill('#aq','elena');await pg.waitForTimeout(600);t=await txt(pg);ok(/Elena Mora/.test(t)&&!/Ana Pérez/.test(t),'Buscador por nombre');await pg.fill('#aq','');await pg.waitForTimeout(600);
 await ir('#view [data-altanew]');ok(await pg.evaluate(()=>!!document.querySelector('#sheet.on #altf')),'«+ Alta» abre el alta');await pg.evaluate(()=>document.getElementById('sheet').classList.remove('on'));
 await pg.evaluate(()=>[...document.querySelectorAll('#view [data-alu]')].find(b=>/Bruno/.test(b.innerText)).click());await pg.waitForTimeout(300);t=await txt(pg);await shot(pg,'m_alumno');ok(/Rosa Gil/.test(t)&&/611222666/.test(t)&&/bruno@correo.es/.test(t)&&!/600 000/.test(t)&&await pg.locator('#view .back').count()===1,'Ficha del alumno: contacto real, no de ejemplo');
 await ir('#view [data-mpay]');ok(log.some(l=>/^POST \/rest\/v1\/pagos .*"socio_id":6,"mes":"2027-01-01"/.test(l)),'Marcar pago en su mes');
 // Mi cuenta
 await ir('#tabs [data-go="perfil"]');await shot(pg,'m_cuenta');const L=await pg.evaluate(()=>[...document.querySelectorAll('#view .dos .todo')].map(e=>e.dataset.go?['go',e.dataset.go]:['sub',e.dataset.sub]));ok(L.length===6,'Mi cuenta: 6 apartados ('+L.length+')');
 for(const [k,v] of L){await ir('#tabs [data-go="perfil"]');await ir(`#view [data-${k}="${v}"]`);t=await txt(pg);ok(t.length>40&&await activo(pg)==='Mi cuenta'&&await pg.locator('#view .back').count()===1&&await cabe(pg),'Mi cuenta › '+v);await shot(pg,'m_c_'+v)}
 await ir('#tabs [data-go="perfil"]');await ir('#view [data-sub="misev"]');await ir('#view [data-ee="new"]');ok(await pg.locator('#evf').count()===1&&await pg.locator('#view .back').count()===1,'Crear un evento');await ir('#tabs [data-go="perfil"]');ok(/En el club/i.test(await txt(pg))&&await pg.locator('#view .back').count()===0,'El menú sale del formulario');
 ok(!errs.length,'Móvil: sin errores'+errs.join(' | '));await ctx.close()};
const horas=async()=>{for(const [h,re,m] of [['2027-01-13T12:00:00+01:00',/Ahora[\s\S]*12:30/,'En mitad de una clase sale «Ahora»'],['2027-01-17T10:00:00+01:00',/Hoy no tienes clases[\s\S]*Semana que viene[\s\S]*Mañana/i,'Domingo: enseña la semana que viene']]){const {ctx,pg,errs}=await abrir(b,base,'ent',{now:new Date(h)});ok(re.test(await txt(pg))&&!errs.length,m);await ctx.close()}};
const pc=async()=>{const {ctx,pg,log,errs}=await abrir(b,base,'ent',{W:1366,H:768});const ir=irA(pg);let t=await txt(pg);ok((await menu(pg)).length===5&&/Alumnos sin pagar enero/i.test(t)&&/Bruno Gil/.test(t)&&/debe también diciembre/.test(t)&&!/Ana Pérez/.test(t),'Ordenador: menú lateral y alumnos sin pagar');await shot(pg,'pc_inicio');
 await ir('#view [data-mpay]');ok(log.some(l=>/^POST \/rest\/v1\/pagos .*"socio_id":6,"mes":"2027-01-01"/.test(l)),'Ordenador: marcar pago desde Inicio');
 await ir('#view [data-go="alumnos"][data-sub]');ok(await activo(pg)==='Alumnos'&&/Contacto|Móvil/.test(await txt(pg)),'Ordenador: el nombre abre su ficha');
 await ir('#tabs [data-go="inicio"]');await ir('#view .prox [data-apd]');ok(await cabe(pg),'Ordenador: pasar lista');await shot(pg,'pc_lista');
 for(const s of ['alumnos','timer','social','perfil']){await ir(`#tabs [data-go="${s}"]`);ok(await cabe(pg),'Ordenador: '+s);await shot(pg,'pc_'+s)}ok(!errs.length,'Ordenador: sin errores'+errs.join(' | '));await ctx.close()};
const r=await Promise.allSettled([movil(),horas(),pc()]);r.forEach(x=>{if(x.status==='rejected')ok(false,'Error en la prueba: '+x.reason.message)});
await b.close();srv.close();console.log(fail?`\n${fail} pruebas fallan`:'\nTodo correcto');process.exit(fail?1:0)})();
