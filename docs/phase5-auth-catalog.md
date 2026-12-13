# VELORA Phase 5 — Supabase Auth and Catalog

## Supabase project
- Project ref: `sxosvqqfiuggxcpgfmcr`
- Project URL: `https://sxosvqqfiuggxcpgfmcr.supabase.co`
- Region: West EU / Ireland
- Authorized owner email: `codexwork59@gmail.com`

## Auth setup
The Dashboard uses `@supabase/supabase-js` from jsDelivr and a publishable key. The only allowed owner email is hardcoded in the account setup flow and verified again by the database trigger. When that exact email is created in Supabase Auth, `public.velora_create_owner_profile()` inserts the `admin_profiles` row with role `owner`.

The trigger function's direct EXECUTE privilege is revoked from `public`, `anon`, and `authenticated`. The trigger itself remains able to run.

## Catalog seed
The original six product records were seeded. 13 color variants x five sizes = 65 `product_variants` records. The source catalog contains per-product/per-size stock but no per-color stock. To avoid duplicating stock, stock was assigned to the first listed color for each product and the other color variants were seeded with zero stock. Confirm/adjust the color-level stock with the owner before making the store live.

## Dashboard scope
- Auth: Supabase signup/sign-in/sign-out.
- Profile: reads the authenticated user's own `admin_profiles` row.
- Read data: `products` with `product_variants`, `pos_invoices` with `pos_invoice_items`.
- Writes: deliberately disabled in this milestone. Next phase must add transactional database functions for product edits, stock adjustments, POS sales and returns. Do not reactivate the legacy Express JSON API.

## Current data status
- Products: 6
- Product variants: 65
- Admin profiles: 0 (will be created on signup of the authorized email)
- Existing Auth user for the authorized email: none at the time of this check
- POS invoices: no imported historical invoices
