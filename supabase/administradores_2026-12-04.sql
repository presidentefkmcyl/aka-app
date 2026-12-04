-- =====================================================================================
-- Dar o quitar el rol de administrador desde la app · App Club AKA · 4/12/2026
-- Pegar entero en Supabase › SQL Editor › Run. Se puede ejecutar más de una vez.
--   · Un administrador puede hacer administrador a un socio con cuenta o a un entrenador.
--   · Puede invitar como administrador a una persona nueva o a un socio que aún no tiene cuenta.
--   · Puede quitar el rol (vuelve a entrenador, deportista o tutor), pero nunca a sí mismo
--     ni al último administrador.
--   · Cada cambio queda apuntado en «roles_historial» (quién, a quién y cuándo).
-- =====================================================================================

create table if not exists roles_historial (
  id        bigserial primary key,
  usuario   uuid,
  email     text not null default '',
  rol_antes text,
  rol_nuevo text,
  hecho_por uuid default auth.uid(),
  hecho_en  timestamptz not null default now()
);
alter table roles_historial enable row level security;
drop policy if exists rh_ver on roles_historial;
create policy rh_ver on roles_historial for select using (mi_rol() = 'adm');
grant select on roles_historial to authenticated;
revoke insert, update, delete, truncate, trigger, references on roles_historial from authenticated;
revoke all on roles_historial from anon;

-- Hacer o dejar de ser administrador (cuentas ya aprobadas)
create or replace function public.cambiar_admin(p_uid uuid, p_admin boolean) returns text
language plpgsql security definer set search_path = public as $$
declare r text; ap boolean; em text; nuevo text;
begin
  if mi_rol() is distinct from 'adm' then raise exception 'Administrador: solo otro administrador puede hacerlo'; end if;
  select rol, aprobado, email into r, ap, em from perfiles where id = p_uid for update;
  if not found then raise exception 'Administrador: no se encuentra esa cuenta'; end if;
  if not ap then raise exception 'Administrador: esa cuenta aún no está aprobada'; end if;
  if p_admin then
    if r = 'adm' then return r; end if;
    nuevo := 'adm';
  else
    if r <> 'adm' then return r; end if;
    if p_uid = auth.uid() then raise exception 'Administrador: no puedes quitarte el rol a ti mismo'; end if;
    if (select count(*) from perfiles where rol = 'adm' and aprobado) <= 1 then
      raise exception 'Administrador: tiene que quedar al menos un administrador'; end if;
    nuevo := case
      when exists (select 1 from entrenador_modalidad where entrenador_id = p_uid) then 'ent'
      when exists (select 1 from socios where tutor_id = p_uid) and not exists (select 1 from socios where user_id = p_uid) then 'tut'
      else 'dep' end;
  end if;
  update perfiles set rol = nuevo where id = p_uid;
  insert into roles_historial(usuario, email, rol_antes, rol_nuevo) values (p_uid, coalesce(em, ''), r, nuevo);
  return nuevo;
end $$;
revoke all on function public.cambiar_admin(uuid, boolean) from public, anon;
grant execute on function public.cambiar_admin(uuid, boolean) to authenticated;

alter table invitaciones drop constraint if exists invitaciones_rol_check;
alter table invitaciones add constraint invitaciones_rol_check check (rol in ('dep','tut','ent','adm'));

-- Invitaciones: ahora también de administrador (para una persona nueva o un socio sin cuenta)
create or replace function public.crear_invitacion(para_rol text default 'dep', socio bigint default null, mods int[] default '{}', para_email text default null)
returns text
language plpgsql security definer set search_path = public, extensions as $$
declare c text := upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 10));
begin
  if mi_rol() is distinct from 'adm' then raise exception 'Solo el administrador'; end if;
  if para_rol not in ('dep','tut','ent','adm') then raise exception 'Rol no válido'; end if;
  if socio is not null and not exists (select 1 from socios where id = socio) then raise exception 'Socio no existe'; end if;
  insert into invitaciones(codigo_hash, rol, socio_id, modalidades, email)
  values (encode(digest(c, 'sha256'), 'hex'), para_rol, socio, coalesce(mods, '{}'), lower(nullif(trim(para_email), '')));
  if para_rol = 'adm' then
    insert into roles_historial(usuario, email, rol_antes, rol_nuevo) values (null, coalesce(lower(nullif(trim(para_email), '')), ''), 'invitación', 'adm');
  end if;
  return c;
end $$;
revoke all on function public.crear_invitacion(text, bigint, int[], text) from public, anon;
grant execute on function public.crear_invitacion(text, bigint, int[], text) to authenticated;

-- Comprobación: debe salir una fila con todo a «true»
select exists (select 1 from pg_proc where proname = 'cambiar_admin') as cambiar_admin,
       exists (select 1 from pg_tables where tablename = 'roles_historial') as historial,
       pg_get_functiondef('public.crear_invitacion(text,bigint,int[],text)'::regprocedure) like '%''adm''%' as invitar_admin;
