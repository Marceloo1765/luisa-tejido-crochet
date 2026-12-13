-- =====================================================================
-- Migración 7: función registrar_venta (la usa el formulario del celular)
--
-- ¿Por qué una función y no insertar directo desde el formulario?
-- Registrar una venta son varios pasos: (opcional) crear la clienta,
-- crear la venta, agregar cada pieza, calcular el total. Si la conexión
-- del celular se corta a la mitad, podría quedar una venta sin piezas.
--
-- Una función en la base corre como una TRANSACCIÓN: o se hacen todos
-- los pasos, o no se hace ninguno. Además el total lo calcula la base,
-- no el celular, así que siempre cuadra con el detalle.
--
-- p_piezas llega como JSON, por ejemplo:
--   [{"pieza_id": 12, "precio": 120}, {"pieza_id": 30, "precio": 45}]
-- =====================================================================

create or replace function registrar_venta(
  p_canal            text,
  p_piezas           jsonb,
  p_fecha            date    default current_date,
  p_feria_id         bigint  default null,
  p_cliente_id       bigint  default null,
  p_cliente_nombre   text    default null,   -- si es una clienta nueva
  p_cliente_contacto text    default null,   -- teléfono o @instagram
  p_metodo_pago      text    default null,
  p_descuento        numeric default 0,
  p_estado           text    default 'pagada',
  p_notas            text    default null
)
returns bigint                      -- devuelve el id de la venta creada
language plpgsql
security invoker                    -- corre con los permisos de quien la llama (respeta RLS)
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

  -- 1. Clienta nueva (opcional)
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

  -- 2. La venta (total provisional 0)
  insert into public.ventas (fecha, canal, cliente_id, feria_id, metodo_pago,
                             descuento, total, estado, notas)
  values (p_fecha, p_canal, v_cliente_id, p_feria_id, p_metodo_pago,
          coalesce(p_descuento, 0), 0, p_estado, p_notas)
  returning id into v_venta_id;

  -- 3. Las piezas. jsonb_to_recordset convierte el JSON en filas.
  --    El trigger trg_estado_pieza las marca como vendidas solo.
  insert into public.detalle_venta (venta_id, pieza_id, precio_cobrado)
  select v_venta_id, x.pieza_id, x.precio
  from jsonb_to_recordset(p_piezas) as x(pieza_id bigint, precio numeric);

  -- 4. Total = suma de precios - descuento
  select sum(precio_cobrado) into v_subtotal
  from public.detalle_venta where venta_id = v_venta_id;

  update public.ventas
  set total = greatest(v_subtotal - coalesce(p_descuento, 0), 0)
  where id = v_venta_id;

  return v_venta_id;
end;
$$;

-- Solo usuarios con sesión iniciada pueden llamarla; los anónimos no.
revoke execute on function registrar_venta from public, anon;
grant execute on function registrar_venta to authenticated;

-- La función del trigger no debe poder llamarse desde la API.
revoke execute on function actualizar_estado_pieza from public, anon, authenticated;
