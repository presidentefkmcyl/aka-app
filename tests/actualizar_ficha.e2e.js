// Solicitudes de alta de alguien que ya tenía ficha (con o sin cuenta). Servidor simulado, datos inventados.
// Ejecutar: node tests/actualizar_ficha.e2e.js   (requiere Playwright)
const {chromium}=require('playwright');const fs=require('fs'),path=require('path'),http=require('http');
const ROOT=path.resolve(__dirname,'..');
const srv=http.createServer((q,r)=>{const f=path.join(ROOT,decodeURIComponent(q.url.split('?')[0]).replace(/^\/+/,'')||'index.html');if(!f.startsWith(ROOT)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.statusCode=404;return r.end()}
 r.setHeader('content-type',{'.html':'text/html','.js':'text/javascript','.css':'text/css','.png':'image/png','.jpg':'image/jpeg','.woff2':'font/woff2'}[path.extname(f)]||'application/octet-stream');r.end(fs.readFileSync(f))});
let fail=0;const ok=(c,m)=>{console.log((c?'✓ ':'✗ ')+m);if(!c)fail++};
const id=n=>String(n).repeat(8)+'-0000-0000-0000-000000000000',ADM=id(1),VIEJA=id(2),NOW=new Date('2027-01-13T10:00:00+01:00');
const S=(o)=>({user_id:null,tutor_id:null,dni:null,movil:null,email:null,baja:false,menor:false,sexo:'M',datos:{},pago_desde:'2026-12-01',...o});
const SOCIOS=()=>[
 S({id:50,user_id:VIEJA,nombre:'Pablo Ruiz de',apellidos:'la Torre',nacimiento:'2005-03-04',movil:'600111222',email:'pablo.viejo@correo.es',datos:{mv:'600111222',loc:'Ávila'}}),
 S({id:51,nombre:'Marta',apellidos:'Gil',nacimiento:null,movil:'600333444',email:'marta.vieja@correo.es'}),
 S({id:52,nombre:'Nora',apellidos:'Sanz Vela',nacimiento:'1999-01-01'}),
 S({id:53,nombre:'Hugo',apellidos:'Peña Rey',nacimiento:'2015-05-05',menor:true,tutor_id:VIEJA,tutor_nombre:'Luis Peña',movil:'600555666'})];
