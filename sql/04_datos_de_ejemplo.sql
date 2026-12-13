-- =====================================================================
-- Datos de EJEMPLO para practicar (inventados, no son del negocio real).
-- Antes de cargar los datos reales, ejecuta 05_borrar_datos_de_ejemplo.sql
-- =====================================================================

-- Fija la "semilla" del azar: así cada vez que se corre, salen los mismos datos.
select setseed(0.42);

insert into categorias (nombre) values
  ('Carteras'), ('Amigurumis'), ('Ropa'), ('Accesorios');

-- Fíjate en el "select ... from categorias where nombre = ...":
-- en vez de escribir categoria_id = 1 a mano, lo buscamos por nombre.
insert into modelos (categoria_id, nombre, precio_sugerido, costo_estimado)
select c.id, m.nombre, m.precio, m.costo
from (values
  ('Carteras',   'Cartera tote',       120, 45),
  ('Carteras',   'Cartera bandolera',   90, 35),
  ('Amigurumis', 'Amigurumi oso',       45, 15),
  ('Amigurumis', 'Amigurumi conejo',    45, 15),
  ('Ropa',       'Gorro con pompón',    40, 12),
  ('Ropa',       'Chalina',             55, 20),
  ('Accesorios', 'Llavero',             12,  3),
  ('Accesorios', 'Vincha',              18,  5)
) as m(categoria, nombre, precio, costo)
join categorias c on c.nombre = m.categoria;

-- Piezas: 6 por modelo, cada una con su código y un color distinto.
-- generate_series(1, 6) produce los números 1..6, uno por fila.
insert into piezas (modelo_id, codigo, descripcion, precio, costo_materiales, estado, fecha_terminada)
select
  m.id,
  upper(left(replace(m.nombre, 'Amigurumi ', 'A'), 3)) || '-' || m.id || lpad(n::text, 2, '0'),
  'Color ' || (array['rojo','azul','beige','verde','rosado','negro'])[n],
  m.precio_sugerido + (n % 3) * 5,                  -- precios un poco distintos entre piezas
  m.costo_estimado,
  case when n = 6 then 'en_proceso' else 'disponible' end,
  date '2026-09-01' + (n * 7)
from modelos m
cross join generate_series(1, 6) as n;

insert into clientes (nombre, telefono, instagram, ciudad, como_nos_conocio) values
  ('Rosa Quispe',     '987 111 001', '@rosaq',       'Lima',     'feria'),
  ('Carmen Flores',   '987 111 002', null,           'Lima',     'feria'),
  ('Lucía Mendoza',   '987 111 003', '@lu.mendoza',  'Lima',     'instagram'),
  ('Patricia Rojas',  '987 111 004', '@patyrojas',   'Arequipa', 'instagram'),
  ('Ana Torres',      '987 111 005', null,           'Lima',     'facebook'),
  ('Milagros Vega',   '987 111 006', '@mili.vega',   'Lima',     'recomendación'),
  ('Sofía Castillo',  '987 111 007', '@sofi.c',      'Callao',   'instagram'),
  ('Gladys Huamán',   '987 111 008', null,           'Lima',     'curso'),
  ('Teresa Paredes',  '987 111 009', null,           'Lima',     'curso'),
  ('Valeria Ríos',    '987 111 010', '@vale.rios',   'Lima',     'feria');

insert into ferias (nombre, lugar, fecha, costo_puesto) values
  ('Feria Artesanal del Parque', 'Miraflores', '2026-10-03', 60),
  ('Bazar de Barranco',          'Barranco',   '2026-10-24', 50),
  ('Feria Artesanal del Parque', 'Miraflores', '2026-11-14', 60),
  ('Feria Navideña',             'Surco',      '2026-12-05', 80);

insert into proveedores (nombre, telefono, que_vende) values
  ('Lanas del Centro',   '01 444 0001', 'Lana acrílica y de alpaca'),
  ('Mercería San Juan',  '01 444 0002', 'Agujas, botones, cierres'),
  ('Rellenos Lima',      '01 444 0003', 'Relleno siliconado para amigurumis');

-- Compras con su detalle. Aquí cada compra se arma en un solo paso con
-- "with" (una CTE): primero se inserta la compra y con su id se insertan las líneas.
with c as (
  insert into compras (proveedor_id, fecha, total)
  select id, '2026-09-05', 180 from proveedores where nombre = 'Lanas del Centro'
  returning id
)
insert into detalle_compra (compra_id, descripcion, cantidad, unidad, precio_unitario)
select c.id, d.descripcion, d.cantidad, d.unidad, d.precio
from c, (values ('Lana acrílica surtida', 20, 'ovillo', 6),
                ('Lana de alpaca beige',   5, 'ovillo', 12)) as d(descripcion, cantidad, unidad, precio);

with c as (
  insert into compras (proveedor_id, fecha, total)
  select id, '2026-09-20', 45 from proveedores where nombre = 'Rellenos Lima'
  returning id
)
insert into detalle_compra (compra_id, descripcion, cantidad, unidad, precio_unitario)
select c.id, 'Relleno siliconado', 3, 'kilo', 15 from c;

