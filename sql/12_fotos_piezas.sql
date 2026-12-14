-- 12. Fotos de las piezas (Supabase Storage)
-- ---------------------------------------------------------------
-- Las fotos NO se guardan dentro de la tabla: van a un "bucket" (una carpeta
-- en la nube) y en piezas.foto_url guardamos solo el enlace a la foto.
-- Así la base sigue liviana y las fotos se sirven rápido.
--
-- El bucket es PÚBLICO para LEER: quien tenga el enlace exacto puede ver la
-- foto (sirve para mandarla por WhatsApp o Instagram). Son fotos de productos,
-- no datos privados. Nadie puede LISTAR las fotos sin sesión.
-- SUBIR, CAMBIAR o BORRAR fotos solo se puede con sesión iniciada.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos-piezas', 'fotos-piezas', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "fotos: ver con sesion" on storage.objects
  for select to authenticated using (bucket_id = 'fotos-piezas');
create policy "fotos: subir con sesion" on storage.objects
  for insert to authenticated with check (bucket_id = 'fotos-piezas');
create policy "fotos: cambiar con sesion" on storage.objects
  for update to authenticated using (bucket_id = 'fotos-piezas');
create policy "fotos: borrar con sesion" on storage.objects
  for delete to authenticated using (bucket_id = 'fotos-piezas');
