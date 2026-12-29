// Prueba de la app con datos «reales» (servidor simulado): deportista, entrenador y administrador.
// Ejecutar: node tests/app_real.e2e.js   (requiere Playwright: npm i -D playwright)
// Comprueba que los socios reales no ven datos de ejemplo, que las firmas se guardan en el club,
// la lista de espera, el plazo de 2 horas para cancelar, la letra grande / alto contraste y que no hay errores.
const {chromium}=require('playwright');const fs=require('fs'),path=require('path'),http=require('http');
const ROOT=path.resolve(__dirname,'..');
const srv=http.createServer((q,r)=>{const f=path.join(ROOT,decodeURIComponent(q.url.split('?')[0]).replace(/^\/+/,'')||'index.html');if(!f.startsWith(ROOT)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.statusCode=404;return r.end()}
 const t={'.html':'text/html','.js':'text/javascript','.css':'text/css','.png':'image/png','.jpg':'image/jpeg','.woff2':'font/woff2','.webmanifest':'application/manifest+json'}[path.extname(f)]||'application/octet-stream';r.setHeader('content-type',t);r.end(fs.readFileSync(f))});
let fail=0;const ok=(c,m)=>{console.log((c?'✓ ':'✗ ')+m);if(!c)fail++};
const UID='11111111-1111-1111-1111-111111111111';
const NOW=new Date('2027-01-13T10:00:00+01:00'); // miércoles, 10:00 en Ávila

