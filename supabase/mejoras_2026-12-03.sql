-- =====================================================================================
-- Mejoras de la revisión del 3/12/2026 · App Club AKA
-- Pegar entero en Supabase › SQL Editor › Run. Se puede ejecutar más de una vez sin problema.
--   1. Registro de pagos: queda constancia de cada pago marcado y de cada pago borrado.
--   2. Cuota familiar sin céntimos perdidos (100 € entre 3 = 33,34 + 33,33 + 33,33).
--   3. Reservas: no se cancela en las 2 horas antes de la clase ni se reserva una clase ya empezada.
--   4. Lista de espera: si una clase está llena te apuntas a la espera y, si alguien cancela,
--      entras solo y te llega un aviso al móvil.
-- =====================================================================================

-- ---------- 1. Registro de pagos (nadie lo puede cambiar ni borrar desde la app) ----------
create table if not exists pagos_historial (
  id        bigserial primary key,
  accion    text not null check (accion in ('marcado','borrado','cambiado')),
  pago_id   bigint,
  socio_id  bigint,                      -- sin relación: se conserva aunque se borre el socio
  socio     text not null default '',    -- nombre del socio en ese momento
  mes       date,
  importe   numeric(8,2),
  metodo    text,
  marcado_por uuid,                      -- quién cobró
  hecho_por uuid default auth.uid(),     -- quién hizo el cambio
  hecho_en  timestamptz not null default now()
);
create index if not exists pagos_historial_fecha on pagos_historial(hecho_en desc);
alter table pagos_historial enable row level security;
drop policy if exists ph_ver on pagos_historial;
create policy ph_ver on pagos_historial for select using (mi_rol() = 'adm');
grant select on pagos_historial to authenticated;
revoke insert, update, delete, truncate, trigger, references on pagos_historial from anon, authenticated;
revoke all on pagos_historial from anon;

create or replace function public.pagos_registrar() returns trigger
language plpgsql security definer set search_path = public as $$
declare r pagos; nom text;
begin
  r := case when tg_op = 'DELETE' then old else new end;
  select trim(coalesce(nombre, '') || ' ' || coalesce(apellidos, '')) into nom from socios where id = r.socio_id;
  insert into pagos_historial(accion, pago_id, socio_id, socio, mes, importe, metodo, marcado_por, hecho_por)
  values (case tg_op when 'INSERT' then 'marcado' when 'DELETE' then 'borrado' else 'cambiado' end,
          r.id, r.socio_id, coalesce(nom, ''), r.mes, r.importe, r.metodo, r.marcado_por, auth.uid());
  return null;
end $$;
drop trigger if exists pagos_registrar on pagos;
create trigger pagos_registrar after insert or update or delete on pagos for each row execute function public.pagos_registrar();
revoke execute on function public.pagos_registrar() from public, anon, authenticated;

-- Los pagos que ya existen quedan apuntados como punto de partida
insert into pagos_historial(accion, pago_id, socio_id, socio, mes, importe, metodo, marcado_por, hecho_por, hecho_en)
select 'marcado', p.id, p.socio_id, trim(coalesce(s.nombre, '') || ' ' || coalesce(s.apellidos, '')), p.mes, p.importe, p.metodo, p.marcado_por, p.marcado_por, p.creado
from pagos p left join socios s on s.id = p.socio_id
where not exists (select 1 from pagos_historial h where h.pago_id = p.id);

-- ---------- 2. Cuota familiar sin perder céntimos ----------
create or replace function public.familia_guardar(p_fam bigint, p_nombre text, p_cuota numeric, p_socios bigint[]) returns bigint
language plpgsql security definer set search_path = public as $$
declare f bigint := p_fam; n int := coalesce(array_length(p_socios, 1), 0); parte numeric; primero bigint;
begin
  if mi_rol() is distinct from 'adm' then raise exception 'Familia: solo el administrador'; end if;
  if p_cuota is null or p_cuota < 0 or p_cuota >= 10000 then raise exception 'Familia: revisa el importe'; end if;
  if f is null and n > 0 then insert into familias(nombre, cuota) values (left(coalesce(p_nombre, ''), 80), p_cuota) returning id into f; end if;
  if f is null then return null; end if;
  update socios set familia_id = null, cuota_especial = null where familia_id = f and not (id = any(coalesce(p_socios, '{}')));
  if n < 2 then
    update socios set familia_id = null, cuota_especial = null where familia_id = f;
    delete from familias where id = f; return null; end if;
  update familias set nombre = left(coalesce(p_nombre, ''), 80), cuota = p_cuota where id = f;
  parte := trunc(p_cuota / n, 2);
  update socios set familia_id = f, cuota_especial = parte where id = any(p_socios);
  select min(x) into primero from unnest(p_socios) x;
  update socios set cuota_especial = parte + (p_cuota - parte * n) where id = primero;   -- el céntimo que sobra
  return f;
end $$;
revoke all on function public.familia_guardar(bigint, text, numeric, bigint[]) from public, anon;
grant execute on function public.familia_guardar(bigint, text, numeric, bigint[]) to authenticated;

-- ---------- 3. Reservas: plazo de cancelación de 2 horas ----------
create or replace function public.clase_empieza(c int, f date) returns timestamp
language sql stable security definer set search_path = public as $$
  select f + (select case when hora_ini ~ '^\d{1,2}:\d{2}$' then hora_ini::time else time '00:00' end from clases where id = c) $$;
revoke all on function public.clase_empieza(int, date) from public, anon;
grant execute on function public.clase_empieza(int, date) to authenticated;

