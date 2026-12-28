-- ---------- Avisos del club: campana en la app y notificaciones en el móvil (web push) ----------
-- Se puede ejecutar más de una vez. Necesita la función «push» desplegada (supabase/functions/push).
create extension if not exists pg_net;
create extension if not exists pg_cron;

-- Suscripciones de cada móvil a las notificaciones (las crea el navegador al pulsar «Activar»)
create table if not exists push_subs (
  endpoint text primary key check (endpoint ~ '^https://' and length(endpoint) < 1000),
  user_id  uuid not null default auth.uid() references auth.users on delete cascade,
  p256dh   text not null check (length(p256dh) < 200),
  auth     text not null check (length(auth) < 100),
  creado   timestamptz not null default now()
);
alter table push_subs enable row level security;
drop policy if exists ps_mio on push_subs;
create policy ps_mio on push_subs for all using (user_id = auth.uid()) with check (user_id = auth.uid() and mi_rol() is not null);
grant select, insert, update, delete on push_subs to authenticated;
revoke all on push_subs from anon;
revoke truncate, trigger, references on push_subs from authenticated;

-- Claves VAPID del club: las crea la función «push» la primera vez. Nadie de la app puede leerlas.
create table if not exists push_cfg (id int primary key default 1 check (id = 1), pub text not null, priv text not null);
alter table push_cfg add column if not exists secreto text not null default encode(extensions.gen_random_bytes(32), 'hex');  -- solo lo conocen la base de datos y la función «push»
alter table push_cfg enable row level security;
revoke all on push_cfg from anon, authenticated;

-- Un aviso por destinatario: lo ve en la campana y le llega como notificación si la activó
create table if not exists avisos (
  id      bigserial primary key,
  user_id uuid not null references auth.users on delete cascade,
  tipo    text not null default 'club' check (tipo in ('club','clase','cuota','alta')),
  titulo  text not null check (length(titulo) between 1 and 80),
  cuerpo  text not null default '' check (length(cuerpo) <= 500),
  autor   uuid,
  creado  timestamptz not null default now(),
  leido   boolean not null default false,
  enviado boolean not null default false
);
create index if not exists avisos_user on avisos(user_id, creado desc);
create index if not exists avisos_pend on avisos(id) where not enviado;
alter table avisos enable row level security;
drop policy if exists av_ver on avisos; drop policy if exists av_leer on avisos;
create policy av_ver on avisos for select using (user_id = auth.uid());
create policy av_leer on avisos for update using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select on avisos to authenticated;
grant update (leido) on avisos to authenticated;
revoke all on avisos from anon;
revoke truncate, trigger, references on avisos from authenticated;

-- Al crear avisos, la base de datos llama a la función «push» para mandarlos a los móviles
create or replace function public.avisos_push() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare s text;
begin
  select secreto into s from push_cfg where id = 1;
  if s is null then return null; end if;          -- aún no hay claves: nadie ha activado notificaciones
  perform net.http_post(url := 'https://rxsreuvovnxpoeckoacn.supabase.co/functions/v1/push',
                        body := '{"enviar":true}'::jsonb,
                        headers := jsonb_build_object('Content-Type', 'application/json', 'x-aka-push', s),
                        timeout_milliseconds := 20000);
  return null;
exception when others then return null;   -- si falla el envío, el aviso sigue en la campana
end $$;
drop trigger if exists avisos_push on avisos;
create trigger avisos_push after insert on avisos for each statement execute function public.avisos_push();
revoke execute on function public.avisos_push() from public, anon, authenticated;

-- Cuentas de la app de un socio: la suya y la de su tutor
create or replace function public.cuentas_socio(s bigint) returns setof uuid
language sql stable security definer set search_path = public as $$
  select u from socios x cross join lateral (values (x.user_id), (x.tutor_id)) v(u)
  where x.id = s and not x.baja and u is not null $$;
revoke execute on function public.cuentas_socio(bigint) from public, anon, authenticated;

