-- =====================================================================
-- CD Ávila Kickboxing Academy · Base de datos y permisos (Supabase)
-- Pegar entero en Supabase › SQL Editor › New query › Run.
-- Se puede ejecutar más de una vez: borra y vuelve a crear las políticas.
-- Cierra los puntos C-1, C-3, H-1, M-3 y L-2 de la auditoría.
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;

-- ---------- Tablas ---------------------------------------------------
create table if not exists perfiles (
  id        uuid primary key references auth.users on delete cascade,
  email     text not null,
  nombre    text not null default '',
  rol       text not null default 'dep' check (rol in ('adm','ent','dep','tut')),
  aprobado  boolean not null default false,
  creado    timestamptz not null default now()
);

create table if not exists modalidades (
  id      serial primary key,
  nombre  text not null unique,
  precio  numeric(8,2),
  color   text not null default '#33c9ff',
  activa  boolean not null default true
);

create table if not exists socios (
  id             bigserial primary key,
  user_id        uuid references perfiles on delete set null,   -- cuenta del deportista adulto
  tutor_id       uuid references perfiles on delete set null,   -- cuenta del padre/madre/tutor si es menor
  nombre         text not null,
  apellidos      text not null default '',
  dni            text,
  nacimiento     date,
  menor          boolean not null default false,
  foto_path      text,                                          -- ruta en el bucket privado 'fotos'
  cuota_especial numeric(8,2),
  grado          smallint,
  baja           boolean not null default false,
  creado         timestamptz not null default now()
);
create index if not exists socios_user on socios(user_id);
create index if not exists socios_tutor on socios(tutor_id);

create table if not exists socio_modalidad (
  socio_id     bigint references socios on delete cascade,
  modalidad_id int references modalidades on delete cascade,
  principal    boolean not null default false,
  primary key (socio_id, modalidad_id)
);

create table if not exists entrenador_modalidad (
  entrenador_id uuid references perfiles on delete cascade,
  modalidad_id  int references modalidades on delete cascade,
  primary key (entrenador_id, modalidad_id)
);

create table if not exists pagos (
  id          bigserial primary key,
  socio_id    bigint not null references socios on delete cascade,
  mes         date not null,                                    -- primer día del mes
  importe     numeric(8,2) not null check (importe >= 0),
  metodo      text not null check (metodo in ('efectivo','tarjeta','bizum_app')),
  marcado_por uuid not null default auth.uid() references perfiles,
  creado      timestamptz not null default now(),
  unique (socio_id, mes)
);

create table if not exists licencias (
  id       bigserial primary key,
  socio_id bigint not null references socios on delete cascade,
  temporada int not null default 2027,
  tipo     text not null check (tipo in ('kb','escolar')),
  datos    jsonb not null default '{}',                        -- domicilio, tutor, centro escolar, asegurador, prestador, tarjeta sanitaria
  tasa     numeric(8,2) not null default 0,
  pagada   boolean not null default false,
  creado   timestamptz not null default now(),
  unique (socio_id, temporada)
);

create table if not exists firmas (
  id          bigserial primary key,
  socio_id    bigint not null references socios on delete cascade,
  doc         text not null,                                    -- 'ficha' | 'lic'
  pdf_path    text not null,                                    -- ruta en el bucket privado 'documentos'
  sha256      text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  firmado_por uuid not null default auth.uid() references perfiles,
  firmado_en  timestamptz not null default now()
);

create table if not exists productos (
  id      serial primary key,
  nombre  text not null,
  precio  numeric(8,2) not null,
  descr   text not null default '',
  tallas  text[] not null default '{}',
  foto_path text,
  activo  boolean not null default true
);

create table if not exists pedidos (
  id          bigserial primary key,
  socio_id    bigint not null references socios on delete cascade,
  producto_id int not null references productos,
  talla       text,
  cantidad    smallint not null default 1 check (cantidad between 1 and 20),
  atendido    boolean not null default false,
  creado      timestamptz not null default now()
);

create table if not exists eventos (
  id      serial primary key,
  nombre  text not null,
  fecha   date,
  hora    text,
  lugar   text,
  precio  numeric(8,2),
  plazas  int,
  activo  boolean not null default true
);

create table if not exists solicitudes (            -- ficha que rellena quien pide el alta, hasta que el admin la aprueba
  user_id uuid primary key references perfiles on delete cascade,
  datos   jsonb not null default '{}',
  pdf_sha256 text,
  creado  timestamptz not null default now()
);

create table if not exists invitaciones (
  codigo_hash text primary key,
  rol         text not null default 'dep' check (rol in ('dep','tut','ent')),
  usado_por   uuid references perfiles,
  caduca      timestamptz not null default now() + interval '30 days'
);
create table if not exists intentos (uid uuid not null, ts timestamptz not null default now());

-- Altas hechas por el administrador desde la pestaña Socios
alter table socios add column if not exists sexo text check (sexo in ('F','M'));
alter table socios add column if not exists movil text;
alter table socios add column if not exists email text;
alter table socios add column if not exists domicilio text;
alter table socios add column if not exists tutor_nombre text;
alter table invitaciones add column if not exists socio_id bigint references socios on delete cascade;
alter table invitaciones add column if not exists modalidades int[] not null default '{}';
alter table invitaciones add column if not exists email text;

-- Eventos: plazas máximas y lista de inscritos
alter table eventos add column if not exists tipo text;
alter table eventos add column if not exists info text;
alter table eventos add column if not exists modalidades int[] not null default '{}';
alter table eventos alter column plazas set default 30;
create table if not exists inscripciones_evento (
  evento_id int references eventos on delete cascade,
  socio_id  bigint references socios on delete cascade,
  creado    timestamptz not null default now(),
  primary key (evento_id, socio_id)
);
create index if not exists insc_socio on inscripciones_evento(socio_id);
create index if not exists intentos_uid_ts on intentos(uid, ts);

-- ---------- Funciones de apoyo (security definer: evitan recursión en RLS) ----
create or replace function public.mi_rol() returns text
language sql stable security definer set search_path = public as $$
  select rol from perfiles where id = auth.uid() and aprobado $$;

