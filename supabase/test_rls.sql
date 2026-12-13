-- Pruebas de permisos (RLS). Ejecutar en una base de PRUEBAS después de schema.sql.
-- Cada bloque simula un usuario distinto y comprueba que solo ve y hace lo que le toca.
\set ON_ERROR_STOP 1
begin;
-- usuarios de prueba
insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-00000000000a','admin@test'),('00000000-0000-0000-0000-00000000000e','ent.boxeo@test'),
 ('00000000-0000-0000-0000-00000000000d','dep1@test'),('00000000-0000-0000-0000-00000000000f','dep2@test'),
 ('00000000-0000-0000-0000-0000000000a1','nuevo@test'),('00000000-0000-0000-0000-0000000000a2','alta.admin@test'),
 ('00000000-0000-0000-0000-0000000000a3','ent.nuevo@test');
update perfiles set rol='adm',aprobado=true where email='admin@test';
update perfiles set rol='ent',aprobado=true where email='ent.boxeo@test';
update perfiles set aprobado=true where email in ('dep1@test','dep2@test');
insert into socios(id,user_id,nombre,menor,foto_path) values
 (1,'00000000-0000-0000-0000-00000000000d','Dep Uno',false,'00000000-0000-0000-0000-00000000000d/f.jpg'),
 (2,'00000000-0000-0000-0000-00000000000f','Dep Dos',false,null),
 (3,null,'Menor Tres',true,'menores/m3.jpg'),
 (4,null,'Menor Cuatro',true,'menores/m4.jpg');
insert into socio_modalidad values (1,(select id from modalidades where nombre='Boxeo'),true),(2,(select id from modalidades where nombre='Kickboxing'),true),(3,(select id from modalidades where nombre='Boxeo'),true),(4,(select id from modalidades where nombre='Kickboxing'),true);
insert into entrenador_modalidad values ('00000000-0000-0000-0000-00000000000e',(select id from modalidades where nombre='Boxeo'));
insert into storage.objects(bucket_id,name) values ('fotos','menores/m3.jpg'),('fotos','menores/m4.jpg'),('fotos','00000000-0000-0000-0000-00000000000d/f.jpg');
grant select,insert,update,delete on all tables in schema public to authenticated;
grant select,insert,update,delete on all tables in schema storage to authenticated;
grant usage on all sequences in schema public to authenticated;

create or replace function pg_temp.como(u text) returns void language plpgsql as $$ begin
  perform set_config('request.jwt.claim.sub', u, true); execute 'set local role authenticated'; end $$;
create temp table res(prueba text, ok boolean);
grant all on res to authenticated;

-- Deportista 1
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
insert into res select 'C-3 deportista solo ve su ficha', (select array_agg(id) from socios) = array[1::bigint];
insert into res select 'C-3 deportista no ve la foto del menor', not exists(select 1 from storage.objects where name='menores/m3.jpg');
do $$ begin insert into pagos(socio_id,mes,importe,metodo) values (1,'2027-01-01',35,'efectivo'); insert into res values('C-3 deportista NO puede marcarse un pago',false);
 exception when insufficient_privilege or check_violation then insert into res values('C-3 deportista NO puede marcarse un pago',true); end $$;
do $$ begin update perfiles set rol='adm' where id=auth.uid(); exception when insufficient_privilege or check_violation then null; end $$;
insert into res select 'C-1 deportista no puede hacerse admin', (select rol from perfiles where id=auth.uid())='dep';
insert into res select 'H-1 invitación inventada no vale', canjear_invitacion('ABCD1234') = false;
do $$ begin perform crear_invitacion('dep'); insert into res values('H-1 deportista no puede crear invitaciones',false);
 exception when others then insert into res values('H-1 deportista no puede crear invitaciones',true); end $$;
reset role;

-- Usuario nuevo SIN aprobar
select pg_temp.como('00000000-0000-0000-0000-0000000000a1');
insert into solicitudes(user_id,datos) values (auth.uid(),'{"n":"Nuevo"}');
insert into res select 'Alta guarda su solicitud', exists(select 1 from solicitudes where user_id=auth.uid());
do $$ begin insert into solicitudes(user_id,datos) values ('00000000-0000-0000-0000-00000000000d','{}'); insert into res values('Alta no puede crear solicitud de otro',false);
 exception when insufficient_privilege or check_violation or unique_violation then insert into res values('Alta no puede crear solicitud de otro',true); end $$;
