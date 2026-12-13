insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('product-media', 'product-media', true, 8388608, array['image/jpeg','image/png','image/webp','image/avif']),
  ('payment-receipts', 'payment-receipts', false, 10485760, array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "VELORA public product media read" on storage.objects;
create policy "VELORA public product media read" on storage.objects for select to anon, authenticated using (bucket_id = 'product-media');

drop policy if exists "VELORA owner manages media and receipts" on storage.objects;
create policy "VELORA owner manages media and receipts" on storage.objects for all to authenticated
using (bucket_id in ('product-media','payment-receipts') and (select public.is_velora_admin()))
with check (bucket_id in ('product-media','payment-receipts') and (select public.is_velora_admin()));
