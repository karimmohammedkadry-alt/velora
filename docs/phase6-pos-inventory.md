# VELORA Phase 6 — POS and inventory transactions

## Scope completed

- Added `admin_restock_variant`: adds stock to one exact color/size variant and writes an `inventory_movements` row in the same transaction.
- Added `admin_create_pos_invoice`: accepts exact `variant_id` + quantity lines, locks variants in stable order, validates approved products and available stock, calculates totals/discounts on the database, creates the invoice and invoice lines, decrements stock, and writes sale movements atomically.
- Added `admin_return_pos_invoice`: locks the invoice, rejects a second return, restores each sold variant, writes return movements, and changes the invoice status atomically.
- All three functions use `SECURITY INVOKER`, an empty `search_path`, and an explicit authenticated owner check. `EXECUTE` is revoked from `PUBLIC` and `anon`, and granted to `authenticated` only. Existing RLS policies remain active.
- Connected the dashboard sales, restock, and full-invoice-return flows to these RPCs.
- The sale form now selects an exact product + color + size variant; it no longer sells from an aggregate product/size stock total.
- Added indexes for the POS and inventory foreign-key lookups.

## Explicitly deferred

The product editor (add/edit/delete products and editing their color/size matrix) is intentionally deferred per the user's instruction. Product changes remain disabled in this phase. The store catalog is not modified by this phase.

## Verification

- Remote migrations applied: `20261206174057_velora_phase6_pos_inventory_rpc` and `20261206174209_velora_phase6_pos_inventory_indexes`.
- Verified all three RPCs exist with `SECURITY DEFINER = false`, `search_path = ''`, no `anon` EXECUTE privilege, and `authenticated` EXECUTE privilege.
- Supabase Security and Health advisors returned no findings.
- Performance advisor still reports pre-existing unindexed foreign keys elsewhere in the schema; indexes for the POS/inventory relationships touched in this phase were added.
- JavaScript syntax and local static serving checks are run as part of the release packaging.
- Live successful-sale, insufficient-stock, restock, and duplicate-return flows have not yet been exercised through the dashboard because the owner Auth account has not been created/signed in. No test invoice or stock movement was inserted into production data.

## RPC payloads

`admin_restock_variant`: `{ p_variant_id, p_quantity, p_note }`

`admin_create_pos_invoice`: `{ p_customer_name, p_payment_method, p_discount_percent, p_notes, p_items: [{ variant_id, quantity }] }`

`admin_return_pos_invoice`: `{ p_invoice_id, p_note }`