insert into res select 'Alta sin aprobar no ve modalidades ni socios', not exists(select 1 from modalidades) and not exists(select 1 from socios);
do $$ begin update perfiles set aprobado=true where id=auth.uid(); exception when insufficient_privilege or check_violation then null; end $$;
insert into res select 'Alta no puede aprobarse sola', (select aprobado from perfiles where id=auth.uid())=false;
reset role;

-- Entrenador de Boxeo
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
insert into res select 'Entrenador no ve solicitudes de alta', not exists(select 1 from solicitudes);
insert into res select 'C-3 entrenador solo ve alumnos de Boxeo', (select array_agg(id order by id) from socios) = array[1::bigint,3];
insert into res select 'Entrenador sí ve foto del menor de su clase', exists(select 1 from storage.objects where name='menores/m3.jpg');
insert into res select 'Entrenador NO ve foto de un menor de otra modalidad', not exists(select 1 from storage.objects where name='menores/m4.jpg');
insert into pagos(socio_id,mes,importe,metodo) values (1,'2027-01-01',35,'efectivo');
insert into res select 'Entrenador marca pago en efectivo de su alumno', exists(select 1 from pagos where socio_id=1);
do $$ begin insert into pagos(socio_id,mes,importe,metodo) values (2,'2027-01-01',35,'efectivo'); insert into res values('Entrenador NO marca pago de alumno de otra modalidad',false);
 exception when insufficient_privilege or check_violation then insert into res values('Entrenador NO marca pago de alumno de otra modalidad',true); end $$;
do $$ begin insert into pagos(socio_id,mes,importe,metodo) values (3,'2027-01-01',25,'bizum_app'); insert into res values('Entrenador NO marca Bizum',false);
 exception when insufficient_privilege or check_violation then insert into res values('Entrenador NO marca Bizum',true); end $$;
reset role;

-- Admin
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
insert into res select 'Admin ve todos los socios', (select count(*) from socios)=4;
insert into res select 'Admin ve solicitudes pendientes', (select count(*) from solicitudes)=1;
insert into res select 'Admin crea invitación', length(crear_invitacion('dep'))=10;
reset role;

-- Deportista 2 canjea una invitación real de un solo uso
do $$ declare c text; begin
  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',true); c := crear_invitacion('dep');
  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000a1',true);
  insert into res values ('H-1 invitación real vale una vez', canjear_invitacion(c));
  insert into res values ('H-1 invitado queda aprobado', (select aprobado from perfiles where email='nuevo@test'));
  insert into res values ('H-1 la misma invitación no vale dos veces', not canjear_invitacion(c));
end $$;
do $$ begin perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000a1',true);
  for i in 1..5 loop perform canjear_invitacion('X'||i); end loop; insert into res values('M-3 límite de intentos',false);
  exception when raise_exception then insert into res values('M-3 límite de intentos', sqlerrm like 'Demasiados%'); end $$;

-- Alta hecha por el admin: ficha + invitación que se enlaza a la cuenta al canjearla
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
insert into socios(id,nombre,apellidos,email,movil,menor) values (5,'Alta','Desde Admin','alta.admin@test','600000000',false);
insert into socio_modalidad values (5,(select id from modalidades where nombre='Boxeo'),true);
insert into res select 'Admin da de alta un deportista', exists(select 1 from socios where id=5);
reset role;
do $$ declare c text; begin
  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',true); c := crear_invitacion('dep', 5, '{}', 'alta.admin@test');
  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000a2',true);
  perform canjear_invitacion(c);
  insert into res values ('Alta del admin: la invitación enlaza la ficha con la cuenta', (select user_id from socios where id=5)='00000000-0000-0000-0000-0000000000a2');
  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',true);
  c := crear_invitacion('ent', null, array[(select id from modalidades where nombre='Kickboxing')], 'ent.nuevo@test');
  perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-0000000000a3',true);
  perform canjear_invitacion(c);
  insert into res values ('Alta de entrenador: recibe rol y sus modalidades', (select rol from perfiles where email='ent.nuevo@test')='ent'
     and exists(select 1 from entrenador_modalidad where entrenador_id='00000000-0000-0000-0000-0000000000a3'));
