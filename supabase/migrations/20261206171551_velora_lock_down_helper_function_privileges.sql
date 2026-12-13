revoke all on function public.is_velora_admin() from public, anon;
grant execute on function public.is_velora_admin() to authenticated;
revoke all on function public.set_updated_at() from public, anon, authenticated;