with c as (
  insert into compras (proveedor_id, fecha, total)
  select id, '2026-10-15', 38 from proveedores where nombre = 'Mercería San Juan'
  returning id
)
insert into detalle_compra (compra_id, descripcion, cantidad, unidad, precio_unitario)
select c.id, d.descripcion, d.cantidad, d.unidad, d.precio
from c, (values ('Agujas de crochet 4 mm', 4, 'unidad', 5),
                ('Cierres para cartera',   6, 'unidad', 3)) as d(descripcion, cantidad, unidad, precio);

with c as (
  insert into compras (proveedor_id, fecha, total)
  select id, '2026-11-20', 150 from proveedores where nombre = 'Lanas del Centro'
  returning id
)
insert into detalle_compra (compra_id, descripcion, cantidad, unidad, precio_unitario)
select c.id, 'Lana acrílica colores navideños', 25, 'ovillo', 6 from c;

insert into cursos (nombre, nivel, modalidad, fecha_inicio, cupos, precio, lugar) values
  ('Crochet desde cero',      'basico',     'presencial', '2026-10-10', 8, 120, 'Casa de Luisa'),
  ('Amigurumis para principiantes', 'intermedio', 'online', '2026-11-07', 12, 90, 'Zoom');

insert into inscripciones (curso_id, cliente_id, fecha, monto_pagado, estado_pago)
select cu.id, cl.id, i.fecha::date, i.monto, i.estado
from (values
  ('Crochet desde cero',            'Gladys Huamán',  '2026-10-01', 120, 'pagado'),
  ('Crochet desde cero',            'Teresa Paredes', '2026-10-02', 120, 'pagado'),
  ('Crochet desde cero',            'Rosa Quispe',    '2026-10-05',  60, 'parcial'),
  ('Amigurumis para principiantes', 'Lucía Mendoza',  '2026-10-28',  90, 'pagado'),
  ('Amigurumis para principiantes', 'Gladys Huamán',  '2026-10-30',  90, 'pagado'),
  ('Amigurumis para principiantes', 'Sofía Castillo', '2026-11-02',   0, 'pendiente')
) as i(curso, cliente, fecha, monto, estado)
join cursos cu on cu.nombre = i.curso
join clientes cl on cl.nombre = i.cliente;

-- ---------------------------------------------------------------------
-- Ventas: las generamos con un pequeño programa (bloque "do").
-- Para cada venta: elige 1 o 2 piezas disponibles al azar, las agrega
-- al detalle (el trigger las marca como vendidas solo) y calcula el total.
-- ---------------------------------------------------------------------
do $$
declare
  r        record;
  v_id     bigint;
  v_feria  bigint;
  v_client bigint;
begin
  for r in
    select * from (values
      -- fecha,        canal,       piezas, ¿con clienta?
      ('2026-10-03', 'feria',     2, false), ('2026-10-03', 'feria',     1, false),
      ('2026-10-03', 'feria',     1, true ), ('2026-10-03', 'feria',     2, false),
      ('2026-10-12', 'instagram', 1, true ), ('2026-10-18', 'facebook',  1, true ),
      ('2026-10-24', 'feria',     1, false), ('2026-10-24', 'feria',     1, false),
      ('2026-10-24', 'feria',     2, true ), ('2026-11-02', 'instagram', 1, true ),
      ('2026-11-09', 'whatsapp',  2, true ), ('2026-11-14', 'feria',     1, false),
      ('2026-11-14', 'feria',     2, false), ('2026-11-14', 'feria',     1, true ),
      ('2026-11-14', 'feria',     1, false), ('2026-11-14', 'feria',     2, false),
      ('2026-11-22', 'instagram', 1, true ), ('2026-11-28', 'instagram', 2, true ),
      ('2026-12-05', 'feria',     2, false), ('2026-12-05', 'feria',     1, true ),
      ('2026-12-05', 'feria',     1, false), ('2026-12-05', 'feria',     2, false),
      ('2026-12-05', 'feria',     1, false), ('2026-12-08', 'facebook',  1, true ),
      ('2026-12-10', 'instagram', 2, true )
    ) as t(fecha, canal, n_piezas, con_cliente)
  loop
    v_feria  := (select id from ferias where fecha = r.fecha::date);
    v_client := case when r.con_cliente
                     then (select id from clientes order by random() limit 1) end;

    insert into ventas (fecha, canal, cliente_id, feria_id, metodo_pago, total)
    values (r.fecha::date, r.canal, v_client, v_feria,
            (array['efectivo','yape','plin'])[1 + floor(random() * 3)::int], 0)
    returning id into v_id;

    insert into detalle_venta (venta_id, pieza_id, precio_cobrado)
    select v_id, id, precio
    from piezas
    where estado = 'disponible'
    order by random()
    limit r.n_piezas;

    update ventas
    set total = (select sum(precio_cobrado) from detalle_venta where venta_id = v_id)
    where id = v_id;
  end loop;
end $$;