end $$;
do $$ begin perform set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',true); perform crear_invitacion('adm'); insert into res values('No se pueden crear invitaciones de admin',false);
 exception when others then insert into res values('No se pueden crear invitaciones de admin',true); end $$;

-- Eventos con plazas máximas
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
insert into eventos(id,nombre,plazas) values (1,'Examen prueba',2);
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
insert into inscripciones_evento(evento_id,socio_id) values (1,1);
insert into res select 'Deportista se apunta a un evento', exists(select 1 from inscripciones_evento where socio_id=1);
do $$ begin insert into inscripciones_evento(evento_id,socio_id) values (1,4); insert into res values('Deportista NO apunta a otro socio',false);
 exception when insufficient_privilege or check_violation then insert into res values('Deportista NO apunta a otro socio',true); end $$;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000f');
insert into inscripciones_evento(evento_id,socio_id) values (1,2);
insert into res select 'Deportista solo ve su inscripción', (select count(*) from inscripciones_evento)=1;
insert into res select 'Plazas libres = 0 al llenarse', plazas_libres(1)=0;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
do $$ begin insert into inscripciones_evento(evento_id,socio_id) values (1,3); insert into res values('Evento lleno: nadie más se apunta',false);
 exception when raise_exception then insert into res values('Evento lleno: nadie más se apunta', sqlerrm='No quedan plazas'); end $$;
do $$ begin update eventos set plazas=1 where id=1; insert into res values('Admin no baja plazas por debajo de inscritos',false);
 exception when raise_exception then insert into res values('Admin no baja plazas por debajo de inscritos',true); end $$;
insert into res select 'Admin ve el listado completo', (select count(*) from inscripciones_evento where evento_id=1)=2;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
insert into res select 'Entrenador de Boxeo solo ve inscritos de sus alumnos', (select array_agg(socio_id) from inscripciones_evento)=array[1::bigint];
reset role;

-- Auditoría 30/11/2026: fotos antiguas de menores, email del perfil y licencias
insert into storage.objects(bucket_id,name) values ('fotos','menores/m3-antigua.jpg');
insert into licencias(socio_id,tipo,tasa) values (1,'kb',50);
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
insert into res select 'Deportista NO ve una foto antigua de un menor', not exists(select 1 from storage.objects where name='menores/m3-antigua.jpg');
do $$ begin update perfiles set email='avilakickboxing@gmail.com' where id=auth.uid(); insert into res values('Deportista NO puede cambiarse el email del perfil',false);
 exception when insufficient_privilege then insert into res values('Deportista NO puede cambiarse el email del perfil',true); end $$;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
insert into res select 'Entrenador ve la foto actual de su alumno menor', exists(select 1 from storage.objects where name='menores/m3.jpg');
do $$ begin update licencias set tasa=0 where socio_id=1; insert into res values('Entrenador NO puede cambiar la tasa de una licencia',false);
 exception when raise_exception then insert into res values('Entrenador NO puede cambiar la tasa de una licencia',true); end $$;
update licencias set pagada=true where socio_id=1;
reset role;
insert into res select 'Entrenador SÍ puede marcar la licencia pagada', (select pagada from licencias where socio_id=1);

-- Clases, reservas y asistencia
insert into res select 'Horario inicial cargado (18 clases)', (select count(*) from clases)=18;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
insert into clases(id,dia,pos,hora_ini,hora_fin,nombre,plazas,modalidades) values
 (901,(extract(isodow from current_date)::int-1),90,'19:00','20:00','Boxeo prueba',2,array[(select id from modalidades where nombre='Boxeo')]),
 (902,(extract(isodow from current_date)::int-1),91,'20:00','21:00','Kick prueba',5,array[(select id from modalidades where nombre='Kickboxing')]);
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
insert into res select 'Deportista ve el horario', (select count(*) from clases)=20;
do $$ begin update clases set plazas=99 where id=901; insert into res values('Deportista NO cambia el horario', not exists(select 1 from clases where plazas=99));
 exception when others then insert into res values('Deportista NO cambia el horario',true); end $$;
insert into reservas(clase_id,fecha,socio_id) values (901,current_date,1);
insert into res select 'Deportista reserva su clase', exists(select 1 from reservas where socio_id=1);
do $$ begin insert into reservas(clase_id,fecha,socio_id) values (902,current_date,1); insert into res values('Deportista NO reserva clase de otra modalidad',false);
 exception when insufficient_privilege or check_violation then insert into res values('Deportista NO reserva clase de otra modalidad',true); end $$;
