-- Pruebas de proteccion_alta_2026-12-28.sql. Ejecutar SOLO en una base de PRUEBAS, después de los demás SQL. No deja nada guardado.
\set ON_ERROR_STOP 1
begin;
insert into auth.users(id,email,email_confirmed_at,created_at,raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000b1','robot@test',now(),now(),jsonb_build_object('nombre',repeat('x',5000))),
 ('00000000-0000-0000-0000-0000000000b2','aprobado@test',now(),now(),'{}'),
 ('00000000-0000-0000-0000-0000000000b3','viejo@test',null,now()-interval '40 days','{}'),
 ('00000000-0000-0000-0000-0000000000b4','reciente@test',null,now()-interval '5 days','{}'),
 ('00000000-0000-0000-0000-0000000000b5','invitado@test',null,now()-interval '40 days','{}'),
 ('00000000-0000-0000-0000-0000000000b6','confirmado@test',now(),now()-interval '40 days','{}');
update perfiles set aprobado=true where email='aprobado@test';
insert into invitaciones(codigo_hash,rol,email) values ('prueba-hash','dep','Invitado@test');
grant select,insert,update,delete on all tables in schema storage to authenticated;
create temp table res(prueba text, ok boolean);grant all on res to authenticated;
create function pg_temp.como(u text) returns void language plpgsql as $$ begin perform set_config('request.jwt.claim.sub', u, true); execute 'set local role authenticated'; end $$;
create function pg_temp.entra(q text) returns boolean language plpgsql as $$ begin execute q; return true; exception when insufficient_privilege or check_violation then return false; end $$;
insert into res select 'El nombre del registro se recorta', (select length(nombre)=120 from perfiles where email='robot@test');
select pg_temp.como('00000000-0000-0000-0000-0000000000b1');
insert into res select 'Solicitud NO admite: '||k, not pg_temp.entra(format('insert into solicitudes(user_id,datos) values (auth.uid(),%L)', v)) from (values
 ('una lista','[]'),('mods de texto','{"mods":"Kickboxing"}'),('mods con objetos','{"mods":[{"a":1}]}'),('nombre que no es texto','{"n":{"x":1}}'),('fecha inventada','{"f":"mañana"}'),('tutor de texto','{"tutor":"si"}'),
 ('nombre enorme','{"n":"'||repeat('x',300)||'"}'),('datos enormes','{"zz":"'||(select string_agg(md5(i::text),'') from generate_series(1,400) i)||'"}')) t(k,v);
insert into res select 'Sin aprobar NO sube fotos', not pg_temp.entra($$insert into storage.objects(bucket_id,name) values('fotos',auth.uid()||'/a.jpg')$$);
insert into res select 'Sin aprobar NO sube documentos', not pg_temp.entra($$insert into storage.objects(bucket_id,name) values('documentos',auth.uid()||'/a.pdf')$$);
insert into res select 'La solicitud normal de la app SÍ entra', pg_temp.entra($$insert into solicitudes(user_id,datos) values (auth.uid(),'{"basica":true,"n":"Ana","a":"Pérez","f":"2015-02-01","mv":"600 000 000","mods":["Kickboxing","Boxeo"],"ya":true,"tutor":true,"tn":"Luis Pérez"}')$$);
reset role;select pg_temp.como('00000000-0000-0000-0000-0000000000b2');
insert into res select 'Aprobado SÍ sube su foto', pg_temp.entra($$insert into storage.objects(bucket_id,name) values('fotos',auth.uid()||'/a.jpg')$$);
insert into res select 'Aprobado NO sube fotos a la carpeta de otro', not pg_temp.entra($$insert into storage.objects(bucket_id,name) values('fotos','00000000-0000-0000-0000-0000000000b1/a.jpg')$$);
insert into res select 'Un usuario NO puede lanzar la limpieza', not pg_temp.entra('select limpiar_cuentas_sin_confirmar()');
reset role;
insert into res select 'Limpieza: borra una cuenta', limpiar_cuentas_sin_confirmar()=1;
insert into res select 'Limpieza: solo la vieja sin confirmar ni invitar', (select array_agg(split_part(email,'@',1) order by email) from auth.users where email like '%@test')=array['aprobado','confirmado','invitado','reciente','robot'];
select (case when ok then '✓ ' else '✗ ' end)||prueba as resultado from res;
select count(*) filter (where ok) || ' de ' || count(*) || ' pasan' as total from res;
rollback;