const sol=(u,n,a,f,mv,x={})=>({user_id:u,datos:{basica:true,n,a,f,mv,mods:['Kickboxing'],ya:true,tutor:false,tn:'',...x}});
const foto=pg=>pg.evaluate(()=>{const l=document.getElementById('lockov');if(l)l.remove();const s=document.querySelector('[data-sbok]');if(s)s.scrollIntoView({block:'center'})});
async function abrir(b,base,s,quitarFalla){const ctx=await b.newContext({viewport:{width:390,height:844},timezoneId:'Europe/Madrid',locale:'es-ES'}),u={id:ADM,aud:'authenticated',role:'authenticated',email:'admin@correo.es',user_metadata:{pw_ok:true},app_metadata:{}};
 await ctx.addInitScript(([u,e])=>localStorage.setItem('sb-rxsreuvovnxpoeckoacn-auth-token',JSON.stringify({access_token:'x.y.z',refresh_token:'r',expires_at:e,expires_in:3600,token_type:'bearer',user:u})),[u,Math.floor(NOW/1000)+3e7]);
 const log=[],socios=SOCIOS();
 await ctx.route(/fkmcyl\.com/,r=>r.abort());
 await ctx.route(/supabase\.co/,r=>{const q=r.request(),U=new URL(q.url()),p=U.pathname,m=q.method(),H={'access-control-allow-origin':'*','access-control-allow-headers':'*','access-control-allow-methods':'*'};
  const J=(o,c=200)=>r.fulfill({status:c,contentType:'application/json',body:JSON.stringify(o),headers:H});if(m==='OPTIONS')return r.fulfill({status:200,headers:H});
  if(p.startsWith('/auth/v1/user'))return J(u);if(p.startsWith('/auth/')||p.startsWith('/storage/'))return J({});
  const one=/object/.test(q.headers().accept||''),t=p.split('/').pop();
  if(m!=='GET'&&!/ocupacion|espera_info/.test(t))log.push({m,t,q:U.search,b:q.postData()?JSON.parse(q.postData()):null});
  if(t==='quitar_cuenta'&&quitarFalla)return J({message:'fallo de prueba'},400);
  if(p.includes('/rpc/'))return J(/ocupacion|espera_info/.test(t)?[]:null);
  const yo={id:ADM,rol:'adm',aprobado:true,nombre:'Admin',email:'admin@correo.es',ficha:{}};
  if(t==='perfiles'){if(m==='PATCH')return J([{id:s.user_id}]);if(U.searchParams.get('aprobado')==='eq.false')return J([{id:s.user_id,email:'nueva@correo.es',rol:'dep',aprobado:false,creado:'2027-01-12'}]);return J(one?yo:[yo,{id:VIEJA,rol:'dep',aprobado:true,nombre:'',email:'cuenta.vieja@correo.es',ficha:{}}])}
  if(t==='clases')return J([{id:1,dia:2,pos:0,hora_ini:'20:30',hora_fin:'21:30',nombre:'Kickboxing',color:'#ff3b3b',plazas:9,etiqueta:'',modalidades:[1],especial:false,borrada:false}]);if(t==='solicitudes')return J(m==='GET'?[s]:[]);if(t==='modalidades')return J([{id:1,nombre:'Kickboxing'}]);
  if(t==='socios')return J(m==='GET'?socios:one?{id:99}:[{id:1}]);if(t==='socio_modalidad')return J(m==='GET'?socios.map(x=>({socio_id:x.id,modalidad_id:1,principal:true})):[]);
  return J(one?null:[])});
 const pg=await ctx.newPage(),errs=[];await pg.clock.install({time:NOW});pg.on('pageerror',e=>errs.push(e.message));await pg.goto(base+'/index.html?sb=1',{waitUntil:'domcontentloaded'});
 await pg.locator('#view [data-aseg="alta"]').first().waitFor({timeout:15000});await pg.evaluate(()=>document.querySelector('#view [data-aseg="alta"]').click());
 await pg.locator('[data-sbok]').first().waitFor({timeout:15000});
 const clk=async q=>{const h=await pg.evaluate(q=>{const e=document.querySelector(q);if(e)e.click();return !!e},q);await pg.waitForTimeout(400);return h};
 return {ctx,pg,log,errs,clk,ver:q=>pg.evaluate(q=>(document.querySelector(q)||{innerText:''}).innerText,q),parche:()=>(log.find(x=>x.m==='PATCH'&&x.t==='socios')||{})}}