async function abrir(b,base,rol){
 const ctx=await b.newContext({acceptDownloads:true,viewport:{width:390,height:844},isMobile:true,hasTouch:true,timezoneId:'Europe/Madrid',locale:'es-ES'});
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
  if(p.endsWith('/modalidades'))return J([{id:1,nombre:'Kickboxing'}]);
  if(p.endsWith('/socios'))return J([{id:5,user_id:UID,nombre:'Prueba',apellidos:'Real',dni:'12345678Z',domicilio:'C/ Real 1',movil:'600000000',email:'prueba@correo.es',baja:false,menor:false,sexo:'M',nacimiento:'1990-01-01',datos:{},pago_desde:'2026-12-01'}]);
  if(p.endsWith('/socio_modalidad'))return J([{socio_id:5,modalidad_id:1,principal:true}]);
  if(p.endsWith('/entrenador_modalidad'))return J(rol==='ent'?[{entrenador_id:UID,modalidad_id:1}]:[]);
  if(p.endsWith('/pagos'))return m==='GET'?J([{id:1,socio_id:5,mes:'2026-12-01',importe:35,metodo:'efectivo',marcado_por:UID},{id:2,socio_id:5,mes:'2027-01-01',importe:35,metodo:'efectivo',marcado_por:UID}]):J([]);
  if(p.endsWith('/clases'))return J([{id:1,dia:2,pos:0,hora_ini:'20:30',hora_fin:'21:30',nombre:'Kickboxing',color:'#ff3b3b',plazas:1,etiqueta:'',modalidades:[1],especial:false,borrada:false},{id:2,dia:2,pos:1,hora_ini:'11:30',hora_fin:'12:30',nombre:'Kickboxing mañana',color:'#33c9ff',plazas:20,etiqueta:'',modalidades:[1],especial:false,borrada:false}]);
  if(p.endsWith('/reservas'))return m==='GET'?J([{clase_id:2,fecha:'2027-01-13',socio_id:5}]):J([]);
  if(p.endsWith('/avisos'))return J(m==='GET'?[{id:9,tipo:'club',titulo:'Cambio de horario',cuerpo:'El viernes se entrena a las 19:00',creado:'2027-01-12T10:00:00Z',leido:false}]:[]);
  if(p.endsWith('/rpc/enviar_aviso'))return J(3);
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

(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port;const b=await chromium.launch();
try{
 // ---------- Deportista ----------
 let {ctx,pg,log,errs}=await abrir(b,base,'dep');
 ok(await pg.evaluate(()=>!document.querySelector('#tabs .mid')&&getComputedStyle(document.querySelector('#tabs [data-go="timer"]')).display==='none'),'Deportista: menú sin Timer Box, que está en Mi cuenta');
 await clk(pg,'#tabs [data-go="perfil"]');await clk(pg,'#view [data-go="ficha"]');await pg.waitForTimeout(400);let t=await txt(pg);
 ok(t.includes('12345678Z')&&!t.includes('00812345D')&&!t.includes('carlos@correo.es'),'Ficha de socio con sus datos reales (sin datos de ejemplo)');
 // firmar
 await pg.check('#ds-ok');const bx=await pg.locator('#sig').boundingBox();await pg.mouse.move(bx.x+20,bx.y+30);await pg.mouse.down();await pg.mouse.move(bx.x+120,bx.y+70,{steps:8});await pg.mouse.move(bx.x+200,bx.y+40,{steps:8});await pg.mouse.up();
 await clk(pg,'[data-dsign="ficha"]');await pg.waitForTimeout(1200);
 ok(log.some(l=>/^POST \/storage\/v1\/object\/documentos\/11111111/.test(l))&&log.some(l=>/^POST \/rest\/v1\/firmas .*"doc":"ficha"/.test(l)),'La firma se guarda en el club (PDF + registro)');
 t=await txt(pg);ok(t.includes('Guardado en el club')&&!/simulado/.test(t),'La firma sale como guardada, no «simulado»');
 await clk(pg,'#tabs [data-go="perfil"]');await clk(pg,'#view [data-go="licencia"]');await pg.waitForTimeout(300);t=await txt(pg);
 ok(!t.includes('KB-05-2026')&&!t.includes('Temporada 2025'),'Licencia sin número ni historial inventados');
 await clk(pg,'#tabs [data-go="perfil"]');await clk(pg,'#view [data-go="ficha"]');await pg.waitForTimeout(300);t=await txt(pg);
 ok(!t.includes('vence 31/12')&&!t.includes('Email y móvil')&&/documentos firmados/i.test(t),'Perfil con documentos reales');
 // avisos (antes «Social», con chats de ejemplo)
 await clk(pg,'#tabs [data-go="social"]');await pg.waitForTimeout(400);t=await txt(pg);
 ok(/Cambio de horario/.test(t)&&!/guantes|Javier|Social|puente/i.test(t)&&!await pg.evaluate(()=>!!document.querySelector('#avf,#cf,[data-chat]')),'Avisos: el deportista lee los avisos reales, sin chats ni mensajes de ejemplo');
 ok(log.some(l=>/^PATCH \/rest\/v1\/avisos .*"leido":true/.test(l)),'Al abrir Avisos quedan como leídos');
 // reservas
 await clk(pg,'#tabs [data-go="reservar"]');await clk(pg,'#view [data-rmes]');await clk(pg,'[data-cal="2027-1-13"]');await pg.waitForTimeout(300);t=await txt(pg);
 ok(t.includes('✓ Apuntado')&&t.includes('ya no se puede cancelar'),'A menos de 2 horas no se puede cancelar');
 ok(await pg.locator('[data-wait]').count()===1,'Clase completa: aparece «Lista de espera»');
 await clk(pg,'[data-wait]');await pg.waitForTimeout(600);
 ok(log.some(l=>/^POST \/rest\/v1\/lista_espera/.test(l)),'Apuntarse a la lista de espera llega al servidor');
 ok(await pg.evaluate(()=>[...document.querySelectorAll('[data-cal]')].every(b=>b.getAttribute('aria-label'))),'Cada día del calendario tiene nombre para el lector de pantalla');
 // vista
 await clk(pg,'#tabs [data-go="perfil"]');await clk(pg,'#view [data-sub="vista"]');await clk(pg,'[data-vista="tg"]');await clk(pg,'[data-vista="hc"]');
 ok(await pg.evaluate(()=>document.documentElement.classList.contains('tg')&&document.documentElement.classList.contains('hc')&&localStorage.getItem('aka_tg')==='1'),'Letra grande y alto contraste se activan y se recuerdan');
 ok(await pg.evaluate(()=>document.getElementById('toast').getAttribute('aria-live')==='polite'),'Los avisos emergentes se leen en voz alta');
 await pg.screenshot({path:path.join(require('os').tmpdir(),'aka_dep.png')});
 ok(!errs.length,'Deportista: sin errores de JavaScript'+(errs.length?': '+errs.join(' | '):''));await ctx.close();

 // ---------- Entrenador ----------
 ({ctx,pg,log,errs}=await abrir(b,base,'ent'));
 ok(await pg.evaluate(()=>document.querySelector('#tabs .mid')?.dataset.go==='timer'),'Entrenador: el Timer sigue en el centro');
 await clk(pg,'#tabs [data-go="reservar"]');await pg.waitForTimeout(300);
 // Pasar lista: descargar la lista de asistencia en PDF y Excel
 await pg.evaluate(()=>{const b=[...document.querySelectorAll('#view [data-list]')].find(x=>x.closest('.cls').innerText.includes('11:30'));b&&b.click()});await pg.waitForTimeout(400);t=await txt(pg);
 ok(/Pasar lista/.test(t)&&/1 apuntados/.test(t)&&await pg.evaluate(()=>!!document.querySelector('[data-exp^="lista|"][data-exp$="|pdf"]')&&!!document.querySelector('[data-exp^="lista|"][data-exp$="|xlsx"]')),'Pasar lista: botones para descargar en PDF y Excel');
 await clk(pg,'#view .rg [data-pi],#view [data-pi]');await pg.waitForTimeout(300);await clk(pg,'#view [data-pres]');await pg.waitForTimeout(600);
 let dl=pg.waitForEvent('download');await clk(pg,'[data-exp^="lista|"][data-exp$="|pdf"]');let f=await dl;let buf=fs.readFileSync(await f.path());
 ok(/^Asistencia_Kickboxing_manana_2027-01-13_11h30\.pdf$/.test(f.suggestedFilename())&&buf.slice(0,5).toString()==='%PDF-'&&/LISTA DE ASISTENCIA/.test(buf.toString('latin1'))&&/Prueba Real/.test(buf.toString('latin1')),'Lista de asistencia en PDF ('+f.suggestedFilename()+')');
 dl=pg.waitForEvent('download');await clk(pg,'[data-exp^="lista|"][data-exp$="|xlsx"]');f=await dl;buf=fs.readFileSync(await f.path());
 ok(/\.xlsx$/.test(f.suggestedFilename())&&buf.slice(0,2).toString()==='PK'&&buf.toString('utf8').includes('Prueba Real')&&buf.toString('utf8').includes('Presente'),'Lista de asistencia en Excel con quién estuvo presente');
 await clk(pg,'#tabs [data-go="social"]');await pg.waitForTimeout(400);
 ok(await pg.evaluate(()=>[...document.querySelectorAll('#av-d option')].map(o=>o.value).join())==='clase:1','Entrenador: destinatarios de los avisos');
 await pg.fill('#av-t','Prueba');await pg.evaluate(()=>document.getElementById('avf').requestSubmit());await pg.waitForTimeout(500);
 ok(log.some(l=>/\/rpc\/enviar_aviso .*"p_titulo":"Prueba"/.test(l)),'Entrenador: el aviso se envía de verdad al servidor');
 ok(!errs.length,'Entrenador: sin errores de JavaScript'+(errs.length?': '+errs.join(' | '):''));await ctx.close();

 // ---------- Administrador ----------
 ({ctx,pg,log,errs}=await abrir(b,base,'adm'));
 await clk(pg,'#tabs [data-aseg="stats"]');await pg.waitForTimeout(400);t=await txt(pg);
 ok(!/\b610\b/.test(t)&&!t.includes('82 %'),'Estadística sin ingresos ni asistencia inventados');
 await clk(pg,'#tabs [data-aseg="pagos"]');await pg.waitForTimeout(300);t=await txt(pg);
 ok(await pg.evaluate(()=>document.querySelector('#cobk')?.selectedOptions[0].text)==='Enero 2027','Pagos muestra el mes en curso');
 ok(await pg.evaluate(()=>[...document.querySelectorAll('#view *')].every(e=>e.getBoundingClientRect().right<=innerWidth+1)),'Nada se sale de la pantalla');
 await clk(pg,'#tabs [data-aseg="coach"]');await pg.waitForTimeout(400);t=await txt(pg);
 ok(/Administradores/i.test(t)&&/Dar rol de administrador/i.test(t)&&await pg.evaluate(()=>!!document.querySelector('#nad')),'Entrenadores: sección para dar el rol de administrador');
 await pg.selectOption('#nad','new');await pg.fill('#nad-em','nuevo@correo.es');await clk(pg,'[data-newadm]');await pg.waitForTimeout(800);
 ok(log.some(l=>/\/rpc\/crear_invitacion .*"para_rol":"adm"/.test(l)),'Invitar a un administrador nuevo crea una invitación de administrador');
 await clk(pg,'#tabs [data-go="social"]');await pg.waitForTimeout(400);
 ok(await pg.evaluate(()=>[...document.querySelectorAll('#av-d option')].map(o=>o.value).join())==='todos,entrenadores,clase:1,socio','Administrador: destinatarios de los avisos');
 await pg.fill('#av-t','Prueba');await pg.evaluate(()=>document.getElementById('avf').requestSubmit());await pg.waitForTimeout(500);
 ok(log.some(l=>/\/rpc\/enviar_aviso .*"p_titulo":"Prueba"/.test(l)),'Administrador: el aviso se envía de verdad al servidor');
 ok(!errs.length,'Administrador: sin errores de JavaScript'+(errs.length?': '+errs.join(' | '):''));await ctx.close();
}catch(e){ok(false,'Error en la prueba: '+e.message)}
await b.close();srv.close();console.log(fail?`\n${fail} pruebas fallan`:'\nTodo correcto');process.exit(fail?1:0)})();
