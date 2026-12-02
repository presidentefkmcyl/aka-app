-- ---------- Cuenta familiar y cuota familiar ----------
-- Una cuenta (un correo) puede llevar a varios socios: el suyo (user_id) y los que gestiona (tutor_id).
-- La cuota familiar es un importe fijo al mes para los socios que el admin elige; cada uno guarda su parte
-- en cuota_especial y al marcar el pago de uno quedan pagados todos los de la familia.
create table if not exists familias (
  id     bigserial primary key,
  nombre text not null default '' check (length(nombre) <= 80),
  cuota  numeric(8,2) not null default 0 check (cuota >= 0 and cuota < 10000),
  creado timestamptz not null default now()
);
alter table socios add column if not exists familia_id bigint references familias on delete set null;
create index if not exists socios_familia on socios(familia_id) where familia_id is not null;
alter table familias enable row level security;
drop policy if exists fam_ver on familias; drop policy if exists fam_adm on familias;
create policy fam_ver on familias for select using (mi_rol() = 'adm' or exists (select 1 from socios s where s.familia_id = familias.id
  and (es_mio(s.id) or (mi_rol() = 'ent' and entrena_socio(s.id)))));
create policy fam_adm on familias for all using (mi_rol() = 'adm') with check (mi_rol() = 'adm');
grant select, insert, update, delete on familias to authenticated;
grant usage on sequence familias_id_seq to authenticated;
revoke all on familias from anon;
revoke truncate, trigger, references on familias from authenticated;

-- El admin guarda la familia: qué socios entran y el importe al mes. Devuelve el id (null si queda vacía).
create or replace function public.familia_guardar(p_fam bigint, p_nombre text, p_cuota numeric, p_socios bigint[]) returns bigint
language plpgsql security definer set search_path = public as $$
declare f bigint := p_fam; n int := coalesce(array_length(p_socios, 1), 0);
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
  update socios set familia_id = f, cuota_especial = round(p_cuota / n, 2) where id = any(p_socios);
  return f;
end $$;
revoke all on function public.familia_guardar(bigint, text, numeric, bigint[]) from public, anon;
grant execute on function public.familia_guardar(bigint, text, numeric, bigint[]) to authenticated;

-- Pago de la familia: el entrenador (de cualquiera de ellos) o el admin lo marca una vez y quedan pagados todos
create or replace function public.pagar_familia(p_socio bigint, p_mes date) returns int
language plpgsql security definer set search_path = public as $$
declare r text := mi_rol(); f bigint; n int;
begin
  if not (r = 'adm' or (r = 'ent' and entrena_socio(p_socio))) then raise exception 'Pago: no puedes marcar este pago'; end if;
  if extract(day from p_mes) <> 1 then raise exception 'Pago: mes no válido'; end if;
  select familia_id into f from socios where id = p_socio;
  insert into pagos(socio_id, mes, importe, metodo, marcado_por)
  select s.id, p_mes, coalesce(s.cuota_especial, 0), 'efectivo', auth.uid() from socios s
  where not s.baja and (s.id = p_socio or (f is not null and s.familia_id = f))
  on conflict (socio_id, mes) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.pagar_familia(bigint, date) from public, anon;
grant execute on function public.pagar_familia(bigint, date) to authenticated;

create or replace function public.deshacer_pago_familia(p_socio bigint, p_mes date) returns int
language plpgsql security definer set search_path = public as $$
declare r text := mi_rol(); f bigint; n int;
begin
  if not (r = 'adm' or (r = 'ent' and entrena_socio(p_socio))) then raise exception 'Pago: no puedes deshacer este pago'; end if;
  select familia_id into f from socios where id = p_socio;
  delete from pagos p using socios s where p.socio_id = s.id and p.mes = p_mes
    and (s.id = p_socio or (f is not null and s.familia_id = f))
    and (r = 'adm' or (p.marcado_por = auth.uid() and p.creado > now() - interval '24 hours'));
  get diagnostics n = row_count;
  if n = 0 and r = 'ent' then raise exception 'Pago: solo puedes deshacer tus pagos de las últimas 24 horas'; end if;
  return n;
end $$;
revoke all on function public.deshacer_pago_familia(bigint, date) from public, anon;
grant execute on function public.deshacer_pago_familia(bigint, date) to authenticated;

-- Añadir a otro miembro de la familia desde la app: queda pendiente hasta que el admin crea su ficha
create table if not exists altas_familia (
  id      bigserial primary key,
  user_id uuid not null default auth.uid() references perfiles on delete cascade,
  datos   jsonb not null check (pg_column_size(datos) < 4000),
  creado  timestamptz not null default now()
);
alter table altas_familia enable row level security;
drop policy if exists af_ver on altas_familia; drop policy if exists af_pedir on altas_familia; drop policy if exists af_quitar on altas_familia;
create policy af_ver on altas_familia for select using (user_id = auth.uid() or mi_rol() = 'adm');
create policy af_pedir on altas_familia for insert with check (user_id = auth.uid() and mi_rol() in ('dep','tut')
  and (select count(*) from altas_familia a where a.user_id = auth.uid()) < 8);
create policy af_quitar on altas_familia for delete using (user_id = auth.uid() or mi_rol() = 'adm');
grant select, insert, delete on altas_familia to authenticated;
grant usage on sequence altas_familia_id_seq to authenticated;
revoke all on altas_familia from anon;
revoke truncate, trigger, references on altas_familia from authenticated;

-- Quitar una cuenta pendiente (sin aprobar y sin ficha). Solo el administrador.
create or replace function quitar_cuenta(p_uid uuid) returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  if mi_rol() is distinct from 'adm' then raise exception 'solo el administrador'; end if;
  if exists (select 1 from socios where user_id = p_uid or tutor_id = p_uid) then
    raise exception 'esa cuenta ya tiene ficha: desenlázala antes';
  end if;
  if not exists (select 1 from perfiles where id = p_uid and aprobado = false) then
    raise exception 'solo se pueden quitar cuentas pendientes';
  end if;
  delete from auth.users where id = p_uid;
end $$;
revoke all on function quitar_cuenta(uuid) from public, anon;
grant execute on function quitar_cuenta(uuid) to authenticated;
