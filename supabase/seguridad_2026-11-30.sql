-- Auditoría de seguridad 30/11/2026. Se puede ejecutar varias veces.
-- 1) Fotos de menores: una foto antigua (o recién subida y aún sin asignar) de un menor
--    la podía ver o listar cualquier usuario aprobado. Ahora los demás solo ven las fotos
--    de entrenadores y administrador; el entrenador, además, las de sus alumnos actuales.
-- 2) Perfiles: el usuario ya no puede cambiarse el email ni la ruta de su foto a mano
--    (el email lo veía el administrador al aprobar altas y se podía falsear).
-- 3) Licencias: el entrenador solo puede marcarlas como pagadas, no cambiar tasa, tipo ni socio.
-- 4) poner_foto: la foto de un hijo ya no sustituye la foto de perfil del tutor.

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
