-- =====================================================================
-- Migración 8: ajustes al modelo según el Excel MATERIALES.xlsx
-- =====================================================================

-- 1. CONFIGURACIÓN: los números de la fórmula de costo de Luisa.
--    Guardarlos en una tabla (y no escritos dentro de las consultas)
--    permite cambiarlos en un solo lugar y que todo se recalcule.
create table configuracion (
  clave       text primary key,          -- aquí la clave primaria es un texto, no un número
  valor       numeric not null,
  descripcion text
);
insert into configuracion values
  ('tarifa_hora',        6,    'Valor de una hora de trabajo (S/)'),
  ('costos_fijos_pieza', 5,    'Costos fijos que se suman a cada pieza (S/)'),
  ('margen',             0.30, 'Margen sobre el costo para el precio sugerido (0.30 = 30%)');

-- 2. CANAL SHOWROOM. Para cambiar un CHECK hay que borrarlo y crearlo de nuevo.
alter table ventas drop constraint ventas_canal_check;
alter table ventas add constraint ventas_canal_check
  check (canal in ('feria', 'showroom', 'instagram', 'facebook', 'whatsapp', 'otro'));

-- 3. MODELOS: tipo de inventario y lista de precios.
alter table modelos
  add column tipo_inventario text not null default 'pieza_unica'
      check (tipo_inventario in ('pieza_unica', 'por_cantidad')),
  add column stock               int not null default 0 check (stock >= 0),   -- solo para 'por_cantidad'
  add column costo_compra        numeric(10,2) check (costo_compra >= 0),     -- solo para reventa
  add column precio_min          numeric(10,2) check (precio_min >= 0),       -- rango de la lista de precios
  add column precio_max          numeric(10,2) check (precio_max >= 0),
  add column descuento_max_pct   numeric(5,2)  check (descuento_max_pct between 0 and 100),
  add column descuento_max_soles numeric(10,2) check (descuento_max_soles >= 0);

-- 4. PIEZAS: los ingredientes del costo.
alter table piezas
  add column hilo              text,                                   -- ej. 'Algodón Tanguis'
  add column precio_hilo_gramo numeric(10,4) check (precio_hilo_gramo >= 0),
  add column peso_gramos       numeric(10,2) check (peso_gramos >= 0),
  add column horas_trabajo     numeric(6,2)  check (horas_trabajo >= 0),
  add column otros_costos      numeric(10,2) not null default 0 check (otros_costos >= 0);

-- 5. DETALLE_VENTA: una línea es una pieza única O un modelo con cantidad.
alter table detalle_venta
  alter column pieza_id drop not null,
  add column modelo_id bigint references modelos(id),
  add column cantidad  int not null default 1 check (cantidad > 0),
  add constraint detalle_pieza_o_modelo check (
    (pieza_id is not null and modelo_id is null and cantidad = 1)
    or (pieza_id is null and modelo_id is not null)
  );
comment on column detalle_venta.precio_cobrado is 'Precio por unidad. Total de la línea = precio_cobrado * cantidad';
create index on detalle_venta (modelo_id);

-- 6. GASTOS generales (bolsas, etiquetas, transporte a la feria...).
create table gastos (
  id        bigint generated always as identity primary key,
  fecha     date not null default current_date,
  concepto  text not null,
  monto     numeric(10,2) not null check (monto >= 0),
  feria_id  bigint references ferias(id),   -- si el gasto es de una feria (ej. taxi)
  notas     text
);
create index on gastos (feria_id);

-- 7. CURSOS: costos del taller.
alter table cursos
  add column costo_kit_alumna numeric(10,2) check (costo_kit_alumna >= 0),  -- materiales por alumna
  add column costo_movilidad  numeric(10,2) check (costo_movilidad >= 0),   -- taxi
  add column costo_clase      numeric(10,2) check (costo_clase >= 0),       -- valor de dictar la clase
  add column pago_local_pct   numeric(5,2)  check (pago_local_pct between 0 and 100);

-- 8. COMPRAS: proveedor opcional, lugar, fecha opcional y proveedor por línea
--    (en Gamarra se compra a varios puestos en una misma salida).
alter table compras
  alter column proveedor_id drop not null,
  alter column fecha drop not null,
  add column lugar text;
alter table detalle_compra add column proveedor_id bigint references proveedores(id);
create index on detalle_compra (proveedor_id);

