-- =====================================================================
-- Migración 2: seguridad con Row Level Security (RLS)
--
-- En Supabase, las tablas se pueden leer desde internet con la "clave
-- pública" del proyecto (la que va en una app o formulario web). Si no
-- activamos RLS, cualquiera con esa clave podría ver o borrar los datos.
--
-- Activar RLS = "nadie puede tocar esta tabla, salvo lo que una política
-- permita". La política de abajo permite todo SOLO a usuarios que
-- iniciaron sesión (rol "authenticated"), es decir, tu mamá y tú.
-- Los visitantes anónimos (rol "anon") no pueden hacer nada.
--
-- Importante: en el panel de Supabase hay que desactivar el registro
-- público de usuarios (Authentication > Sign In / Providers > "Allow new
-- users to sign up"), para que nadie más pueda crearse una cuenta.
-- =====================================================================

do $$
declare
  t text;
begin
  foreach t in array array[
    'clientes', 'categorias', 'modelos', 'piezas', 'ferias', 'ventas',
    'detalle_venta', 'proveedores', 'compras', 'detalle_compra',
    'cursos', 'inscripciones'
  ]
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format(
      'create policy "solo usuarios con sesion" on public.%I
         for all to authenticated using (true) with check (true)', t);
  end loop;
end $$;
