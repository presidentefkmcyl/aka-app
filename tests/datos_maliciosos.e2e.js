// Prueba defensiva con el servidor simulado: TODOS los textos que llegan de la base de datos traen código malicioso.
// Ejecutar: node tests/datos_maliciosos.e2e.js   (requiere Playwright)
// Recorre la app como deportista, tutor, entrenador y administrador pulsando cada botón y comprueba que nada se ejecuta.
const {chromium}=require('playwright');const fs=require('fs'),path=require('path'),http=require('http');
const ROOT=path.resolve(__dirname,'..');
const srv=http.createServer((q,r)=>{const f=path.join(ROOT,decodeURIComponent(q.url.split('?')[0]).replace(/^\/+/,'')||'index.html');if(!f.startsWith(ROOT)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.statusCode=404;return r.end()}
 const t={'.html':'text/html','.js':'text/javascript','.css':'text/css','.png':'image/png','.jpg':'image/jpeg','.woff2':'font/woff2'}[path.extname(f)]||'application/octet-stream';r.setHeader('content-type',t);r.end(fs.readFileSync(f))});
let fail=0;const ok=(c,m)=>{console.log((c?'✓ ':'✗ ')+m);if(!c)fail++};
const U='11111111-1111-1111-1111-111111111111',U2='22222222-2222-2222-2222-222222222222',NOW=new Date('2027-01-13T10:00:00+01:00');
// Cierra comillas y etiquetas; cada campo lleva su nombre para saber cuál falla
const P=k=>`z'"></b></option></select><img src=x data-pwn="${k}" onerror="(window.__pwn=window.__pwn||{})['${k}']=1">`;
const datos=rol=>({
 perfiles:[{id:U,rol,aprobado:true,nombre:P('perfiles.nombre'),email:'prueba@correo.es',foto_path:null,ficha:{n:P('ficha.n'),a:P('ficha.a'),dni:P('ficha.dni'),mv:P('ficha.mv'),dir:P('ficha.dir')},creado:'2026-12-01'},
  {id:U2,rol:'ent',aprobado:true,nombre:P('entrenador.nombre'),email:P('entrenador.email'),foto_path:null,ficha:{n:P('ent.ficha.n')},creado:'2026-12-01'}],
 pendientes:[{id:'33333333-3333-3333-3333-333333333333',rol:'dep',aprobado:false,nombre:P('pend.nombre'),email:P('pend.email'),creado:'2027-01-10'},{id:'44444444-4444-4444-4444-444444444444',rol:'dep',aprobado:false,nombre:'',email:'raro@correo.es',creado:'2027-01-10'}],
 // la segunda solicitud trae los campos con un tipo que la app no espera
 solicitudes:[{user_id:'33333333-3333-3333-3333-333333333333',datos:{n:P('sol.n'),a:P('sol.a'),tn:P('sol.tn'),mv:P('sol.mv'),f:'2015-01-01',tutor:true,ya:true,mods:[P('sol.mods'),'Kickboxing']},creado:'2027-01-10'},{user_id:'44444444-4444-4444-4444-444444444444',datos:{n:{x:1},a:7,f:'no-es-fecha',mods:'Kickboxing',tn:[1],mv:9,tutor:'si'},creado:'2027-01-10'}],
 altas_familia:[{id:1,user_id:U,datos:{n:P('af.n'),a:P('af.a'),f:'2015-01-01',mods:[P('af.mods')],rel:P('af.rel')},creado:'2027-01-10'}],
 modalidades:[{id:1,nombre:'Kickboxing'},{id:2,nombre:'Boxeo'}],
 socios:[{id:5,user_id:rol==='tut'?null:U,tutor_id:rol==='tut'?U:null,nombre:P('socios.nombre'),apellidos:P('socios.apellidos'),dni:P('socios.dni'),domicilio:P('socios.domicilio'),movil:P('socios.movil'),email:P('socios.email'),tutor_nombre:P('socios.tutor'),baja:false,menor:rol==='tut',sexo:'M',nacimiento:rol==='tut'?'2015-01-01':'1990-01-01',datos:{tn:P('datos.tn'),te:P('datos.te'),tm:P('datos.tm'),colegio:P('datos.colegio'),seguro:P('datos.seguro'),origen:P('datos.origen'),categoria:P('datos.categoria'),rel:P('datos.rel'),pt:P('datos.pt'),loc:P('datos.loc'),cp:P('datos.cp'),ciu:P('datos.ciu'),pais:P('datos.pais')},pago_desde:'2026-12-01',familia_id:1,cuota_especial:17.5},
  {id:6,user_id:null,tutor_id:U,nombre:P('socio2.nombre'),apellidos:P('socio2.apellidos'),baja:false,menor:true,nacimiento:'2014-01-01',datos:{},pago_desde:'2026-12-01',familia_id:1,cuota_especial:17.5}],
 socio_modalidad:[{socio_id:5,modalidad_id:1,principal:true},{socio_id:6,modalidad_id:1,principal:true}],
 entrenador_modalidad:[{entrenador_id:U2,modalidad_id:1},...(rol==='ent'?[{entrenador_id:U,modalidad_id:1}]:[])],
 familias:[{id:1,nombre:P('familias.nombre'),cuota:35}],
 pagos:[{id:1,socio_id:5,mes:'2026-12-01',importe:35,metodo:'efectivo',marcado_por:U2,creado:'2026-12-02'}],
 pagos_historial:[{id:1,accion:'marcado',pago_id:1,socio_id:5,socio:P('hist.socio'),mes:'2026-12-01',importe:35,metodo:'efectivo',marcado_por:U2,hecho_por:U2,hecho_en:'2026-12-02'}],
 roles_historial:[{id:1,usuario:U2,email:P('rh.email'),rol_antes:'dep',rol_nuevo:'ent',hecho_por:U,hecho_en:'2026-12-02'}],
 clases:[{id:1,dia:2,pos:0,hora_ini:'20:30',hora_fin:'21:30',nombre:P('clases.nombre'),color:'#ff3b3b',plazas:9,etiqueta:P('clases.etiqueta'),modalidades:[1],especial:false,borrada:false}],
 reservas:[{clase_id:1,fecha:'2027-01-13',socio_id:5}],cancelaciones:[{clase_id:1,fecha:'2027-01-20',motivo:P('cancel.motivo')}],lista_espera:[],
 avisos:[{id:1,tipo:'club',titulo:P('avisos.titulo'),cuerpo:P('avisos.cuerpo'),creado:'2027-01-12T10:00:00Z',leido:false}],
 eventos:['grados','competicion'].map((tipo,i)=>({id:i+1,nombre:P('eventos.nombre'),fecha:'2027-02-10',hora:P('eventos.hora'),lugar:P('eventos.lugar'),info:P('eventos.info'),precio:10,plazas:30,activo:true,tipo,modalidades:[1],creado_por:i?U:U2,precios:null,diploma_texto:P('eventos.diploma'),diploma_path:null,diploma_y:50})),
 inscripciones_evento:[{evento_id:1,socio_id:5,cinturon:P('ins.cinturon'),escala:'adulto',precio:10,aprobado:false}],
 productos:[{id:1,nombre:P('prod.nombre'),precio:10,descr:P('prod.descr'),tallas:[P('prod.talla')],foto_path:null,activo:true}],
 pedidos:[{id:1,socio_id:5,producto_id:1,talla:P('ped.talla'),cantidad:1,atendido:false,creado:'2027-01-10'}],
 licencias:[{id:1,socio_id:5,temporada:2027,tipo:'kb',datos:{x:P('lic.datos')},tasa:10,pagada:false}],
 firmas:[{socio_id:5,doc:P('firmas.doc'),pdf_path:P('firmas.path'),sha256:'a'.repeat(64),firmado_en:'2027-01-02'}],pausas:[]});
