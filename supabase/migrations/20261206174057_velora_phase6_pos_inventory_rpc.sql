-- VELORA Phase 6: secure transactional point-of-sale and inventory RPCs.
-- SECURITY INVOKER keeps the existing RLS policies in force.
create or replace function public.admin_restock_variant(p_variant_id uuid,p_quantity integer,p_note text default null)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_stock integer;
begin
 if auth.uid() is null or not public.is_velora_admin() then raise exception 'غير مصرح بتنفيذ العملية' using errcode='42501'; end if;
 if p_variant_id is null or p_quantity is null or p_quantity<=0 then raise exception 'أدخل كمية تزويد صحيحة أكبر من صفر' using errcode='22023'; end if;
 update public.product_variants set stock=stock+p_quantity,updated_at=now() where id=p_variant_id returning stock into v_stock;
 if not found then raise exception 'المقاس المحدد غير موجود' using errcode='P0002'; end if;
 insert into public.inventory_movements(variant_id,movement_type,quantity_delta,reference_type,reference_id,note,created_by)
 values(p_variant_id,'restock',p_quantity,'manual_restock',p_variant_id::text,nullif(btrim(coalesce(p_note,'')),''),auth.uid());
 return jsonb_build_object('variant_id',p_variant_id,'stock',v_stock,'added',p_quantity);
end $$;

create or replace function public.admin_create_pos_invoice(p_customer_name text,p_payment_method text,p_discount_percent numeric,p_notes text,p_items jsonb)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_line record; v_variant record; v_invoice_id text; v_subtotal numeric(12,2):=0; v_total numeric(12,2); v_discount numeric(5,2):=coalesce(p_discount_percent,0); v_stock integer; v_item_count integer:=0;
begin
 if auth.uid() is null or not public.is_velora_admin() then raise exception 'غير مصرح بتنفيذ العملية' using errcode='42501'; end if;
 if p_items is null or jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'الفاتورة يجب أن تحتوي على صنف واحد على الأقل' using errcode='22023'; end if;
 if v_discount<0 or v_discount>50 then raise exception 'نسبة الخصم يجب أن تكون بين 0 و50%%' using errcode='22023'; end if;
 if nullif(btrim(coalesce(p_payment_method,'')),'') is null then raise exception 'حدد طريقة الدفع' using errcode='22023'; end if;
 if exists(select 1 from jsonb_to_recordset(p_items) as x(variant_id uuid,quantity integer) where x.variant_id is null or x.quantity is null or x.quantity<=0) then raise exception 'بيانات الأصناف أو الكميات غير صحيحة' using errcode='22023'; end if;
 for v_line in select x.variant_id,sum(x.quantity)::integer quantity from jsonb_to_recordset(p_items) as x(variant_id uuid,quantity integer) group by x.variant_id order by x.variant_id loop
  select v.id,v.product_id,v.size,v.stock,p.name,p.sku,p.category,p.price_egp,p.cost_egp into v_variant
  from public.product_variants v join public.products p on p.id=v.product_id
  where v.id=v_line.variant_id and p.approval_status='approved' for update of v;
  if not found then raise exception 'أحد المقاسات غير موجود أو المنتج غير معتمد للبيع' using errcode='P0002'; end if;
  if v_variant.stock<v_line.quantity then raise exception 'المخزون غير كافٍ للصنف: % / المقاس % (المتاح: %)',v_variant.name,v_variant.size,v_variant.stock using errcode='23514'; end if;
  v_subtotal:=v_subtotal+(v_variant.price_egp*v_line.quantity); v_item_count:=v_item_count+1;
 end loop;
 v_total:=round(v_subtotal*(1-v_discount/100),2);
 v_invoice_id:='VL-'||to_char(now(),'YYMMDDHH24MISS')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,6));
 insert into public.pos_invoices(id,customer_name,payment_method,status,discount_percent,total_amount_egp,notes,created_by)
 values(v_invoice_id,coalesce(nullif(btrim(p_customer_name),''),'عميل مباشر'),p_payment_method,'مكتمل',v_discount,v_total,nullif(btrim(coalesce(p_notes,'')),''),auth.uid());
 for v_line in select x.variant_id,sum(x.quantity)::integer quantity from jsonb_to_recordset(p_items) as x(variant_id uuid,quantity integer) group by x.variant_id order by x.variant_id loop
  select v.id,v.product_id,v.size,p.name,p.sku,p.category,p.price_egp,p.cost_egp into v_variant
  from public.product_variants v join public.products p on p.id=v.product_id where v.id=v_line.variant_id;
  update public.product_variants set stock=stock-v_line.quantity,updated_at=now() where id=v_line.variant_id and stock>=v_line.quantity returning stock into v_stock;
  if not found then raise exception 'تغير المخزون أثناء تنفيذ البيع؛ أعد المحاولة' using errcode='40001'; end if;
  insert into public.pos_invoice_items(invoice_id,product_id,variant_id,product_name_snapshot,sku_snapshot,category_snapshot,size,quantity,unit_price_egp,unit_cost_egp)
  values(v_invoice_id,v_variant.product_id,v_variant.id,v_variant.name,v_variant.sku,v_variant.category,v_variant.size,v_line.quantity,v_variant.price_egp,v_variant.cost_egp);
  insert into public.inventory_movements(variant_id,movement_type,quantity_delta,reference_type,reference_id,note,created_by)
  values(v_variant.id,'sale',-v_line.quantity,'pos_invoice',v_invoice_id,'بيع من نقطة البيع',auth.uid());
 end loop;
 return jsonb_build_object('invoice_id',v_invoice_id,'subtotal_egp',v_subtotal,'discount_percent',v_discount,'total_amount_egp',v_total,'distinct_items',v_item_count);
