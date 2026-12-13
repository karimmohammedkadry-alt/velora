alter function public.set_updated_at() set search_path = '';
alter function public.is_velora_admin() set search_path = '';

drop policy if exists "VELORA owner full access" on public.products;
drop policy if exists "VELORA owner full access" on public.product_variants;
drop policy if exists "VELORA owner full access" on public.product_reviews;

create policy "Products readable by public or owner" on public.products for select to anon, authenticated
using (approval_status = 'approved' or (select public.is_velora_admin()));
create policy "Product variants readable by public or owner" on public.product_variants for select to anon, authenticated
using ((select public.is_velora_admin()) or exists (select 1 from public.products p where p.id = product_variants.product_id and p.approval_status = 'approved'));
create policy "Reviews readable by public or owner" on public.product_reviews for select to anon, authenticated
using ((select public.is_velora_admin()) or exists (select 1 from public.products p where p.id = product_reviews.product_id and p.approval_status = 'approved'));

create policy "VELORA owner inserts products" on public.products for insert to authenticated with check ((select public.is_velora_admin()));
create policy "VELORA owner updates products" on public.products for update to authenticated using ((select public.is_velora_admin())) with check ((select public.is_velora_admin()));
create policy "VELORA owner deletes products" on public.products for delete to authenticated using ((select public.is_velora_admin()));
create policy "VELORA owner inserts variants" on public.product_variants for insert to authenticated with check ((select public.is_velora_admin()));
create policy "VELORA owner updates variants" on public.product_variants for update to authenticated using ((select public.is_velora_admin())) with check ((select public.is_velora_admin()));
create policy "VELORA owner deletes variants" on public.product_variants for delete to authenticated using ((select public.is_velora_admin()));
create policy "VELORA owner inserts reviews" on public.product_reviews for insert to authenticated with check ((select public.is_velora_admin()));
create policy "VELORA owner updates reviews" on public.product_reviews for update to authenticated using ((select public.is_velora_admin())) with check ((select public.is_velora_admin()));
create policy "VELORA owner deletes reviews" on public.product_reviews for delete to authenticated using ((select public.is_velora_admin()));
