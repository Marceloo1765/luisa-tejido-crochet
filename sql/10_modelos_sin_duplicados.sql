-- =====================================================================
-- Migración 10: crear modelos nuevos sin duplicar nombres
--
-- Dos niveles de protección:
--   1. BLOQUEO (en la base): no se puede guardar un nombre que, al
--      "normalizarlo", sea igual a otro. "Falda", "falda ", "FALDA",
--      "Faldas" y "Fálda" se consideran el mismo nombre.
--   2. AVISO (en la app): antes de crear, se buscan nombres PARECIDOS
--      ("Cartera" vs "Carteras y bolsos", "Chompa" vs "Chompas", errores
--      de tipeo) y se le pregunta a la persona si quiso decir uno de esos.
-- =====================================================================

-- Extensiones de PostgreSQL (vienen incluidas en Supabase, solo hay que activarlas):
--   unaccent: quita tildes ('Fálda' -> 'Falda')
--   pg_trgm:  mide qué tan parecidos son dos textos (0 = nada, 1 = idénticos)
create extension if not exists unaccent with schema extensions;
create extension if not exists pg_trgm  with schema extensions;

-- Función que "normaliza" un nombre: minúsculas, sin tildes, sin espacios
-- de más, y sin la "s" final de cada palabra (plural simple).
--   'Llaveros y  Landyards' -> 'llavero y landyard'
-- IMMUTABLE le dice a Postgres que para el mismo texto siempre devuelve
-- lo mismo; es requisito para poder usarla en un índice.
create or replace function normalizar_nombre(p text)
returns text
language sql
immutable
set search_path = ''
as $$
  select regexp_replace(
           regexp_replace(
             lower(trim(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(p, '')))),
             '\s+', ' ', 'g'),          -- varios espacios -> uno
           '(\w{3,})s\M', '\1', 'g')    -- palabras de 4+ letras: quita la s final
           -- Ojo: en Postgres el fin de palabra es \M (no \b como en otros lenguajes;
           -- en Postgres \b significa "retroceso"). Ese error lo cometí y lo corregí.
$$;

-- Índice ÚNICO sobre el nombre normalizado: la base rechaza duplicados,
-- venga el dato de la app, del panel de Supabase o de una consulta SQL.
create unique index modelos_nombre_normalizado_unico on modelos (normalizar_nombre(nombre));

-- Buscar modelos con nombre parecido (para el aviso de la app).
create or replace function buscar_modelos_parecidos(p_nombre text)
returns table (id bigint, nombre text, categoria text, parecido real)
language sql
stable
security invoker
set search_path = ''
as $$
  select m.id, m.nombre, c.nombre,
         extensions.similarity(public.normalizar_nombre(m.nombre), public.normalizar_nombre(p_nombre)) as parecido
  from public.modelos m
  join public.categorias c on c.id = m.categoria_id
  where length(trim(p_nombre)) >= 3
    and (
      extensions.similarity(public.normalizar_nombre(m.nombre), public.normalizar_nombre(p_nombre)) >= 0.35
      -- o uno contiene al otro: 'cartera' dentro de 'cartera y bolso'
      or public.normalizar_nombre(m.nombre) like '%' || public.normalizar_nombre(p_nombre) || '%'
      or public.normalizar_nombre(p_nombre) like '%' || public.normalizar_nombre(m.nombre) || '%'
    )
  order by parecido desc
  limit 5
$$;

revoke execute on function buscar_modelos_parecidos from public, anon;
grant execute on function buscar_modelos_parecidos to authenticated;