-- Enviar aviso: el admin a todos, a una clase (modalidad), a los entrenadores o a una persona.
-- El entrenador solo a sus clases. Devuelve a cuántas cuentas ha llegado.
create or replace function public.enviar_aviso(p_destino text, p_id bigint, p_titulo text, p_cuerpo text) returns int
language plpgsql security definer set search_path = public as $$
declare n int; r text := mi_rol();
begin
  if r is null or r not in ('adm','ent') then raise exception 'Aviso: solo el club o los entrenadores'; end if;
  if r = 'ent' and not (p_destino = 'clase' and exists (select 1 from entrenador_modalidad
                         where entrenador_id = auth.uid() and modalidad_id = p_id)) then
    raise exception 'Aviso: solo puedes avisar a tus clases'; end if;
  if length(trim(coalesce(p_titulo, ''))) < 2 or length(p_titulo) > 80 or length(coalesce(p_cuerpo, '')) > 500 then
    raise exception 'Aviso: escribe un título (máx. 80) y un mensaje (máx. 500)'; end if;
  if (select count(distinct creado) from avisos where autor = auth.uid() and creado > now() - interval '1 day') >= 20 then
    raise exception 'Aviso: has enviado muchos avisos hoy, prueba mañana'; end if;
  insert into avisos(user_id, tipo, titulo, cuerpo, autor)
  select distinct u, 'club', trim(p_titulo), trim(coalesce(p_cuerpo, '')), auth.uid() from (
    select c.u from socios x cross join lateral cuentas_socio(x.id) c(u)
     where p_destino = 'todos' and not x.baja
    union select c.u from socio_modalidad sm cross join lateral cuentas_socio(sm.socio_id) c(u)
     where p_destino = 'clase' and sm.modalidad_id = p_id
    union select c.u from cuentas_socio(p_id) c(u) where p_destino = 'socio'
    union select id from perfiles where p_destino in ('todos','entrenadores') and rol = 'ent' and aprobado
  ) d(u) where u is not null and u <> auth.uid();
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.enviar_aviso(text, bigint, text, text) from public, anon;
grant execute on function public.enviar_aviso(text, bigint, text, text) to authenticated;

-- Clases canceladas un día concreto (por el admin o el entrenador de esa clase)
create table if not exists cancelaciones (
  clase_id int references clases on delete cascade,
  fecha    date not null,
  motivo   text not null default '' check (length(motivo) <= 200),
  por      uuid default auth.uid(),
  creado   timestamptz not null default now(),
  primary key (clase_id, fecha)
);
alter table cancelaciones enable row level security;
drop policy if exists cc_ver on cancelaciones; drop policy if exists cc_quitar on cancelaciones;
create policy cc_ver on cancelaciones for select using (mi_rol() is not null);
create policy cc_quitar on cancelaciones for delete using (mi_rol() = 'adm' or (mi_rol() = 'ent' and entrena_clase(clase_id)));
grant select, delete on cancelaciones to authenticated;
revoke all on cancelaciones from anon;
revoke truncate, trigger, references on cancelaciones from authenticated;

-- Cancela la clase ese día, quita las reservas y avisa a los alumnos de la clase
create or replace function public.cancelar_clase(p_clase int, p_fecha date, p_motivo text) returns int
language plpgsql security definer set search_path = public as $$
declare n int; k clases; dl text[] := array['lunes','martes','miércoles','jueves','viernes','sábado','domingo'];
begin
  if not (mi_rol() = 'adm' or (mi_rol() = 'ent' and entrena_clase(p_clase))) then
    raise exception 'Cancelar: solo el administrador o el entrenador de esa clase'; end if;
  select * into k from clases where id = p_clase;
  if k.id is null then raise exception 'Cancelar: clase no encontrada'; end if;
  if p_fecha < (now() at time zone 'Europe/Madrid')::date then raise exception 'Cancelar: esa clase ya ha pasado'; end if;
  insert into cancelaciones(clase_id, fecha, motivo) values (p_clase, p_fecha, left(trim(coalesce(p_motivo, '')), 200))
  on conflict (clase_id, fecha) do update set motivo = excluded.motivo;
  insert into avisos(user_id, tipo, titulo, cuerpo, autor)
  select distinct u, 'clase', left('Clase cancelada: ' || k.nombre, 80),
         left('El ' || dl[extract(isodow from p_fecha)::int] || ' ' || extract(day from p_fecha) || '/' || extract(month from p_fecha)
              || ' a las ' || k.hora_ini || ' no hay clase.' || coalesce(' ' || nullif(trim(p_motivo), ''), ''), 500), auth.uid()
  from (select c.u from socio_modalidad sm cross join lateral cuentas_socio(sm.socio_id) c(u) where sm.modalidad_id = any(k.modalidades)
        union select c.u from reservas r cross join lateral cuentas_socio(r.socio_id) c(u) where r.clase_id = p_clase and r.fecha = p_fecha) d(u)
  where u is not null and u <> auth.uid();
  get diagnostics n = row_count;
  delete from reservas where clase_id = p_clase and fecha = p_fecha;
  return n;
