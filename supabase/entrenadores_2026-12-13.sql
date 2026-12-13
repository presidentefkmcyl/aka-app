-- =====================================================================================
-- Dar o quitar el rol de entrenador a un socio desde el panel · App Club AKA · 13/12/2026
-- Pegar entero en Supabase › SQL Editor › Run. Se puede ejecutar más de una vez.
-- Requiere antes el SQL de administradores (tabla «roles_historial»).
--   · Solo un administrador puede hacerlo.
--   · Un socio que ya tiene cuenta pasa a entrenador al momento, sin código ni alta nueva,
--     y se le pueden marcar a la vez las clases que da.
--   · Si el socio es administrador, sigue siendo administrador y solo se le añaden las clases.
--   · Quitar el rol borra sus clases y le devuelve a deportista (o tutor, si solo tiene hijos).
--     A un administrador solo se le quitan las clases: sigue siendo administrador.
--   · Cada cambio queda apuntado en «roles_historial».
--   · Para un socio SIN cuenta, la app usa crear_invitacion('ent', ...) que ya existía.
-- =====================================================================================

create or replace function public.cambiar_entrenador(p_uid uuid, p_ent boolean, p_mods int[] default '{}')
returns text
language plpgsql security definer set search_path = public as $$
declare r text; ap boolean; em text; nuevo text;
begin
  if mi_rol() is distinct from 'adm' then raise exception 'Entrenador: solo el administrador puede hacerlo'; end if;
  select rol, aprobado, email into r, ap, em from perfiles where id = p_uid for update;
  if not found then raise exception 'Entrenador: no se encuentra esa cuenta'; end if;
  if not ap then raise exception 'Entrenador: esa cuenta aún no está aprobada. Apruébala primero en Socios'; end if;
  if coalesce(array_length(p_mods, 1), 0) > 30 then raise exception 'Entrenador: demasiadas clases'; end if;
  if p_ent then
    if exists (select 1 from unnest(coalesce(p_mods, '{}')) m where not exists (select 1 from modalidades where id = m)) then
      raise exception 'Entrenador: clase no válida'; end if;
    nuevo := case when r = 'adm' then 'adm' else 'ent' end;
    update perfiles set rol = nuevo where id = p_uid and rol is distinct from nuevo;
    insert into entrenador_modalidad(entrenador_id, modalidad_id)
      select p_uid, m from unnest(coalesce(p_mods, '{}')) m on conflict do nothing;
  else
    delete from entrenador_modalidad where entrenador_id = p_uid;
    nuevo := case
      when r <> 'ent' then r
      when exists (select 1 from socios where tutor_id = p_uid) and not exists (select 1 from socios where user_id = p_uid) then 'tut'
      else 'dep' end;
    update perfiles set rol = nuevo where id = p_uid and rol is distinct from nuevo;
  end if;
  if nuevo is distinct from r then
    insert into roles_historial(usuario, email, rol_antes, rol_nuevo) values (p_uid, coalesce(em, ''), r, nuevo);
  end if;
  return nuevo;
end $$;
revoke all on function public.cambiar_entrenador(uuid, boolean, int[]) from public, anon;
grant execute on function public.cambiar_entrenador(uuid, boolean, int[]) to authenticated;

-- Comprobación: debe salir una fila con todo a «true»
select exists (select 1 from pg_proc where proname = 'cambiar_entrenador') as cambiar_entrenador,
       exists (select 1 from pg_tables where tablename = 'roles_historial') as historial;