drop policy if exists res_crear on reservas;
create policy res_crear on reservas for insert with check (
  mi_rol() in ('dep','tut') and es_mio(socio_id) and puede_clase(clase_id, socio_id)
  and fecha >= (now() at time zone 'Europe/Madrid')::date
  and date_trunc('week', fecha)::date - 1 <= (now() at time zone 'Europe/Madrid')::date
  and clase_empieza(clase_id, fecha) > (now() at time zone 'Europe/Madrid'));
drop policy if exists res_quitar on reservas;
create policy res_quitar on reservas for delete using (
  mi_rol() in ('dep','tut') and es_mio(socio_id)
  and clase_empieza(clase_id, fecha) - interval '2 hours' >= (now() at time zone 'Europe/Madrid'));

-- ---------- 4. Lista de espera ----------
create table if not exists lista_espera (
  clase_id int references clases on delete cascade,
  fecha    date not null,
  socio_id bigint references socios on delete cascade,
  creado   timestamptz not null default now(),
  primary key (clase_id, fecha, socio_id)
);
create index if not exists lista_espera_orden on lista_espera(clase_id, fecha, creado);
alter table lista_espera enable row level security;
drop policy if exists le_ver on lista_espera; drop policy if exists le_crear on lista_espera;
drop policy if exists le_quitar on lista_espera; drop policy if exists le_adm on lista_espera;
create policy le_ver on lista_espera for select using (es_mio(socio_id) or (mi_rol() = 'ent' and entrena_clase(clase_id)) or mi_rol() = 'adm');
create policy le_crear on lista_espera for insert with check (
  mi_rol() in ('dep','tut') and es_mio(socio_id) and puede_clase(clase_id, socio_id)
  and fecha >= (now() at time zone 'Europe/Madrid')::date
  and date_trunc('week', fecha)::date - 1 <= (now() at time zone 'Europe/Madrid')::date
  and clase_empieza(clase_id, fecha) > (now() at time zone 'Europe/Madrid')
  and not exists (select 1 from reservas r where r.clase_id = lista_espera.clase_id and r.fecha = lista_espera.fecha and r.socio_id = lista_espera.socio_id));
create policy le_quitar on lista_espera for delete using (es_mio(socio_id));
create policy le_adm on lista_espera for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');
grant select, insert, delete on lista_espera to authenticated;
revoke all on lista_espera from anon;
revoke truncate, trigger, references, update on lista_espera from authenticated;

-- Cuántos esperan en cada clase (solo números) y en qué puesto estoy yo
create or replace function public.espera_info(desde date, hasta date)
returns table(clase_id int, fecha date, n int, socio_id bigint, puesto int)
language sql stable security definer set search_path = public as $$
  select e.clase_id, e.fecha, count(*) over (partition by e.clase_id, e.fecha)::int,
         case when es_mio(e.socio_id) then e.socio_id end,
         (row_number() over (partition by e.clase_id, e.fecha order by e.creado))::int
  from lista_espera e
  where e.fecha between desde and hasta and mi_rol() is not null and hasta - desde <= 62 $$;
revoke all on function public.espera_info(date, date) from public, anon;
grant execute on function public.espera_info(date, date) to authenticated;

-- Al reservar, sale de la lista de espera
create or replace function public.espera_limpiar() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from lista_espera where clase_id = new.clase_id and fecha = new.fecha and socio_id = new.socio_id;
  return null;
end $$;
drop trigger if exists espera_limpiar on reservas;
create trigger espera_limpiar after insert on reservas for each row execute function public.espera_limpiar();
revoke execute on function public.espera_limpiar() from public, anon, authenticated;

-- Al cancelar alguien, entra el primero de la lista que pueda (y le llega un aviso)
create or replace function public.espera_promover() returns trigger
language plpgsql security definer set search_path = public as $$
declare w record; k record;
begin
  if clase_empieza(old.clase_id, old.fecha) <= (now() at time zone 'Europe/Madrid') then return null; end if;
  select nombre, hora_ini into k from clases where id = old.clase_id;
  for w in select * from lista_espera where clase_id = old.clase_id and fecha = old.fecha order by creado loop
    begin
      insert into reservas(clase_id, fecha, socio_id) values (w.clase_id, w.fecha, w.socio_id);
      insert into avisos(user_id, tipo, titulo, cuerpo)
      select distinct u, 'clase', '¡Tienes plaza!',
             'Se ha liberado una plaza y ya estás apuntado a ' || coalesce(k.nombre, 'la clase') || ' el ' ||
             to_char(w.fecha, 'DD/MM') || ' a las ' || coalesce(k.hora_ini, '') || '. Si no puedes ir, cancela la reserva.'
      from cuentas_socio(w.socio_id) c(u) where u is not null;
      exit;   -- solo entra uno por cada plaza libre
    exception when others then
      if sqlerrm like '%plazas%' then exit; end if;   -- ya no hay sitio: se queda la lista como está
      -- si esa persona no puede (cuota pendiente, pausa…), se prueba con la siguiente
    end;
  end loop;
  return null;
end $$;
drop trigger if exists espera_promover on reservas;
create trigger espera_promover after delete on reservas for each row execute function public.espera_promover();
revoke execute on function public.espera_promover() from public, anon, authenticated;

-- Comprobación: debe salir una fila con todo a «true»
select exists (select 1 from pg_trigger where tgname = 'pagos_registrar') as registro_pagos,
       exists (select 1 from pg_tables where tablename = 'lista_espera') as lista_espera,
       exists (select 1 from pg_policies where tablename = 'reservas' and policyname = 'res_quitar'
               and qual like '%clase_empieza%') as plazo_cancelar;
