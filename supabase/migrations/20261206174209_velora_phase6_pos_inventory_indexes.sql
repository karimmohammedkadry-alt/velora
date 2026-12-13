-- Supporting indexes for transactional POS and inventory history lookups.
create index if not exists inventory_movements_variant_id_idx on public.inventory_movements(variant_id);
create index if not exists inventory_movements_created_by_idx on public.inventory_movements(created_by);
create index if not exists pos_invoice_items_invoice_id_idx on public.pos_invoice_items(invoice_id);
create index if not exists pos_invoice_items_product_id_idx on public.pos_invoice_items(product_id);
create index if not exists pos_invoice_items_variant_id_idx on public.pos_invoice_items(variant_id);
create index if not exists pos_invoices_created_by_idx on public.pos_invoices(created_by);
