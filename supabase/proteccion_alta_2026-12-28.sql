-- ============================================================================================
-- Protección del alta contra robots y abusos · App Club AKA · 28/12/2026
-- Pegar entero en Supabase › SQL Editor › Run. Se puede ejecutar más de una vez.
--   1) La solicitud de alta solo admite los datos esperados y con un tamaño máximo.
--   2) Una cuenta sin aprobar no puede subir fotos ni documentos.
--   3) El nombre que manda quien se registra queda limitado.
--   4) Las cuentas que nunca confirmaron su correo se borran solas a los 30 días.
-- No cambia ni borra ninguna ficha de socio.
-- ============================================================================================

-- 1) Solicitud de alta: la escribe un desconocido, así que el servidor comprueba su forma
create or replace function public.solicitud_valida(d jsonb) returns boolean
language sql immutable set search_path = public as $$
  select coalesce(
    jsonb_typeof(d) = 'object' and pg_column_size(d) < 8000
    and not exists (select 1 from unnest(array['n','a','tn','mv','dni','f']) k
                    where d ? k and (jsonb_typeof(d->k) <> 'string' or length(d->>k) > 200))
    and not exists (select 1 from unnest(array['tutor','ya']) k where d ? k and jsonb_typeof(d->k) <> 'boolean')
    and (coalesce(d->>'f', '') = '' or d->>'f' ~ '^\d{4}-\d{2}-\d{2}$')
    and case when not d ? 'mods' then true
             when jsonb_typeof(d->'mods') <> 'array' then false
             else jsonb_array_length(d->'mods') <= 12
                  and not exists (select 1 from jsonb_array_elements(d->'mods') m where jsonb_typeof(m) <> 'string' or length(m #>> '{}') > 80) end
  , false) $$;
revoke execute on function public.solicitud_valida(jsonb) from public, anon;
grant  execute on function public.solicitud_valida(jsonb) to authenticated;
alter table public.solicitudes drop constraint if exists solicitudes_datos_ok;
alter table public.solicitudes add  constraint solicitudes_datos_ok
  check (public.solicitud_valida(datos) and (pdf_sha256 is null or pdf_sha256 ~ '^[0-9a-f]{64}$')) not valid;

-- 2) Fotos y documentos: solo cuentas aprobadas por el club
drop policy if exists foto_subir on storage.objects;
create policy foto_subir on storage.objects for insert with check (
  bucket_id = 'fotos' and mi_rol() is not null and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists doc_subir on storage.objects;
create policy doc_subir on storage.objects for insert with check (
  bucket_id = 'documentos' and mi_rol() is not null and (storage.foldername(name))[1] = auth.uid()::text);

-- 3) Nombre del registro, limitado
create or replace function public.nuevo_perfil() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into perfiles(id, email, nombre) values (new.id, lower(new.email), left(coalesce(new.raw_user_meta_data->>'nombre',''), 120))
  on conflict (id) do nothing;
  return new;
end $$;
revoke execute on function public.nuevo_perfil() from public, anon, authenticated;
alter table public.perfiles drop constraint if exists perfiles_nombre_tam;
alter table public.perfiles add  constraint perfiles_nombre_tam check (length(nombre) <= 200) not valid;

-- 4) Limpieza diaria: cuentas de más de 30 días que nunca confirmaron el correo, sin aprobar, sin ficha
--    y sin una invitación del club pendiente
create or replace function public.limpiar_cuentas_sin_confirmar() returns integer
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from auth.users u where u.email_confirmed_at is null and u.created_at < now() - interval '30 days'
    and exists (select 1 from perfiles p where p.id = u.id and not p.aprobado)
    and not exists (select 1 from socios s where s.user_id = u.id or s.tutor_id = u.id)
    and not exists (select 1 from invitaciones i where lower(i.email) = lower(u.email) and i.usado_por is null and i.caduca > now());
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.limpiar_cuentas_sin_confirmar() from public, anon, authenticated;
select cron.unschedule(jobid) from cron.job where jobname = 'aka-limpia-cuentas';
select cron.schedule('aka-limpia-cuentas', '45 3 * * *', 'select public.limpiar_cuentas_sin_confirmar()');
