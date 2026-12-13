# VELORA Backend Architecture — Phase 4

## Project target

- Supabase project: `VELORA`
- Project ref: `sxosvqqfiuggxcpgfmcr`
- Region: `eu-west-1` (West EU / Ireland)
- PostgreSQL: 17
- Operating assumption: online-first, one owner/admin account initially.
- Frontend clients: Store (public), Dashboard (authenticated), Tauri Windows shell.

## What was applied

The database was empty before this phase. The following migrations were applied to the VELORA project:

1. `20261206171420_velora_initial_commerce_inventory_schema`
2. `20261206171433_velora_rls_policy_hardening`
3. `20261206171438_velora_remove_duplicate_read_policies`
4. `20261206171452_velora_storage_buckets_and_access`
5. `20261206171539_velora_restrict_anon_sensitive_table_grants`
6. `20261206171551_velora_lock_down_helper_function_privileges`

The schema contains 18 public tables. RLS is enabled on all 18. Anonymous table privileges were revoked for all sensitive tables (orders, payments, customers, POS, inventory, coupons, gift cards, settings, and admin profile). The `store_settings` singleton row is the only inserted business row. No demo customers, products, orders, invoices, receipts, or passwords were imported.

## Main data groups

- Catalog: `products`, `product_variants`, `suppliers`, `product_reviews`
- Inventory: `inventory_movements`
- Customers and commerce: `customers`, `orders`, `order_items`, `payment_transactions`
- Fulfilment: `shipment_events`, `return_requests`
- Store operations: `coupons`, `gift_cards`, `loyalty_transactions`, `store_settings`
- Point of sale: `pos_invoices`, `pos_invoice_items`
- Access control: `admin_profiles`

Product sizes are normalized into variant rows (`product_id + color_id + size`) instead of storing stock in a JSON object. Inventory movement records are retained as an audit trail; stock should be changed only through trusted transactional functions in the next backend phase.

## Security model

- Public clients can read approved products, their variants, approved-product reviews, and public objects in `product-media`.
- Unauthenticated clients do not receive direct table permissions for customers, orders, payments, invoices, stock movements, returns, coupons, gift cards, or store settings.
- Dashboard access is protected by Supabase Auth plus an `admin_profiles` row with role `owner`.
- Admin authorization is checked by `public.is_velora_admin()` and RLS policies. Users cannot insert or update their own admin role from the client.
- `payment-receipts` is a private Storage bucket. Customer uploads and public order lookups must be mediated by Edge Functions / signed upload URLs.
- `SUPABASE_SERVICE_ROLE_KEY` must remain server-side and must never be copied into HTML, CSS, browser JavaScript, or Tauri frontend assets.

The initial admin profile is intentionally not provisioned yet because no owner email/account was supplied. After the owner account is created through Supabase Auth, a trusted server-side provisioning step must insert its `auth.users.id` into `public.admin_profiles`. Do not expose a public "make me admin" endpoint.

## Required next backend work

1. Create trusted Edge Functions for:
   - `create-order`: validate cart items and current prices from the database, calculate discounts/shipping on the server, reserve/deduct stock atomically, create order and order items.
   - `create-payment-upload`: issue a short-lived signed upload URL for the private `payment-receipts` bucket.
   - `track-order`: return only a limited order timeline after verifying order number plus customer phone (with rate limiting).
   - `validate-promotion`: validate coupons/gift cards without exposing their full tables.
2. Add transactional Postgres RPCs for checkout, POS sale, cancellation, return/restock, and payment verification. These must update stock and append inventory movement records in one transaction.
3. Migrate Dashboard login from the current custom Express token flow to Supabase Auth. Keep all admin operations behind RLS.
4. Replace `Dashboard/server.ts` JSON-file persistence with Supabase queries. The current JSON store is only a temporary local backend and is not connected to the new schema.
5. Replace Store checkout/tracking placeholders with the Edge Function flows. The current converted Store still has UI stubs for order creation, receipt upload, tracking, reviews, and loyalty.
6. Import the product catalog only after confirming which entries are real products and reviewing their prices, costs, supplier IDs, images, and available stock. Existing seed order/customer examples are not production data.
7. Package Tauri with a remote Supabase connection. The desktop shell must not bundle a service-role key or depend on a publicly exposed local admin API.

## Current frontend/API compatibility notes

- The converted Dashboard currently expects `/api/auth/status`, `/api/auth/setup`, `/api/auth/login`, `/api/store`, `/api/products`, and `/api/invoices` endpoints from `Dashboard/server.ts`.
- The converted Store currently renders its catalog locally from `Store/js/products.js`; checkout and tracking are placeholders.
- Therefore, applying the database schema does **not** mean either frontend is already connected to Supabase. The adapter and Edge Functions are still required.
- Dashboard legacy inventory uses one stock quantity per size. The new schema supports stock by product + color + size. The next adapter must aggregate or select variants carefully so the UI does not accidentally combine different colors.

## Validation performed

- Confirmed project status `ACTIVE_HEALTHY` before schema changes.
- Confirmed the initial public schema had zero tables and zero migrations.
- Applied the four migrations listed above.
- Re-queried schema: 18 public tables; all 18 have RLS enabled; 27 policies exist.
- Supabase security/performance/health issue scan after hardening returned no findings at warning severity or above.
- Confirmed `store_settings` contains one default configuration row; no catalog or customer seed records were imported.

## Important operational note

The current converted frontend and Tauri scaffold are not production-ready yet. Do not publish the current app as a live store until the transactional backend functions, admin provisioning, real catalog import, and end-to-end checkout tests are complete.


## Phase 5 update (2026-12-06)

- Supabase Auth is now wired into the Dashboard frontend.
- Owner allowlist is restricted to `codexwork59@gmail.com`; a trigger creates the owner profile only for this exact email.
- The initial six catalog products and 65 size/color variants were seeded from the supplied project catalog. Stock was assigned only to each product's first listed color because the original source data specified stock by size at product level, not by color; other colors remain zero to avoid inventing availability.
- Dashboard reads products, variants, POS invoices and invoice lines from Supabase.
- The legacy JSON API has been disabled. Dashboard write operations remain intentionally disabled until transactional RPCs are implemented and tested.
