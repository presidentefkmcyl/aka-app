// Prueba: en Socios › Buscar deportistas se indica quién tiene la app activa (ficha enlazada a una cuenta,
// la suya o la de su tutor), qué datos le faltan, y se puede filtrar por «Con app» y «Sin app».
// Ejecutar: node tests/app_activa.e2e.js   (requiere Playwright: npm i -D playwright)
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
  if(p.endsWith('/socios'))return J(SOC.map(([id,nombre,apellidos,dni])=>({id,user_id:id===5||id===6?'c'+id:null,tutor_id:id===8?'c8':null,nombre,apellidos,dni:id===6||id===8?null:dni,domicilio:'',movil:'600000000',email:'',baja:false,menor:id===8,sexo:'M',nacimiento:'1990-01-01',datos:{},pago_desde:'2026-12-01'})));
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


const filas=pg=>pg.evaluate(()=>Object.fromEntries([...document.querySelectorAll('#view [data-socio]')].map(b=>[b.querySelector('b').innerText,b.innerText.replace(/\s+/g,' ')])));
(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port;const b=await chromium.launch();
try{
 const {ctx,pg,errs}=await abrir(b,base,'adm');
 await clk(pg,'#view [data-aseg="socios"]');await pg.waitForTimeout(400);
 await pg.evaluate(()=>document.querySelectorAll('#view details[data-ag]').forEach(d=>d.open=true));
 let F=await filas(pg);const on=n=>/App activa/.test(F[n]||'');
 ok(on('Ana Pérez')&&on('Bruno Gil'),'Quien tiene cuenta sale con «App activa»');
 ok(on('David Sanz (menor)'),'El menor sale activo si ha entrado su tutor');
 ok(F['Carla Ruiz']&&F['Elena Mora']&&!on('Carla Ruiz')&&!on('Elena Mora'),'Quien no ha entrado no lleva la marca');
 ok(/Falta: DNI/.test(F['Bruno Gil'])&&!/Falta/.test(F['Ana Pérez']),'Se avisa del DNI que falta, solo a quien le falta');
 ok(!/Falta/.test(F['David Sanz (menor)']),'A un menor no se le pide el DNI');
 ok(/Todos · 5/.test(await txt(pg))&&/Con app · 3/.test(await txt(pg))&&/Sin app · 2/.test(await txt(pg)),'Los contadores cuadran');
 if(process.env.SHOT){await pg.evaluate(()=>document.querySelector('#aq').scrollIntoView());await pg.screenshot({path:process.env.SHOT})}
 await clk(pg,'#view [data-appfil="si"]');await pg.waitForTimeout(300);
 ok(/3 deportistas en todas/.test(await txt(pg)),'El filtro «Con app» deja solo a los activos');
 await clk(pg,'#view [data-appfil="no"]');await pg.waitForTimeout(300);F=await filas(pg);
 ok(Object.keys(F).sort().join()==='Carla Ruiz,Elena Mora','El filtro «Sin app» deja solo a los que faltan');
 await clk(pg,'#view [data-appfil=""]');await pg.waitForTimeout(300);
 ok(/5 deportistas en todas/.test(await txt(pg)),'«Todos» quita el filtro');
 ok(await pg.evaluate(()=>[...document.querySelectorAll('#view *')].every(e=>e.getBoundingClientRect().right<=innerWidth+1)),'Nada se sale de la pantalla');
 await clk(pg,'#view [data-socio="0"]');await pg.waitForTimeout(300);
 ok(/App activa/.test(await txt(pg)),'La marca sale también en la ficha');
 ok(!errs.length,'Sin errores de JavaScript'+(errs.length?': '+errs.join(' | '):''));await ctx.close();
}catch(e){ok(false,'Error en la prueba: '+e.message)}
await b.close();srv.close();console.log(fail?`\n${fail} pruebas fallan`:'\nTodo correcto');process.exit(fail?1:0)})();