do $$ begin insert into reservas(clase_id,fecha,socio_id) values (901,current_date,3); insert into res values('Deportista NO reserva por otro socio',false);
 exception when insufficient_privilege or check_violation then insert into res values('Deportista NO reserva por otro socio',true); end $$;
do $$ begin insert into reservas(clase_id,fecha,socio_id) values (901,current_date-7,1); insert into res values('Deportista NO reserva en el pasado',false);
 exception when insufficient_privilege or check_violation then insert into res values('Deportista NO reserva en el pasado',true); end $$;
do $$ begin insert into reservas(clase_id,fecha,socio_id) values (901,current_date+14,1); insert into res values('Deportista NO reserva antes de que abra la semana',false);
 exception when insufficient_privilege or check_violation then insert into res values('Deportista NO reserva antes de que abra la semana',true); end $$;
do $$ begin insert into asistencia(clase_id,fecha,socio_id) values (901,current_date,1); insert into res values('Deportista NO se marca asistencia',false);
 exception when insufficient_privilege or check_violation then insert into res values('Deportista NO se marca asistencia',true); end $$;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000f');
insert into res select 'Otro deportista no ve reservas ajenas pero sí la ocupación', (select count(*) from reservas)=0 and (select n from ocupacion(current_date,current_date) where clase_id=901)=1;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
insert into reservas(clase_id,fecha,socio_id) values (901,current_date,3);
do $$ begin insert into reservas(clase_id,fecha,socio_id) values (901,current_date,4); insert into res values('Clase llena: nadie más reserva',false);
 exception when raise_exception then insert into res values('Clase llena: nadie más reserva', sqlerrm='No quedan plazas'); end $$;
do $$ begin insert into reservas(clase_id,fecha,socio_id) values (902,current_date+1,2); insert into res values('No se reserva un día sin esa clase',false);
 exception when raise_exception then insert into res values('No se reserva un día sin esa clase', sqlerrm='Ese día no hay esta clase'); end $$;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
insert into res select 'Entrenador ve las reservas de su clase', (select count(*) from reservas where clase_id=901)=2;
insert into asistencia(clase_id,fecha,socio_id,marcado_por) values (901,current_date,1,'00000000-0000-0000-0000-00000000000e');
insert into res select 'Entrenador pasa lista en su clase', exists(select 1 from asistencia where socio_id=1);
do $$ begin insert into asistencia(clase_id,fecha,socio_id,marcado_por) values (902,current_date,2,'00000000-0000-0000-0000-00000000000e'); insert into res values('Entrenador NO pasa lista en clases ajenas',false);
 exception when insufficient_privilege or check_violation then insert into res values('Entrenador NO pasa lista en clases ajenas',true); end $$;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
insert into res select 'Deportista ve su asistencia', (select presente from asistencia where socio_id=1);
delete from reservas where clase_id=901 and socio_id=1;
insert into res select 'Deportista cancela su reserva', not exists(select 1 from reservas where socio_id=1);
reset role;

-- Invitación por email: solo con el email confirmado
reset role;
insert into invitaciones(codigo_hash,rol,email,modalidades) values ('h-email','ent','ent.email@test',array[(select id from modalidades where nombre='Boxeo')]);
insert into auth.users(id,email) values ('00000000-0000-0000-0000-0000000000b1','ent.email@test');
select pg_temp.como('00000000-0000-0000-0000-0000000000b1');
insert into res select 'Invitación por email NO se aplica sin confirmar', not canjear_por_email();
reset role;
update auth.users set email_confirmed_at=now() where id='00000000-0000-0000-0000-0000000000b1';
select pg_temp.como('00000000-0000-0000-0000-0000000000b1');
insert into res select 'Invitación por email se aplica al confirmar', canjear_por_email();
reset role;
insert into res select 'Queda entrenador aprobado con sus modalidades', (select rol='ent' and aprobado from perfiles where id='00000000-0000-0000-0000-0000000000b1') and exists(select 1 from entrenador_modalidad where entrenador_id='00000000-0000-0000-0000-0000000000b1');
select pg_temp.como('00000000-0000-0000-0000-00000000000f');
insert into res select 'Otro usuario no usa invitaciones de otro email', not canjear_por_email();
reset role;

