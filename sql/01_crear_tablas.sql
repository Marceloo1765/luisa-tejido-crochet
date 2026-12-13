-- =====================================================================
-- Base de datos: Luisa Tejido Crochet
-- Migración 1: crear las 12 tablas y sus relaciones
--
-- Convenciones que vas a ver en todo el archivo:
--   * id bigint generated always as identity primary key
--       -> clave primaria: un número que la base asigna sola (1, 2, 3...)
--          y que nunca se repite. "always" impide escribirlo a mano.
--   * references otra_tabla(id)
--       -> clave foránea: obliga a que el valor exista en la otra tabla.
--          Así no puede haber una venta de una clienta que no existe.
--   * numeric(10,2)
--       -> montos de dinero: hasta 10 dígitos, 2 decimales. Nunca usar
--          "float" para dinero, porque redondea (0.1 + 0.2 = 0.30000004).
--   * check (...)
--       -> regla que la base revisa antes de guardar (ej. precio >= 0).
--   * creado_en timestamptz default now()
--       -> fecha y hora en que se creó la fila, se llena sola.
-- =====================================================================


-- ---------------------------------------------------------------------
-- PERSONAS
-- ---------------------------------------------------------------------

-- Clientas y alumnas en una sola tabla (una persona puede ser ambas).
create table clientes (
  id               bigint generated always as identity primary key,
  nombre           text not null,          -- not null = obligatorio
  telefono         text,                   -- text, no número: puede llevar +51 o espacios
  instagram        text,
  facebook         text,
  email            text,
  ciudad           text,
  como_nos_conocio text,
  fecha_registro   date not null default current_date,
  notas            text,
  creado_en        timestamptz not null default now()
);


-- ---------------------------------------------------------------------
-- CATÁLOGO: categorias -> modelos -> piezas
-- ---------------------------------------------------------------------

create table categorias (
  id     bigint generated always as identity primary key,
  nombre text not null unique              -- unique: no dos categorías con el mismo nombre
);

-- El "molde" o tipo de producto: Cartera tote, Gorro con pompón...
create table modelos (
  id              bigint generated always as identity primary key,
  categoria_id    bigint not null references categorias(id),
  nombre          text not null,
  descripcion     text,
  precio_sugerido numeric(10,2) check (precio_sugerido >= 0),
  costo_estimado  numeric(10,2) check (costo_estimado >= 0),
  activo          boolean not null default true,  -- false = ya no se hace, pero se conserva el historial
  creado_en       timestamptz not null default now()
);

-- Cada pieza única que se teje: "Cartera tote CAR-012, azul con borde blanco".
create table piezas (
  id               bigint generated always as identity primary key,
  modelo_id        bigint not null references modelos(id),
  codigo           text unique,            -- ej. CAR-012; unique evita dos piezas con el mismo código
  descripcion      text,                   -- colores, detalles
  foto_url         text,
  precio           numeric(10,2) check (precio >= 0),
  costo_materiales numeric(10,2) check (costo_materiales >= 0),
  estado           text not null default 'disponible'
                   check (estado in ('en_proceso', 'disponible', 'reservada', 'vendida')),
  fecha_terminada  date,
  creado_en        timestamptz not null default now()
);


-- ---------------------------------------------------------------------
-- VENTAS: ferias, ventas (la "boleta") y detalle_venta (sus líneas)
-- ---------------------------------------------------------------------

create table ferias (
  id           bigint generated always as identity primary key,
  nombre       text not null,
  lugar        text,
  fecha        date not null,
  costo_puesto numeric(10,2) not null default 0 check (costo_puesto >= 0),
  notas        text
);

