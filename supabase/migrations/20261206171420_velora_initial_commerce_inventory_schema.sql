create extension if not exists pgcrypto;

do $$ begin
  create type public.velora_product_size as enum ('S','M','L','XL','XXL');
exception when duplicate_object then null; end $$;

create table public.admin_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  role text not null default 'owner' check (role in ('owner')),
  created_at timestamptz not null default now()
);

create table public.suppliers (
  id text primary key, name text not null, specialty text not null, city text, contact_phone text,
  quality_score numeric(5,2) not null default 0 check (quality_score between 0 and 100),
  on_time_rate numeric(5,2) not null default 0 check (on_time_rate between 0 and 100),
  lead_time_hours integer not null default 24 check (lead_time_hours >= 0),
  active boolean not null default true, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table public.products (
  id text primary key, sku text not null unique,
  category text not null check (category in ('hoodies','sweatpants')),
  sub_category text not null, name text not null, subtitle text not null default '', description text not null default '',
  fabric text not null default '', fit_note text not null default '',
  sales_count integer not null default 0 check (sales_count >= 0), release_order integer not null default 0,
  price_egp numeric(12,2) not null check (price_egp >= 0),
  original_price_egp numeric(12,2) check (original_price_egp is null or original_price_egp >= 0),
  is_new_drop boolean not null default false, is_flash_sale boolean not null default false, price_drop_label text,
  style_tags text[] not null default '{}', supplier_id text references public.suppliers(id) on delete set null,
  cost_egp numeric(12,2) not null default 0 check (cost_egp >= 0),
  approval_status text not null default 'pending' check (approval_status in ('approved','pending','rejected')),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table public.product_variants (
  id uuid primary key default gen_random_uuid(), product_id text not null references public.products(id) on delete cascade,
  color_id text not null, color_name text not null, color_hex text not null check (color_hex ~ '^#[0-9A-Fa-f]{6}$'),
  image_url text not null default '', size public.velora_product_size not null,
  stock integer not null default 0 check (stock >= 0), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique(product_id, color_id, size)
);

create table public.inventory_movements (
  id uuid primary key default gen_random_uuid(), variant_id uuid not null references public.product_variants(id) on delete restrict,
  movement_type text not null check (movement_type in ('opening','restock','sale','return','adjustment','reservation','reservation_release')),
  quantity_delta integer not null check (quantity_delta <> 0), reference_type text, reference_id text, note text,
  created_by uuid references auth.users(id) on delete set null, created_at timestamptz not null default now()
);

create table public.customers (
  id uuid primary key default gen_random_uuid(), full_name text not null, phone text not null, email text, city text, address text,
  loyalty_points integer not null default 0 check (loyalty_points >= 0),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index customers_phone_idx on public.customers(phone);

create table public.orders (
  order_id text primary key, customer_id uuid references public.customers(id) on delete set null,
  customer_name text not null, customer_phone text not null, city text not null, address text not null,
  source text not null default 'online' check (source in ('online','pos')),
  payment_method text not null check (payment_method in ('instapay','wallet','cash','card','cod')),
  payment_ref text, payment_verified boolean not null default false,
  subtotal_egp numeric(12,2) not null check (subtotal_egp >= 0),
  bundle_discount_egp numeric(12,2) not null default 0 check (bundle_discount_egp >= 0),
  first_order_discount_egp numeric(12,2) not null default 0 check (first_order_discount_egp >= 0),
  coupon_discount_egp numeric(12,2) not null default 0 check (coupon_discount_egp >= 0),
  gift_card_discount_egp numeric(12,2) not null default 0 check (gift_card_discount_egp >= 0),
  loyalty_discount_egp numeric(12,2) not null default 0 check (loyalty_discount_egp >= 0),
  shipping_egp numeric(12,2) not null default 0 check (shipping_egp >= 0), total_egp numeric(12,2) not null check (total_egp >= 0),
  status text not null default 'pending' check (status in ('pending','confirmed','processing','shipped','delivered','cancelled','returned')),
  current_step text not null default 'confirmed' check (current_step in ('confirmed','atelier_qc','dispatched','out_for_delivery','delivered')),
  estimated_delivery text, courier_name text, points_earned integer not null default 0 check (points_earned >= 0),
  points_redeemed integer not null default 0 check (points_redeemed >= 0),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index orders_customer_phone_idx on public.orders(customer_phone);
create index orders_created_at_idx on public.orders(created_at desc);
create index orders_status_idx on public.orders(status);

create table public.order_items (
  id uuid primary key default gen_random_uuid(), order_id text not null references public.orders(order_id) on delete cascade,
  product_id text references public.products(id) on delete set null, variant_id uuid references public.product_variants(id) on delete set null,
  supplier_id text references public.suppliers(id) on delete set null, product_name_snapshot text not null, sku_snapshot text not null,
  size public.velora_product_size not null, color_id_snapshot text not null, quantity integer not null check (quantity > 0),
  unit_price_egp numeric(12,2) not null check (unit_price_egp >= 0), unit_cost_egp numeric(12,2) not null default 0 check (unit_cost_egp >= 0),
  created_at timestamptz not null default now()
);
create index order_items_order_id_idx on public.order_items(order_id);

create table public.payment_transactions (
  id uuid primary key default gen_random_uuid(), order_id text not null references public.orders(order_id) on delete cascade,
  payment_method text not null check (payment_method in ('instapay','wallet','cash','card','cod')),
  payment_reference text, receipt_path text, amount_egp numeric(12,2) not null check (amount_egp >= 0),
  status text not null default 'pending' check (status in ('pending','verified','rejected','refunded')),
  verified_by uuid references auth.users(id) on delete set null, verified_at timestamptz, created_at timestamptz not null default now()
);

create table public.shipment_events (
  id uuid primary key default gen_random_uuid(), order_id text not null references public.orders(order_id) on delete cascade,
  step text not null check (step in ('confirmed','atelier_qc','dispatched','out_for_delivery','delivered')),
  location text not null, note text not null, occurred_at timestamptz not null default now()
);
create index shipment_events_order_time_idx on public.shipment_events(order_id, occurred_at);

create table public.return_requests (
  id uuid primary key default gen_random_uuid(), order_id text not null references public.orders(order_id) on delete cascade,
  rma_code text not null unique, request_type text not null check (request_type in ('return','exchange')),
  reason text not null, status text not null default 'pending_review' check (status in ('pending_review','approved_pickup','refunded','rejected')),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table public.pos_invoices (
  id text primary key, customer_name text not null default 'عميل مباشر', payment_method text not null,
  status text not null default 'مكتمل' check (status in ('مكتمل','مرتجع')),
  discount_percent numeric(5,2) not null default 0 check (discount_percent between 0 and 50),
  total_amount_egp numeric(12,2) not null check (total_amount_egp >= 0), notes text,
  created_by uuid references auth.users(id) on delete set null, created_at timestamptz not null default now()
);
create index pos_invoices_created_at_idx on public.pos_invoices(created_at desc);

create table public.pos_invoice_items (
  id uuid primary key default gen_random_uuid(), invoice_id text not null references public.pos_invoices(id) on delete cascade,
  product_id text references public.products(id) on delete set null, variant_id uuid references public.product_variants(id) on delete set null,
  product_name_snapshot text not null, sku_snapshot text not null, category_snapshot text not null,
  size public.velora_product_size not null, quantity integer not null check (quantity > 0),
  unit_price_egp numeric(12,2) not null check (unit_price_egp >= 0), unit_cost_egp numeric(12,2) not null default 0 check (unit_cost_egp >= 0)
);

create table public.coupons (
  code text primary key, discount_percent numeric(5,2) not null check (discount_percent between 0 and 100),
  min_order_egp numeric(12,2) not null default 0 check (min_order_egp >= 0), active boolean not null default true,
  uses_count integer not null default 0 check (uses_count >= 0), label text not null default '', created_at timestamptz not null default now()
);

create table public.gift_cards (
  code text primary key, amount_egp numeric(12,2) not null check (amount_egp >= 0),
  remaining_egp numeric(12,2) not null check (remaining_egp >= 0 and remaining_egp <= amount_egp),
  recipient_name text not null, created_at timestamptz not null default now()
);

create table public.product_reviews (
  id text primary key, product_id text not null references public.products(id) on delete cascade,
  author text not null, rating integer not null check (rating between 1 and 5), comment text not null,
  verified_purchase boolean not null default false, created_at timestamptz not null default now()
);

create table public.loyalty_transactions (
  id uuid primary key default gen_random_uuid(), customer_id uuid not null references public.customers(id) on delete cascade,
  order_id text references public.orders(order_id) on delete set null, points_delta integer not null check (points_delta <> 0),
  reason text not null, created_at timestamptz not null default now()
);

create table public.store_settings (
  singleton boolean primary key default true check (singleton), store_name text not null default 'VELORA',
  free_shipping_threshold_egp numeric(12,2) not null default 2500, shipping_fee_egp numeric(12,2) not null default 95,
  first_order_discount_percent numeric(5,2) not null default 10, bundle_discount_percent numeric(5,2) not null default 15,
  flash_sale_active boolean not null default true, whatsapp_number text not null default '', updated_at timestamptz not null default now()
);
insert into public.store_settings(singleton) values (true) on conflict (singleton) do nothing;

create or replace function public.set_updated_at() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end; $$;

do $$ declare t text; begin
  foreach t in array array['suppliers','products','product_variants','customers','orders','return_requests','store_settings'] loop
    execute format('create trigger %I before update on public.%I for each row execute function public.set_updated_at()', 'set_updated_at_' || t, t);
  end loop;
end $$;

create or replace function public.is_velora_admin() returns boolean language sql stable as $$
  select exists (select 1 from public.admin_profiles ap where ap.user_id = (select auth.uid()) and ap.role = 'owner');
$$;

alter table public.admin_profiles enable row level security;
create policy "Admin profile can be read by its owner" on public.admin_profiles for select to authenticated using (user_id = (select auth.uid()));

do $$ declare t text; begin
  foreach t in array array['suppliers','products','product_variants','inventory_movements','customers','orders','order_items','payment_transactions','shipment_events','return_requests','pos_invoices','pos_invoice_items','coupons','gift_cards','product_reviews','loyalty_transactions','store_settings'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy "VELORA owner full access" on public.%I for all to authenticated using (public.is_velora_admin()) with check (public.is_velora_admin())', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

create policy "Public can read approved products" on public.products for select to anon, authenticated using (approval_status = 'approved');
create policy "Public can read variants of approved products" on public.product_variants for select to anon, authenticated using (exists (select 1 from public.products p where p.id = product_variants.product_id and p.approval_status = 'approved'));
create policy "Public can read reviews of approved products" on public.product_reviews for select to anon, authenticated using (exists (select 1 from public.products p where p.id = product_reviews.product_id and p.approval_status = 'approved'));

grant usage on schema public to anon, authenticated;
grant select on public.products, public.product_variants, public.product_reviews to anon, authenticated;
grant select on public.admin_profiles to authenticated;
grant execute on function public.is_velora_admin() to authenticated;
