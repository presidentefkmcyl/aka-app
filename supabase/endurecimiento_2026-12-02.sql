-- ============================================================================================
-- Endurecimiento de seguridad · 2 de diciembre de 2026 · App del Club AKA
-- Para pegar en Supabase › SQL Editor y pulsar Run. Se puede ejecutar varias veces sin romper nada.
-- Las políticas RLS de cada tabla están en schema.sql y avisos.sql (ya aplicadas y probadas).
-- Este script añade una red de seguridad general y corrige lo encontrado en la auditoría.
-- ============================================================================================

-- 1) RLS activada en TODAS las tablas del esquema público, también en las que se creen en el futuro
--    (una tabla sin políticas queda cerrada: nadie la lee desde la app).
do $$ declare t record; begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relkind in ('r','p') loop
    execute format('alter table public.%I enable row level security', t.relname);
  end loop; end $$;

-- 2) El rol anónimo (sin sesión) no puede leer ni escribir NINGUNA tabla ni secuencia.
--    La app no necesita datos públicos: todo se ve después de entrar.
revoke all on all tables    in schema public from anon;
revoke all on all sequences in schema public from anon;
alter default privileges in schema public revoke all on tables    from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke execute on functions from anon, public;

-- 3) Avisos: el usuario solo puede marcar sus avisos como leídos, no cambiar su texto.
revoke update on public.avisos from authenticated;
grant  update (leido) on public.avisos to authenticated;

-- 4) Función sin search_path fijo (aviso del asesor de Supabase).
alter function public.precios_grados() set search_path = public;
revoke execute on function public.precios_grados() from public, anon;

-- 5) Documentos: solo pueden subir PDFs las cuentas aprobadas (antes, cualquier cuenta recién creada).
drop policy if exists doc_subir on storage.objects;
create policy doc_subir on storage.objects for insert with check (
  bucket_id = 'documentos' and mi_rol() is not null and (storage.foldername(name))[1] = auth.uid()::text);

-- 6) Función «push»: solo la base de datos puede pedir el envío de notificaciones.
--    Se guarda un secreto aleatorio que la app no puede leer (push_cfg está cerrada) y viaja en una cabecera.
alter table public.push_cfg add column if not exists secreto text not null default encode(extensions.gen_random_bytes(32), 'hex');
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
exception when others then return null;           -- si falla el envío, el aviso sigue en la campana
end $$;
revoke execute on function public.avisos_push() from public, anon, authenticated;

-- 7) Comprobación final: debe salir vacía (tablas públicas sin RLS o abiertas al rol anónimo)
select c.relname as tabla_con_problema,
       c.relrowsecurity as rls_activa,
       has_table_privilege('anon', c.oid, 'SELECT') as anon_puede_leer
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind in ('r','p')
  and (not c.relrowsecurity or has_table_privilege('anon', c.oid, 'SELECT'));
