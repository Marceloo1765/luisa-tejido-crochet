-- 11. Código automático de piezas (trigger BEFORE INSERT)
-- ---------------------------------------------------------------
-- ¿Por qué BEFORE y no AFTER?
--   BEFORE corre ANTES de guardar la fila, y puede CAMBIARLA (NEW.codigo := ...).
--   AFTER corre cuando la fila ya está guardada: sirve para reaccionar
--   (como trg_estado_pieza, que cambia OTRA tabla), no para modificar la fila.
--
-- Regla del código:  PREFIJO-NN   (ej. FAL-09)
--   PREFIJO = el que ya usan las piezas de ese modelo; si es el primero,
--             las 3 primeras letras del nombre del modelo, sin tildes.
--   NN      = el número más alto con ese prefijo + 1.
--
-- ¿Y si dos celulares guardan a la vez?  pg_advisory_xact_lock pone un
-- "candado" por prefijo: la segunda inserción espera a que termine la
-- primera, y así nunca calculan el mismo número.

create or replace function public.generar_codigo_pieza()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_prefijo text;
  v_max     int;
begin
  -- Si alguien ya mandó un código, se respeta
  if new.codigo is not null and btrim(new.codigo) <> '' then
    new.codigo := upper(btrim(new.codigo));
    return new;
  end if;

  -- 1) Prefijo que ya usa este modelo
  select split_part(p.codigo, '-', 1) into v_prefijo
  from public.piezas p
  where p.modelo_id = new.modelo_id and p.codigo like '%-%'
  limit 1;

  -- 2) Si es la primera pieza del modelo: 3 letras del nombre
  if v_prefijo is null then
    select left(regexp_replace(upper(extensions.unaccent(m.nombre)), '[^A-Z]', '', 'g'), 3)
      into v_prefijo
    from public.modelos m where m.id = new.modelo_id;
  end if;
  if v_prefijo is null or v_prefijo = '' then
    v_prefijo := 'PZA';
  end if;

  -- Candado por prefijo hasta que termine la transacción
  perform pg_advisory_xact_lock(hashtext('codigo_pieza:' || v_prefijo));

  select coalesce(max(nullif(regexp_replace(split_part(p.codigo, '-', 2), '\D', '', 'g'), '')::int), 0)
    into v_max
  from public.piezas p
  where p.codigo like v_prefijo || '-%';

  new.codigo := v_prefijo || '-' || lpad((v_max + 1)::text, 2, '0');
  return new;
end;
$$;

drop trigger if exists trg_codigo_pieza on public.piezas;
create trigger trg_codigo_pieza
  before insert on public.piezas
  for each row execute function public.generar_codigo_pieza();
