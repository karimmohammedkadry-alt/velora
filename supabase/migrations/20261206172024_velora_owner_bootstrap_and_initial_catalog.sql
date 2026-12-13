create or replace function public.velora_create_owner_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if lower(coalesce(new.email, '')) = 'codexwork59@gmail.com' then
    insert into public.admin_profiles(user_id, display_name, role)
    values (
      new.id,
      coalesce(nullif(new.raw_user_meta_data->>'display_name',''), 'VELORA Owner'),
      'owner'
    )
    on conflict (user_id) do update
      set display_name = excluded.display_name,
          role = 'owner';
  end if;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_velora_owner on auth.users;
create trigger on_auth_user_created_velora_owner
after insert on auth.users
for each row execute function public.velora_create_owner_profile();

insert into public.products
(id, sku, category, sub_category, name, subtitle, description, fabric, fit_note, sales_count, release_order, price_egp, original_price_egp, is_new_drop, is_flash_sale, style_tags, approval_status)
values
('vlr-hoodie-01','VLR-HD01','hoodies','هودي أوفرسايز','هودي أوبسيديان أوفرسايز 500 جرام','قطن مصري ثقيل · كتف ساقط شبابي','هودي شبابي بقصّة أوفرسايز واسعة من قطن مبطّن بوزن 500 جرام لكل متر مربع، مع قبعة مزدوجة الطبقات وجيب أمامي مريح.','100% قطن مصري مشطّب بوزن 500gsm','Oversized',340,1,1450,1850,true,true,array['streetwear','hoodie'], 'approved'),
('vlr-sweat-02','VLR-SW02','sweatpants','سويتبانتس وايد ليج','سويتبانتس وايد ليج هيذر فحمي','فرينش تيري ناعم · ثنية أمامية أنيقة','بنطلون سويتبانتس شبابي بأرجل واسعة مريحة وخياطة طولية أمامية تمنحك إطلالة ستريت وير نظيفة.','92% قطن فرينش تيري · 8% بوليستر مرن 420gsm','Wide leg',295,2,1180,1400,true,true,array['streetwear','sweatpants'], 'approved'),
('vlr-zip-05','VLR-ZP05','hoodies','زيب هودي','زيب هودي سيج زيتوني بسحّاب مزدوج','سحّاب معدني مزدوج الاتجاه · قصّة عصرية','هودي بسحّاب أمامي ثنائي الاتجاه مع خامة فليس دافئة عالية الكثافة.','100% قطن فليس ممشّط 480gsm','Relaxed',260,3,1590,null,true,false,array['streetwear','zip-hoodie'], 'approved'),
('vlr-sweat-cargo-03','VLR-SC03','sweatpants','سويتبانتس كارجو','سويتبانتس كارجو ستريت بجيوب جانبية','قطن تويل مرن · قصّة أوفرسايز عملية','سويتبانتس كارجو بجيوب جانبية مخفية وأربطة سفلية قابلة للتعديل عند الكاحل.','100% قطن فرينش تيري سميك 440gsm','Oversized',225,4,1320,null,false,false,array['streetwear','cargo'], 'approved'),
('vlr-hoodie-ivory-04','VLR-HI04','hoodies','هودي أوفرسايز','هودي فيلورا عاجي أوفرسايز 480 جرام','قطن ثقيل · لون عاجي هادئ','هودي بقصّة واسعة وخامة قطن ثقيل ولمسة ناعمة للاستخدام اليومي.','100% قطن ثقيل 480gsm','Oversized',190,5,1490,null,true,false,array['streetwear','hoodie'], 'approved'),
('vlr-sweat-mono-06','VLR-SM06','sweatpants','سويتبانتس وايد ليج','سويتبانتس مونوليث أسود ثقيل 450 جرام','قماش ثقيل · تصميم مينيمال','سويتبانتس أسود بقصّة واسعة وتفاصيل بسيطة تناسب الإطلالات اليومية.','قطن ثقيل 450gsm','Wide leg',170,6,1240,null,false,false,array['streetwear','sweatpants'], 'approved')
on conflict (id) do nothing;

with variant_source as (
  select * from (values
    ('vlr-hoodie-01','obsidian','أسود أوبسيديان','#0d0d0f','product_heavy_hoodie_1796573224107.jpg','{"S":8,"M":14,"L":19,"XL":3,"XXL":0}'::jsonb),
    ('vlr-hoodie-01','olive','أخضر زيتوني','#6f7a63','product_zip_hoodie_olive_1796573225914.jpg','{"S":0,"M":0,"L":0,"XL":0,"XXL":0}'::jsonb),
    ('vlr-hoodie-01','alabaster','عاجي فاتح','#efece6','product_cashmere_knit_1796572547314.jpg','{"S":0,"M":0,"L":0,"XL":0,"XXL":0}'::jsonb),
    ('vlr-sweat-02','charcoal','رمادي فحمي','#383b40','product_cargo_sweatpants_1796573225340.jpg','{"S":5,"M":11,"L":0,"XL":7,"XXL":4}'::jsonb),
    ('vlr-sweat-02','obsidian','أسود مطفي','#141417','product_tailored_trousers_1796572547320.jpg','{"S":0,"M":0,"L":0,"XL":0,"XXL":0}'::jsonb),
    ('vlr-zip-05','olive','سيج زيتوني','#737e67','product_zip_hoodie_olive_1796573225914.jpg','{"S":7,"M":10,"L":12,"XL":2,"XXL":3}'::jsonb),
    ('vlr-zip-05','obsidian','أسود أوبسيديان','#121214','product_heavy_hoodie_1796573224107.jpg','{"S":0,"M":0,"L":0,"XL":0,"XXL":0}'::jsonb),
    ('vlr-sweat-cargo-03','charcoal','رمادي فحمي','#383b40','product_cargo_sweatpants_1796573225340.jpg','{"S":6,"M":8,"L":9,"XL":4,"XXL":2}'::jsonb),
    ('vlr-sweat-cargo-03','obsidian','أسود مطفي','#141417','product_tailored_trousers_1796572547320.jpg','{"S":0,"M":0,"L":0,"XL":0,"XXL":0}'::jsonb),
    ('vlr-hoodie-ivory-04','alabaster','عاجي فاتح','#efece6','product_cashmere_knit_1796572547314.jpg','{"S":4,"M":8,"L":10,"XL":6,"XXL":1}'::jsonb),
    ('vlr-hoodie-ivory-04','obsidian','أسود أوبسيديان','#121214','product_heavy_hoodie_1796573224107.jpg','{"S":0,"M":0,"L":0,"XL":0,"XXL":0}'::jsonb),
    ('vlr-sweat-mono-06','obsidian','أسود مطفي','#141417','product_tailored_trousers_1796572547320.jpg','{"S":5,"M":9,"L":7,"XL":3,"XXL":2}'::jsonb),
    ('vlr-sweat-mono-06','charcoal','رمادي فحمي','#383b40','product_cargo_sweatpants_1796573225340.jpg','{"S":0,"M":0,"L":0,"XL":0,"XXL":0}'::jsonb)
  ) as v(product_id,color_id,color_name,color_hex,image_file,stock_json)
)
insert into public.product_variants(product_id,color_id,color_name,color_hex,image_url,size,stock)
select s.product_id,s.color_id,s.color_name,s.color_hex,
       'assets/images/'||s.image_file,
       kv.key::public.velora_product_size,
       kv.value::integer
from variant_source s
cross join lateral jsonb_each_text(s.stock_json) kv
on conflict (product_id,color_id,size) do nothing;