create table ventas (
  id          bigint generated always as identity primary key,
  fecha       date not null default current_date,
  canal       text not null
              check (canal in ('feria', 'instagram', 'facebook', 'whatsapp', 'otro')),
  cliente_id  bigint references clientes(id),   -- sin "not null": en la feria puede quedar vacío
  feria_id    bigint references ferias(id),     -- solo se llena si canal = 'feria'
  metodo_pago text check (metodo_pago in ('efectivo', 'yape', 'plin', 'transferencia', 'tarjeta', 'otro')),
  descuento   numeric(10,2) not null default 0 check (descuento >= 0),
  total       numeric(10,2) not null check (total >= 0),
  estado      text not null default 'pagada'
              check (estado in ('pendiente', 'pagada', 'entregada')),
  notas       text,
  creado_en   timestamptz not null default now(),
  -- Regla entre columnas: si la venta tiene feria, el canal tiene que ser 'feria'.
  check (feria_id is null or canal = 'feria')
);

create table detalle_venta (
  id             bigint generated always as identity primary key,
  -- on delete cascade: si se borra una venta, se borran sus líneas con ella.
  venta_id       bigint not null references ventas(id) on delete cascade,
  -- unique: una pieza única solo puede venderse una vez.
  pieza_id       bigint not null unique references piezas(id),
  precio_cobrado numeric(10,2) not null check (precio_cobrado >= 0)
);


-- ---------------------------------------------------------------------
-- COMPRAS: proveedores, compras y detalle_compra
-- ---------------------------------------------------------------------

create table proveedores (
  id        bigint generated always as identity primary key,
  nombre    text not null,
  contacto  text,
  telefono  text,
  que_vende text,
  notas     text
);

create table compras (
  id           bigint generated always as identity primary key,
  proveedor_id bigint not null references proveedores(id),
  fecha        date not null default current_date,
  total        numeric(10,2) not null check (total >= 0),
  notas        text,
  creado_en    timestamptz not null default now()
);

create table detalle_compra (
  id              bigint generated always as identity primary key,
  compra_id       bigint not null references compras(id) on delete cascade,
  descripcion     text not null,           -- ej. "lana acrílica roja"
  cantidad        numeric(10,2) not null check (cantidad > 0),
  unidad          text,                    -- ovillo, metro, kilo, unidad...
  precio_unitario numeric(10,2) not null check (precio_unitario >= 0)
);


-- ---------------------------------------------------------------------
-- CURSOS: cursos e inscripciones
-- ---------------------------------------------------------------------

create table cursos (
  id           bigint generated always as identity primary key,
  nombre       text not null,
  nivel        text check (nivel in ('basico', 'intermedio', 'avanzado')),
  modalidad    text check (modalidad in ('presencial', 'online')),
  fecha_inicio date,
  cupos        int check (cupos > 0),
  precio       numeric(10,2) check (precio >= 0),
  lugar        text,
  creado_en    timestamptz not null default now()
);

create table inscripciones (
  id           bigint generated always as identity primary key,
  curso_id     bigint not null references cursos(id),
  cliente_id   bigint not null references clientes(id),
  fecha        date not null default current_date,
  monto_pagado numeric(10,2) not null default 0 check (monto_pagado >= 0),
  estado_pago  text not null default 'pendiente'
               check (estado_pago in ('pendiente', 'parcial', 'pagado')),
  -- Una alumna no puede inscribirse dos veces al mismo curso.
  unique (curso_id, cliente_id)
);


-- ---------------------------------------------------------------------
-- ÍNDICES
-- Un índice es como el índice de un libro: permite encontrar filas sin
-- leer la tabla entera. Postgres crea uno solo para las claves primarias
-- y los "unique"; para las claves foráneas conviene crearlos a mano,
-- porque son las columnas que más se usan para unir tablas.
-- ---------------------------------------------------------------------

create index on modelos (categoria_id);
create index on piezas (modelo_id);
create index on ventas (cliente_id);
create index on ventas (feria_id);
create index on ventas (fecha);          -- los reportes por mes filtran por fecha
create index on detalle_venta (venta_id);
create index on compras (proveedor_id);
create index on detalle_compra (compra_id);
create index on inscripciones (cliente_id);