-- Datos de perfil
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
update perfiles set ficha='{"a":"García","mv":"600111222"}' where id='00000000-0000-0000-0000-00000000000e';
insert into res select 'Entrenador guarda los datos de su perfil', (select ficha->>'mv' from perfiles where id=auth.uid())='600111222';
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select guardar_mi_ficha(1,'{"mv":"611222333","e":"dep1@correo.es","dir":"C/ Mayor 1","cp":"05001","dni":"12345678Z","s":"F"}');
insert into res select 'Deportista guarda sus datos de contacto', (select movil='611222333' and datos->>'cp'='05001' and dni='12345678Z' and sexo='F' from socios where id=1);
select guardar_mi_ficha(1,'{"dni":"99999999R","n":"Otro"}');
insert into res select 'Deportista NO cambia DNI ni nombre ya puestos', (select dni='12345678Z' and nombre='Dep Uno' from socios where id=1);
do $$ begin perform guardar_mi_ficha(2,'{"mv":"1"}'); insert into res values('Deportista NO cambia la ficha de otro',false);
 exception when raise_exception then insert into res values('Deportista NO cambia la ficha de otro',true); end $$;
reset role;

-- Eventos de entrenadores (el entrenador de prueba lleva Boxeo)
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
insert into eventos(id,nombre,plazas,modalidades,creado_por) values (50,'Sparring Boxeo',10,array[(select id from modalidades where nombre='Boxeo')],'00000000-0000-0000-0000-00000000000e');
insert into res select 'Entrenador crea un evento para su modalidad', exists(select 1 from eventos where id=50);
do $$ begin insert into eventos(id,nombre,plazas,modalidades,creado_por) values (51,'Kick',10,array[(select id from modalidades where nombre='Kickboxing')],'00000000-0000-0000-0000-00000000000e'); insert into res values('Entrenador NO crea eventos de otra modalidad',false);
 exception when insufficient_privilege or check_violation then insert into res values('Entrenador NO crea eventos de otra modalidad',true); end $$;
do $$ begin insert into eventos(id,nombre,plazas,modalidades,creado_por) values (52,'Suplanta',10,array[(select id from modalidades where nombre='Boxeo')],'00000000-0000-0000-0000-00000000000a'); insert into res values('Entrenador NO crea eventos a nombre de otro',false);
 exception when insufficient_privilege or check_violation then insert into res values('Entrenador NO crea eventos a nombre de otro',true); end $$;
update eventos set nombre='Examen cambiado' where id=1;
insert into res select 'Entrenador NO modifica eventos del admin', (select nombre from eventos where id=1)='Examen prueba';
update eventos set plazas=12 where id=50;
insert into res select 'Entrenador modifica su evento', (select plazas from eventos where id=50)=12;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
insert into inscripciones_evento(evento_id,socio_id) values (50,1);
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
insert into res select 'Entrenador ve quién se apunta a su evento', exists(select 1 from inscripciones_evento where evento_id=50);
delete from eventos where id=1;
insert into res select 'Entrenador NO borra eventos del admin', exists(select 1 from eventos where id=1);
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
insert into res select 'Admin ve el evento del entrenador', exists(select 1 from eventos where id=50);
update eventos set nombre='Sparring (admin)' where id=50;
insert into res select 'Admin modifica el evento del entrenador', (select nombre from eventos where id=50)='Sparring (admin)';
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
delete from eventos where id=50;
insert into res select 'Entrenador borra su evento', not exists(select 1 from eventos where id=50);
reset role;

-- Examen de grados: escala por edad y precio fijado por el servidor
reset role;
update socios set nacimiento='2000-01-01' where id=1;
update socios set nacimiento=(current_date - interval '10 years')::date where id=3;
insert into eventos(id,nombre,plazas,tipo,fecha) values (60,'Examen de grados',20,'grados',current_date+30);
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
do $$ begin insert into inscripciones_evento(evento_id,socio_id,cinturon) values (60,1,'naranja-verde'); insert into res values('Adulto NO elige cinturón infantil',false);
 exception when raise_exception then insert into res values('Adulto NO elige cinturón infantil',true); end $$;
