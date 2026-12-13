-- =====================================================================
-- Migración 3: automatización (trigger) y vistas de reportes
-- =====================================================================


-- ---------------------------------------------------------------------
-- TRIGGER: marcar la pieza como vendida automáticamente
--
-- Un trigger ("disparador") es código que la base ejecuta sola cuando
-- pasa algo en una tabla. Aquí: cada vez que se agrega una línea en
-- detalle_venta, la pieza correspondiente pasa a estado 'vendida'.
-- Si se borra la línea (venta anulada), la pieza vuelve a 'disponible'.
-- Así nadie tiene que acordarse de actualizar el estado a mano.
-- ---------------------------------------------------------------------

create or replace function actualizar_estado_pieza()
returns trigger
language plpgsql
set search_path = ''          -- buena práctica de seguridad en Supabase
as $$
begin
  if tg_op = 'INSERT' then
    -- No se puede vender algo que todavía se está tejiendo.
    if (select estado from public.piezas where id = new.pieza_id) = 'en_proceso' then
      raise exception 'La pieza % todavía está en proceso', new.pieza_id;
    end if;
    update public.piezas set estado = 'vendida' where id = new.pieza_id;
    return new;
  elsif tg_op = 'DELETE' then
    update public.piezas set estado = 'disponible' where id = old.pieza_id;
    return old;
  end if;
  return null;
end;
$$;

create trigger trg_estado_pieza
after insert or delete on detalle_venta
for each row execute function actualizar_estado_pieza();


-- ---------------------------------------------------------------------
-- VISTAS
-- Una vista es una consulta guardada con nombre. Se usa como si fuera
-- una tabla (select * from v_stock_por_modelo), pero no guarda datos:
-- cada vez que la consultas, se recalcula con lo último.
--
-- security_invoker = true: la vista respeta la seguridad (RLS) de quien
-- la consulta. Sin esto, una vista podría saltarse las políticas.
-- ---------------------------------------------------------------------

-- Cuántas piezas hay de cada modelo, según su estado.
create view v_stock_por_modelo with (security_invoker = true) as
select
  c.nombre                                             as categoria,
  m.nombre                                             as modelo,
  count(*) filter (where p.estado = 'disponible')      as disponibles,
  count(*) filter (where p.estado = 'reservada')       as reservadas,
  count(*) filter (where p.estado = 'en_proceso')      as en_proceso,
  count(*) filter (where p.estado = 'vendida')         as vendidas
from modelos m
join categorias c on c.id = m.categoria_id
left join piezas p on p.modelo_id = m.id   -- left join: muestra el modelo aunque no tenga piezas
group by c.nombre, m.nombre;

-- Ventas por mes y canal.
create view v_ventas_mensuales with (security_invoker = true) as
select
  date_trunc('month', fecha)::date as mes,   -- "redondea" la fecha al primer día del mes
  canal,
  count(*)                         as numero_ventas,
  sum(total)                       as total_vendido
from ventas
group by 1, 2;

-- Rentabilidad de cada feria: lo vendido menos el costo del puesto.
create view v_rentabilidad_ferias with (security_invoker = true) as
select
  f.nombre,
  f.fecha,
  f.costo_puesto,
  coalesce(sum(v.total), 0)                  as total_vendido,   -- coalesce: si no hubo ventas, 0 en vez de vacío
  coalesce(sum(v.total), 0) - f.costo_puesto as ganancia_feria,
  count(v.id)                                as numero_ventas
from ferias f
left join ventas v on v.feria_id = f.id
group by f.id, f.nombre, f.fecha, f.costo_puesto;
