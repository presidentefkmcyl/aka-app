// Pruebas defensivas de la app AKA. Ejecutar: node tests/seguridad.test.js [ruta/index.html]
// Requiere Playwright (npm i -D playwright). Carga la app, mete datos maliciosos y recorre todas las pantallas.
const {chromium}=require('playwright');const fs=require('fs'),path=require('path'),http=require('http');
const ROOT=path.dirname(path.resolve(process.argv[2]||path.join(__dirname,'..','index.html')));
const srv=http.createServer((q,r)=>{const f=path.join(ROOT,decodeURIComponent(q.url.split('?')[0]).replace(/^\/+/,'')||'index.html');if(!f.startsWith(ROOT)||!fs.existsSync(f)){r.statusCode=404;return r.end()}r.end(fs.readFileSync(f))});
const PAY='<img src=x onerror="window.__xss=(window.__xss||0)+1">';
const HOOK=`window.__t={get st(){return st},MEM,CO,PR,EV,DI,render};`;
(async()=>{await new Promise(r=>srv.listen(0,r));const port=srv.address().port;
const html=fs.readFileSync(path.join(ROOT,'index.html'),'utf8').replace(/render\(\);(newsLoad\(\);)?\n\}\n<\/script>/,m=>m.replace("\n}",""+HOOK+"\n}"));
const tmp=path.join(ROOT,'__test.html');fs.writeFileSync(tmp,html);
const b=await chromium.launch(),p=await b.newPage(),errs=[];p.on('pageerror',e=>errs.push(e.message));
let fail=0;const ok=(c,m)=>{console.log((c?'✓ ':'✗ ')+m);if(!c)fail++};
try{await p.goto(`http://localhost:${port}/__test.html`);await p.waitForTimeout(800);
const res=await p.evaluate(PAY=>{const T=window.__t,st=T.st;
 // 1) XSS almacenado: un deportista, un entrenador, un artículo y un evento con nombre malicioso
 T.MEM[2].n='Laura '+PAY;T.CO[0].n='Javier '+PAY;T.CO[0].a=PAY;T.PR[0].n='Guantes '+PAY;T.EV[0].n='Examen '+PAY;
 T.MEM[2].byCoach={c:PAY,w:PAY,t:'hoy'};
 const views=[];st.auth=null;
 for(const [role,tabs] of [['adm',['inicio','reservar','social','perfil']],['ent',['inicio','reservar','social','perfil']],['dep',['inicio','reservar','social','perfil','licencia','cuotas','equipate','ficha']]]){st.role=role;st.adm=role==='adm';st.co=0;
  for(const t of tabs){st.tab=t;st.sub=null;try{T.render();views.push(role+':'+t)}catch(e){views.push('ERR '+role+':'+t+' '+e.message)}
   if(role==='adm'&&t==='inicio')for(const seg of ['socios','mod','pagos','stats','coach','hor','ev','shop','log']){st.aseg=seg;try{T.render();views.push('adm:'+seg)}catch(e){views.push('ERR adm:'+seg+' '+e.message)}}}}
 return {views};},PAY);
await p.waitForTimeout(500);
const x=await p.evaluate(()=>window.__xss||0);
ok(!res.views.some(v=>v.startsWith('ERR')),'Todas las pantallas se pintan sin errores ('+res.views.length+')');
ok(x===0,'Ningún nombre malicioso ejecuta código (XSS bloqueado), ejecuciones: '+x);
ok(errs.length===0,'Sin errores de JavaScript'+(errs.length?': '+errs.join(' | '):''));
// 2) Secretos: no hay claves, tokens ni contraseñas escritas en el código
const src=fs.readFileSync(path.join(ROOT,'index.html'),'utf8');
// «apikey:SBCFG.key» es la clave pública de Supabase (puede estar en el cliente); la clave secreta y la service_role no
ok(!/(api[_-]?key\s*[:=]\s*['"]|secret|service_role|sb_secret_|bearer\s+[a-z0-9]|sk-[a-z0-9]{10}|password\s*[:=]\s*['"][^'"]+)/i.test(src),'No hay secretos escritos en el código');
// 3) El rol de administrador NO debe poder obtenerse solo escribiendo el email (fallará hasta que haya backend)
const p2=await b.newPage();await p2.goto(`http://localhost:${port}/__test.html`);await p2.waitForTimeout(500);
await p2.evaluate(()=>{localStorage.setItem('aka_role','adm');localStorage.setItem('aka_bio','1')});await p2.reload();await p2.waitForTimeout(500);
const esc=await p2.evaluate(()=>{const b=document.querySelector('[data-bio]');if(b)b.click();return new Promise(r=>setTimeout(()=>r(window.__t.st.role),1500))});
ok(esc!=='adm','Editar localStorage no da rol de administrador (pendiente: requiere backend)');
// 4) C-1: el email del administrador con una contraseña cualquiera NO entra; con la buena (variable ADMIN_PW) sí
const p3=await b.newPage();await p3.goto(`http://localhost:${port}/__test.html`);await p3.waitForTimeout(500);
const tryLogin=async pw=>{await p3.evaluate(()=>{localStorage.removeItem('aka_lk');const t=window.__t;t.st.auth='login';t.st.adm=false;t.st.admOk=false;t.render()});await p3.fill('#af input[type=email]','avilakickboxing@gmail.com');await p3.fill('#af input[type=password]',pw);await p3.evaluate(()=>document.querySelector('#af button.btn').click());await p3.waitForTimeout(1200);return p3.evaluate(()=>window.__t.st.adm===true&&window.__t.st.auth==null)};
ok(!(await tryLogin('cualquiera123')),'El email del administrador con contraseña falsa no entra');
ok(!(await tryLogin('')),'El email del administrador sin contraseña no entra');
if(process.env.ADMIN_PW)ok(await tryLogin(process.env.ADMIN_PW),'Con la contraseña correcta sí entra');
// 5) C-1: sin servidor nadie entra como administrador con ninguna contraseña (no hay huella en el código)
for(let i=0;i<3;i++){await p3.evaluate(()=>{const t=window.__t;t.st.auth='login';t.render()});await p3.fill('#af input[type=email]','avilakickboxing@gmail.com');await p3.fill('#af input[type=password]','prueba'+i);await p3.evaluate(()=>document.querySelector('#af button.btn').click());await p3.waitForTimeout(500)}
ok(await p3.evaluate(()=>!window.__t.st.adm)&&!/ADMPW|PBKDF2',\s*hash/.test(src),'Sin servidor nadie entra como administrador y no hay huella de su contraseña en el código');
// 6) La contraseña no está escrita en claro en el código (solo su huella PBKDF2)
ok(!process.env.ADMIN_PW||!src.includes(process.env.ADMIN_PW),'La contraseña no aparece en claro en el código');
// 7) Botón Administrador del panel lateral no da acceso sin contraseña
await p3.evaluate(()=>{const t=window.__t;t.st.auth=null;t.st.role='dep';t.st.adm=false;t.st.admOk=false;t.render();document.getElementById('r-adm').click()});
ok(await p3.evaluate(()=>!window.__t.st.adm&&window.__t.st.auth==='login'),'El botón «Administrador» pide la contraseña');
}finally{await b.close();srv.close();fs.unlinkSync(tmp)}
console.log(fail?`\n${fail} prueba(s) fallan`:'\nTodas las pruebas pasan');process.exit(fail?1:0)})();