insert into inscripciones_evento(evento_id,socio_id,cinturon,precio,aprobado) values (60,1,'azul',1,true);
insert into res select 'Adulto se apunta a azul y paga 25 € (no lo que mande la app)', (select precio=25 and escala='adulto' and not aprobado from inscripciones_evento where evento_id=60 and socio_id=1);
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
insert into inscripciones_evento(evento_id,socio_id,cinturon) values (60,3,'verde-azul');
insert into res select 'Menor de 14: escala infantil, verde-azul a 15 €', (select precio=15 and escala='infantil' from inscripciones_evento where evento_id=60 and socio_id=3);
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
update inscripciones_evento set aprobado=true, precio=0, cinturon='marrón' where evento_id=60 and socio_id=1;
insert into res select 'Entrenador marca aprobado sin poder cambiar precio ni cinturón', (select aprobado and precio=25 and cinturon='azul' from inscripciones_evento where evento_id=60 and socio_id=1);
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
update inscripciones_evento set aprobado=false where evento_id=60 and socio_id=1;
insert into res select 'Deportista NO se cambia el aprobado', (select aprobado from inscripciones_evento where evento_id=60 and socio_id=1);
reset role;

-- El email del club solo es admin cuando está confirmado
insert into auth.users(id,email) values ('00000000-0000-0000-0000-0000000000c1','avilakickboxing@gmail.com');
insert into res select 'Email del club sin confirmar NO es admin', (select rol from perfiles where id='00000000-0000-0000-0000-0000000000c1')='dep';
update auth.users set email_confirmed_at=now() where id='00000000-0000-0000-0000-0000000000c1';
insert into res select 'Email del club confirmado pasa a admin', (select rol='adm' and aprobado from perfiles where id='00000000-0000-0000-0000-0000000000c1');

-- Dar y quitar el rol de entrenador a un socio con cuenta (cambiar_entrenador)
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
do $$ begin perform cambiar_entrenador(auth.uid(), true, '{}'); insert into res values('Deportista NO puede hacerse entrenador',false);
 exception when others then insert into res values('Deportista NO puede hacerse entrenador',true); end $$;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
do $$ begin perform cambiar_entrenador('00000000-0000-0000-0000-00000000000f', true, '{}'); insert into res values('Entrenador NO puede dar el rol de entrenador',false);
 exception when others then insert into res values('Entrenador NO puede dar el rol de entrenador',true); end $$;
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select cambiar_entrenador('00000000-0000-0000-0000-00000000000f', true, array[(select id from modalidades where nombre='Kickboxing')]);
reset role;
insert into res select 'Admin hace entrenador a un socio con cuenta, con sus clases',
 (select rol='ent' and aprobado from perfiles where id='00000000-0000-0000-0000-00000000000f')
 and exists(select 1 from entrenador_modalidad where entrenador_id='00000000-0000-0000-0000-00000000000f' and modalidad_id=(select id from modalidades where nombre='Kickboxing'))
 and exists(select 1 from roles_historial where usuario='00000000-0000-0000-0000-00000000000f' and rol_nuevo='ent');
select pg_temp.como('00000000-0000-0000-0000-00000000000f');
insert into res select 'El socio hecho entrenador ve a los alumnos de su clase', exists(select 1 from socios where id=4);
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select cambiar_entrenador('00000000-0000-0000-0000-00000000000f', false);
reset role;
insert into res select 'Admin quita el rol de entrenador: vuelve a deportista y sin clases',
 (select rol='dep' from perfiles where id='00000000-0000-0000-0000-00000000000f')
 and not exists(select 1 from entrenador_modalidad where entrenador_id='00000000-0000-0000-0000-00000000000f');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select cambiar_entrenador(auth.uid(), true, array[(select id from modalidades where nombre='Boxeo')]);
reset role;
insert into res select 'Un administrador hecho entrenador sigue siendo administrador',
 (select rol='adm' from perfiles where id='00000000-0000-0000-0000-00000000000a')
 and exists(select 1 from entrenador_modalidad where entrenador_id='00000000-0000-0000-0000-00000000000a');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select cambiar_entrenador(auth.uid(), false);
reset role;
insert into res select 'Quitar clases a un administrador no le quita el rol de administrador',
 (select rol='adm' from perfiles where id='00000000-0000-0000-0000-00000000000a')
 and not exists(select 1 from entrenador_modalidad where entrenador_id='00000000-0000-0000-0000-00000000000a');

select (case when ok then '✓ ' else '✗ ' end)||prueba as resultado from res;
select count(*) filter (where ok) || ' de ' || count(*) || ' pasan' as total from res;
rollback;
