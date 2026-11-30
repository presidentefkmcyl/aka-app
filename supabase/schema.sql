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
  insert into perfiles(id, email, nombre) values (new.id, lower(new.email), coalesce(new.raw_user_meta_data->>'nombre',''))
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists al_registrarse on auth.users;
create trigger al_registrarse after insert on auth.users for each row execute function public.nuevo_perfil();

-- Canjear código de invitación: un solo uso, caduca, máximo 5 intentos cada 15 minutos (H-1, M-3)
create or replace function public.canjear_invitacion(codigo text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare r text;
begin
  if auth.uid() is null then raise exception 'Sin sesión'; end if;
  if (select count(*) from intentos where uid = auth.uid() and ts > now() - interval '15 minutes') >= 5 then
    raise exception 'Demasiados intentos, espera 15 minutos'; end if;
  insert into intentos(uid) values (auth.uid());
  update invitaciones set usado_por = auth.uid()
   where codigo_hash = encode(digest(upper(trim(codigo)), 'sha256'), 'hex') and usado_por is null and caduca > now()
   returning rol into r;
  if r is null then return false; end if;
  update perfiles set rol = r, aprobado = true where id = auth.uid();   -- invitado por el club = aprobado
  return true;
end $$;

-- Crear invitación (solo admin). Devuelve el código en claro una única vez.
create or replace function public.crear_invitacion(para_rol text default 'dep') returns text
language plpgsql security definer set search_path = public, extensions as $$
declare c text := upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 10));
begin
  if mi_rol() is distinct from 'adm' then raise exception 'Solo el administrador'; end if;
  insert into invitaciones(codigo_hash, rol) values (encode(digest(c, 'sha256'), 'hex'), para_rol);
  return c;
end $$;

revoke all on function public.crear_invitacion(text) from public, anon;
revoke all on function public.canjear_invitacion(text) from public, anon;
grant execute on function public.crear_invitacion(text), public.canjear_invitacion(text) to authenticated;

-- ---------- RLS: activar en todas las tablas ---------------------------
do $$ declare t text; begin
  foreach t in array array['perfiles','modalidades','socios','socio_modalidad','entrenador_modalidad','pagos','licencias','firmas','productos','pedidos','eventos','invitaciones','intentos','solicitudes'] loop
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

-- Fotos: carpeta = id del usuario. Las de menores solo las ven entrenadores y admin (C-3)
create policy foto_ver on storage.objects for select using (
  bucket_id = 'fotos' and (
    mi_rol() = 'adm'
    or (mi_rol() = 'ent' and (foto_de_alumno(name) or not foto_de_menor(name)))
    or (storage.foldername(name))[1] = auth.uid()::text
    or (mi_rol() is not null and not foto_de_menor(name))));
create policy foto_subir on storage.objects for insert with check (bucket_id = 'fotos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy foto_adm on storage.objects for all using (bucket_id = 'fotos' and mi_rol() = 'adm') with check (bucket_id = 'fotos' and mi_rol() = 'adm');

-- Documentos firmados: solo el dueño y el admin
create policy doc_ver on storage.objects for select using (bucket_id = 'documentos' and ((storage.foldername(name))[1] = auth.uid()::text or mi_rol() = 'adm'));
create policy doc_subir on storage.objects for insert with check (bucket_id = 'documentos' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- Datos iniciales ----------------------------------------------
insert into modalidades(nombre, precio, color) values
 ('Kickboxing',35,'#ff3b3b'),('Boxeo',35,'#ffd23f'),('Selfdefense',30,'#33c9ff'),('Kickboxing Infantil',25,'#3ddc84'),
 ('Kickboxing Cadete',30,'#a3e635'),('Kickboxing Mañanas',30,'#ff9a2e'),('Kickboxing 17:00',30,'#ff4fb0'),('MMA',null,'#b07bff'),('Cardiokickboxing',30,'#ff4fb0')
on conflict (nombre) do nothing;

-- ---------- Último paso, A MANO ------------------------------------------
-- 1) En Authentication › Users › Add user, crea avilakickboxing@gmail.com con su contraseña.
-- 2) Después ejecuta SOLO esta línea para hacerlo administrador:
--    update perfiles set rol = 'adm', aprobado = true where email = 'avilakickboxing@gmail.com';
