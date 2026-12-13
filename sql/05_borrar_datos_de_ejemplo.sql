-- =====================================================================
-- Borra TODOS los datos (no las tablas) y reinicia los contadores de id.
-- Úsalo una sola vez, antes de cargar los datos reales del negocio.
-- ¡Ojo! Si ya hay datos reales, esto también los borraría.
--
-- truncate = vaciar la tabla de golpe (más rápido que delete).
-- restart identity = el próximo id vuelve a empezar en 1.
-- =====================================================================
truncate table
  detalle_venta, ventas, ferias, piezas, modelos, categorias,
  detalle_compra, compras, proveedores, inscripciones, cursos, clientes, gastos
restart identity;