create or replace function public.entrena_socio(s bigint) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from socio_modalidad sm join entrenador_modalidad em using (modalidad_id)
                 where sm.socio_id = s and em.entrenador_id = auth.uid()) $$;

create or replace function public.es_mio(s bigint) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from socios where id = s and (user_id = auth.uid() or tutor_id = auth.uid())) $$;

-- ¿Esta foto es de un menor? (security definer: mira todos los socios aunque el usuario no pueda verlos)
create or replace function public.foto_de_menor(p text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from socios where foto_path = p and menor) $$;

create or replace function public.foto_de_alumno(p text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from socios where foto_path = p and entrena_socio(id)) $$;

-- Perfil automático al registrarse: siempre deportista y SIN aprobar
create or replace function public.nuevo_perfil() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into perfiles(id, email, nombre) values (new.id, lower(new.email), left(coalesce(new.raw_user_meta_data->>'nombre',''), 120))
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists al_registrarse on auth.users;
create trigger al_registrarse after insert on auth.users for each row execute function public.nuevo_perfil();

-- Canjear código de invitación: un solo uso, caduca, máximo 5 intentos cada 15 minutos (H-1, M-3)
create or replace function public.canjear_invitacion(codigo text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare r text; s bigint; m int[];
begin
  if auth.uid() is null then raise exception 'Sin sesión'; end if;
  if (select count(*) from intentos where uid = auth.uid() and ts > now() - interval '15 minutes') >= 5 then
    raise exception 'Demasiados intentos, espera 15 minutos'; end if;
  insert into intentos(uid) values (auth.uid());
  update invitaciones set usado_por = auth.uid()
   where codigo_hash = encode(digest(upper(trim(codigo)), 'sha256'), 'hex') and usado_por is null and caduca > now()
   returning rol, socio_id, modalidades into r, s, m;
  if r is null then return false; end if;
  update perfiles set rol = r, aprobado = true where id = auth.uid();   -- invitado por el club = aprobado
  -- Si el admin dio de alta la ficha, se enlaza con esta cuenta; si es entrenador, recibe sus modalidades
  if s is not null then
    if r = 'tut' then update socios set tutor_id = auth.uid() where id = s and tutor_id is null;
    else update socios set user_id = auth.uid() where id = s and user_id is null; end if;
  end if;
  if r = 'ent' and m is not null then
    insert into entrenador_modalidad(entrenador_id, modalidad_id) select auth.uid(), unnest(m) on conflict do nothing;
  end if;
  return true;
end $$;

-- Crear invitación (solo admin). Devuelve el código en claro una única vez.
drop function if exists public.crear_invitacion(text);
create or replace function public.crear_invitacion(para_rol text default 'dep', socio bigint default null,
                                                   mods int[] default '{}', para_email text default null) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare c text := upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 10));
begin
  if mi_rol() is distinct from 'adm' then raise exception 'Solo el administrador'; end if;
  if para_rol not in ('dep','tut','ent') then raise exception 'Rol no válido'; end if;
  if socio is not null and not exists (select 1 from socios where id = socio) then raise exception 'Socio no existe'; end if;
  insert into invitaciones(codigo_hash, rol, socio_id, modalidades, email)
  values (encode(digest(c, 'sha256'), 'hex'), para_rol, socio, coalesce(mods, '{}'), lower(nullif(trim(para_email), '')));
  return c;   -- el email se simula: el admin entrega el código
end $$;

-- Plazas de eventos: nadie se apunta si está lleno; el admin no puede bajar plazas por debajo de los inscritos
create or replace function public.control_plazas() returns trigger
language plpgsql security definer set search_path = public as $$
declare mx int; act boolean;
begin
  select plazas, activo into mx, act from eventos where id = new.evento_id for update;
  if not found or not act then raise exception 'Evento no disponible'; end if;
  if mx is not null and (select count(*) from inscripciones_evento where evento_id = new.evento_id) >= mx then
    raise exception 'No quedan plazas'; end if;
  return new;
end $$;
drop trigger if exists plazas_evento on inscripciones_evento;
create trigger plazas_evento before insert on inscripciones_evento for each row execute function public.control_plazas();

create or replace function public.control_bajar_plazas() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.plazas is not null and new.plazas < (select count(*) from inscripciones_evento where evento_id = new.id) then
    raise exception 'Hay más inscritos que plazas'; end if;
  return new;
end $$;
drop trigger if exists bajar_plazas on eventos;
create trigger bajar_plazas before update of plazas on eventos for each row execute function public.control_bajar_plazas();

-- Plazas libres de un evento (el deportista no ve quién más se ha apuntado, solo cuántas quedan)
create or replace function public.plazas_libres(ev int) returns int
language sql stable security definer set search_path = public as $$
  select greatest(0, coalesce(e.plazas, 0) - (select count(*) from inscripciones_evento i where i.evento_id = e.id))::int
  from eventos e where e.id = ev and e.activo and mi_rol() is not null $$;

revoke all on function public.crear_invitacion(text, bigint, int[], text) from public, anon;
revoke all on function public.canjear_invitacion(text) from public, anon;
revoke all on function public.plazas_libres(int) from public, anon;
grant execute on function public.crear_invitacion(text, bigint, int[], text), public.canjear_invitacion(text), public.plazas_libres(int) to authenticated;

-- ---------- RLS: activar en todas las tablas ---------------------------
do $$ declare t text; begin
  foreach t in array array['perfiles','modalidades','socios','socio_modalidad','entrenador_modalidad','pagos','licencias','firmas','productos','pedidos','eventos','invitaciones','intentos','solicitudes','inscripciones_evento'] loop
    execute format('alter table %I enable row level security', t);
  end loop; end $$;

-- Borrar políticas anteriores para poder re-ejecutar el script
do $$ declare p record; begin
  for p in select policyname, tablename from pg_policies where schemaname = 'public' loop
    execute format('drop policy %I on %I', p.policyname, p.tablename);
  end loop; end $$;

