-- Alta de deportistas por el entrenador o el admin: nombre, apellidos, DNI y correo.
-- Crea la ficha en su clase y una invitación ligada al correo: al confirmarlo, la cuenta queda enlazada a esa ficha.
drop function if exists public.alta_en_clase(text, text, text, text, integer, text);
create or replace function public.alta_en_clase(p_nombre text, p_apellidos text, p_email text, p_movil text, p_modalidad integer, p_tutor text default null, p_dni text default null)
returns bigint language plpgsql security definer set search_path = public, extensions as $$
declare s bigint; em text := lower(trim(coalesce(p_email, ''))); mn boolean := nullif(trim(coalesce(p_tutor, '')), '') is not null;
        d text := upper(regexp_replace(coalesce(p_dni, ''), '[^0-9A-Za-z]', '', 'g'));
begin
  if not (mi_rol() = 'adm' or (mi_rol() = 'ent' and exists (select 1 from entrenador_modalidad
          where entrenador_id = auth.uid() and modalidad_id = p_modalidad))) then
    raise exception 'Alta: solo el administrador o el entrenador de esa clase'; end if;
  if (select count(*) from socios where datos->>'alta_por' = auth.uid()::text and creado > now() - interval '1 day') >= 30 then
    raise exception 'Alta: demasiadas altas hoy, habla con el club'; end if;
  if length(trim(coalesce(p_nombre, ''))) < 2 or length(p_nombre) > 80 or length(coalesce(p_apellidos, '')) > 120
     or length(coalesce(p_tutor, '')) > 160 or length(coalesce(p_movil, '')) > 40 then
    raise exception 'Alta: revisa el nombre'; end if;
  if d <> '' and d !~ '^[XYZ]?[0-9]{7,8}[A-Z]$' then raise exception 'Alta: revisa el DNI o NIE'; end if;
  if d = '' and not mn then raise exception 'Alta: falta el DNI o NIE'; end if;
  if d <> '' and exists (select 1 from socios where upper(dni) = d and not baja) then
    raise exception 'Alta: ya hay una ficha con ese DNI. Búscalo en la lista por su nombre'; end if;
  if em !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' or length(em) > 200 then raise exception 'Alta: el correo no es válido'; end if;
  if exists (select 1 from perfiles where lower(email) = em) then
    raise exception 'Alta: ese correo ya tiene cuenta en la app. Búscalo en la lista por su nombre o pide al club que lo enlace'; end if;
  if not exists (select 1 from modalidades where id = p_modalidad) then raise exception 'Alta: clase no válida'; end if;
  insert into socios(nombre, apellidos, dni, email, movil, menor, tutor_nombre, datos)
  values (trim(p_nombre), trim(coalesce(p_apellidos, '')), nullif(d, ''), em, nullif(trim(coalesce(p_movil, '')), ''), mn,
          case when mn then trim(p_tutor) end,
          jsonb_build_object('origen', 'Alta por el club', 'alta_por', auth.uid()::text))
  returning id into s;
  insert into socio_modalidad(socio_id, modalidad_id, principal) values (s, p_modalidad, true);
  insert into invitaciones(codigo_hash, rol, socio_id, modalidades, email, caduca)
  values (encode(digest(gen_random_uuid()::text || clock_timestamp()::text, 'sha256'), 'hex'),
          case when mn then 'tut' else 'dep' end, s, '{}', em, now() + interval '60 days');
  return s;
end $$;
revoke all on function public.alta_en_clase(text, text, text, text, integer, text, text) from public, anon;
grant execute on function public.alta_en_clase(text, text, text, text, integer, text, text) to authenticated;