-- 9. Seguridad para las tablas nuevas (misma regla que las demás).
alter table configuracion enable row level security;
alter table gastos        enable row level security;
create policy "solo usuarios con sesion" on configuracion for all to authenticated using (true) with check (true);
create policy "solo usuarios con sesion" on gastos        for all to authenticated using (true) with check (true);


-- =====================================================================
-- TRIGGER ampliado: piezas únicas -> 'vendida'; productos por cantidad -> stock
-- =====================================================================
create or replace function actualizar_estado_pieza()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_tipo  text;
  v_stock int;
begin
  if tg_op = 'INSERT' then
    if new.pieza_id is not null then
      if (select estado from public.piezas where id = new.pieza_id) = 'en_proceso' then
        raise exception 'La pieza % todavía está en proceso', new.pieza_id;
      end if;
      update public.piezas set estado = 'vendida' where id = new.pieza_id;
    else
      select tipo_inventario, stock into v_tipo, v_stock from public.modelos where id = new.modelo_id;
      if v_tipo <> 'por_cantidad' then
        raise exception 'El modelo % se vende por pieza única: elige la pieza', new.modelo_id;
      end if;
      if v_stock < new.cantidad then
        raise exception 'No hay stock suficiente (quedan %)', v_stock;
      end if;
      update public.modelos set stock = stock - new.cantidad where id = new.modelo_id;
    end if;
    return new;
  elsif tg_op = 'DELETE' then
    if old.pieza_id is not null then
      update public.piezas set estado = 'disponible' where id = old.pieza_id;
    else
      update public.modelos set stock = stock + old.cantidad where id = old.modelo_id;
    end if;
    return old;
  end if;
  return null;
end;
$$;
revoke execute on function actualizar_estado_pieza from public, anon, authenticated;


-- =====================================================================
-- registrar_venta: ahora acepta líneas de pieza o de modelo + cantidad
--   p_piezas: [{"pieza_id": 12, "precio": 120},
--              {"modelo_id": 40, "cantidad": 2, "precio": 29}]
-- =====================================================================
create or replace function registrar_venta(
  p_canal            text,
  p_piezas           jsonb,
  p_fecha            date    default current_date,
  p_feria_id         bigint  default null,
  p_cliente_id       bigint  default null,
  p_cliente_nombre   text    default null,
  p_cliente_contacto text    default null,
  p_metodo_pago      text    default null,
  p_descuento        numeric default 0,
  p_estado           text    default 'pagada',
  p_notas            text    default null
)
returns bigint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_cliente_id bigint := p_cliente_id;
  v_venta_id   bigint;
  v_subtotal   numeric;
begin
  if p_piezas is null or jsonb_array_length(p_piezas) = 0 then
    raise exception 'La venta debe tener al menos una pieza';
  end if;

  if v_cliente_id is null and nullif(trim(p_cliente_nombre), '') is not null then
    insert into public.clientes (nombre, telefono, instagram, como_nos_conocio)
    values (
      trim(p_cliente_nombre),
      case when p_cliente_contacto not like '@%' then p_cliente_contacto end,
      case when p_cliente_contacto like '@%' then p_cliente_contacto end,
      p_canal
    )
    returning id into v_cliente_id;
  end if;

  insert into public.ventas (fecha, canal, cliente_id, feria_id, metodo_pago,
                             descuento, total, estado, notas)
  values (p_fecha, p_canal, v_cliente_id, p_feria_id, p_metodo_pago,
          coalesce(p_descuento, 0), 0, p_estado, p_notas)
  returning id into v_venta_id;

  insert into public.detalle_venta (venta_id, pieza_id, modelo_id, cantidad, precio_cobrado)
  select v_venta_id, x.pieza_id,
         case when x.pieza_id is null then x.modelo_id end,
         coalesce(x.cantidad, 1), x.precio
  from jsonb_to_recordset(p_piezas) as x(pieza_id bigint, modelo_id bigint, cantidad int, precio numeric);

  select sum(precio_cobrado * cantidad) into v_subtotal
  from public.detalle_venta where venta_id = v_venta_id;

  update public.ventas
  set total = greatest(v_subtotal - coalesce(p_descuento, 0), 0)
  where id = v_venta_id;

  return v_venta_id;
end;
$$;
revoke execute on function registrar_venta from public, anon;
grant execute on function registrar_venta to authenticated;


-- =====================================================================
-- VISTAS nuevas y actualizadas
-- =====================================================================