(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port,b=await chromium.launch();
await Promise.all(['dep','tut','ent','adm'].map(async rol=>{const D=datos(rol),errs=[];
 const ctx=await b.newContext({viewport:{width:390,height:844},timezoneId:'Europe/Madrid',locale:'es-ES',permissions:['clipboard-read','clipboard-write']});
 await ctx.addInitScript(([id,e])=>{localStorage.setItem('sb-rxsreuvovnxpoeckoacn-auth-token',JSON.stringify({access_token:'x.y.z',refresh_token:'r',expires_at:e,expires_in:3600,token_type:'bearer',user:{id,aud:'authenticated',role:'authenticated',email:'prueba@correo.es',user_metadata:{pw_ok:true},app_metadata:{}}}));window.print=()=>{};window.open=()=>null},[U,Math.floor(NOW/1000)+3600*24*365]);
 await ctx.route(/fkmcyl\.com/,r=>r.abort());
 await ctx.route(/supabase\.co/,async r=>{const q=r.request(),u=new URL(q.url()),p=u.pathname,m=q.method(),H={'access-control-allow-origin':'*','access-control-allow-headers':'*','access-control-allow-methods':'*'};
  const J=o=>r.fulfill({status:200,contentType:'application/json',body:JSON.stringify(o),headers:H});if(m==='OPTIONS')return r.fulfill({status:200,headers:H});
  if(p.startsWith('/auth/v1/user'))return J({id:U,aud:'authenticated',email:'prueba@correo.es',user_metadata:{pw_ok:true},app_metadata:{}});if(p.startsWith('/auth/')||p.startsWith('/storage/')||p.startsWith('/functions/'))return J({});
  if(p.includes('/rpc/'))return J(/ocupacion|espera_info/.test(p)?[]:null);
  const t=p.split('/').pop(),one=/object/.test(q.headers()['accept']||'');let L=D[t]||[];if(t==='perfiles'&&u.searchParams.get('aprobado')==='eq.false')L=D.pendientes;if(m!=='GET')return J(one?null:[]);return J(one?L[0]||null:L)});
 const pg=await ctx.newPage();await pg.clock.install({time:NOW});pg.on('pageerror',e=>errs.push(e.message));pg.on('dialog',d=>d.dismiss());
 await pg.goto(base+'/index.html?sb=1',{waitUntil:'domcontentloaded'});await pg.waitForTimeout(1500);
 const pwn=new Set();let clics=0;
 const mira=async()=>(await pg.evaluate(()=>[...Object.keys(window.__pwn||{}),...[...document.querySelectorAll('img[data-pwn]')].map(i=>i.dataset.pwn)])).forEach(x=>pwn.add(x));
 // Recorrido en anchura: cada tipo de botón (atributo data-*) se pulsa una vez desde cada pantalla principal
 const base0=rol==='adm'?['home','socios','alta','mas','como','grados','mod','pagos','coach','hor','ev','stats','shop','log'].map(x=>['inicio',x]):[];
 const pant=[...['inicio','reservar',...(rol==='ent'?['alumnos']:[]),'social','perfil','timer'].map(x=>[x,null]),...base0];const hechos=new Set();
 const ir=([t,s])=>pg.evaluate(([t,s])=>{const S=document.getElementById('sheet');S&&S.classList.remove('on');const c=q=>{const e=document.querySelector(q);if(e)e.click()};c('#tabs [data-go="'+t+'"]');c('#tabs [data-go="'+t+'"]');if(s)c('[data-aseg="'+s+'"]')},[t,s]);
 for(const pn of pant){await ir(pn);await pg.waitForTimeout(120);await mira();
  const L=await pg.evaluate(()=>[...document.querySelectorAll('#view button,#view a[data-go],#view [data-go],#view summary')].flatMap(e=>[...e.attributes].filter(a=>/^data-/.test(a.name)).map(a=>[a.name,a.value])));
  for(const [k,v] of L){const id=pn.join()+k+(/^data-(go|aseg|sub|pi|cal)$/.test(k)?v:'');if(hechos.has(id)||/logout|salir|pwn/.test(k+v))continue;hechos.add(id);
   await ir(pn);const dio=await pg.evaluate(([k,v])=>{const e=[...document.querySelectorAll('#view ['+k+']')].find(x=>x.getAttribute(k)===v);if(!e)return false;e.click();document.querySelectorAll('details').forEach(d=>d.open=true);return true},[k,v]);if(dio){clics++;await pg.waitForTimeout(40);await mira();
    // un segundo nivel: lo que haya aparecido en la hoja emergente
    await pg.evaluate(()=>{const s=document.querySelector('#sheet.on button:not([data-close])');if(s)s.click()});await pg.waitForTimeout(20);await mira()}}}
 ok(clics>10,rol+': pantallas recorridas ('+clics+' botones)');
 ok(!pwn.size,rol+': ningún texto del servidor se convierte en código'+(pwn.size?': '+[...pwn].join(', '):''));
 ok(!errs.length,rol+': sin errores de JavaScript'+(errs.length?': '+[...new Set(errs)].slice(0,6).join(' | '):''));
 if(rol==='adm'){await ir(['inicio','alta']);await pg.waitForTimeout(400);ok(await pg.evaluate(()=>/raro@correo\.es/.test(document.body.innerText)),'adm: una solicitud mal formada no rompe la lista de altas')}
 await ctx.close()}));
await b.close();srv.close();console.log(fail?`\n${fail} prueba(s) fallan`:'\nTodo correcto');process.exit(fail?1:0)})().catch(e=>{console.error(e);process.exit(1)});