end $$;
revoke all on function public.cancelar_clase(int, date, text) from public, anon;
grant execute on function public.cancelar_clase(int, date, text) to authenticated;

-- Nadie reserva una clase cancelada
create or replace function public.control_cancelada() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from cancelaciones where clase_id = new.clase_id and fecha = new.fecha) then
    raise exception 'Cancelada: esa clase está cancelada ese día'; end if;
  return new;
end $$;
drop trigger if exists control_cancelada on reservas;
create trigger control_cancelada before insert on reservas for each row execute function public.control_cancelada();
revoke execute on function public.control_cancelada() from public, anon, authenticated;

-- Alta aprobada: aviso de bienvenida
create or replace function public.aviso_alta() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.aprobado and not coalesce(old.aprobado, false) then
    insert into avisos(user_id, tipo, titulo, cuerpo)
    values (new.id, 'alta', '¡Ya tienes acceso al club!', 'Tu alta en la app del CD Ávila Kickboxing Academy está aprobada. Completa tu perfil y reserva tus clases.');
  end if;
  return null;
end $$;
drop trigger if exists aviso_alta on perfiles;
create trigger aviso_alta after update of aprobado on perfiles for each row execute function public.aviso_alta();
revoke execute on function public.aviso_alta() from public, anon, authenticated;

-- Recordatorio de pago: el día 6 (aviso) y el día 10 (ya no puede reservar), a las 10:00 de Madrid
create or replace function public.avisos_cuota() returns int
language plpgsql security definer set search_path = public as $$
declare hoy date := (now() at time zone 'Europe/Madrid')::date; d int := extract(day from hoy); n int;
begin
  if d not in (6, 10) then return 0; end if;
  insert into avisos(user_id, tipo, titulo, cuerpo)
  select distinct c.u, 'cuota',
         case when d = 10 then 'Cuota sin pagar' else 'Recordatorio de pago' end,
         case when d = 10 then 'Tienes la cuota pendiente y no puedes reservar clases. Paga en el club y tu entrenador lo marcará.'
              else 'Recuerda pagar la cuota de este mes. A partir del día 10 no podrás reservar clases.' end
  from socios x cross join lateral cuentas_socio(x.id) c(u)
  where not x.baja and meses_debe(x.id, hoy, d) > 0;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.avisos_cuota() from public, anon, authenticated;
select cron.unschedule(jobid) from cron.job where jobname = 'aka-aviso-cuota';
select cron.schedule('aka-aviso-cuota', '0 8,9 6,10 * *', $$select public.avisos_cuota() where extract(hour from now() at time zone 'Europe/Madrid') = 10$$);

-- Borrar avisos de más de 6 meses (cada noche)
select cron.unschedule(jobid) from cron.job where jobname = 'aka-limpia-avisos';
select cron.schedule('aka-limpia-avisos', '30 3 * * *', $$delete from public.avisos where creado < now() - interval '6 months'$$);

-- La función «push» toma los avisos pendientes y los marca como enviados en un solo paso
create or replace function public.avisos_tomar(n int) returns setof avisos
language sql security definer set search_path = public as $$
  update avisos set enviado = true where id in (
    select id from avisos where not enviado and creado > now() - interval '1 day' order by id limit n for update skip locked)
  returning * $$;
revoke execute on function public.avisos_tomar(int) from public, anon, authenticated;
grant execute on function public.avisos_tomar(int) to service_role;

-- La función «push» usa service_role: necesita leer y escribir sus tablas (este proyecto no da permisos por defecto)
grant select, insert, update on push_cfg to service_role;
grant select, delete on push_subs to service_role;
grant select, update on avisos to service_role;