-- Costo de cada pieza con la fórmula de Luisa:
-- costo = materiales + horas x tarifa + costos fijos + otros;  precio sugerido = costo x (1 + margen)
create view v_costo_piezas with (security_invoker = true) as
with conf as (
  select
    max(valor) filter (where clave = 'tarifa_hora')        as tarifa_hora,
    max(valor) filter (where clave = 'costos_fijos_pieza') as fijos,
    max(valor) filter (where clave = 'margen')             as margen
  from configuracion
),
base as (
  select p.id, p.codigo, m.nombre as modelo, p.descripcion, p.estado, p.precio,
         coalesce(p.costo_materiales, p.peso_gramos * p.precio_hilo_gramo, 0) as costo_materiales,
         coalesce(p.horas_trabajo, 0) * conf.tarifa_hora                     as costo_mano_obra,
         conf.fijos + p.otros_costos                                          as costos_fijos_y_otros,
         conf.margen
  from piezas p
  join modelos m on m.id = p.modelo_id
  cross join conf          -- cross join: pega la única fila de conf a cada pieza
)
select id, codigo, modelo, descripcion, estado, precio,
       round(costo_materiales, 2)                                                     as costo_materiales,
       round(costo_mano_obra, 2)                                                      as costo_mano_obra,
       round(costo_materiales + costo_mano_obra + costos_fijos_y_otros, 2)            as costo_total,
       round((costo_materiales + costo_mano_obra + costos_fijos_y_otros) * (1 + margen), 2) as precio_sugerido,
       round(precio - (costo_materiales + costo_mano_obra + costos_fijos_y_otros), 2) as ganancia_si_se_vende
from base;

-- Stock: piezas únicas se cuentan; productos por cantidad usan su columna stock.
-- Las columnas cambian, así que hay que borrar la vista y crearla de nuevo.
drop view v_stock_por_modelo;
create view v_stock_por_modelo with (security_invoker = true) as
select
  c.nombre as categoria,
  m.nombre as modelo,
  m.tipo_inventario,
  case when m.tipo_inventario = 'por_cantidad' then m.stock
       else count(p.id) filter (where p.estado = 'disponible') end as disponibles,
  count(p.id) filter (where p.estado = 'reservada')  as reservadas,
  count(p.id) filter (where p.estado = 'en_proceso') as en_proceso,
  count(p.id) filter (where p.estado = 'vendida')    as vendidas
from modelos m
join categorias c on c.id = m.categoria_id
left join piezas p on p.modelo_id = m.id
group by c.nombre, m.nombre, m.tipo_inventario, m.stock;

-- Rentabilidad de ferias, ahora restando también los gastos de esa feria.
-- Se usan subconsultas para no mezclar ventas y gastos en un mismo join
-- (si no, cada venta se repetiría por cada gasto y las sumas saldrían infladas).
drop view v_rentabilidad_ferias;
create view v_rentabilidad_ferias with (security_invoker = true) as
select
  f.nombre,
  f.fecha,
  f.costo_puesto,
  coalesce(v.total_vendido, 0)                                          as total_vendido,
  coalesce(g.otros_gastos, 0)                                           as otros_gastos,
  coalesce(v.total_vendido, 0) - f.costo_puesto - coalesce(g.otros_gastos, 0) as ganancia_feria,
  coalesce(v.numero_ventas, 0)                                          as numero_ventas
from ferias f
left join (select feria_id, sum(total) as total_vendido, count(*) as numero_ventas
           from ventas group by feria_id) v on v.feria_id = f.id
left join (select feria_id, sum(monto) as otros_gastos
           from gastos group by feria_id) g on g.feria_id = f.id;

-- Rentabilidad de cada curso o taller.
create view v_rentabilidad_cursos with (security_invoker = true) as
select
  cu.nombre,
  cu.fecha_inicio,
  count(i.id)                                       as alumnas,
  coalesce(sum(i.monto_pagado), 0)                  as ingresos,
  round(coalesce(cu.costo_kit_alumna, 0) * count(i.id)
        + coalesce(cu.costo_movilidad, 0)
        + coalesce(cu.costo_clase, 0)
        + coalesce(sum(i.monto_pagado), 0) * coalesce(cu.pago_local_pct, 0) / 100, 2) as costos,
  round(coalesce(sum(i.monto_pagado), 0)
        - (coalesce(cu.costo_kit_alumna, 0) * count(i.id)
           + coalesce(cu.costo_movilidad, 0)
           + coalesce(cu.costo_clase, 0)
           + coalesce(sum(i.monto_pagado), 0) * coalesce(cu.pago_local_pct, 0) / 100), 2) as ganancia
from cursos cu
left join inscripciones i on i.curso_id = cu.id
group by cu.id;