(async()=>{await new Promise(r=>srv.listen(0,r));const base='http://localhost:'+srv.address().port,b=await chromium.launch(),N=id(7);
const caso=async(t,s,f,qf)=>{const x=await abrir(b,base,s,qf);try{await f(x,(c,m)=>ok(c,t+': '+m));ok(!x.errs.length,t+': sin errores de JavaScript '+x.errs.join('|'))}catch(e){ok(false,t+': '+e.message)}await x.ctx.close()};
await Promise.all([
 caso('Misma persona con cuenta',sol(N,'Pablo','Ruiz de la Torre','2005-03-04','+34600999888'),async(x,k)=>{
  k(await x.clk('[data-sblink$="|50"]'),'el botón de actualizar se puede pulsar');const h=await x.ver('#sheet');if(process.env.FOTO)await foto(x.pg),await x.pg.screenshot({path:process.env.FOTO+'/actualizar.png'});
  k(/600111222/.test(h)&&/600999888/.test(h)&&/cuenta\.vieja@correo\.es/.test(h),'enseña lo de antes, lo de ahora y con qué cuenta entrará');k(!x.log.length,'no guarda nada hasta confirmar');
  await x.clk('[data-sblinkok]');const p=x.parche();k(p.b&&p.b.movil==='+34600999888'&&p.b.nombre==='Pablo'&&p.b.apellidos==='Ruiz de la Torre','guarda el móvil y el nombre nuevos');
  k(p.b&&p.b.datos.mv==='+34600999888'&&p.b.datos.loc==='Ávila','el perfil también enseñará el móvil nuevo y conserva lo demás');k(p.b&&!('user_id'in p.b)&&!('email'in p.b)&&/id=eq\.50/.test(p.q),'no cambia la cuenta ni otra ficha');
  k(x.log.some(l=>l.t==='quitar_cuenta'&&l.b.p_uid===N),'quita la cuenta repetida');k(!x.log.some(l=>l.m==='POST'&&l.t==='socios'),'no crea una ficha duplicada')}),
 caso('Hermano mellizo',sol(N,'Javier','Ruiz de la Torre','2005-03-04','600999889'),async(x,k)=>{if(process.env.FOTO)await foto(x.pg),await x.pg.screenshot({path:process.env.FOTO+'/mellizo.png',fullPage:true});
  k(!await x.clk('[data-sblink$="|50"]'),'no se puede escribir en la ficha del otro');k(/nombre no es el mismo/.test(await x.ver('#view')),'explica qué hacer');
  await x.clk('[data-sbok]');k(!x.log.length,'pide confirmar');await x.clk('[data-sbok]');k(x.log.some(l=>l.m==='POST'&&l.t==='socios'&&l.b.nombre==='Javier'&&l.b.user_id===N),'«Ficha nueva» crea su propia ficha');k(!x.parche().b,'la ficha del hermano no se toca')}),
 caso('Ficha sin cuenta',sol(N,'Marta','Gil López','1990-02-02','600333445'),async(x,k)=>{await x.clk('[data-sblink$="|51"]');k(!x.log.length,'enseña los cambios antes de guardar');await x.clk('[data-sblinkok]');const p=x.parche().b||{};
  k(p.user_id===N&&p.apellidos==='Gil López'&&p.nacimiento==='1990-02-02'&&p.movil==='600333445'&&p.email==='nueva@correo.es','enlaza y actualiza nombre, nacimiento, móvil y email');k(!x.log.some(l=>l.t==='quitar_cuenta'),'no borra la cuenta')}),
 caso('Ficha sin cuenta ni datos',sol(N,'Nora','Sanz','1999-01-01',''),async(x,k)=>{await x.clk('[data-sblink$="|52"]');const p=x.parche().b||{};k(p.user_id===N&&p.email==='nueva@correo.es','enlaza en un paso si no se pisa ningún dato');k(!('apellidos'in p)&&!('movil'in p),'un dato vacío o incompleto no borra el que había')}),
 caso('Menor con cuenta de su tutor',sol(N,'Hugo','Peña Rey','2015-05-05','600777888',{tutor:true,tn:'Luis Peña Mora'}),async(x,k)=>{await x.clk('[data-sblink$="|53"]');await x.clk('[data-sblinkok]');const l=x.parche();k(l.b&&l.b.movil==='600777888'&&l.b.tutor_nombre==='Luis Peña Mora'&&/tutor_id=eq/.test(l.q),'actualiza el móvil y el tutor')}),
 caso('Fallo al quitar la cuenta',sol(N,'Pablo','Ruiz de la Torre','2005-03-04','600999888'),async(x,k)=>{await x.clk('[data-sblink$="|50"]');await x.clk('[data-sblinkok]');k(!/✓ Ficha actualizada/.test(await x.ver('#sheet.on'))&&/no se pudo quitar/.test(await x.pg.evaluate(()=>document.body.innerText)),'lo avisa')},true)]);
await b.close();srv.close();console.log(fail?`\n${fail} prueba(s) fallan`:'\nTodo correcto');process.exit(fail?1:0)})().catch(e=>{console.error(e);process.exit(1)});