end $$;

create or replace function public.admin_return_pos_invoice(p_invoice_id text,p_note text default null)
returns jsonb language plpgsql security invoker set search_path=''
as $$
declare v_invoice public.pos_invoices%rowtype; v_line record; v_stock integer; v_returned integer:=0;
begin
 if auth.uid() is null or not public.is_velora_admin() then raise exception 'غير مصرح بتنفيذ العملية' using errcode='42501'; end if;
 if nullif(btrim(coalesce(p_invoice_id,'')),'') is null then raise exception 'رقم الفاتورة غير صحيح' using errcode='22023'; end if;
 select * into v_invoice from public.pos_invoices where id=p_invoice_id for update;
 if not found then raise exception 'الفاتورة غير موجودة' using errcode='P0002'; end if;
 if v_invoice.status='مرتجع' then raise exception 'تم إرجاع هذه الفاتورة بالفعل' using errcode='23505'; end if;
 for v_line in select variant_id,sum(quantity)::integer quantity from public.pos_invoice_items where invoice_id=p_invoice_id and variant_id is not null group by variant_id order by variant_id loop
  perform 1 from public.product_variants where id=v_line.variant_id for update;
  if not found then raise exception 'تعذر العثور على أحد المقاسات المرتبطة بالفاتورة' using errcode='P0002'; end if;
  update public.product_variants set stock=stock+v_line.quantity,updated_at=now() where id=v_line.variant_id returning stock into v_stock;
  insert into public.inventory_movements(variant_id,movement_type,quantity_delta,reference_type,reference_id,note,created_by)
  values(v_line.variant_id,'return',v_line.quantity,'pos_invoice_return',p_invoice_id,coalesce(nullif(btrim(coalesce(p_note,'')),''),'إرجاع فاتورة نقطة البيع'),auth.uid());
  v_returned:=v_returned+v_line.quantity;
 end loop;
 update public.pos_invoices set status='مرتجع' where id=p_invoice_id;
 return jsonb_build_object('invoice_id',p_invoice_id,'status','مرتجع','restored_quantity',v_returned);
end $$;

revoke all on function public.admin_restock_variant(uuid,integer,text) from public,anon;
revoke all on function public.admin_create_pos_invoice(text,text,numeric,text,jsonb) from public,anon;
revoke all on function public.admin_return_pos_invoice(text,text) from public,anon;
grant execute on function public.admin_restock_variant(uuid,integer,text) to authenticated;
grant execute on function public.admin_create_pos_invoice(text,text,numeric,text,jsonb) to authenticated;
grant execute on function public.admin_return_pos_invoice(text,text) to authenticated;