-- perfiles: cada uno ve el suyo; nadie se cambia el rol ni se aprueba a sí mismo (C-1)
create policy perfil_ver on perfiles for select using (id = auth.uid() or mi_rol() = 'adm');
create policy perfil_editar on perfiles for update using (id = auth.uid())
  with check (id = auth.uid()
              and rol = (select p.rol from perfiles p where p.id = auth.uid())
              and aprobado = (select p.aprobado from perfiles p where p.id = auth.uid()));
-- (perfil_editar se endurece al final, en «Auditoría de seguridad»)
create policy perfil_admin on perfiles for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

-- catálogo visible para cualquier usuario aprobado; solo el admin lo cambia
create policy mod_ver  on modalidades for select using (mi_rol() is not null);
create policy mod_adm  on modalidades for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');
create policy prod_ver on productos   for select using (mi_rol() is not null and activo);
create policy prod_adm on productos   for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');
create policy ev_ver   on eventos     for select using (mi_rol() is not null and activo);
create policy ev_adm   on eventos     for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

-- socios (C-3): el deportista o tutor ve su ficha; el entrenador, solo alumnos de sus modalidades; el admin, todo
create policy socio_propio on socios for select using (user_id = auth.uid() or tutor_id = auth.uid());
create policy socio_ent    on socios for select using (mi_rol() = 'ent' and entrena_socio(id));
create policy socio_adm    on socios for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

create policy sm_ver on socio_modalidad for select using (es_mio(socio_id) or (mi_rol() = 'ent' and entrena_socio(socio_id)));
create policy sm_adm on socio_modalidad for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');
create policy em_ver on entrenador_modalidad for select using (entrenador_id = auth.uid() or mi_rol() = 'adm');
create policy em_adm on entrenador_modalidad for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

-- pagos: el deportista solo los lee; marca el entrenador (de esa modalidad) o el admin; deshacer en 24 h
create policy pago_ver on pagos for select using (es_mio(socio_id) or (mi_rol() = 'ent' and entrena_socio(socio_id)) or mi_rol() = 'adm');
create policy pago_ent on pagos for insert with check (mi_rol() = 'ent' and entrena_socio(socio_id) and metodo = 'efectivo' and marcado_por = auth.uid());
create policy pago_ent_deshacer on pagos for delete using (mi_rol() = 'ent' and marcado_por = auth.uid() and creado > now() - interval '24 hours');
create policy pago_adm on pagos for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

-- licencias: la pide el propio deportista/tutor; la ve su entrenador; pagada solo la marca entrenador o admin
create policy lic_ver on licencias for select using (es_mio(socio_id) or (mi_rol() = 'ent' and entrena_socio(socio_id)) or mi_rol() = 'adm');
create policy lic_pedir on licencias for insert with check (es_mio(socio_id) and pagada = false);
create policy lic_ent_pagar on licencias for update using (mi_rol() = 'ent' and entrena_socio(socio_id)) with check (mi_rol() = 'ent' and entrena_socio(socio_id));
create policy lic_adm on licencias for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

-- firmas (L-2): se crean una vez y no se pueden cambiar ni borrar
create policy firma_crear on firmas for insert with check (es_mio(socio_id) and firmado_por = auth.uid());
create policy firma_ver   on firmas for select using (es_mio(socio_id) or mi_rol() = 'adm');

-- pedidos de Equípate: el deportista pide y ve los suyos; el admin los atiende y quita
create policy ped_crear on pedidos for insert with check (es_mio(socio_id) and atendido = false);
create policy ped_ver   on pedidos for select using (es_mio(socio_id) or mi_rol() = 'adm');
create policy ped_adm   on pedidos for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

-- solicitudes de alta: cada uno la suya (una sola vez); el admin las ve y las borra al aprobar
create policy sol_crear on solicitudes for insert with check (user_id = auth.uid());
create policy sol_ver   on solicitudes for select using (user_id = auth.uid() or mi_rol() = 'adm');
create policy sol_adm   on solicitudes for delete using (mi_rol() = 'adm');

-- inscripciones a eventos: el deportista o tutor apunta y quita al suyo; el entrenador ve a sus alumnos; el admin todo
create policy ins_ver    on inscripciones_evento for select using (es_mio(socio_id) or (mi_rol() = 'ent' and entrena_socio(socio_id)) or mi_rol() = 'adm');
create policy ins_crear  on inscripciones_evento for insert with check (mi_rol() in ('dep','tut') and es_mio(socio_id));
create policy ins_quitar on inscripciones_evento for delete using (mi_rol() in ('dep','tut') and es_mio(socio_id));
create policy ins_adm    on inscripciones_evento for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

-- invitaciones e intentos: sin políticas = nadie los lee desde la app (solo las funciones)

