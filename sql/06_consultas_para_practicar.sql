-- =====================================================================
-- Consultas para practicar SQL con los datos de ejemplo
--
-- Cómo usarlo: en el panel de Supabase, abre "SQL Editor", pega UNA
-- consulta a la vez y presiona "Run". Lee el comentario antes de correrla
-- e intenta adivinar qué va a salir.
-- =====================================================================


-- ---------------------------------------------------------------------
-- NIVEL 1: leer una sola tabla
-- ---------------------------------------------------------------------

-- 1. Todas las clientas. "*" significa "todas las columnas".
select * from clientes;

-- 2. Solo algunas columnas, ordenadas por nombre.
select nombre, instagram, ciudad
from clientes
order by nombre;

-- 3. Filtrar con WHERE: piezas que todavía están disponibles.
select codigo, descripcion, precio
from piezas
where estado = 'disponible'
order by precio desc;          -- desc = de mayor a menor

-- 4. Contar y sumar: ¿cuántas ventas hay y cuánto suman?
select count(*) as numero_ventas, sum(total) as total_vendido
from ventas;


-- ---------------------------------------------------------------------
-- NIVEL 2: agrupar (GROUP BY)
-- GROUP BY junta las filas que comparten un valor y calcula un resumen
-- por cada grupo, como una tabla dinámica de Excel.
-- ---------------------------------------------------------------------

-- 5. Ventas por canal.
select canal, count(*) as numero_ventas, sum(total) as total_vendido
from ventas
group by canal
order by total_vendido desc;

-- 6. Lo mismo pero por mes y canal (esto ya está guardado en la vista
--    v_ventas_mensuales; compara con: select * from v_ventas_mensuales).
select date_trunc('month', fecha)::date as mes, canal, sum(total) as total_vendido
from ventas
group by 1, 2
order by 1, 2;


-- ---------------------------------------------------------------------
-- NIVEL 3: unir tablas (JOIN)
-- JOIN conecta filas de dos tablas usando la clave foránea.
-- "on p.id = dv.pieza_id" significa: une cada línea de venta con su pieza.
-- Las letras (dv, p, m) son apodos de las tablas para escribir menos.
-- ---------------------------------------------------------------------

-- 7. Cada pieza vendida con su modelo y el precio cobrado.
select v.fecha, v.canal, p.codigo, m.nombre as modelo, dv.precio_cobrado
from detalle_venta dv
join ventas  v on v.id = dv.venta_id
join piezas  p on p.id = dv.pieza_id
join modelos m on m.id = p.modelo_id
order by v.fecha;

-- 8. ¿Qué modelo deja más ganancia? (precio cobrado menos costo de materiales)
--    Esta es una de las preguntas más útiles para el negocio.
select m.nombre                                    as modelo,
       count(*)                                    as piezas_vendidas,
       sum(dv.precio_cobrado)                      as ingresos,
       sum(dv.precio_cobrado - p.costo_materiales) as ganancia
from detalle_venta dv
join piezas  p on p.id = dv.pieza_id
join modelos m on m.id = p.modelo_id
group by m.nombre
order by ganancia desc;

-- 9. ¿Qué feria conviene más? (vista ya creada)
select * from v_rentabilidad_ferias order by ganancia_feria desc;

-- 10. Stock: cuántas piezas quedan de cada modelo (vista ya creada).
select * from v_stock_por_modelo order by categoria, modelo;


-- ---------------------------------------------------------------------
-- NIVEL 4: preguntas que cruzan áreas del negocio
-- ---------------------------------------------------------------------

-- 11. Alumnas de los cursos que también compraron productos.
--     Esto solo es posible porque clientes y alumnas están en UNA tabla.
select distinct c.nombre
from clientes c
join inscripciones i on i.cliente_id = c.id
join ventas v        on v.cliente_id = c.id;

-- 12. Ingresos por cursos vs. por productos.
select 'productos' as fuente, sum(total) as ingresos from ventas
union all                                  -- union all = pegar un resultado debajo del otro
select 'cursos', sum(monto_pagado) from inscripciones;

-- 13. Inscripciones con pago pendiente o parcial (para cobrar).
select cl.nombre, cl.telefono, cu.nombre as curso, i.monto_pagado, cu.precio,
       cu.precio - i.monto_pagado as falta_pagar
from inscripciones i
join clientes cl on cl.id = i.cliente_id
join cursos   cu on cu.id = i.curso_id
where i.estado_pago <> 'pagado';           -- <> significa "distinto de"


-- ---------------------------------------------------------------------
-- EJERCICIOS (inténtalos tú; si te trabas, pregúntame)
-- ---------------------------------------------------------------------
-- A. ¿Qué clienta ha gastado más en total? (pista: ventas + clientes, group by)
-- B. ¿Cuánto se gastó en compras a cada proveedor? (compras + proveedores)
-- C. ¿Qué categoría vende más en ferias y cuál en Instagram?
--    (pista: detalle_venta -> piezas -> modelos -> categorias, y ventas.canal)
-- D. ¿Qué método de pago se usa más: efectivo, Yape o Plin?
-- E. Registra tú una venta nueva: crea la venta en "ventas", agrega una
--    línea en "detalle_venta" con una pieza disponible, y comprueba que
--    la pieza pasó sola a 'vendida' gracias al trigger.