-- ---------- Almacenamiento privado --------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', false, 10485760, array['image/jpeg','image/png','image/webp']),
       ('documentos', 'documentos', false, 10485760, array['application/pdf'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists foto_ver on storage.objects;
drop policy if exists foto_subir on storage.objects;
drop policy if exists foto_adm on storage.objects;
drop policy if exists doc_ver on storage.objects;
drop policy if exists doc_subir on storage.objects;

-- Fotos: carpeta = id del usuario. La política foto_ver está al final, en «Auditoría de seguridad» (C-3)
create policy foto_subir on storage.objects for insert with check (bucket_id = 'fotos' and mi_rol() is not null and (storage.foldername(name))[1] = auth.uid()::text);
create policy foto_adm on storage.objects for all using (bucket_id = 'fotos' and mi_rol() = 'adm') with check (bucket_id = 'fotos' and mi_rol() = 'adm');

-- Documentos firmados: solo el dueño y el admin
create policy doc_ver on storage.objects for select using (bucket_id = 'documentos' and ((storage.foldername(name))[1] = auth.uid()::text or mi_rol() = 'adm'));
create policy doc_subir on storage.objects for insert with check (bucket_id = 'documentos' and mi_rol() is not null and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- Datos iniciales ----------------------------------------------
insert into modalidades(nombre, precio, color) values
 ('Kickboxing',35,'#ff3b3b'),('Boxeo',35,'#ffd23f'),('Selfdefense',30,'#33c9ff'),('Kickboxing Infantil',25,'#3ddc84'),
 ('Kickboxing Cadete',30,'#a3e635'),('Kickboxing Mañanas',30,'#ff9a2e'),('Kickboxing 17:00',30,'#ff4fb0'),('MMA',null,'#b07bff'),('Cardiokickboxing',30,'#ff4fb0')
on conflict (nombre) do nothing;

-- ---------- Administrador del club ------------------------------------
-- El email del club pasa a administrador SOLO cuando su email está confirmado (prueba que es suyo)
create or replace function public.admin_del_club() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if lower(new.email) = 'avilakickboxing@gmail.com' and new.email_confirmed_at is not null then
    update perfiles set rol = 'adm', aprobado = true where id = new.id;
  end if;
  return new;
end $$;
drop trigger if exists admin_al_confirmar on auth.users;
create trigger admin_al_confirmar after insert or update of email_confirmed_at on auth.users
  for each row execute function public.admin_del_club();

-- Funciones de apoyo: solo usuarios con sesión. Funciones de trigger: nadie por la API.
revoke execute on function public.mi_rol(), public.entrena_socio(bigint), public.es_mio(bigint),
  public.foto_de_menor(text), public.foto_de_alumno(text) from public, anon;
grant execute on function public.mi_rol(), public.entrena_socio(bigint), public.es_mio(bigint),
  public.foto_de_menor(text), public.foto_de_alumno(text) to authenticated;
revoke execute on function public.nuevo_perfil(), public.control_plazas(), public.control_bajar_plazas(),
  public.admin_del_club() from public, anon, authenticated;

-- ---------- Fotos de perfil ---------------------------------------------
alter table perfiles add column if not exists foto_path text;

-- ---------- Permisos de la API (los proyectos nuevos de Supabase no los dan solos) ----
grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
revoke truncate, trigger, references on all tables in schema public from anon, authenticated;
alter default privileges in schema public grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema public grant usage, select on sequences to authenticated;
revoke all on table invitaciones, intentos from anon, authenticated;

-- ---------- Auditoría de seguridad 30/11/2026 (igual que seguridad_2026-11-30.sql) ----
create or replace function public.foto_de_staff(p text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from perfiles where foto_path = p and aprobado and rol in ('adm','ent')
                   and split_part(p, '/', 1) = id::text)
     and not exists (select 1 from socios where foto_path = p and menor) $$;
revoke execute on function public.foto_de_staff(text) from public, anon;
grant execute on function public.foto_de_staff(text) to authenticated;

drop policy if exists foto_ver on storage.objects;
create policy foto_ver on storage.objects for select using (
  bucket_id = 'fotos' and (
    mi_rol() = 'adm'
    or (storage.foldername(name))[1] = auth.uid()::text
    or (mi_rol() = 'ent' and foto_de_alumno(name))
    or (mi_rol() is not null and foto_de_staff(name))));

drop policy if exists perfil_editar on perfiles;
create policy perfil_editar on perfiles for update using (id = auth.uid())
  with check (id = auth.uid()
              and rol = (select p.rol from perfiles p where p.id = auth.uid())
              and aprobado = (select p.aprobado from perfiles p where p.id = auth.uid())
              and email is not distinct from (select p.email from perfiles p where p.id = auth.uid())
              and foto_path is not distinct from (select p.foto_path from perfiles p where p.id = auth.uid()));

create or replace function public.licencia_solo_pagada() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if mi_rol() = 'ent' and (new.id, new.socio_id, new.temporada, new.tipo, new.datos, new.tasa, new.creado)
       is distinct from (old.id, old.socio_id, old.temporada, old.tipo, old.datos, old.tasa, old.creado) then
    raise exception 'El entrenador solo puede marcar la licencia como pagada';
  end if;
  return new;
end $$;
revoke execute on function public.licencia_solo_pagada() from public, anon, authenticated;
drop trigger if exists licencia_solo_pagada on licencias;
create trigger licencia_solo_pagada before update on licencias
  for each row execute function public.licencia_solo_pagada();

create or replace function public.poner_foto(p text, socio bigint default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or p is null or split_part(p, '/', 1) <> auth.uid()::text then raise exception 'Ruta no válida'; end if;
  if socio is not null and not exists (select 1 from socios where id = socio and user_id = auth.uid()) then
    if not es_mio(socio) then raise exception 'No es tu ficha'; end if;
    update socios set foto_path = p where id = socio;          -- foto del hijo: no toca el perfil del tutor
  else
    update socios set foto_path = p where user_id = auth.uid();
    update perfiles set foto_path = p where id = auth.uid();
  end if;
end $$;
revoke all on function public.poner_foto(text, bigint) from public, anon;
grant execute on function public.poner_foto(text, bigint) to authenticated;
-- ---------- Clases, reservas y asistencia --------------------------------------------
create table if not exists clases (
  id          serial primary key,
  dia         smallint not null check (dia between 0 and 6),   -- 0 = lunes
  pos         smallint not null,                               -- orden dentro del día (no se reutiliza)
  hora_ini    text not null,
  hora_fin    text not null,
  nombre      text not null default '',
  color       text not null default '#33c9ff',
  plazas      int  not null default 40 check (plazas between 1 and 200),
  etiqueta    text not null default '',
  modalidades int[] not null default '{}',
  especial    boolean not null default false,                  -- entrenamiento especial: solo invitados por el admin
  borrada     boolean not null default false,
  unique (dia, pos)
);
create table if not exists reservas (
  clase_id int references clases on delete cascade,
  fecha    date not null,
  socio_id bigint references socios on delete cascade,
  creado   timestamptz not null default now(),
  primary key (clase_id, fecha, socio_id)
);
create index if not exists reservas_socio on reservas(socio_id, fecha);
create index if not exists reservas_fecha on reservas(fecha);
create table if not exists asistencia (
  clase_id    int references clases on delete cascade,
  fecha       date not null,
  socio_id    bigint references socios on delete cascade,
  presente    boolean not null default true,
  marcado_por uuid references perfiles on delete set null,
  creado      timestamptz not null default now(),
  primary key (clase_id, fecha, socio_id)
);
create index if not exists asistencia_socio on asistencia(socio_id, fecha);

-- ¿El usuario entrena alguna modalidad de esta clase?
create or replace function public.entrena_clase(c int) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from clases k join entrenador_modalidad em on em.modalidad_id = any(k.modalidades)
                 where k.id = c and em.entrenador_id = auth.uid()) $$;
-- ¿Este socio puede reservar esta clase? (está inscrito en alguna de sus modalidades)
create or replace function public.puede_clase(c int, s bigint) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from clases k join socio_modalidad sm on sm.modalidad_id = any(k.modalidades)
                 where k.id = c and sm.socio_id = s and not k.borrada and not k.especial) $$;
-- Plazas ocupadas por clase y día (solo números, sin nombres)
create or replace function public.ocupacion(desde date, hasta date)
returns table(clase_id int, fecha date, n int)
language sql stable security definer set search_path = public as $$
  select r.clase_id, r.fecha, count(*)::int from reservas r
  where r.fecha between desde and hasta and mi_rol() is not null and hasta - desde <= 62
  group by r.clase_id, r.fecha $$;
-- Aforo: no se puede reservar por encima de las plazas de la clase
create or replace function public.control_aforo() returns trigger
language plpgsql security definer set search_path = public as $$
declare cap int; d smallint; usadas int;
begin
  select plazas, dia into cap, d from clases where id = new.clase_id and not borrada for update;
  if cap is null then raise exception 'Clase no disponible'; end if;
  if extract(isodow from new.fecha)::int - 1 <> d then raise exception 'Ese día no hay esta clase'; end if;
  select count(*) into usadas from reservas where clase_id = new.clase_id and fecha = new.fecha;
  if usadas >= cap then raise exception 'No quedan plazas'; end if;
  return new;
end $$;
drop trigger if exists control_aforo on reservas;
create trigger control_aforo before insert on reservas for each row execute function public.control_aforo();

revoke execute on function public.control_aforo() from public, anon, authenticated;
revoke all on function public.entrena_clase(int), public.puede_clase(int, bigint), public.ocupacion(date, date) from public, anon;
grant execute on function public.entrena_clase(int), public.puede_clase(int, bigint), public.ocupacion(date, date) to authenticated;

alter table clases enable row level security;
alter table reservas enable row level security;
alter table asistencia enable row level security;
drop policy if exists cl_ver on clases;      drop policy if exists cl_adm on clases;
drop policy if exists res_ver on reservas;   drop policy if exists res_crear on reservas;
drop policy if exists res_quitar on reservas; drop policy if exists res_adm on reservas;
drop policy if exists as_ver on asistencia;  drop policy if exists as_ent on asistencia;
drop policy if exists as_adm on asistencia;

create policy cl_ver on clases for select using (mi_rol() is not null);
create policy cl_adm on clases for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

-- reservas: el deportista o tutor reserva y cancela las suyas (desde el domingo anterior y nunca en el pasado)
create policy res_ver on reservas for select using (es_mio(socio_id) or (mi_rol() = 'ent' and entrena_clase(clase_id)) or mi_rol() = 'adm');
create policy res_crear on reservas for insert with check (
  mi_rol() in ('dep','tut') and es_mio(socio_id) and puede_clase(clase_id, socio_id)
  and fecha >= (now() at time zone 'Europe/Madrid')::date
  and date_trunc('week', fecha)::date - 1 <= (now() at time zone 'Europe/Madrid')::date);
create policy res_quitar on reservas for delete using (
  mi_rol() in ('dep','tut') and es_mio(socio_id) and fecha >= (now() at time zone 'Europe/Madrid')::date);
create policy res_adm on reservas for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

-- asistencia: pasa lista el entrenador de esa clase o el admin; el deportista ve la suya
create policy as_ver on asistencia for select using (es_mio(socio_id) or (mi_rol() = 'ent' and entrena_clase(clase_id)) or mi_rol() = 'adm');
create policy as_ent on asistencia for all using (mi_rol() = 'ent' and entrena_clase(clase_id))
  with check (mi_rol() = 'ent' and entrena_clase(clase_id) and marcado_por = auth.uid());
create policy as_adm on asistencia for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');

grant select, insert, update, delete on clases, reservas, asistencia to authenticated;
grant usage, select on sequence clases_id_seq to authenticated;
revoke truncate, trigger, references on clases, reservas, asistencia from anon, authenticated;

-- Horario inicial del club (solo si aún no hay clases)
insert into clases (dia, pos, hora_ini, hora_fin, nombre, color, plazas, etiqueta, modalidades, especial)
select v.dia, v.pos, v.hi, v.hf, v.nombre, v.color, 40, v.etq,
       coalesce((select array_agg(m.id order by m.id) from modalidades m where m.nombre = any(v.mods)), '{}'), v.esp
from (values
 (0,0,'19:15','20:15','Cardiokickboxing','#ff4fb0','Queen Kickboxing',array['Cardiokickboxing']::text[],false),
 (0,1,'20:30','21:45','Boxeo','#ffd23f','',array['Boxeo']::text[],false),
 (1,0,'11:00','12:00','Kickboxing','#ff3b3b','Mañanas',array['Kickboxing Mañanas']::text[],false),
 (1,1,'17:00','18:00','Kickboxing','#ff3b3b','',array['Kickboxing 17:00']::text[],false),
 (1,2,'18:00','19:00','Kickboxing Cadete','#3ddc84','9 a 13 años',array['Kickboxing Cadete']::text[],false),
 (1,3,'19:15','20:15','Kickboxing Selfdefense','#33c9ff','',array['Selfdefense']::text[],false),
 (1,4,'20:30','21:45','Kickboxing','#ff3b3b','Junior y Senior +14',array['Kickboxing']::text[],false),
 (2,0,'18:00','19:00','Kickboxing Infantil','#3ddc84','5 a 8 años',array['Kickboxing Infantil']::text[],false),
 (2,1,'19:15','20:15','Cardiokickboxing','#ff4fb0','Queen Kickboxing',array['Cardiokickboxing']::text[],false),
 (2,2,'20:30','21:45','Boxeo','#ffd23f','',array['Boxeo']::text[],false),
 (3,0,'11:00','12:00','Kickboxing','#ff3b3b','Mañanas',array['Kickboxing Mañanas']::text[],false),
 (3,1,'17:00','18:00','Kickboxing','#ff3b3b','',array['Kickboxing 17:00']::text[],false),
 (3,2,'18:00','19:00','Kickboxing Cadete','#3ddc84','9 a 13 años',array['Kickboxing Cadete']::text[],false),
 (3,3,'19:15','20:15','Kickboxing Selfdefense','#33c9ff','',array['Selfdefense']::text[],false),
 (3,4,'20:30','21:45','Kickboxing','#ff3b3b','Junior y Senior +14',array['Kickboxing']::text[],false),
 (4,0,'19:15','20:15','Kickboxing y Boxeo','#ff3b3b','',array['Kickboxing','Boxeo']::text[],false),
 (5,0,'10:30','12:30','Entrenamiento especial','#b07bff','Sábados alternos · horario por confirmar',array[]::text[],true),
 (5,1,'12:30','13:30','MMA','#b07bff','Horario por confirmar',array['MMA']::text[],false)
) as v(dia, pos, hi, hf, nombre, color, etq, mods, esp)
where not exists (select 1 from clases);


-- ---------- Invitación por email confirmado ---------------------------------------------
-- Si el admin invitó a este email y la persona ya lo ha confirmado, la invitación se aplica sola
-- (sirve aunque el código se pierda al abrir el enlace del email en otra pestaña o en Safari).
create or replace function public.canjear_por_email() returns boolean
language plpgsql security definer set search_path = public as $$
declare em text; r text; s bigint; m int[];
begin
  if auth.uid() is null then return false; end if;
  select lower(email) into em from auth.users where id = auth.uid() and email_confirmed_at is not null;
  if em is null then return false; end if;
  update invitaciones set usado_por = auth.uid()
   where codigo_hash = (select codigo_hash from invitaciones
                         where lower(email) = em and usado_por is null and caduca > now()
                         order by caduca desc limit 1)
   returning rol, socio_id, modalidades into r, s, m;
  if r is null then return false; end if;
  update perfiles set rol = r, aprobado = true where id = auth.uid();
  if s is not null then
    if r = 'tut' then update socios set tutor_id = auth.uid() where id = s and tutor_id is null;
    else update socios set user_id = auth.uid() where id = s and user_id is null; end if;
  end if;
  if r = 'ent' and m is not null then
    insert into entrenador_modalidad(entrenador_id, modalidad_id) select auth.uid(), unnest(m) on conflict do nothing;
  end if;
  return true;
end $$;
revoke all on function public.canjear_por_email() from public, anon;
grant execute on function public.canjear_por_email() to authenticated;

-- ---------- Datos de perfil que guarda cada usuario ---------------------------------------
-- Entrenadores y administrador: su ficha (apellidos, DNI, móvil, tallas…) en perfiles.ficha
alter table perfiles add column if not exists ficha jsonb not null default '{}';
alter table socios add column if not exists datos jsonb not null default '{}';
do $$ begin
  alter table perfiles add constraint perfiles_ficha_tam check (pg_column_size(ficha) < 8000);
exception when duplicate_object then null; end $$;
do $$ begin
  alter table socios add constraint socios_datos_tam check (pg_column_size(datos) < 8000);
exception when duplicate_object then null; end $$;

-- Deportista o tutor: actualiza los datos de contacto de su ficha. Nombre, DNI y nacimiento
-- solo se rellenan si estaban vacíos; para cambiarlos después hay que pedirlo al club.
create or replace function public.guardar_mi_ficha(socio bigint, d jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare t text := nullif(trim(coalesce(d->>'f','')), '');
begin
  if auth.uid() is null or not es_mio(socio) then raise exception 'No es tu ficha'; end if;
  if pg_column_size(d) > 6000 then raise exception 'Datos demasiado grandes'; end if;
  update socios set
    movil        = left(nullif(trim(coalesce(d->>'mv','')), ''), 20),
    email        = left(nullif(trim(coalesce(d->>'e','')), ''), 120),
    domicilio    = left(nullif(trim(coalesce(d->>'dir','')), ''), 200),
    sexo         = case when d->>'s' in ('F','M') then d->>'s' else sexo end,
    tutor_nombre = case when menor then left(nullif(trim(coalesce(d->>'tn','')), ''), 120) else tutor_nombre end,
    nombre       = case when coalesce(nombre,'') = '' then left(coalesce(d->>'n',''), 80) else nombre end,
    apellidos    = case when coalesce(apellidos,'') = '' then left(coalesce(d->>'a',''), 120) else apellidos end,
    dni          = case when coalesce(dni,'') = '' then left(nullif(upper(trim(coalesce(d->>'dni',''))), ''), 12) else dni end,
    nacimiento   = case when nacimiento is null and t ~ '^\d{4}-\d{2}-\d{2}$' then t::date else nacimiento end,
    datos        = (d - 'n' - 'a' - 'dni' - 'f')
  where id = socio;
end $$;
revoke all on function public.guardar_mi_ficha(bigint, jsonb) from public, anon;
grant execute on function public.guardar_mi_ficha(bigint, jsonb) to authenticated;

-- ---------- Eventos creados por entrenadores --------------------------------------------
-- El entrenador crea eventos solo para sus modalidades, y modifica o borra solo los suyos.
-- El admin los ve todos y puede modificarlos o borrarlos (política ev_adm).
alter table eventos add column if not exists creado_por uuid references perfiles on delete set null;
create or replace function public.mis_modalidades() returns int[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(modalidad_id), '{}') from entrenador_modalidad where entrenador_id = auth.uid() $$;
create or replace function public.evento_mio(ev int) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from eventos where id = ev and creado_por = auth.uid()) $$;
revoke all on function public.mis_modalidades(), public.evento_mio(int) from public, anon;
grant execute on function public.mis_modalidades(), public.evento_mio(int) to authenticated;
drop policy if exists ev_ent_crear on eventos;
drop policy if exists ev_ent_editar on eventos;
drop policy if exists ev_ent_borrar on eventos;
drop policy if exists ev_ent_ver on eventos;
create policy ev_ent_ver on eventos for select using (mi_rol() = 'ent' and creado_por = auth.uid());
create policy ev_ent_crear on eventos for insert with check (
  mi_rol() = 'ent' and creado_por = auth.uid() and cardinality(modalidades) > 0 and modalidades <@ mis_modalidades());
create policy ev_ent_editar on eventos for update using (mi_rol() = 'ent' and creado_por = auth.uid())
  with check (mi_rol() = 'ent' and creado_por = auth.uid() and cardinality(modalidades) > 0 and modalidades <@ mis_modalidades());
create policy ev_ent_borrar on eventos for delete using (mi_rol() = 'ent' and creado_por = auth.uid());
-- El entrenador ve quién se ha apuntado a sus eventos y puede quitar a alguien
drop policy if exists ins_ent_ver on inscripciones_evento;
drop policy if exists ins_ent_quitar on inscripciones_evento;
create policy ins_ent_ver on inscripciones_evento for select using (mi_rol() = 'ent' and evento_mio(evento_id));
create policy ins_ent_quitar on inscripciones_evento for delete using (mi_rol() = 'ent' and evento_mio(evento_id));

-- ---------- Examen de grados (cinturones, precio por cinturón y diploma) -------------------
-- Escala por edad el día del examen: menos de 14 años = infantil/cadete; 14 o más = junior/senior.
alter table eventos add column if not exists precios jsonb;          -- {"adulto":{"amarillo":10,…},"infantil":{…}}
alter table eventos add column if not exists diploma_texto text;
alter table eventos add column if not exists diploma_path text;      -- plantilla PDF en el bucket privado 'diplomas'
alter table eventos add column if not exists diploma_y int not null default 50 check (diploma_y between 5 and 95);
alter table inscripciones_evento add column if not exists cinturon text;
alter table inscripciones_evento add column if not exists escala text;
alter table inscripciones_evento add column if not exists precio numeric(8,2);
alter table inscripciones_evento add column if not exists aprobado boolean not null default false;

create or replace function public.precios_grados() returns jsonb language sql immutable as $$
  select '{"adulto":{"amarillo":10,"naranja":15,"verde":20,"azul":25,"marrón":30},
           "infantil":{"blanco-amarillo":10,"amarillo":10,"amarillo-naranja":10,"naranja":10,"naranja-verde":10,"verde":10,
                       "verde-azul":15,"azul":15,"azul-marrón":15,"marrón":15}}'::jsonb $$;

create or replace function public.grados_inscripcion() returns trigger
language plpgsql security definer set search_path = public as $$
declare e record; nac date; edad int; esc text; pr numeric;
begin
  select tipo, fecha, precio, coalesce(precios, precios_grados()) as precios into e from eventos where id = new.evento_id;
  if e.tipo is distinct from 'grados' then
    new.cinturon := null; new.escala := null; new.precio := e.precio; new.aprobado := false; return new;
  end if;
  select nacimiento into nac from socios where id = new.socio_id;
  if nac is null then raise exception 'Falta la fecha de nacimiento del deportista'; end if;
  edad := extract(year from age(coalesce(e.fecha, current_date), nac))::int;
  esc := case when edad < 14 then 'infantil' else 'adulto' end;
  pr := (e.precios -> esc ->> new.cinturon)::numeric;
  if new.cinturon is null or pr is null then raise exception 'Ese cinturón no corresponde a su edad'; end if;
  new.escala := esc; new.precio := pr; new.aprobado := false;
  return new;
end $$;
drop trigger if exists grados_inscripcion on inscripciones_evento;
create trigger grados_inscripcion before insert on inscripciones_evento for each row execute function public.grados_inscripcion();

-- Al marcar aprobado, el entrenador no puede tocar nada más
create or replace function public.solo_aprobado() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if mi_rol() is distinct from 'adm' then
    new.evento_id := old.evento_id; new.socio_id := old.socio_id; new.cinturon := old.cinturon;
    new.escala := old.escala; new.precio := old.precio; new.creado := old.creado;
  end if;
  return new;
end $$;
drop trigger if exists solo_aprobado on inscripciones_evento;
create trigger solo_aprobado before update on inscripciones_evento for each row execute function public.solo_aprobado();
revoke execute on function public.grados_inscripcion(), public.solo_aprobado() from public, anon, authenticated;

-- El entrenador marca aprobado a sus alumnos (o en sus propios eventos)
drop policy if exists ins_ent_aprobar on inscripciones_evento;
create policy ins_ent_aprobar on inscripciones_evento for update
  using (mi_rol() = 'ent' and (entrena_socio(socio_id) or evento_mio(evento_id)))
  with check (mi_rol() = 'ent' and (entrena_socio(socio_id) or evento_mio(evento_id)));

-- Plantillas de diploma: las sube el admin; las leen los usuarios aprobados para generar su diploma
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('diplomas', 'diplomas', false, 10485760, array['application/pdf'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists dipl_ver on storage.objects;
drop policy if exists dipl_adm on storage.objects;
create policy dipl_ver on storage.objects for select using (bucket_id = 'diplomas' and mi_rol() is not null);
create policy dipl_adm on storage.objects for all using (bucket_id = 'diplomas' and mi_rol() = 'adm') with check (bucket_id = 'diplomas' and mi_rol() = 'adm');

-- ---------- Último paso, en el panel de Supabase ------------------------------------------
-- En Authentication › Users › Add user, crea avilakickboxing@gmail.com con su contraseña
-- y marca «Auto Confirm User». Al quedar confirmado pasa solo a administrador.

-- ---------- Cuotas mensuales: primer mes a pagar, pausas, aviso desde el día 6 y bloqueo desde el día 10 ----------
-- pago_desde: primer mes que el deportista tiene que pagar. Cuota especial 0 = exento (sin avisos ni bloqueo).
alter table socios add column if not exists pago_desde date not null
  default greatest(date_trunc('month', now() at time zone 'Europe/Madrid')::date, date '2026-12-01');
-- Para probar la app se cobra ya diciembre de 2026 (pedido por el club el 1/12/2026)
update socios set pago_desde = date '2026-12-01' where pago_desde > date '2026-12-01';

-- Pausas: el admin desconecta a un deportista un mes que no va a entrenar (no paga ni puede reservar ese mes)
create table if not exists pausas (
  socio_id bigint references socios on delete cascade,
  mes      date not null check (extract(day from mes) = 1),
  creado   timestamptz not null default now(),
  primary key (socio_id, mes)
);
alter table pausas enable row level security;
drop policy if exists pausa_ver on pausas; drop policy if exists pausa_adm on pausas;
create policy pausa_ver on pausas for select using (es_mio(socio_id) or (mi_rol() = 'ent' and entrena_socio(socio_id)) or mi_rol() = 'adm');
create policy pausa_adm on pausas for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');
grant select, insert, update, delete on pausas to authenticated;
revoke all on pausas from anon;
revoke truncate, trigger, references on pausas from authenticated;

-- Meses que debe un socio en la fecha «hoy»: desde pago_desde hasta el mes actual, sin pago ni pausa.
-- El mes actual solo cuenta a partir del día «umbral» (6 = aviso, 10 = bloqueo).
create or replace function public.meses_debe(s bigint, hoy date, umbral int) returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from socios x
  cross join lateral generate_series(x.pago_desde, date_trunc('month', hoy)::date, interval '1 month') g(m)
  where x.id = s and not x.baja and coalesce(x.cuota_especial, 1) <> 0
    and (g.m::date < date_trunc('month', hoy)::date or extract(day from hoy) >= umbral)
    and (umbral < 10 or g.m::date >= date '2027-01-01')   -- diciembre de 2026 es de prueba: no bloquea
    and not exists (select 1 from pagos p where p.socio_id = s and p.mes = g.m::date)
    and not exists (select 1 from pausas z where z.socio_id = s and z.mes = g.m::date) $$;
revoke execute on function public.meses_debe(bigint, date, int) from public, anon, authenticated;

-- Reservas: el deportista o tutor no reserva si tiene cuotas pendientes desde el día 10, ni en un mes en pausa
create or replace function public.control_cuota() returns trigger
language plpgsql security definer set search_path = public as $$
declare hoy date := (now() at time zone 'Europe/Madrid')::date;
begin
  if mi_rol() in ('dep','tut') then
    if exists (select 1 from pausas where socio_id = new.socio_id and mes = date_trunc('month', new.fecha)::date) then
      raise exception 'Pausa: ese mes estás en pausa y no puedes reservar'; end if;
    if meses_debe(new.socio_id, hoy, 10) > 0 then
      raise exception 'Cuota pendiente: no puedes reservar hasta que pagues'; end if;
  end if;
  return new;
end $$;
drop trigger if exists control_cuota on reservas;
create trigger control_cuota before insert on reservas for each row execute function public.control_cuota();
revoke execute on function public.control_cuota() from public, anon, authenticated;

-- ---------- Alta rápida desde «Pasar lista»: el entrenador de esa clase o el admin crea la ficha ----------
-- Crea el socio en la clase y una invitación por email: al confirmar el correo y entrar, la cuenta queda
-- aprobada y enlazada con la ficha (canjear_por_email). La contraseña la crea Supabase Auth, nunca esta tabla.
create or replace function public.alta_en_clase(p_nombre text, p_apellidos text, p_email text, p_movil text,
                                                p_modalidad int, p_tutor text default null) returns bigint
language plpgsql security definer set search_path = public, extensions as $$
declare s bigint; em text := lower(trim(coalesce(p_email, ''))); mn boolean := nullif(trim(coalesce(p_tutor, '')), '') is not null;
begin
  if not (mi_rol() = 'adm' or (mi_rol() = 'ent' and exists (select 1 from entrenador_modalidad
          where entrenador_id = auth.uid() and modalidad_id = p_modalidad))) then
    raise exception 'Alta: solo el administrador o el entrenador de esa clase'; end if;
  if (select count(*) from socios where datos->>'alta_por' = auth.uid()::text and creado > now() - interval '1 day') >= 30 then
    raise exception 'Alta: demasiadas altas hoy, habla con el club'; end if;
  if length(trim(coalesce(p_nombre, ''))) < 2 or length(p_nombre) > 80 or length(coalesce(p_apellidos, '')) > 120
     or length(coalesce(p_tutor, '')) > 160 or length(coalesce(p_movil, '')) > 40 then
    raise exception 'Alta: revisa el nombre'; end if;
  if em !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' or length(em) > 200 then raise exception 'Alta: el correo no es válido'; end if;
  if exists (select 1 from perfiles where lower(email) = em) then
    raise exception 'Alta: ese correo ya tiene cuenta en la app. Búscalo en la lista por su nombre'; end if;
  if not exists (select 1 from modalidades where id = p_modalidad) then raise exception 'Alta: clase no válida'; end if;
  insert into socios(nombre, apellidos, email, movil, menor, tutor_nombre, datos)
  values (trim(p_nombre), trim(coalesce(p_apellidos, '')), em, nullif(trim(coalesce(p_movil, '')), ''), mn,
          case when mn then trim(p_tutor) end,
          jsonb_build_object('origen', 'Alta en clase', 'alta_por', auth.uid()::text))
  returning id into s;
  insert into socio_modalidad(socio_id, modalidad_id, principal) values (s, p_modalidad, true);
  insert into invitaciones(codigo_hash, rol, socio_id, modalidades, email, caduca)
  values (encode(digest(gen_random_uuid()::text || clock_timestamp()::text, 'sha256'), 'hex'),
          case when mn then 'tut' else 'dep' end, s, '{}', em, now() + interval '60 days');
  return s;
end $$;
revoke all on function public.alta_en_clase(text, text, text, text, int, text) from public, anon;
grant execute on function public.alta_en_clase(text, text, text, text, int, text) to authenticated;
